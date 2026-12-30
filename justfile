# Default recipe (run when just is called without arguments)
default: update-gitconfig update-zshrc install-oh-my-zsh install-plugins setup-rsa install-python-env install-nodejs install-nvim update-nvim install-aws install-vscode link-claude-config restart-shell verify-install optional-installs

# Update Git configuration
update-gitconfig:
    git config --global core.editor "nvim"
    git config --global init.defaultBranch "main"
    git config --global push.default "current"
    git config --global push.autoSetupRemote "true"
    git config --global pull.rebase "false"
    git config --global pull.ff "only"
    git config --global fetch.prune "true"
    git config --global alias.ac "!git add -A && git commit -a"
    git config --global alias.mainlog "log --graph --first-parent"
    # Single quotes: git finds the branch when the alias runs. In double quotes, the shell writes the branch of this repository into the alias.
    git config --global alias.set-upstream '!git branch --set-upstream-to=origin/$(git symbolic-ref --short HEAD)'

# Update Zsh configuration
update-zshrc:
    #!/bin/bash
    if [ -f "${HOME}/.zshrc" ]; then
        cat "${HOME}/.zshrc" > "${HOME}/.zshrc.bak"
    else
        echo "No existing .zshrc file found."
    fi
    cp zshrc_update "${HOME}/.zshrc"

# Install Oh My Zsh
install-oh-my-zsh: update-zshrc
    #!/bin/bash
    if [ ! -d "${HOME}/.oh-my-zsh" ]; then
        # Download the install script first to avoid interpolation issues
        curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o /tmp/oh-my-zsh-install.sh
        sh -c "sh /tmp/oh-my-zsh-install.sh --unattended --keep-zshrc"
        rm -f /tmp/oh-my-zsh-install.sh
        echo "Type 'exit' to continue installation script."
    else
        echo "Oh My Zsh is already installed."
    fi

# Install Zsh plugins
install-plugins: install-oh-my-zsh
    #!/bin/bash
    declare -A plugins=(
        ["ohmyzsh-full-autoupdate"]="https://github.com/Pilaton/OhMyZsh-full-autoupdate.git"
        ["zsh-autosuggestions"]="https://github.com/zsh-users/zsh-autosuggestions.git"
        ["zsh-completions"]="https://github.com/zsh-users/zsh-completions.git"
        ["zsh-vi-mode"]="https://github.com/jeffreytse/zsh-vi-mode.git"
    )
    for plugin in "${!plugins[@]}"; do
        plugin_url="${plugins[$plugin]}"
        plugin_dir="${HOME}/.oh-my-zsh/custom/plugins/${plugin}"
        if [ ! -d "$plugin_dir" ]; then
            git clone "$plugin_url" "$plugin_dir"
        else
            echo "Plugin $plugin is already installed."
        fi
    done
    # The oh-my-zsh fzf plugin needs `fzf --zsh` (fzf 0.48+). Distro builds are often older, and
    # minimized images strip the /usr/share/doc key bindings that the plugin falls back to.
    if [ ! -x "${HOME}/.local/bin/fzf" ]; then
        mkdir -p "${HOME}/.local/bin"
        FZF_VERSION="$(curl -fsSL https://api.github.com/repos/junegunn/fzf/releases/latest | jq -r .tag_name)"
        curl -fsSL "https://github.com/junegunn/fzf/releases/download/${FZF_VERSION}/fzf-${FZF_VERSION#v}-linux_amd64.tar.gz" \
            | tar -xz -C "${HOME}/.local/bin" fzf
    else
        echo "fzf is already installed: $(${HOME}/.local/bin/fzf --version)"
    fi

# Setup RSA keys
setup-rsa:
    #!/bin/bash
    if [ ! -d "${HOME}/.ssh/" ]; then
        mkdir "${HOME}/.ssh"
    fi
    if [ ! -f "${HOME}/.ssh/id_rsa" ] || [ ! -f "${HOME}/.ssh/id_rsa.pub" ]; then
        rm -f "${HOME}/.ssh/id_rsa" "${HOME}/.ssh/id_rsa.pub"
        ssh-keygen -f "${HOME}/.ssh/id_rsa" -t rsa -N ''
    fi

# Install Python environment with uv
install-python-env: install-plugins
    ./install_python.sh

# Install the newest LTS Node.js
install-nodejs:
    #!/bin/bash
    set -e
    # Use the newest LTS release. The newest "current" release can be an odd-numbered line, which has a short life.
    NODE_VERSION="$(wget -qO- https://nodejs.org/dist/index.json | python3 -c 'import json, sys; print(next(release["version"] for release in json.load(sys.stdin) if release["lts"]))')"
    if type node && type npm && [ "$(node --version)" = "${NODE_VERSION}" ]; then
        echo "Node.js ${NODE_VERSION} and npm $(npm --version) are already installed"
        exit 0
    fi
    echo "Installing Node.js ${NODE_VERSION} and npm from binary distribution..."
    case "$(uname -m)" in
        aarch64 | arm64) NODE_ARCH="arm64" ;;
        *) NODE_ARCH="x64" ;;
    esac
    NODE_DIST="node-${NODE_VERSION}-linux-${NODE_ARCH}"
    NODE_TMP="$(mktemp -d)"
    trap 'rm -rf "${NODE_TMP}"' EXIT
    cd "${NODE_TMP}"
    wget "https://nodejs.org/dist/${NODE_VERSION}/${NODE_DIST}.tar.xz" "https://nodejs.org/dist/${NODE_VERSION}/SHASUMS256.txt"
    # SHASUMS256.txt lists every file of the release. --ignore-missing checks only the file that is here.
    sha256sum --check --ignore-missing SHASUMS256.txt
    tar -xf "${NODE_DIST}.tar.xz"
    # /usr/local/bin comes before /usr/bin in PATH, so this Node.js replaces one from a system package.
    sudo cp -r "${NODE_DIST}"/bin/* /usr/local/bin/
    sudo cp -r "${NODE_DIST}"/lib/* /usr/local/lib/
    if [ "$(node --version)" = "${NODE_VERSION}" ]; then
        echo "Node.js $(node --version) and npm $(npm --version) installed successfully"
    else
        echo "Node.js ${NODE_VERSION} is installed in /usr/local/bin, but a different node comes first in PATH"
        exit 1
    fi

# Install Neovim
install-nvim: install-nodejs
    #!/bin/bash
    if ! type nvim; then
        echo "Installing Neovim..."
        # First try: use the official PPA (this is Ubuntu's recommended method)
        if sudo add-apt-repository ppa:neovim-ppa/unstable -y && \
           sudo apt-get update && \
           sudo apt-get install -y neovim; then
            echo "Neovim successfully installed from PPA."
        else
            # Second try: download the pre-compiled binary
            echo "PPA installation failed, trying to download pre-compiled binary..."
            NVIM_VERSION="v0.9.5"
            wget -q "https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}/nvim-linux64.tar.gz"
            if [ -f "nvim-linux64.tar.gz" ]; then
                sudo rm -rf /opt/nvim
                sudo mkdir -p /opt/nvim
                sudo tar -xzf nvim-linux64.tar.gz -C /opt/nvim --strip-components=1
                rm -f nvim-linux64.tar.gz
                sudo ln -sf /opt/nvim/bin/nvim /usr/local/bin/nvim
                echo "Neovim installed via pre-compiled binary."
            else
                # Third try: use apt repository (may be outdated)
                echo "Binary download failed, trying apt repository..."
                sudo apt-get update && sudo apt-get install -y neovim
            fi
        fi
        # Set up the editor alternatives
        if type nvim; then
            # Store the path to nvim using command substitution
            NVIM_PATH="$(command -v nvim)"
            sudo update-alternatives --install /usr/bin/vi vi "${NVIM_PATH}" 110
            sudo update-alternatives --install /usr/bin/vim vim "${NVIM_PATH}" 110
            sudo update-alternatives --install /usr/bin/editor editor "${NVIM_PATH}" 110
            # Create aliases in /usr/local/bin if they don't exist
            for cmd in ex view vimdiff; do
                if ! type "${cmd}"; then
                    echo '#!/bin/sh' | sudo tee "/usr/local/bin/${cmd}" > /dev/null
                    echo "exec nvim -c '${cmd}' \"\$@\"" | sudo tee -a "/usr/local/bin/${cmd}" > /dev/null
                    sudo chmod +x "/usr/local/bin/${cmd}"
                fi
            done
        fi
    else
        echo "Neovim is already installed."
    fi

# Update Neovim configuration
update-nvim: install-nvim
    #!/bin/bash
    mkdir -p "${HOME}/.config/nvim"
    if [ -f "${HOME}/.config/nvim/init.vim" ]; then
        cat "${HOME}/.config/nvim/init.vim" > "${HOME}/.config/nvim/init.vim.bak"
    else
        echo "No existing init.vim file found."
    fi
    # Use PWD to ensure file is found regardless of current directory
    if [ -f "init.vim" ]; then
        cp "init.vim" "${HOME}/.config/nvim/init.vim"
    elif [ -f "${PWD}/init.vim" ]; then
        cp "${PWD}/init.vim" "${HOME}/.config/nvim/init.vim"
    else
        echo "Warning: Could not find init.vim in current directory. Skipping."
    fi
    
    # Install vim-plug if not already installed
    if [ ! -f "${HOME}/.local/share/nvim/site/autoload/plug.vim" ]; then
        echo "Installing vim-plug..."
        curl -fLo "${HOME}/.local/share/nvim/site/autoload/plug.vim" --create-dirs \
            https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
    fi
    
    # Continue with plugin installation
    nvim -c "PlugInstall" -c "qa" || echo "PlugInstall failed, continuing anyway"
    nvim -c "PlugUpdate" -c "qa" || echo "PlugUpdate failed, continuing anyway"

# Install AWS CLI v2
install-aws:
    #!/bin/bash
    # Thoroughly remove any existing AWS CLI installations
    echo "Checking for existing AWS CLI installations..."
    
    # Check current version if AWS CLI is installed
    if type aws; then
        AWS_VERSION=$(aws --version 2>&1)
        echo "Found AWS CLI: $AWS_VERSION"
        
        # If it's already v2, no action needed
        if [[ "$AWS_VERSION" == *"aws-cli/2."* ]]; then
            echo "AWS CLI v2 is already installed."
            exit 0
        fi
        
        echo "Found non-v2 AWS CLI. Removing all installations..."
    else
        echo "No AWS CLI found. Will install v2."
    fi
    
    # Remove all known installation methods
    
    # 1. apt-installed
    if dpkg -l | grep -q awscli; then
        echo "Removing apt-installed AWS CLI..."
        sudo apt remove -y awscli
        sudo apt autoremove -y
    fi
    
    # 2. pip/uv-installed in system Python
    echo "Removing pip-installed AWS CLI from system Python..."
    pip uninstall -y awscli botocore 2>/dev/null || true
    pip3 uninstall -y awscli botocore 2>/dev/null || true
    
    # 3. Check all virtual environments including dotfiles and any user environments
    if [ -d "${HOME}/dotfiles/.venv" ]; then
        echo "Removing AWS CLI from dotfiles virtual environment..."
        ${HOME}/dotfiles/.venv/bin/pip uninstall -y awscli botocore 2>/dev/null || true
    fi
    
    # 4. uv-installed
    if type uv; then
        echo "Removing uv-installed AWS CLI..."
        uv pip uninstall --all -y awscli botocore 2>/dev/null || true
    fi
    
    # 5. Remove from PATH - check common locations
    for awspath in /usr/local/bin/aws /usr/bin/aws ~/.local/bin/aws ~/bin/aws; do
        if [ -f "$awspath" ] || [ -L "$awspath" ]; then
            echo "Removing AWS CLI binary at $awspath..."
            sudo rm -f "$awspath" 2>/dev/null || rm -f "$awspath" 2>/dev/null
        fi
    done
    
    # 6. Check bundled installations
    if [ -d "/usr/local/aws-cli" ]; then
        echo "Removing bundled AWS CLI installation..."
        sudo rm -rf "/usr/local/aws-cli"
    fi
    
    # Verify all aws binaries are gone
    echo "Checking if AWS CLI was successfully removed..."
    if type aws; then
        AWS_PATH=$(which aws)
        echo "⚠️ WARNING: AWS CLI is still present at: $AWS_PATH"
        echo "Trying to forcefully remove it..."
        sudo rm -f "$AWS_PATH" 2>/dev/null || rm -f "$AWS_PATH" 2>/dev/null
    fi
    
    # Install AWS CLI v2
    echo "Installing AWS CLI v2..."
    curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
    unzip -q awscliv2.zip
    
    # Use --update if /usr/local/aws-cli exists to handle reinstallation
    if [ -d "/usr/local/aws-cli" ]; then
        sudo ./aws/install --update
    else
        sudo ./aws/install
    fi
    
    # Clean up downloaded files
    rm -rf aws awscliv2.zip
    
    # Verify installation
    if type aws; then
        AWS_VERSION=$(aws --version 2>&1)
        if [[ "$AWS_VERSION" == *"aws-cli/2."* ]]; then
            echo "✅ AWS CLI v2 installed successfully: $AWS_VERSION"
        else
            echo "❌ AWS CLI installation might not be v2: $AWS_VERSION"
        fi
    else
        echo "❌ AWS CLI installation failed."
    fi

# Install VS Code
install-vscode:
    #!/bin/bash
    if ! type code; then
        wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > packages.microsoft.gpg
        sudo install -D -o root -g root -m 644 packages.microsoft.gpg /etc/apt/keyrings/packages.microsoft.gpg
        sudo sh -c 'echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" > /etc/apt/sources.list.d/vscode.list'
        rm -f packages.microsoft.gpg
        sudo apt update
        sudo apt install code -y
    else
        echo "VS Code is already installed."
    fi

# Install the VS Code extensions in vscode/extensions.txt, and link the settings and the keybindings in vscode/
setup-vscode:
    #!/bin/bash
    set -euo pipefail
    if ! type code; then
        echo "VS Code is not installed. Run just install-vscode first."
        exit 0
    fi
    user_dir="${HOME}/.config/Code/User"
    mkdir -p "$user_dir"
    for file in settings.json keybindings.json; do
        src="{{justfile_directory()}}/vscode/$file"
        dest="$user_dir/$file"
        if [ "$(readlink "$dest" 2>/dev/null)" = "$src" ]; then
            echo "$dest already linked"
            continue
        fi
        # A file that is not the link has settings from this host. Keep it next to the link.
        if [ -e "$dest" ]; then
            mv "$dest" "$dest.bak.$(date +%s)"
            echo "backed up $dest"
        fi
        ln -sfn "$src" "$dest"
        echo "$dest -> $src"
    done
    # VS Code does not install an extension again when it is present.
    grep -v '^#' vscode/extensions.txt | xargs -n 1 code --install-extension

# Link Claude config file
link-claude-config:
    ./setup_claude_config.sh

# Restart shell prompt
restart-shell:
    echo "Please restart your shell for changes to take effect"

# Verify installation
verify-install:
    #!/bin/bash
    echo -e "\n=== Verifying installation and configuration ==="
    # Check system info first
    echo -e "\n--- System Information ---"
    echo "OS: $(cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2 | tr -d \")"
    echo "Architecture: $(uname -m)"
    echo "Kernel: $(uname -r)"
    echo "Hostname: $(hostname)"
    echo "Username: $(whoami)"
    
    # Check $PATH environment variable
    echo -e "\n--- PATH Environment Variable ---"
    echo "Current PATH: $PATH"
    echo "PATH components:"
    echo "$PATH" | tr ':' '\n'
    
    echo -e "\n--- Checking shell configuration ---"
    SHELLS=0
    for shell_conf in ~/.zshrc ~/.bashrc ~/.profile ~/.bash_profile; do
        if [ -f "$shell_conf" ]; then
            echo "✓ $shell_conf exists"
            SHELLS=$((SHELLS+1))
            if grep -q "\.local/bin" "$shell_conf"; then
                echo "  ✓ .local/bin in PATH"
            else
                echo "  ⚠️ .local/bin NOT in PATH"
            fi
        fi
    done
    if [ "$SHELLS" -eq 0 ]; then
        echo "⚠️ No shell config files found"
    fi
    
    echo -e "\n--- Checking Python installation ---"
    # First check in common locations for uv
    UV_FOUND=false
    for uv_path in "$HOME/.local/bin/uv" "/usr/local/bin/uv" "/usr/bin/uv"; do
        if [ -f "$uv_path" ]; then
            echo "✓ uv binary found at: $uv_path"
            UV_FOUND=true
            # Check if executable
            if [ -x "$uv_path" ]; then
                echo "  ✓ uv is executable"
            else
                echo "  ⚠️ uv is not executable"
            fi
            ls -la "$uv_path"
            break
        fi
    done
    
    if ! $UV_FOUND; then
        echo "⚠️ uv binary not found in common locations"
    fi
    
    # Then check using command -v
    if command -v uv >/dev/null 2>&1; then
        echo "✓ uv: $(uv --version 2>&1 | head -n 1)"
        echo "  uv path: $(which uv)"
    else
        echo "⚠️ uv not accessible through PATH"
    fi
    
    # Check available Python versions
    echo -e "\n--- Available Python versions ---"
    for pyver in python python3 python3.8 python3.9 python3.10 python3.11 python3.12; do
        if command -v $pyver >/dev/null 2>&1; then
            echo "✓ $pyver: $($pyver --version)"
            echo "  Path: $(which $pyver)"
        fi
    done
    
    # Primary Python
    if command -v python3 >/dev/null 2>&1; then
        echo "✓ python: $(python3 --version)"
    else
        echo "⚠️ python not installed"
    fi
    
    echo -e "\n--- Checking core tooling ---"
    if command -v aws >/dev/null 2>&1; then
        echo "✓ aws: $(aws --version 2>&1)"
        echo "  aws path: $(which aws)"
    else
        echo "⚠️ aws not installed"
    fi
    
    if command -v git >/dev/null 2>&1; then
        echo "✓ git: $(git --version)"
    else
        echo "⚠️ git not installed"
    fi
    
    if command -v node >/dev/null 2>&1; then
        echo "✓ node: $(node --version)"
    else
        echo "⚠️ node not installed"
    fi
    
    if command -v npm >/dev/null 2>&1; then
        echo "✓ npm: $(npm --version)"
    else
        echo "⚠️ npm not installed"
    fi
    
    if command -v nvim >/dev/null 2>&1; then
        echo "✓ nvim: $(nvim --version | head -n 1)"
    else
        echo "⚠️ nvim not installed"
    fi
    
    if command -v ninja >/dev/null 2>&1; then
        echo "✓ ninja: $(ninja --version)"
    else
        echo "⚠️ ninja not installed"
    fi
    
    echo -e "\n--- Checking additional tools ---"
    for tool in cruft dive hadolint lazydocker just; do
        if command -v $tool >/dev/null 2>&1; then
            echo "✓ $tool installed"
            echo "  Path: $(which $tool)"
        else
            echo "⚠️ $tool not installed"
            # Try to find the binary in common locations
            for tool_path in "$HOME/.local/bin/$tool" "/usr/local/bin/$tool" "/usr/bin/$tool"; do
                if [ -f "$tool_path" ]; then
                    echo "  Found binary at: $tool_path"
                    ls -la "$tool_path"
                    break
                fi
            done
        fi
    done
    
    echo -e "\n--- Checking config files ---"
    
    if [ -f "${HOME}/.config/nvim/init.vim" ]; then
        echo "✓ Neovim config exists"
    else
        echo "⚠️ Neovim config not found"
    fi
    
    if [ -f "${HOME}/.claude/CLAUDE.md" ]; then
        echo "✓ Claude instructions linked"
    else
        echo "⚠️ Claude instructions not linked"
    fi
    
    echo -e "\n=== Verification complete ===\n"
    echo "For any warnings above, you might want to run the specific target manually or check the logs."

# ===== Optional Installations =====
# These are only installed on personal machines (non-EC2/non-ubuntu user)


# Install PyMol for molecular visualization
optional-install-pymol:
    #!/bin/bash
    if type pymol; then
        echo "PyMol is already installed: $(pymol --version 2>&1 | head -n 1 || echo "version unknown")"
    else
        echo "Installing PyMol..."
        
        # Create directories if they don't exist
        mkdir -p "$HOME/pymol"
        mkdir -p "$HOME/.local/bin"
        
        # Download and extract PyMol
        PYMOL_URL="https://storage.googleapis.com/pymol-storage/installers/PyMOL-3.1.3.1_appveyor1974-Linux-x86_64-py310.tar.bz2"
        PYMOL_TAR="/tmp/pymol.tar.bz2"
        
        wget -O "$PYMOL_TAR" "$PYMOL_URL"
        tar -xjf "$PYMOL_TAR" -C "$HOME/pymol" --strip-components=1
        rm -f "$PYMOL_TAR"
        
        # Create symlink
        ln -sf "$HOME/pymol/pymol" "$HOME/.local/bin/pymol"
        
        if type pymol; then
            echo "✅ PyMol installed successfully"
        else
            echo "❌ PyMol installation failed. Try adding $HOME/.local/bin to your PATH"
        fi
    fi

# Install Slack
optional-install-slack:
    #!/bin/bash
    if type slack || [ -d "/usr/lib/slack" ] || [ -d "/opt/slack" ]; then
        echo "Slack is already installed"
    else
        echo "Installing Slack..."
        
        # Using Slack's DEB package as referenced in the instructions
        sudo apt-get update
        
        wget -O /tmp/slack.deb "https://downloads.slack-edge.com/releases/linux/4.33.73/prod/x64/slack-desktop-4.33.73-amd64.deb" || \
            wget -O /tmp/slack.deb "https://downloads.slack-edge.com/linux_releases/slack-desktop-4.29.149-amd64.deb"
        
        sudo apt-get install -y /tmp/slack.deb
        rm -f /tmp/slack.deb
        
        if [ -d "/usr/lib/slack" ] || [ -d "/opt/slack" ] || type slack; then
            echo "✅ Slack installed successfully"
        else
            echo "❌ Slack installation failed"
        fi
    fi

# Install Docker with the rootless engine. The argument rootless replaces the system engine on a machine that has Docker already.
optional-install-docker engine='':
    #!/bin/bash
    engine="{{engine}}"
    # The check is for the command only. A daemon that is not in operation is not a reason to install again.
    if type docker; then
        echo "Docker is already installed: $(docker --version)"
    else
        engine=rootless
        echo "Installing Docker according to instructions..."
        
        # Remove existing Docker installations as per instructions
        for pkg in docker.io docker-doc docker-compose; do
            sudo apt-get -y remove $pkg || true
        done
        
        # Install Docker
        sudo apt-get -y update
        sudo install -m 0755 -d /etc/apt/keyrings
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
        sudo chmod a+r /etc/apt/keyrings/docker.gpg
        
        echo \
          "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
          $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
          sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
          
        sudo apt-get -y update
        sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    fi

    # The rootless engine is a user service. Its unit file shows that the engine is set up, also in a session that has no systemd user bus.
    if [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/docker.service" ]; then
        echo "The rootless Docker engine is already set up"
    elif [ "$engine" != rootless ]; then
        # A machine that had Docker before must ask for the change.
        echo "This machine has no rootless Docker engine. Its Docker setup stays as it is."
        echo "To replace the system engine with the rootless engine (this stops the system engine and its containers): just optional-install-docker rootless"
    else
        echo "Setting up the rootless Docker engine..."
        sudo apt-get install -y docker-ce-rootless-extras uidmap dbus-user-session fuse-overlayfs slirp4netns

        # Examine the machine before the system engine stops. A failure after the stop leaves the machine with no engine.
        # The rootless engine is a user service, which needs the systemd user bus.
        # check --force: without --force, the tool stops when the user can write to /var/run/docker.sock.
        # The tool tests RootlessKit only when it installs.
        if ! systemctl --user show-environment > /dev/null || ! dockerd-rootless-setuptool.sh check --force || ! rootlesskit true; then
            echo "❌ This machine cannot run the rootless Docker engine now. Its Docker setup stays as it is."
            exit 1
        fi

        # The setup tool does not install while the user can write to /var/run/docker.sock. The socket file stays after the units stop.
        sudo systemctl disable --now docker.service docker.socket
        sudo rm -f /var/run/docker.sock
        if ! dockerd-rootless-setuptool.sh install; then
            echo "❌ The setup of the rootless Docker engine failed. The system engine is stopped."
            # The setup tool writes the unit file before it starts the engine. The uninstall removes the file.
            echo "To go back: dockerd-rootless-setuptool.sh uninstall && sudo systemctl enable --now docker.service docker.socket"
            exit 1
        fi

        # Start the engine at boot, before a login.
        loginctl enable-linger $(whoami)
        echo "✅ The rootless Docker engine is in operation"
    fi

# Install Docker Desktop (optional). The package needs the apt repository of Docker, which optional-install-docker adds.
optional-install-docker-desktop: optional-install-docker
    #!/bin/bash
    set -euo pipefail
    if [ -d /opt/docker-desktop ]; then
        echo "Docker Desktop is already installed"
    else
        echo "Installing Docker Desktop..."
        wget -O /tmp/docker-desktop-amd64.deb https://desktop.docker.com/linux/main/amd64/docker-desktop-amd64.deb
        sudo apt-get update
        # apt prints a note that it cannot open the file as the user _apt. The note is not an error.
        sudo apt-get install -y /tmp/docker-desktop-amd64.deb
        rm -f /tmp/docker-desktop-amd64.deb
        echo "Start Docker Desktop with: systemctl --user start docker-desktop"
        # The Zsh configuration sets DOCKER_HOST for the rootless engine, which has priority over the context that Docker Desktop selects.
        echo "With the rootless engine set up, the docker command stays on it. To use Docker Desktop: docker --context desktop-linux"
    fi

# Install AWS VPN Client
optional-install-awsvpn:
    #!/bin/bash
    if [ -d "/opt/awsvpnclient" ]; then
        echo "AWS VPN Client is already installed"
    else
        echo "Installing AWS VPN Client according to instructions..."
        
        # Add AWS VPN Client repository as per instructions
        wget -qO- https://d20adtppz83p9s.cloudfront.net/GTK/latest/debian-repo/awsvpnclient_public_key.asc | sudo tee /etc/apt/trusted.gpg.d/awsvpnclient_public_key.asc
        echo "deb [arch=amd64] https://d20adtppz83p9s.cloudfront.net/GTK/latest/debian-repo ubuntu main" | sudo tee /etc/apt/sources.list.d/aws-vpn-client.list
        
        # Install the client
        sudo apt-get update
        sudo apt-get install -y awsvpnclient
        
        if [ -d "/opt/awsvpnclient" ]; then
            echo "✅ AWS VPN Client installed successfully"
        else
            echo "❌ AWS VPN Client installation failed"
        fi
    fi

# Install Obsidian (optional)
optional-install-obsidian:
    #!/bin/bash
    if type obsidian; then
        echo "Obsidian is already installed"
    else
        echo "Installing Obsidian..."
        sudo snap install obsidian --classic
    fi

# Install the Brave browser (optional)
optional-install-brave:
    #!/bin/bash
    set -euo pipefail
    if type brave-browser; then
        echo "Brave is already installed"
    else
        echo "Installing Brave..."
        # The apt repository of Brave: the signing key, then the source list.
        # curl -fsSLo: fail on an HTTP error, show errors only, follow redirects, write to the file.
        sudo curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
        sudo curl -fsSLo /etc/apt/sources.list.d/brave-browser-release.sources https://brave-browser-apt-release.s3.brave.com/brave-browser.sources
        sudo apt-get update
        sudo apt-get install -y brave-browser
    fi

# Install the 1Password desktop app (optional)
optional-install-1password:
    #!/bin/bash
    set -euo pipefail
    if type 1password; then
        echo "1Password is already installed"
    else
        echo "Installing 1Password..."
        key_url=https://downloads.1password.com/linux/keys/1password.asc
        # The apt repository of 1Password: the signing key, then the source list.
        curl -fsS "$key_url" | sudo gpg --dearmor --output /usr/share/keyrings/1password-archive-keyring.gpg
        echo 'deb [arch=amd64 signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/amd64 stable main' \
            | sudo tee /etc/apt/sources.list.d/1password.list
        # The debsig-verify policy and key. dpkg uses them to examine the signature of the package.
        sudo mkdir -p /etc/debsig/policies/AC2D62742012EA22 /usr/share/debsig/keyrings/AC2D62742012EA22
        curl -fsS https://downloads.1password.com/linux/debian/debsig/1password.pol | sudo tee /etc/debsig/policies/AC2D62742012EA22/1password.pol
        curl -fsS "$key_url" | sudo gpg --dearmor --output /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg
        sudo apt-get update
        sudo apt-get install -y 1password
    fi

# Clone the personal knowledge base vault and install its sync timer (PKB_DIR, PKB_REMOTE)
setup-pkb:
    ./setup_pkb.sh

# Install all optional tools if on a personal machine
optional-installs:
    #!/bin/bash
    if [ "$(whoami)" = "ubuntu" ]; then
        echo "Detected EC2/cloud user, skipping all optional installations"
    else
        echo "Personal machine detected, installing optional tools..."
        just optional-install-pymol || echo "Skipping PyMol installation"
        just optional-install-slack || echo "Skipping Slack installation"
        just optional-install-docker || echo "Skipping Docker installation"
        just optional-install-docker-desktop || echo "Skipping Docker Desktop installation"
        just optional-install-awsvpn || echo "Skipping AWS VPN Client installation"
        just optional-install-obsidian || echo "Skipping Obsidian installation"
        just optional-install-brave || echo "Skipping Brave installation"
        just optional-install-1password || echo "Skipping 1Password installation"
        just setup-pkb || echo "Skipping knowledge base setup"
        just setup-vscode || echo "Skipping VS Code setup"
    fi
