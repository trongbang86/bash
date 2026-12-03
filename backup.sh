# Bootstrap a new machine:
#   curl -fsSL https://raw.githubusercontent.com/trongbang86/bash/master/init.sh | bash
#   # open new terminal, then:
#   abp
#   abp.backup    # loads this file + custom_bash/backup.env.sh
#   backup        # create zip (or zips, see BACKUP_NUM_PARTS)
#
# Restore on new machine:
#   abp.backup
#   backup.unzip /path/to/backup_YYYYMMDD.zip               # single zip
#   backup.unzip /path/to/backup_YYYYMMDD_part*.zip          # split backup (all parts)
#
# Required env vars (set in custom_bash/backup.env.sh):
#   FILES_TO_BACKUP    - bash array of paths to back up
#   TMP_BACKUP         - staging directory for rsync before zipping
#   BACKUP_DESTINATION - directory where the final zip is written
#   BACKUP_NUM_PARTS   - optional. 1 or -1 (default) disables splitting: one
#                        backup_YYYYMMDD.zip. When > 1, files/folders are grouped
#                        (largest-first, into whichever part is currently smallest
#                        by real compressed size) so the N parts come out roughly
#                        equal in size. Output is backup_YYYYMMDD_part1.N.zip,
#                        part2.N.zip, etc., each an independently extractable zip
#                        containing the full .backup.manifest plus only the files
#                        staged in that part.

# Recursively descend into any item larger than max_bytes so no single emitted
# item is too big to help balance the parts (unless it's an unsplittable file).
# Emits "size_bytes\tpath" lines.
function _backup_expand_item() {
  local path="$1" max_bytes="$2"
  local size_kb size
  size_kb=$(du -sk "$path" 2>/dev/null | awk '{print $1}')
  size=$(( size_kb * 1024 ))

  if [ ! -d "$path" ] || [ "$size" -le "$max_bytes" ]; then
    printf '%s\t%s\n' "$size" "$path"
    return
  fi

  local child found=0
  for child in "$path"/* "$path"/.[!.]*; do
    [ -e "$child" ] || continue
    found=1
    _backup_expand_item "$child" "$max_bytes"
  done
  [ "$found" -eq 0 ] && printf '%s\t%s\n' "$size" "$path"
}

# Splits the staged $tmp directory into exactly num_parts independent,
# individually-extractable zip parts (fewer if there aren't enough items),
# each containing the full manifest. Items are expanded (see
# _backup_expand_item) against a per-part size target, sorted largest-first,
# then greedily assigned one at a time to whichever part currently has the
# smallest REAL compressed .zip size (longest-processing-time-first bin
# packing) — so the parts come out roughly equal in size rather than one part
# being capped and the rest draining into a small leftover. Finished parts are
# moved into $destination (which may be a cloud-synced folder) only once fully
# built, so no partial/rewritten file is ever visible there mid-build.
# Prints the list of created zip paths (one per line).
function _backup_zip_balanced() {
  local tmp="$1" destination="$2" date_suffix="$3" num_parts="$4" manifest="$5"

  local item items=()
  for item in "$tmp"/* "$tmp"/.[!.]*; do
    [ -e "$item" ] || continue
    [ "$item" = "$manifest" ] && continue
    items+=("$item")
  done

  local total_bytes=0 size_kb
  for item in "${items[@]}"; do
    size_kb=$(du -sk "$item" 2>/dev/null | awk '{print $1}')
    total_bytes=$(( total_bytes + size_kb * 1024 ))
  done
  local target_bytes=$(( total_bytes / num_parts ))
  [ "$target_bytes" -le 0 ] && target_bytes=1

  local expanded
  expanded=$(mktemp)
  for item in "${items[@]}"; do
    _backup_expand_item "$item" "$target_bytes" >> "$expanded"
  done
  sort -t $'\t' -k1,1nr -o "$expanded" "$expanded"

  local item_count
  item_count=$(wc -l < "$expanded" | tr -d ' ')
  [ "$item_count" -gt 0 ] && [ "$item_count" -lt "$num_parts" ] && num_parts="$item_count"

  local build_dir
  build_dir=$(mktemp -d)

  local part_zips=() part_sizes=()
  local i
  for ((i = 1; i <= num_parts; i++)); do
    part_zips+=("$build_dir/backup_${date_suffix}_part${i}.${num_parts}.zip")
    zip -rq "${part_zips[$((i - 1))]}" "$manifest"
    part_sizes+=("$(stat -f%z "${part_zips[$((i - 1))]}" 2>/dev/null || stat -c%s "${part_zips[$((i - 1))]}" 2>/dev/null)")
  done

  local size path smallest_idx
  while IFS=$'\t' read -r size path; do
    smallest_idx=0
    for ((i = 1; i < num_parts; i++)); do
      [ "${part_sizes[$i]}" -lt "${part_sizes[$smallest_idx]}" ] && smallest_idx=$i
    done
    zip -rq "${part_zips[$smallest_idx]}" "$path"
    part_sizes[$smallest_idx]=$(stat -f%z "${part_zips[$smallest_idx]}" 2>/dev/null || stat -c%s "${part_zips[$smallest_idx]}" 2>/dev/null)
  done < "$expanded"

  rm -f "$expanded"

  local f
  for f in "${part_zips[@]}"; do
    mv "$f" "$destination/"
    echo "$destination/$(basename "$f")"
  done
  rmdir "$build_dir" 2>/dev/null
}

function backup() {
  local destination="${BACKUP_DESTINATION:?BACKUP_DESTINATION is not set}"
  local tmp="${TMP_BACKUP:?TMP_BACKUP is not set}"

  if [ ${#FILES_TO_BACKUP[@]} -eq 0 ]; then
    echo "FILES_TO_BACKUP is empty — nothing to back up." >&2
    return 1
  fi

  # Default excludes — can be overridden via BACKUP_EXCLUDES environment variable
  local default_excludes=('.terraform' 'node_modules' '.venv' '.git' 'dist' 'build' '.next' 'target' '.pytest_cache' '__pycache__')
  local excludes=()

  if [ -n "$BACKUP_EXCLUDES" ]; then
    IFS=':' read -ra excludes <<< "$BACKUP_EXCLUDES"
  else
    excludes=("${default_excludes[@]}")
  fi

  mkdir -p "$tmp"

  local copied_files=() failed_files=() excluded_files=()
  local manifest="$tmp/.backup.manifest"
  printf "# FORMAT: ORIGINAL_PATH\tSTAGING_ITEM\n# TMP_BACKUP=%s\n" "$tmp" > "$manifest"

  # Staging mirrors the original path (e.g. Users/me/.local/share/nvim/scratch)
  # so items with the same basename can't collide. Drop stale staging entries
  # left over from earlier layouts so they don't end up in the zip.
  local keep_tops=() entry top
  for entry in "${FILES_TO_BACKUP[@]}"; do
    if [[ "$entry" == /* ]]; then
      top="${entry#/}"
      top="${top%%/*}"
    else
      top="${entry#\*}"
      top=$(echo "$top" | tr '/' '-')
    fi
    keep_tops+=("$top")
  done
  local existing keep found
  for existing in "$tmp"/* "$tmp"/.[!.]*; do
    [ -e "$existing" ] || continue
    [ "$existing" = "$manifest" ] && continue
    found=0
    for keep in "${keep_tops[@]}"; do
      [ "$(basename "$existing")" = "$keep" ] && found=1 && break
    done
    [ "$found" -eq 0 ] && rm -rf "$existing"
  done

  for FILE in "${FILES_TO_BACKUP[@]}"; do
    local orig="$FILE"
    local staging_name dest_file
    if [[ "$FILE" == /* ]]; then
      staging_name="${FILE#/}"
      dest_file="$tmp/$staging_name"
      mkdir -p "$(dirname "$dest_file")"
    else
      FILE="${FILE#\*}"
      staging_name=$(echo "$FILE" | tr '/' '-')
      dest_file="$tmp/$staging_name"
    fi
    printf "%s\t%s\n" "$orig" "$staging_name" >> "$manifest"

    local rsync_excludes=()
    for ex in "${excludes[@]}"; do rsync_excludes+=("--exclude=$ex"); done

    local rsync_src="$FILE" rsync_dst="$dest_file"
    [ -d "$FILE" ] && rsync_src="$FILE/" && rsync_dst="$dest_file/"
    set +m
    if rsync -a --delete "${rsync_excludes[@]}" "$rsync_src" "$rsync_dst"; then
      copied_files+=("$FILE")
    else
      failed_files+=("$FILE")
    fi
    set -m
  done

  for ex in "${excludes[@]}"; do
    while IFS= read -r -d '' f; do
      excluded_files+=("$f")
      rm -rf "$f"
    done < <(find "$tmp" -name "$ex" -type d -print0)
  done

  local date_suffix
  date_suffix=$(date +%Y%m%d)
  mkdir -p "$destination"

  local num_parts="${BACKUP_NUM_PARTS:--1}"
  local destination_summary

  if [[ "$num_parts" =~ ^-?[0-9]+$ ]] && [ "$num_parts" -gt 1 ]; then
    echo "Splitting backup into ${num_parts} size-balanced parts..."
    destination_summary=$(_backup_zip_balanced "$tmp" "$destination" "$date_suffix" "$num_parts" "$manifest")
  else
    local zip_file="$destination/backup_${date_suffix}.zip"
    zip -rq "$zip_file" "$tmp"
    destination_summary="$zip_file"
  fi

  echo "Backup Summary:"
  echo "Destination:"
  echo "$destination_summary" | sed 's/^/  /'
  echo "Copied (${#copied_files[@]}):"
  for f in "${copied_files[@]}"; do echo "  $f"; done
  [ ${#failed_files[@]} -gt 0 ] && echo "Failed (${#failed_files[@]}):" && for f in "${failed_files[@]}"; do echo "  $f"; done
  [ ${#excluded_files[@]} -gt 0 ] && echo "Excluded before zip (${#excluded_files[@]}):" && for f in "${excluded_files[@]}"; do echo "  $f"; done
}

# Restore a backup zip (or split backup.unzip zip parts) to a new machine,
# with optional prefix remapping.
# Usage: backup.unzip /path/to/backup_YYYYMMDD.zip
#        backup.unzip /path/to/backup_YYYYMMDD_part*.zip   # all parts of a split backup
function backup.unzip() {
  local zip_files=("$@")
  [ ${#zip_files[@]} -eq 0 ] && echo "Usage: backup.unzip <zip_file> [zip_file ...]" >&2 && return 1

  local zip_file
  for zip_file in "${zip_files[@]}"; do
    [ ! -f "$zip_file" ] && echo "File not found: $zip_file" >&2 && return 1
  done

  local tmp_dir
  tmp_dir=$(mktemp -d)
  for zip_file in "${zip_files[@]}"; do
    echo "Extracting $zip_file to $tmp_dir ..."
    unzip -oq "$zip_file" -d "$tmp_dir"
  done

  local manifest
  manifest=$(find "$tmp_dir" -name ".backup.manifest" | head -1)
  if [ -z "$manifest" ]; then
    echo "No .backup.manifest found in zip — cannot determine original paths." >&2
    rm -rf "$tmp_dir"
    return 1
  fi

  local staging_root
  staging_root=$(grep "^# TMP_BACKUP=" "$manifest" | cut -d= -f2-)
  local full_staging="$tmp_dir/$(echo "$staging_root" | sed 's|^/||')"

  # Detect old prefix from first non-comment path
  local first_path
  first_path=$(grep -v "^#" "$manifest" | awk -F'\t' '{print $1}' | sed 's/^\*//' | head -1)
  local suggested_old
  suggested_old=$(echo "$first_path" | grep -oE '^/[^/]+/[^/]+' | head -1)

  echo ""
  echo "=== Items in this backup ==="
  grep -v "^#" "$manifest" | awk -F'\t' '{printf "  %-50s <- %s\n", $1, $2}'
  echo ""
  echo "Detected source prefix: $suggested_old"
  read -rp "Old prefix to replace [$suggested_old]: " old_prefix
  old_prefix="${old_prefix:-$suggested_old}"

  read -rp "New prefix (e.g. $HOME) [$HOME]: " new_prefix
  new_prefix="${new_prefix:-$HOME}"

  echo ""
  echo "=== Restore plan ==="
  local entries=() srcs=() dests=()
  while IFS=$'\t' read -r orig staging_name; do
    [[ "$orig" == \#* ]] && continue
    local clean_orig="${orig#\*}"
    local dest="${new_prefix}${clean_orig#$old_prefix}"
    local src="$full_staging/$staging_name"
    printf "  %s\n    -> %s\n" "$clean_orig" "$dest"
    entries+=("$orig")
    srcs+=("$src")
    dests+=("$dest")
  done < "$manifest"

  echo ""
  read -rp "Proceed with restore? [y/N] " confirm
  if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    echo "Aborted."
    rm -rf "$tmp_dir"
    return 0
  fi

  local i ok=0 fail=0
  for i in "${!srcs[@]}"; do
    local src="${srcs[$i]}" dest="${dests[$i]}"
    if [ ! -e "$src" ]; then
      echo "  SKIP (not in zip): $src"
      (( fail++ ))
      continue
    fi
    mkdir -p "$(dirname "$dest")"
    set +m
    if [ -d "$src" ]; then
      mkdir -p "$dest"
      rsync -a "$src/" "$dest/"
    else
      rsync -a "$src" "$dest"
    fi
    set -m
    echo "  OK: $dest"
    (( ok++ ))
  done

  rm -rf "$tmp_dir"
  echo ""
  echo "Restore complete: $ok restored, $fail skipped."
}

# Deletes the rsync staging dir ($TMP_BACKUP) and any half-built zip parts left
# in $TMPDIR by an interrupted backup. The next `backup` run recreates staging.
# Usage: backup.staging.cleanup [-y]   (-y skips the confirmation prompt)
function backup.staging.cleanup() {
  local tmp="${TMP_BACKUP:-}"
  case "$tmp" in
    ""|"/"|"$HOME"|"$HOME/"|"$HOME/Dev"|"$HOME/Dev/")
      echo "Refusing to clean unsafe TMP_BACKUP: '${tmp}'" >&2; return 1 ;;
  esac

  local leftovers=() d
  while IFS= read -r d; do
    [ -n "$d" ] && leftovers+=("$d")
  done < <(find "${TMPDIR:-/tmp}" -maxdepth 2 -name 'backup_*_part*.zip' -exec dirname {} \; 2>/dev/null | sort -u)

  [ -d "$tmp" ] && echo "Staging:  $tmp ($(du -sh "$tmp" 2>/dev/null | cut -f1))"
  for d in "${leftovers[@]}"; do echo "Leftover: $d ($(du -sh "$d" 2>/dev/null | cut -f1))"; done
  if [ ! -d "$tmp" ] && [ ${#leftovers[@]} -eq 0 ]; then
    echo "Nothing to clean."; return 0
  fi

  if [ "$1" != "-y" ]; then
    local confirm
    read -rp "Delete the above? [y/N] " confirm
    [[ "$confirm" == [yY] ]] || { echo "Aborted."; return 0; }
  fi

  [ -d "$tmp" ] && rm -rf "$tmp"
  for d in "${leftovers[@]}"; do rm -rf "$d"; done
  echo "Cleaned. Free space: $(df -h /System/Volumes/Data 2>/dev/null | awk 'NR==2{print $4}')"
}
