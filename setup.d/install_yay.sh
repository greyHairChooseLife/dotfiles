#!/bin/bash
# Install dependencies
sudo pacman -S --needed --noconfirm git base-devel

# Clone yay-bin repository
GIT_TERMINAL_PROMPT=0 git clone https://aur.archlinux.org/yay-bin.git

# Build and install yay
cd yay-bin
makepkg -si --noconfirm

# Remove the build directory after installation
cd ..
rm -rf yay-bin
