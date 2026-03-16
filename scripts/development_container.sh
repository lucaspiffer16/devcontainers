#!/bin/bash

# ---- Dev Container Helpers ----

##
# Build a development container image
# Usage: dcb <image_name> <technology>
###
function dcb() {
    local IMAGE_NAME="$1"
    local TECH="$2"

    if [[ -z "$IMAGE_NAME" || -z "$TECH" ]]; then
        echo "Error: Image name and technology suffix are required."
        echo "Usage: dcb <image_name> <technology>"
        echo "Example: dcb my_project_image node"
        return 1
    fi

    local DOCKERFILE_PATH="$HOME/.devcontainer/Dockerfile.${TECH}"

    # Check if the specific Dockerfile actually exists
    if [[ ! -f "$DOCKERFILE_PATH" ]]; then
        echo "Error: Dockerfile not found at '$DOCKERFILE_PATH'."
        return 1
    fi

    echo "Building Docker image '$IMAGE_NAME' from $DOCKERFILE_PATH..."

    docker build -f "$DOCKERFILE_PATH" \
        --build-arg USER_UID=$(id -u) \
        --build-arg USER_GID=$(id -g) \
        -t "$IMAGE_NAME" \
	"$HOME/.devcontainer"
}

###
# Run or start a development container
# Usage: dcr <project_name> [optional_image_name]
###
function dcr() {
    local PROJECT_NAME="$1"
    local IMAGE_NAME="${2:-development_container}"

    if [[ -z "$PROJECT_NAME" ]]; then
        echo "Error: Project name is required."
        echo "Usage: dcr <project_name> [optional_image_name]"
        return 1
    fi

    # --- SSH AGENT FORWARDING SETUP ---
    local SSH_PROXY_DIR="$HOME/.ssh/agent-proxy"
    mkdir -p "$SSH_PROXY_DIR"
    local SSH_PROXY_SOCKET="$SSH_PROXY_DIR/socket"

    if [[ -n "$SSH_AUTH_SOCK" ]]; then
        ln -sf "$SSH_AUTH_SOCK" "$SSH_PROXY_SOCKET"
    else
        echo "Warning: \$SSH_AUTH_SOCK is empty. SSH Agent may not work inside the container."
        touch "$SSH_PROXY_SOCKET"
    fi
    # --- END SSH AGENT SETUP ---

    # If container already exists, just start it
    if docker ps -a --format '{{.Names}}' | grep -Eq "^${PROJECT_NAME}$"; then
        echo "Container '$PROJECT_NAME' already exists. Starting it..."

        if docker start "$PROJECT_NAME"; then
            echo "Container '$PROJECT_NAME' is active."
            return 0
        else
            echo "Critical error while starting the container."
            return 1
        fi
    fi

    echo "Starting NEW container '$PROJECT_NAME' using image '$IMAGE_NAME'..."

    # Ensure the image exists locally (pull if necessary)
    if ! docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
        echo "Image '$IMAGE_NAME' not found locally. Pulling from registry..."
        docker pull "$IMAGE_NAME"

        if [[ $? -ne 0 ]]; then
            echo "Failed to pull image '$IMAGE_NAME'."
            return 1
        fi
    fi

    docker run -d \
      --privileged \
      -v /dev/bus/usb:/dev/bus/usb \
      -p 2222:22 \
      --name "$PROJECT_NAME" \
      -v "$(pwd):/workspace" \
      -v "$SSH_PROXY_SOCKET:/run/ssh-agent" \
      -e "SSH_AUTH_SOCK=/run/ssh-agent" \
      "$IMAGE_NAME"

    if [[ $? -eq 0 ]]; then
        echo "Container '$PROJECT_NAME' is up and running!"
    else
        echo "Failed to start container. Check logs or image '$IMAGE_NAME'."
        return 1
    fi
}
