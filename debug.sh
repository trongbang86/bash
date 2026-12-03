function is.debug() {
    [[ "$DEBUG" == "true" ]] && return 0
    return 1
}

function debug.enable() {
    export DEBUG=true
}

function debug.disable() {
    export DEBUG=false
}

# Prints $1 (language-specific text), then offers the shared nvim-dap keys.
# Enter skips; y/Y shows them.
function debug.common() {
    printf '%s\n\n' "$1"
    local answer
    read -rp "Show the nvim debug key instructions? [y/N] " answer
    [[ "$answer" == [yY] ]] || return 0
    cat <<'NVIM'

nvim-dap keys
  <F9>   toggle breakpoint on the current line
  <F5>   start/continue -> choose "Attach: port (prompt, default port)" -> Enter
  <F10>  step over     <F11> step into     <S-F11> step out
  <leader>Du toggle UI   <leader>Do reopen UI (after <leader>ol closed it)   <leader>Dr REPL
  <leader>Dl re-run last   <leader>DB conditional breakpoint
  Avoid <leader>ol while debugging (it closes the UI panels).
NVIM
}

function debug.python() {
    debug.common "$(cat <<'EOF2'
Debug Python with nvim (nvim-dap + debugpy)

  python3 -m venv .venv && . .venv/bin/activate && pip install debugpy
  uv-created venv (has no pip; plain `pip` would hit another python):
    uv pip install --python .venv/bin/python debugpy     # or: uv add --dev debugpy
  check:  .venv/bin/python -c "import debugpy"

  python -m debugpy --listen 5678 --wait-for-client path/to/file.py
  (modules/servers: python -m debugpy --listen 5678 --wait-for-client -m uvicorn app:app
                    python -m debugpy --listen 5678 --wait-for-client -m flask run --no-reload)
  attach port: 5678
EOF2
)"
}

function debug.typescript() {
    debug.common "$(cat <<'EOF2'
Debug Node TypeScript app with nvim (nvim-dap + js-debug-adapter)

  npm run dev -- --inspect=9229
  attach port: 9229
EOF2
)"
}
