#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

mkdir -p build
clang -O -framework AppKit -o build/hide-front main.m

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/.config/karabiner/bin"
    cp build/hide-front "$HOME/.config/karabiner/bin/hide-front"
    echo "Installed $HOME/.config/karabiner/bin/hide-front"
else
    echo "Built build/hide-front"
fi
