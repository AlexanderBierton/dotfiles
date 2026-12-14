#!/usr/bin/env bash

# Exit immediately if any command fails
set -e

# --- Configuration ---
# Updated to use the SSH URL instead of HTTPS
DOTFILES_REPO="git@github.com:AlexanderBierton/dotfiles.git"
DOTFILES_DIR="$HOME/dotfiles"

echo "🚀 Starting dotfiles setup..."

# 1. Install GNU Stow & Neovim Dependencies based on the OS package manager
echo "📦 Checking and installing system dependencies..."
if command -v pacman &> /dev/null; then
    echo "🐧 Arch/CachyOS detected. Fetching packages via pacman..."
    # --needed ensures it doesn't reinstall things already present!
    sudo pacman -Sy --needed --noconfirm \
        stow neovim tmux git curl unzip \
        xclip wl-clipboard \
        tree-sitter tree-sitter-cli nodejs npm rust cargo go \
        python python-pip ripgrep fd gcc make
elif command -v apt-get &> /dev/null; then
    echo "🐧 Debian/Ubuntu detected. Fetching packages via apt..."
    sudo apt-get update
    # Note: Ubuntu repos use 'fd-find' instead of 'fd', and 'build-essential'
    # provides the C compiler/make used to build tree-sitter parsers and plugins.
    sudo apt-get install -y \
        stow tmux git curl wget unzip ca-certificates \
        xclip wl-clipboard \
        nodejs npm golang-go python3 python3-venv python3-pip \
        ripgrep fd-find build-essential

    ARCH="$(uname -m)"
    case "$ARCH" in
        x86_64)        NVIM_ASSET="nvim-linux-x86_64.tar.gz"; TS_ASSET="tree-sitter-cli-linux-x64.zip" ;;
        aarch64|arm64) NVIM_ASSET="nvim-linux-arm64.tar.gz";  TS_ASSET="tree-sitter-cli-linux-arm64.zip" ;;
        *) echo "❌ Unsupported architecture: $ARCH"; exit 1 ;;
    esac

    # Debian/Ubuntu ship Neovim and tree-sitter-cli versions that are far too
    # old for this config (nvim-treesitter's main branch needs Neovim 0.12+
    # and tree-sitter-cli 0.26+), so install current upstream releases.
    echo "⬇️  Installing current Neovim ($NVIM_ASSET)..."
    curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/$NVIM_ASSET" -o /tmp/nvim.tar.gz
    rm -rf /tmp/nvim-extract
    mkdir -p /tmp/nvim-extract
    tar -xzf /tmp/nvim.tar.gz -C /tmp/nvim-extract
    sudo rm -rf /opt/nvim
    sudo mv /tmp/nvim-extract/nvim-* /opt/nvim
    sudo ln -sf /opt/nvim/bin/nvim /usr/local/bin/nvim
    rm -rf /tmp/nvim.tar.gz /tmp/nvim-extract

    echo "⬇️  Installing current tree-sitter CLI ($TS_ASSET)..."
    curl -fsSL "https://github.com/tree-sitter/tree-sitter/releases/latest/download/$TS_ASSET" -o /tmp/tree-sitter.zip
    sudo unzip -o /tmp/tree-sitter.zip tree-sitter -d /usr/local/bin
    sudo chmod +x /usr/local/bin/tree-sitter
    rm -f /tmp/tree-sitter.zip

    # Avante.nvim requires Rust 1.86+, which is newer than Debian/Ubuntu's
    # packaged Rust, so install the current toolchain via rustup.
    if ! command -v rustup &> /dev/null; then
        echo "🦀 Installing Rust via rustup..."
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
    fi
    if [ -f "$HOME/.cargo/env" ]; then
        # shellcheck disable=SC1091
        source "$HOME/.cargo/env"
    fi
elif command -v brew &> /dev/null; then
    echo "🍏 macOS detected. Fetching packages via brew..."
    if ! xcode-select -p &> /dev/null; then
        echo "🧰 Xcode Command Line Tools are required to compile parsers and plugins."
        xcode-select --install
        echo "⚠️  Re-run this script once the Command Line Tools finish installing."
        exit 1
    fi
    brew install stow neovim tmux tree-sitter-cli \
        node rust go python \
        ripgrep fd

    # macOS's path_helper puts /usr/bin ahead of Homebrew, so the system
    # Python 3.9 shadows Homebrew's Python 3 and Mason can't install
    # black/mypy. Loading Homebrew's shellenv from the login profile fixes it.
    BREW_SHELLENV='eval "$(/opt/homebrew/bin/brew shellenv)"'
    if ! grep -qxF "$BREW_SHELLENV" "$HOME/.zprofile" 2>/dev/null; then
        echo "$BREW_SHELLENV" >> "$HOME/.zprofile"
    fi
else
    echo "❌ No supported package manager found (apt, pacman, or brew)."
    exit 1
fi

echo "✅ System dependencies are installed and ready for action."

# 2. Clone or update the dotfiles repository
if [ -d "$DOTFILES_DIR/.git" ]; then
    echo "📂 Dotfiles repository already exists at $DOTFILES_DIR."
    echo "⬇️ Pulling latest changes..."
    cd "$DOTFILES_DIR"
    git pull origin trunk
else
    echo "📥 Cloning dotfiles repository via SSH..."
    git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
    cd "$DOTFILES_DIR"
fi

# 3. Prevent the "Stow .config Trap"
echo "📁 Ensuring ~/.config exists..."
mkdir -p "$HOME/.config"

# 4. Link the packages
echo "🔗 Stowing Neovim and Tmux..."
stow -v -R -t "$HOME" nvim tmux

# 5. Install Tmux Plugin Manager (TPM)
TPM_DIR="$HOME/.config/tmux/plugins/tpm"
if [ ! -d "$TPM_DIR" ]; then
    echo "📦 Installing Tmux Plugin Manager..."
    git clone https://github.com/tmux-plugins/tpm "$TPM_DIR"
else
    echo "✅ TPM is already installed."
fi

echo "🎉 Setup complete! Thy configs are linked."
echo "💡 Note: Open tmux and press 'Prefix + I' to install thy plugins."
