export IGNOREEOF=4   # Shell only exits after the 4th consecutive Ctrl-d

# Portable coloured prompts. Override BASH_PS1_STYLE before running abp to use
# short, medium, or long as the initial style.
PS1LONG="${PS1LONG:-\[\033[36m\]\u\[\033[m\]@\[\033[32m\]\h:\[\033[33;1m\]\W\[\033[36m\][\$(date +%H:%M:%S)]\[\033[m\] \n\$ }"
PS1MEDIUM="${PS1MEDIUM:-\[\033[33;1m\]\W\[\033[36m\][\$(date +%H:%M:%S)]\[\033[m\] \n\$ }"
PS1SHORT="${PS1SHORT:-\[\033[33;1m\]\W\[\033[m\] \$ }"
# ps1.mini: show as many dash-separated words as fit, abbreviate the rest as .x.y
# Override PS1MINI_LEN (default 15) to change the budget.
PS1MINI_LEN="${PS1MINI_LEN:-15}"
_ps1_dir() {
    local d="${PWD##*/}" max="$PS1MINI_LEN"
    if (( ${#d} <= max )); then printf '%s' "$d"; return; fi
    local -a parts
    IFS='-' read -ra parts <<< "$d"
    if (( ${#parts[@]} <= 1 )); then printf '%s…' "${d:0:$((max-1))}"; return; fi
    local n=${#parts[@]} result="" i
    for (( i=0; i<n; i++ )); do
        local next="${result:+$result-}${parts[$i]}"
        local remaining=$(( n - i - 1 ))
        # each remaining word contributes ".x" (2 chars) to the suffix
        if (( ${#next} + remaining * 2 <= max )); then
            result="$next"
        else
            break
        fi
    done
    local initials="" j
    for (( j=i; j<n; j++ )); do
        initials="${initials:+$initials.}${parts[$j]:0:1}"
    done
    [ -n "$result" ] && printf '%s.%s' "$result" "$initials" || printf '%s' "$initials"
}
PS1MINI="${PS1MINI:-\[\033[33;1m\]\$(_ps1_dir)\[\033[m\] \$ }"
export PS1LONG PS1MEDIUM PS1SHORT PS1MINI

ps1.long() { PS1=$PS1LONG; export PS1; }
ps1.medium() { PS1=$PS1MEDIUM; export PS1; }
ps1.short() { PS1=$PS1SHORT; export PS1; }
ps1.mini() { PS1=$PS1MINI; export PS1; }

if [[ $- == *i* ]]; then
    case "${BASH_PS1_STYLE:-short}" in
        long) ps1.long ;;
        medium) ps1.medium ;;
        short) ps1.short ;;
        mini) ps1.mini ;;
        *) printf 'Unknown BASH_PS1_STYLE: %s (using short)\n' "$BASH_PS1_STYLE" >&2; ps1.short ;;
    esac
fi

alias 'cd.=cd ~'
alias 'cd.bash=cd ~/bash'
alias 'cd.custom.bash=cd ~/custom_bash/'
alias 'cl=clear'
alias 'll=CLICOLOR_FORCE=1 ls -at'
alias 'll.10=ll | head -10'
alias 'll.grep=ll | grep -i'
alias 'lll=ll | less -R'
alias 'files.biggest=du -a . | sort -n -r | head -n 10'
alias 'vbp=nvim ~/.bash_profile'
alias "vbpa=nvim $BASH_PROFILE_AFTER"
alias "vbpb=nvim $BASH_PROFILE_BEFORE"
alias 'vteamocil=nvim ~/.teamocil'
function v() { if [ -d "${1:-.}" ]; then cd "$1" && nvim .; else nvim "$@"; fi; }
alias 'vbash=v ~/bash'
alias 'vcbash=v ~/custom_bash'
alias 'vdocs=v ~/Dev/docs'
tm.abp() { . "${BASH_DIR:-$HOME/bash}/tmux.sh"; }
alias 'find.no.git=find . ! \( -path "*/.git*" -prune \)'
alias 'find.smart=find . ! \( -path "*/.git*" -prune \) -and ! \( -path "*/node_modules*" -prune \) -and ! \( -path "*/bower_components*" -prune \) -and ! \( -path "*/.idea*" \) -and ! \( -path "*/build/*" \)'
alias 'hist=history | less'

# This searches and replaces content in the current folder
function grep.replace() {
  local file
  while IFS= read -r file; do bsed_in_place "s/$1/$2/g" "$file"; done < <(grep -RIl "$1" .)
}

# This adds more line breaks
function awk.more.lines() {
    awk '{printf("%s\n\n\n\n",$0)}'
}

function ps1 {
    if [ "$PS1" = "$PS1LONG" ]; then ps1.medium
    elif [ "$PS1" = "$PS1MEDIUM" ]; then ps1.short
    elif [ "$PS1" = "$PS1SHORT" ]; then ps1.mini
    else ps1.long
    fi
}

alias "t2f=tee $T2F"
alias "lt2f= less -R $T2F"
alias "vt2f= vim $T2F"

t2f.latest() {
    cb_file=/tmp/cb.t2f.latest.txt
    cb_i=$(wc -l $T2F | awk '{print $1}')
    echo 'Press Enter to continue...'; read DUMMY
    tail -$cb_i $T2F > $cb_file
    less -R $cb_file
    rm $cb_file
    unset cb_file
    unset cb_i
}


less.latest() {
    [ "$1" == "" ] && echo Please specify file... && return
    [ ! -f "$1" ] && echo File does not exist... && return
    i=$(wc -l "$1" | awk '{print $1}')
    echo The last line number at this moment is $i
    echo 'Press Enter to continue...'; read DUMMY
    less -R +$i "$1"
    unset i
}

function openssl.getCert() {
    read -p "Enter server: " server
    read -p "Enter port: " port
    read -p "Output .cer file: " file
    openssl s_client -showcerts -connect $server:$port -servername $server < /dev/null 2> /dev/null | openssl x509 -outform PEM > $file
    unset server
    unset port
    unset file
}

function ps.grep() {
    # add more lines between new lines
    # split -D with new lines for java
    ps aux | \
        grep $1 |  \
        sed $'s/$/\\\n\\\n\\\n\\\n\\\n/g' | \
        sed $'s/-D/\\\n-D/g' | \
        less
}

# Get the name of the corresponding script
# for the current folder
function scripts.name() {
    echo /tmp/scripts_$(pwd | sed 's/\//_/g' | sed 's/:/_/g').sh
}

# Creating on-the-fly script to edit
function scripts.edit() {
    vim $(scripts.name)
}

# Source the on-the-fly script
function scripts.source() {
    source $(scripts.name)
}

# Run the on-the-fly script
function scripts.run() {
    . $(scripts.name)
}

# Cross-platform clipboard helpers. platform.sh supplies bcopy/bpaste.
pwd.copy() { pwd | bcopy; }
pbl() { bpaste | less; }
vim.pb() { bpaste | nvim -R -; }
pbedit() {
    local file="${TMPDIR:-/tmp}/pbedit.$$"
    bpaste > "$file" || return
    vim "$file"
    bcopy < "$file"
    rm -f "$file"
}
git.add.from.clipboard() {
    bpaste | sed -e 's/^[[:space:]]*//' -e 's/^both modified://' -e 's/^modified://' -e 's/^deleted://' |
        while IFS= read -r file; do [ -n "$file" ] && git add -- "$file"; done
    git status
}
git.checkout.HEAD.from.clipboard() {
    bpaste | sed -e 's/^[[:space:]]*//' -e 's/^modified://' -e 's/^deleted://' |
        while IFS= read -r file; do [ -n "$file" ] && git checkout HEAD -- "$file"; done
    git status
}

function v() {
    if [ ! -t 0 ]; then
        nvim -
    elif [ -n "$1" ]; then
        local target
        target="$(cd "$(dirname "$1")" 2>/dev/null && pwd)/$(basename "$1")"
        if [ -d "$target" ]; then
            ( cd "$target" && nvim -c "NvimTreeOpen" )
        else
            local dir
            dir="$(dirname "$target")"
            ( cd "$dir" && nvim "$target" )
        fi
    else
        nvim -c "NvimTreeOpen"
    fi
}

function pbcopy.no.icons() {
    bpaste | python3 ~/bash/resources/pbcopy_no_icons.py | bcopy
}

function vim.diff.clipboard() {
    echo 'Please copy the first text object and hit enter'
    read -n1
    bpaste | fmt -130 | cat > /tmp/diff.file1
    echo 'Please copy the second text object and hit enter'
    read -n1
    bpaste | fmt -130 | cat > /tmp/diff.file2
    nvim -d /tmp/diff.file1 /tmp/diff.file2
}

function bqr() {
    bpaste | python3 ~/bash/resources/qr.py
}

function bqr.split() {
    bpaste | python3 ~/bash/resources/qr.py --split
}

# bqr.join < chunks.txt (stdout)
# bqr.join < chunks.txt | bcopy (to clipboard)
function bqr.join() {
    python3 ~/bash/resources/qr_join.py
}

# Encode: bqr.gz
# Decode: bqr.join.gz < chunks.txt
# bqr.join.gz < chunks.txt | bcopy
function bqr.gz() {
    bpaste | gzip | base64 | fold -w 76 | python3 ~/bash/resources/qr.py --split
}

# bqr.join.gz: join + decompress from stdin
# Usage: bqr.join.gz < chunks.txt | bcopy
function bqr.join.gz() {
    python3 ~/bash/resources/qr_join.py | base64 -d | gunzip
}

# bqr.gz.join: join + decompress from clipboard or file
# Usage: bqr.gz.join — reads chunks from clipboard
# bqr.gz.join chunks.txt — reads chunks from file
# bqr.gz.join | bcopy
function bqr.gz.join() {
    if [ -n "$1" ]; then
        python3 ~/bash/resources/qr_join.py < "$1" | base64 -d | gunzip
    else
        bpaste | python3 ~/bash/resources/qr_join.py | base64 -d | gunzip
    fi
}

# Full round-trip test: compress clipboard → split chunks → join → decompress → diff.
# Usage: echo "test" | bcopy && bqr.gz.test
function bqr.gz.test() {
    local orig recovered
    orig=$(mktemp)
    recovered=$(mktemp)
    bpaste > "$orig"
    bpaste \
        | gzip | base64 | fold -w 76 \
        | python3 ~/bash/resources/qr.py --split --text-only 2>/dev/null \
        | python3 ~/bash/resources/qr_join.py 2>/dev/null \
        | base64 -d | gunzip > "$recovered"
    local orig_bytes recovered_bytes
    orig_bytes=$(wc -c < "$orig" | tr -d ' ')
    recovered_bytes=$(wc -c < "$recovered" | tr -d ' ')
    if diff -q "$orig" "$recovered" > /dev/null 2>&1; then
        echo "PASS: round-trip matches ($orig_bytes bytes)"
    else
        echo "FAIL: mismatch (orig=$orig_bytes bytes, recovered=$recovered_bytes bytes)"
        diff "$orig" "$recovered" | head -20
    fi
    rm "$orig" "$recovered"
}

# git diff → compress → clipboard → QR codes.
# Usage: git.diff.qr [context_lines] (default: 0)
# Decode on the other side: bqr.join.gz < chunks.txt
function git.diff.qr() {
    local ctx="${1:-0}"
    git diff -U"$ctx" | bcopy
    bqr.gz
}

# Proxy stubs — override in your custom_bash after sourcing this file.
# Example (~/custom_bash/keys.sh):
# function proxy.local() { proxy.cntlm; } # local daemon, e.g. cntlm
# function proxy.specific() { proxy.cba; } # named corporate/VPN proxy
function proxy.local() { echo "[proxy] proxy.local not configured — define it in custom_bash" >&2; }
function proxy.specific() { echo "[proxy] proxy.specific not configured — define it in custom_bash" >&2; }
function proxy.unset() {
    pkill -9 cntlm 2>/dev/null || true
    export http_proxy= https_proxy= HTTP_PROXY= HTTPS_PROXY=
    export no_proxy="${NOPROXY:-}"
}
