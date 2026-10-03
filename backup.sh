# Bootstrap a new machine:
# curl -fsSL https://raw.githubusercontent.com/trongbang86/bash/master/init.sh | bash
# # open new terminal, then:
# abp
# abp.backup # loads this file + custom_bash/backup.env.sh
# backup # create zip
#
# Restore on new machine:
# abp.backup
# backup.unzip /path/to/backup_YYYYMMDD.zip
#
# Required env vars (set in custom_bash/backup.env.sh):
# FILES_TO_BACKUP - bash array of paths to back up
# TMP_BACKUP - staging directory for rsync before zipping
# BACKUP_DESTINATION - directory where the final zip is written

function backup() {
 local destination="${BACKUP_DESTINATION:?BACKUP_DESTINATION is not set}"
 local tmp="${TMP_BACKUP:?TMP_BACKUP is not set}"

 if [ ${#FILES_TO_BACKUP[@]} -eq 0 ]; then
 echo "FILES_TO_BACKUP is empty — nothing to back up." >&2
 return 1
 fi

 local excludes=('.terraform' 'node_modules' '.venv')
 mkdir -p "$tmp"

 local copied_files=() failed_files=() excluded_files=()
 local manifest="$tmp/.backup.manifest"
 printf "# FORMAT: ORIGINAL_PATH\tSTAGING_ITEM\n# TMP_BACKUP=%s\n" "$tmp" > "$manifest"

 for FILE in "${FILES_TO_BACKUP[@]}"; do
 local orig="$FILE"
 local staging_name dest_file
 if "$FILE" == /* ; then
 staging_name=$(basename "$FILE")
 dest_file="$tmp/$staging_name"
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

 local date_suffix zip_file
 date_suffix=$(date +%Y%m%d)
 zip_file="$destination/backup_${date_suffix}.zip"
 mkdir -p "$destination"
 zip -rq "$zip_file" "$tmp"

 echo "Backup Summary:"
 echo "Destination: $zip_file"
 echo "Copied (${#copied_files[@]}):"
 for f in "${copied_files[@]}"; do echo " $f"; done
 [ ${#failed_files[@]} -gt 0 ] && echo "Failed (${#failed_files[@]}):" && for f in "${failed_files[@]}"; do echo " $f"; done
 [ ${#excluded_files[@]} -gt 0 ] && echo "Excluded before zip (${#excluded_files[@]}):" && for f in "${excluded_files[@]}"; do echo " $f"; done
}

# Restore a backup zip to a new machine with optional prefix remapping.
# Usage: backup.unzip /path/to/backup_YYYYMMDD.zip
function backup.unzip() {
 local zip_file="$1"
 [ -z "$zip_file" ] && echo "Usage: backup.unzip <zip_file>" >&2 && return 1
 [ ! -f "$zip_file" ] && echo "File not found: $zip_file" >&2 && return 1

 local tmp_dir
 tmp_dir=$(mktemp -d)
 echo "Extracting to $tmp_dir ..."
 unzip -q "$zip_file" -d "$tmp_dir"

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
 grep -v "^#" "$manifest" | awk -F'\t' '{printf " %-50s <- %s\n", $1, $2}'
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
 "$orig" == \#* && continue
 local clean_orig="${orig#\*}"
 local dest="${new_prefix}${clean_orig#$old_prefix}"
 local src="$full_staging/$staging_name"
 printf " %s\n -> %s\n" "$clean_orig" "$dest"
 entries+=("$orig")
 srcs+=("$src")
 dests+=("$dest")
 done < "$manifest"

 echo ""
 read -rp "Proceed with restore? [y/N] " confirm
 if "$confirm" != "y" && "$confirm" != "Y" ; then
 echo "Aborted."
 rm -rf "$tmp_dir"
 return 0
 fi

 local i ok=0 fail=0
 for i in "${!srcs[@]}"; do
 local src="${srcs[$i]}" dest="${dests[$i]}"
 if [ ! -e "$src" ]; then
 echo " SKIP (not in zip): $src"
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
 echo " OK: $dest"
 (( ok++ ))
 done

 rm -rf "$tmp_dir"
 echo ""
 echo "Restore complete: $ok restored, $fail skipped."
}
