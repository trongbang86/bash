export GOPATH="${GOPATH:-$HOME/go}"
case ":$PATH:" in *":$GOPATH/bin:"*) ;; *) PATH="$PATH:$GOPATH/bin";; esac
export PATH

function go.__create_launch_json() {
    local launch_file="$1"
    cat > "$launch_file" <<'EOL'
{
    "version": "0.2.0",
    "configurations": [
        {
            "name": "Attach to Delve",
            "type": "go",
            "request": "attach",
            "mode": "remote",
            "remotePath": "${workspaceFolder}",
            "port": 2345,
            "host": "127.0.0.1",
            "apiVersion": 2
        }
    ]
}
EOL
    echo "Configured $launch_file"
}

function go.__setup_vscode() {
    local vscode_dir=".vscode"
    local launch_file="$vscode_dir/launch.json"
    [ ! -d "$vscode_dir" ] && mkdir "$vscode_dir"
    local choice="Y"
    [ -f "$launch_file" ] && read -rp "launch.json already exists. Overwrite? (y/n): " choice
    if [[ "$choice" == "y" || "$choice" == "Y" ]]; then
        go.__create_launch_json "$launch_file"
    else
        echo "Skipping launch.json"
    fi
}

function go.dlv.test.with.vscode() {
    local test_folder="${1:-}"
    [ -z "$test_folder" ] && read -rp "Enter the folder containing the test file: " test_folder
    go.__setup_vscode
    dlv test "$test_folder" --headless --listen=:2345 --api-version=2 --log
}

function go.dlv.with.vscode() {
    local package_path="${1:-.}"
    shift 2>/dev/null || true
    go.__setup_vscode
    if [ $# -eq 0 ]; then
        dlv debug "$package_path" --headless --listen=:2345 --api-version=2 --log
    else
        dlv debug "$package_path" --headless --listen=:2345 --api-version=2 --log "$@"
    fi
}
