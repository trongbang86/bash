docker.require() { command -v docker >/dev/null 2>&1 || { echo 'docker was not found.' >&2; return 127; }; }

function docker.login() {
    local registry="$1"
    if [ -z "$registry" ]; then
        echo "Usage: docker.login <registry>" >&2
        return 1
    fi
    local config="$HOME/.docker/config.json"

    if [ ! -f "$config" ]; then
        echo "No Docker config found. Logging in to $registry..."
        docker login "$registry"
        return
    fi

    local credsStore
    credsStore=$(grep -o '"credsStore":space:*::space:*"[^"]*"' "$config" | cut -d'"' -f4)

    if grep -q "\"$registry\"" "$config"; then
        if [ "$credsStore" = "desktop" ]; then
            echo "Registry $registry found with credsStore=desktop (assuming logged in)"
            return 0
        else
            echo "Registry found but credsStore is '$credsStore' (not desktop). Re-login..."
        fi
    else
        echo "Registry $registry not found in config. Logging in..."
    fi

    docker login "$registry"
}

function docker.clean() {
    local timeframe="${1:-}"

    if [ -z "$timeframe" ]; then
        echo "Docker Cleanup Options:"
        echo " 0 - Remove all dangling images, volumes, and exited containers"
        echo " -1h - Remove images, volumes, and containers created more than 1 hour ago"
        echo " -3d - Remove images, volumes, and containers created more than 3 days ago"
        echo " -7d - Remove images, volumes, and containers created more than 7 days ago"
        echo ""
        read -p "Select option (0, -1h, -3d, -7d): " timeframe
        if [ -z "$timeframe" ]; then
            echo "No option selected. Exiting."
            return 1
        fi
    fi

    echo "Docker cleanup - Timeframe: $timeframe"

    if [ "$timeframe" = "0" ]; then
        echo "Pruning all dangling images, containers, volumes, and networks..."
        docker system prune -a --volumes -f
    else
        if ! [[ "$timeframe" =~ ^-[0-9]+(h|d)$ ]]; then
            echo "Invalid timeframe format. Use -3d, -7d, -1h, etc."
            return 1
        fi
        echo "Removing resources older than $timeframe..."
        echo "Stopping and removing exited containers older than $timeframe..."
        docker container prune --filter "until=${timeframe:1}" -f
        echo "Removing images created more than $timeframe ago..."
        docker image prune --filter "until=${timeframe:1}" -a -f
        echo "Removing volumes older than $timeframe..."
        docker volume prune --filter "until=${timeframe:1}" -f
    fi

    echo "Docker cleanup completed!"
    docker system df
}

function docker.clean.container() {
    local pattern="${1:-}"

    if [ -z "$pattern" ]; then
        read -p "Pattern: " pattern
        if [ -z "$pattern" ]; then
            echo "No pattern given."
            return 1
        fi
    fi

    echo ""

    local TMP_C_PAT="$pattern" TMP_C_MATCHES TMP_ANSWER
    while true; do
        TMP_C_MATCHES=$(docker ps -a --format "{{.Names}}\t{{.Status}}\t{{.Image}}" | grep "$TMP_C_PAT")
        echo "Containers ($TMP_C_PAT):"
        if [ -n "$TMP_C_MATCHES" ]; then
            echo "$TMP_C_MATCHES" | awk -F'\t' '{printf " %-40s %-25s %s\n", $1, $2, $3}'
        else
            echo " (none)"
        fi
        read -p " [enter=remove / new pattern to refine / skip]: " TMP_ANSWER
        if [ -z "$TMP_ANSWER" ]; then
            [ -n "$TMP_C_MATCHES" ] && echo "$TMP_C_MATCHES" | awk -F'\t' '{print $1}' | xargs -r docker rm -f && echo " Containers removed."
            break
        elif [[ "$TMP_ANSWER" == "skip" ]]; then echo " Skipped."; break
        else TMP_C_PAT="$TMP_ANSWER"
        fi
    done

    echo ""

    local TMP_I_PAT="$pattern" TMP_I_MATCHES
    while true; do
        TMP_I_MATCHES=$(docker images --format "{{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}" | grep "$TMP_I_PAT")
        echo "Images ($TMP_I_PAT):"
        if [ -n "$TMP_I_MATCHES" ]; then
            echo "$TMP_I_MATCHES" | awk -F'\t' '{printf " %-50s %-15s %s\n", $1, $2, $3}'
        else
            echo " (none)"
        fi
        read -p " [enter=remove / new pattern to refine / skip]: " TMP_ANSWER
        if [ -z "$TMP_ANSWER" ]; then
            [ -n "$TMP_I_MATCHES" ] && echo "$TMP_I_MATCHES" | awk -F'\t' '{print $2}' | xargs -r docker rmi -f && echo " Images removed."
            break
        elif [[ "$TMP_ANSWER" == "skip" ]]; then echo " Skipped."; break
        else TMP_I_PAT="$TMP_ANSWER"
        fi
    done

    echo ""

    local TMP_V_PAT="$pattern" TMP_V_MATCHES
    while true; do
        TMP_V_MATCHES=$(docker volume ls --format "{{.Name}}" | grep "$TMP_V_PAT")
        echo "Volumes ($TMP_V_PAT):"
        if [ -n "$TMP_V_MATCHES" ]; then
            echo "$TMP_V_MATCHES" | awk '{printf " %s\n", $1}'
        else
            echo " (none)"
        fi
        read -p " [enter=remove / new pattern to refine / skip]: " TMP_ANSWER
        if [ -z "$TMP_ANSWER" ]; then
            [ -n "$TMP_V_MATCHES" ] && echo "$TMP_V_MATCHES" | xargs -r docker volume rm && echo " Volumes removed."
            break
        elif [[ "$TMP_ANSWER" == "skip" ]]; then echo " Skipped."; break
        else TMP_V_PAT="$TMP_ANSWER"
        fi
    done

    echo ""
    echo "Done."
}
