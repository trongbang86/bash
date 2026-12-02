# Claude terminal backend: "direct" (API gateway, fast) or "claude" (Claude Code CLI, has tools)
export AI_OPTIONS_CLAUDE_TERMINAL="${AI_OPTIONS_CLAUDE_TERMINAL:-direct}"

# ai: unified terminal assistant entry point.
# No args → interactive Claude Code session.
# With args → dispatches to cl1 (direct) or cl (claude) based on AI_OPTIONS_CLAUDE_TERMINAL.
function ai() {
  if [ $# -eq 0 ]; then
    claude --dangerously-skip-permissions
    return
  fi
  if [[ "$AI_OPTIONS_CLAUDE_TERMINAL" == "claude" ]]; then
    cl "$@"
  else
    cl1 "$@"
  fi
}

# cl: terminal assistant via Claude Code CLI (supports tool calls — reads files, runs commands).
function cl() {
  if [ $# -eq 0 ]; then
    claude --dangerously-skip-permissions
    return
  fi

  [ -z "$CL_SESSION_ID" ] && export CL_SESSION_ID="$$"

  local term_file="/tmp/terminal.${CL_SESSION_ID}"
  local clip_file="/tmp/clipboard"
  local out_file="/tmp/claude.output.${CL_SESSION_ID}"
  local local_md="${HOME}/.claude/claude.local.md"

  history | tail -100 > "$term_file" 2>/dev/null
  bpaste > "$clip_file" 2>/dev/null
  rm -f "$out_file"

  local instructions=""
  [ -f "$local_md" ] && instructions=$(cat "$local_md")

  local recent_cmds clip_text
  recent_cmds=$(tail -20 "$term_file" 2>/dev/null)
  clip_text=$(cat "$clip_file" 2>/dev/null)

  local tmp_prompt
  tmp_prompt=$(mktemp /tmp/cl_prompt.XXXXXX)
  {
    printf '%s\n' "$instructions"
    printf '\nContext:\n'
    printf -- '- Terminal history (full): %s\n' "$term_file"
    printf -- '- Clipboard (full): %s\n' "$clip_file"
    printf -- '- Output file: %s\n' "$out_file"
    printf '\nRecent commands (last 20):\n%s\n' "$recent_cmds"
    printf '\nClipboard:\n%s\n' "$clip_text"
    printf '\nRequest: %s\n' "$*"
  } > "$tmp_prompt"

  (unset CLAUDECODE; claude --dangerously-skip-permissions --print "$(cat "$tmp_prompt")") > /dev/null 2>&1
  rm -f "$tmp_prompt"

  if [ ! -f "$out_file" ]; then
    echo "[cl] No output file written by Claude." >&2
    return 1
  fi

  local code content
  code=$(sed -n 's/^code=//p' "$out_file" | head -1)
  content=$(sed -n 's/^content=//p' "$out_file" | head -1)

  case "$code" in
    echo)
      echo "$content"
      printf '%s' "$content" | bcopy
      ;;
    *)    [ -n "$code" ] && echo "[cl] Unknown action: $code" >&2 ;;
  esac
}

# cl1: terminal assistant via direct API gateway call (fast — no Claude Code startup).
# All context embedded inline; no tool execution.
function cl1() {
  if [ $# -eq 0 ]; then
    echo "Usage: cl1 <request>" >&2
    return 1
  fi

  [ -z "$CL_SESSION_ID" ] && export CL_SESSION_ID="$$"
  local term_file="/tmp/terminal.${CL_SESSION_ID}"
  local local_md="${HOME}/.claude/claude.local.md"
  local settings="${HOME}/.claude/settings.json"

  history | tail -100 > "$term_file" 2>/dev/null

  local recent_cmds clipboard instructions
  recent_cmds=$(tail -20 "$term_file" 2>/dev/null)
  clipboard=$(bpaste 2>/dev/null)
  [ -f "$local_md" ] && instructions=$(cat "$local_md")

  local base_url auth_token model
  base_url="${ANTHROPIC_BASE_URL:-$(python3 -c "import json; d=json.load(open('$settings')); print(d['env']['ANTHROPIC_BASE_URL'])" 2>/dev/null)}"
  auth_token="${ANTHROPIC_AUTH_TOKEN:-$(python3 -c "import json; d=json.load(open('$settings')); print(d['env']['ANTHROPIC_AUTH_TOKEN'])" 2>/dev/null)}"
  model="${ANTHROPIC_MODEL:-$(python3 -c "import json; d=json.load(open('$settings')); print(d['env']['ANTHROPIC_MODEL'])" 2>/dev/null)}"

  local raw code content
  raw=$(CL1_INSTRUCTIONS="$instructions" \
        CL1_HISTORY="$recent_cmds" \
        CL1_CLIPBOARD="$clipboard" \
        CL1_REQUEST="$*" \
        CL1_BASE_URL="$base_url" \
        CL1_AUTH_TOKEN="$auth_token" \
        CL1_MODEL="$model" \
        python3 "${BASH_DIR:-$HOME/bash}/resources/cl1.py") || return 1

  code=$(printf '%s' "$raw" | sed -n 's/^code=//p' | head -1)
  content=$(printf '%s' "$raw" | sed -n 's/^content=//p' | head -1)

  case "$code" in
    echo)
      echo "$content"
      printf '%s' "$content" | bcopy
      ;;
    *)    [ -n "$code" ] && echo "[cl1] Unknown action: $code" >&2 ;;
  esac
}

# ai.claude.terminal.swap: switch between direct (API gateway) and claude (Claude Code CLI).
function ai.claude.terminal.swap() {
  local current="${AI_OPTIONS_CLAUDE_TERMINAL:-direct}"
  local next
  [[ "$current" == "direct" ]] && next="claude" || next="direct"

  local m1="" m2=""
  [[ "$current" == "direct"  ]] && m1=" (active)"
  [[ "$current" == "claude"  ]] && m2=" (active)"
  [[ "$next"    == "direct"  ]] && m1="${m1} [default]"
  [[ "$next"    == "claude"  ]] && m2="${m2} [default]"

  echo ""
  echo "Claude terminal mode"
  printf "  1. direct%s\n"  "$m1"
  printf "  2. claude%s\n"  "$m2"
  echo ""

  local next_num
  [[ "$next" == "direct" ]] && next_num=1 || next_num=2

  local choice
  read -p "Switch to [1-2] (default ${next_num}): " choice
  [[ -z "$choice" ]] && choice=$next_num

  case "$choice" in
    1) export AI_OPTIONS_CLAUDE_TERMINAL="direct"  ;;
    2) export AI_OPTIONS_CLAUDE_TERMINAL="claude"  ;;
    *)
      echo "Invalid selection. Aborting."
      return 1
      ;;
  esac

  echo "AI_OPTIONS_CLAUDE_TERMINAL=${AI_OPTIONS_CLAUDE_TERMINAL}"
}

# ai.provider.swap: switch between AI providers (claude, gemini, codex, …).
# Reads AI_PROVIDERS array and ai.provider.config.<name> functions from custom_bash.
# Writes the chosen provider's env vars to ${AI_ENV_FILE} and sources it.
function ai.provider.swap() {
  if [[ ${#AI_PROVIDERS[@]} -eq 0 ]]; then
    echo "[ai] AI_PROVIDERS not defined — add it to custom_bash/ai.sh" >&2
    return 1
  fi

  local env_file="${AI_ENV_FILE:-$HOME/custom_bash/ai.env.sh}"
  local current="${AI_ACTIVE_PROVIDER:-}"
  local n=${#AI_PROVIDERS[@]}

  local cur_idx=-1
  for i in "${!AI_PROVIDERS[@]}"; do
    [[ "${AI_PROVIDERS[$i]}" == "$current" ]] && cur_idx=$i && break
  done
  local next_idx=$(( (cur_idx + 1) % n ))

  echo ""
  echo "AI provider  (active: ${current:-none})"
  for i in "${!AI_PROVIDERS[@]}"; do
    local marker=""
    [[ "${AI_PROVIDERS[$i]}" == "$current" ]] && marker=" (active)"
    [[ "$i" -eq "$next_idx" ]] && marker="${marker} [default]"
    printf "  %d. %s%s\n" "$((i+1))" "${AI_PROVIDERS[$i]}" "$marker"
  done
  echo ""

  local choice
  read -p "Switch to [1-${n}] (default $((next_idx+1))): " choice
  [[ -z "$choice" ]] && choice=$((next_idx+1))

  if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > n )); then
    echo "Invalid selection. Aborting." >&2
    return 1
  fi

  local target="${AI_PROVIDERS[$((choice-1))]}"
  local config_fn="ai.provider.config.${target}"

  if ! declare -f "$config_fn" > /dev/null 2>&1; then
    echo "[ai] Config function not found: $config_fn — define it in custom_bash/ai.sh" >&2
    return 1
  fi

  {
    echo "# ai.provider: ${target} — $(date)"
    echo "export AI_ACTIVE_PROVIDER=\"${target}\""
    "$config_fn"
  } > "$env_file"

  source "$env_file"
  echo "Done. Active provider: ${target}"
}
