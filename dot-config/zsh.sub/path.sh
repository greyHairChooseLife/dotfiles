# feature commands are linked into ~/.local/bin (see ~/Systems/dotfiles/features/*/bin)
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
