#!/bin/bash
# dotfiles setup.
#
# With no arguments, print the step (number) and feature (letter) lists and prompt for a selection.
# With arguments, interpret them as the selection input as-is.
#
#   ./setup.sh                 print the lists and prompt
#   ./setup.sh 1,3,5           steps 1, 3, 5 only
#   ./setup.sh a,c-f           enable features a, c-f
#   ./setup.sh -e,-h           disable features e, h
#   ./setup.sh all             steps 1-6 + all uninstalled features
#   ./setup.sh unstow          remove symlinks created in $HOME
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")" || exit 1

STEPS=(yay mirror packages zsh-plugins stow shell)
STEP_DESC=(
    'install AUR helper'
    'refresh pacman mirrorlist (reflector)'
    'install base packages'
    'install pure prompt + fzf-tab'
    'link dotfiles into $HOME'
    'change default shell to zsh'
)

FEATURE_DIRS=()
FEATURE_NAMES=()
FEATURE_DESC=()
# q is the quit command, so skip it (timew would be unselectable with q)
LETTERS=(a b c d e f g h i j k l m n o p r s t u v w x y z)

scan_features() {
    local d
    FEATURE_DIRS=()
    FEATURE_NAMES=()
    FEATURE_DESC=()
    for d in features/*/; do
        [ -f "${d}install.sh" ] || continue
        FEATURE_DIRS+=("$d")
        FEATURE_NAMES+=("$(basename "$d")")
        FEATURE_DESC+=("$(awk 'NR>1 && NF {print; exit}' "${d}README.md" 2>/dev/null)")
    done
}

step_state() {
    case "$1" in
        yay) command -v yay >/dev/null 2>&1 && echo installed || echo '-' ;;
        mirror) echo '-' ;;
        packages) echo '-' ;;
        zsh-plugins)
            { [ -d "$HOME/.zsh/pure" ] && [ -d "$HOME/.zsh/fzf-tab" ]; } && echo installed || echo '-'
            ;;
        stow)
            { [ -L "$HOME/.zshrc" ] && [ -L "$HOME/.pi" ]; } && echo linked || echo '-'
            ;;
        shell) basename "${SHELL:-unknown}" ;;
    esac
}

feature_state() { # $1 = feature index
    # bound time and stdin so the menu/`all` scan cannot stall or eat input
    if timeout 5 bash "${FEATURE_DIRS[$1]}install.sh" --status >/dev/null 2>&1 </dev/null; then
        echo installed
    else
        echo '-'
    fi
}

trunc() { # $1 text, $2 width
    local t="$1" w="${2:-58}"
    if [ "${#t}" -gt "$w" ]; then
        printf '%s…' "${t:0:$((w - 1))}"
    else
        printf '%s' "$t"
    fi
}

print_menu() {
    local i n
    printf '\n  #   step          state      description\n'
    for i in "${!STEPS[@]}"; do
        printf '  %-3s %-13s %-10s %s\n' "$((i + 1))" "${STEPS[$i]}" "$(step_state "${STEPS[$i]}")" "$(trunc "${STEP_DESC[$i]}" 50)"
    done

    printf '\n  #   feature        state      description\n'
    for i in "${!FEATURE_NAMES[@]}"; do
        printf '  %-3s %-13s %-10s %s\n' "${LETTERS[$i]}" "${FEATURE_NAMES[$i]}" "$(feature_state "$i")" "$(trunc "${FEATURE_DESC[$i]}" 58)"
    done
    printf '\n'
}

letter_index() { # $1 = letter -> feature index, fails when no such feature
    local i
    for i in "${!LETTERS[@]}"; do
        if [ "${LETTERS[$i]}" = "$1" ]; then
            [ "$i" -lt "${#FEATURE_NAMES[@]}" ] || return 1
            echo "$i"
            return 0
        fi
    done
    return 1
}

# ---- selection parsing -------------------------------------------------------------

SEL_ALL=0
SEL_QUIT=0
SEL_STEPS=()
SEL_ENABLE=()
SEL_DISABLE=()

add_step_range() { # $1 start, $2 end
    local n
    for ((n = $1; n <= $2; n++)); do
        [ "$n" -ge 1 ] && [ "$n" -le "${#STEPS[@]}" ] && SEL_STEPS+=("$n")
    done
}

add_feature_range() { # $1 start letter, $2 end letter
    local start end i
    start=$(letter_index "$1") || return 1
    end=$(letter_index "$2") || return 1
    for ((i = start; i <= end; i++)); do
        [ -n "${FEATURE_NAMES[$i]:-}" ] && SEL_ENABLE+=("$i")
    done
}

# Selection syntax: number = step, lowercase letter = enable feature, -letter = disable feature
# Ranges (1-3, a-c), comma/space separation, all = everything, q = quit.
parse_selection() {
    local input="$1" tok
    input="${input//,/ }"

    for tok in $input; do
        case "$tok" in
            all | ALL) SEL_ALL=1 ;;
            q | quit | exit) SEL_QUIT=1 ;;
            -[a-z])
                letter=$(letter_index "${tok#-}") && SEL_DISABLE+=("$letter") ||
                    echo "  ! no such feature: ${tok#-}" >&2
                ;;
            -*) echo "  ! unknown input: $tok" >&2 ;;
            [0-9]-[0-9]) add_step_range "${tok%-*}" "${tok#*-}" ;;
            [a-z]-[a-z]) add_feature_range "${tok%-*}" "${tok#*-}" || echo "  ! bad feature range: $tok" >&2 ;;
            [0-9])
                if [ "$tok" -ge 1 ] && [ "$tok" -le "${#STEPS[@]}" ]; then
                    SEL_STEPS+=("$tok")
                else
                    echo "  ! no such step: $tok" >&2
                fi
                ;;
            [a-z])
                letter=$(letter_index "$tok") && SEL_ENABLE+=("$letter") ||
                    echo "  ! no such feature: $tok" >&2
                ;;
            *) echo "  ! unknown input: $tok" >&2 ;;
        esac
    done
}

dedup() {
    printf '%s\n' "$@" | awk 'NF && !seen[$0]++'
}

# ---- step execution -------------------------------------------------------------

RESULT_ORDER=()
RESULT_STATE=()

record() { # $1 label, $2 ok|fail|skip
    RESULT_ORDER+=("$1")
    RESULT_STATE+=("$2")
}

step_yay() {
    if command -v yay >/dev/null 2>&1; then
        record "1 yay" skip
        return 0
    fi
    bash setup.d/install_yay.sh && record "1 yay" ok || record "1 yay" fail
}

step_mirror() {
    bash setup.d/update_mirror.sh && record "2 mirror" ok || record "2 mirror" fail
}

step_packages() {
    bash setup.d/install_pkgs.sh && record "3 packages" ok || record "3 packages" fail
}

step_zsh_plugins() {
    local ok=0
    mkdir -p "$HOME/.zsh"
    if [ -d "$HOME/.zsh/pure" ]; then
        echo "[skip] $HOME/.zsh/pure already exists"
    else
        GIT_TERMINAL_PROMPT=0 git clone https://github.com/sindresorhus/pure.git "$HOME/.zsh/pure" || ok=1
    fi
    if [ -d "$HOME/.zsh/fzf-tab" ]; then
        echo "[skip] $HOME/.zsh/fzf-tab already exists"
    else
        GIT_TERMINAL_PROMPT=0 git clone https://github.com/Aloxaf/fzf-tab "$HOME/.zsh/fzf-tab" || ok=1
    fi
    [ "$ok" -eq 0 ] && record "4 zsh-plugins" ok || record "4 zsh-plugins" fail
}

step_stow() {
    if ! command -v stow >/dev/null 2>&1; then
        echo "  ! stow is missing. Run step 3 (packages) first." >&2
        record "5 stow" fail
        return 1
    fi
    # stow fails entirely if any target path is already occupied by a regular
    # file or a wrong/stale link. Back conflicts up instead of deleting them.
    local backup_dir="$HOME/.dotfiles-backup/$(date +%Y%m%d%H%M%S)" entry target repo_rel link_text
    local rel_path first mapped top_target
    repo_rel=$(realpath -m --relative-to="$HOME" "$PWD")
    for entry in dot-*; do
        target="$HOME/.${entry#dot-}"
        if [ -f "$target" ] && [ ! -L "$target" ]; then
            mkdir -p "$backup_dir"
            mv "$target" "$backup_dir/" && echo "  backup: $target -> $backup_dir/"
        elif [ -L "$target" ] && [ "$(readlink "$target")" != "${repo_rel}/${entry}" ]; then
            mkdir -p "$backup_dir"
            mv "$target" "$backup_dir/" && echo "  backup stale link: $target -> $backup_dir/"
        fi
    done
    # Nested targets under a real ~/.config, ~/.local, ... can conflict too.
    while IFS= read -r -d '' rel_path; do
        first=${rel_path%%/*}
        mapped=".${first#dot-}${rel_path#"$first"}"
        target="$HOME/$mapped"
        { [ -e "$target" ] || [ -L "$target" ]; } || continue
        top_target="$HOME/.${first#dot-}"
        if [ -L "$top_target" ] && [ "$(readlink "$top_target")" = "${repo_rel}/${first}" ]; then
            continue
        fi
        if [ "$(realpath -m "$target")" = "$(realpath -m "$PWD/$rel_path")" ]; then
            continue
        fi
        mkdir -p "$backup_dir/$(dirname "$mapped")"
        mv "$target" "$backup_dir/$mapped" && echo "  backup: $target -> $backup_dir/$mapped"
    done < <(find dot-* \( -type f -o -type l \) -print0 2>/dev/null)
    # A folded ~/.config, ~/.local or ~/.pi link makes every program write
    # machine-local state into this repo. Replace those with real directories
    # so stow links the contents instead of the whole directory.
    local pair unfold_dest unfold_src rel bin_link
    for pair in ".config:dot-config" ".local:dot-local" ".local/bin:dot-local/bin" ".local/share:dot-local/share" ".pi:dot-pi" ".pi/agent:dot-pi/agent"; do
        rel=${pair%%:*}
        unfold_src=$(realpath -m "$PWD/${pair#*:}")
        unfold_dest="$HOME/$rel"
        [ -d "$unfold_src" ] || continue
        if [ -L "$unfold_dest" ] && [ "$(realpath -m "$unfold_dest")" = "$unfold_src" ]; then
            mkdir -p "$backup_dir/$(dirname "$rel")"
            mv "$unfold_dest" "$backup_dir/$rel" && echo "  unfold: $unfold_dest (moved to $backup_dir/$rel)"
            mkdir -p "$unfold_dest"
        elif [ ! -e "$unfold_dest" ] && [ ! -L "$unfold_dest" ]; then
            mkdir -p "$unfold_dest"
        fi
    done
    # Feature commands are absolute links into the repo at install time.
    # After moving the repo they dangle; back them up so reinstalling is obvious.
    for bin_link in "$HOME/.local/bin"/*; do
        [ -L "$bin_link" ] && [ ! -e "$bin_link" ] || continue
        case "$(readlink "$bin_link")" in
            */features/*)
                mkdir -p "$backup_dir/.local/bin"
                mv "$bin_link" "$backup_dir/.local/bin/" && echo "  backup dangling feature link: $bin_link"
                ;;
        esac
    done
    if stow --target "$HOME" --dotfiles -R .; then
        record "5 stow" ok
    else
        record "5 stow" fail
    fi
}

step_shell() {
    if [ "$(basename "${SHELL:-}")" = "zsh" ]; then
        record "6 shell" skip
        return 0
    fi
    if ! command -v zsh >/dev/null 2>&1; then
        echo "  ! zsh is missing. Run step 3 (packages) first." >&2
        record "6 shell" fail
        return 1
    fi
    if chsh -s "$(command -v zsh)"; then
        record "6 shell" ok
        echo "  default shell changed. It applies after you log in again."
    else
        record "6 shell" fail
    fi
}

run_step() { # $1 = step number
    case "$1" in
        1) step_yay ;;
        2) step_mirror ;;
        3) step_packages ;;
        4) step_zsh_plugins ;;
        5) step_stow ;;
        6) step_shell ;;
    esac
}

enable_feature() { # $1 = feature index
    local name="${FEATURE_NAMES[$1]}" dir="${FEATURE_DIRS[$1]}"
    if bash "${dir}install.sh"; then
        record "${LETTERS[$1]} $name" ok
    else
        record "${LETTERS[$1]} $name" fail
    fi
}

disable_feature() { # $1 = feature index
    local name="${FEATURE_NAMES[$1]}" dir="${FEATURE_DIRS[$1]}"
    if bash "${dir}uninstall.sh"; then
        record "-${LETTERS[$1]} $name" ok
    else
        record "-${LETTERS[$1]} $name" fail
    fi
}

print_summary() {
    local i state
    printf '\n---- summary ----\n'
    for i in "${!RESULT_ORDER[@]}"; do
        state="${RESULT_STATE[$i]}"
        case "$state" in
            ok) printf '  [ok]   %s\n' "${RESULT_ORDER[$i]}" ;;
            skip) printf '  [skip] %s\n' "${RESULT_ORDER[$i]}" ;;
            *) printf '  [FAIL] %s\n' "${RESULT_ORDER[$i]}" ;;
        esac
    done
    printf '\nShell/session settings apply after you log in again.\n'
}

# ---- entry point ----------------------------------------------------------------

scan_features

if [ "${1:-}" = "unstow" ]; then
    stow --target "$HOME" --dotfiles -D . && echo "removed all symlinks."
    exit 0
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
fi

if [ $# -gt 0 ]; then
    selection="$*"
else
    print_menu
    cat <<'EOF'
Usage: type the numbers/letters to run below, then press Enter.
  number        run a step (e.g. 5 = stow only, 1-3 = steps 1 to 3)
  lowercase     enable a feature (the letter in the list, e.g. a = audio)
  -letter       disable a feature (e.g. -e = disable file-picker)
  comma/space   combine several (e.g. 5,a-c)
  all           recommended on a fresh system: steps 1-6 + all uninstalled features
  Enter only    run nothing
  q             quit (feature letters skip q)

If asked for a sudo password while running, type it. Long installs print progress.

EOF
    read -rp 'Select (e.g. 2,5,a-c,-e / all / q): ' selection
fi

parse_selection "$selection"

if [ "$SEL_QUIT" -eq 1 ]; then
    echo "Cancelled."
    exit 0
fi

if [ "$SEL_ALL" -eq 1 ]; then
    for ((n = 1; n <= ${#STEPS[@]}; n++)); do SEL_STEPS+=("$n"); done
    echo "  checking installed features..."
    for i in "${!FEATURE_NAMES[@]}"; do
        [ "$(feature_state "$i")" = installed ] || SEL_ENABLE+=("$i")
    done
fi

# auto-include dependency steps
if [ ${#SEL_STEPS[@]} -gt 0 ]; then
    steps_sorted=$(dedup "${SEL_STEPS[@]}" | sort -n)
    SEL_STEPS=($steps_sorted)

    needs_yay=0
    needs_stow=0
    needs_pkgs=0
    for n in "${SEL_STEPS[@]}"; do
        [ "$n" = 3 ] && ! command -v yay >/dev/null 2>&1 && needs_yay=1
        [ "$n" = 4 ] && ! command -v git >/dev/null 2>&1 && needs_pkgs=1
        [ "$n" = 5 ] && ! command -v stow >/dev/null 2>&1 && needs_pkgs=1
        [ "$n" = 6 ] && [ "$(step_state stow)" != linked ] && needs_stow=1
        [ "$n" = 6 ] && ! command -v zsh >/dev/null 2>&1 && needs_pkgs=1
    done
    [ "$needs_pkgs" -eq 1 ] && ! command -v yay >/dev/null 2>&1 && needs_yay=1
    if [ "$needs_pkgs" -eq 1 ]; then
        echo "  + also run 3 packages (steps 4/5/6 need it)"
        SEL_STEPS=($(printf '%s\n' "${SEL_STEPS[@]}" 3 | sort -nu))
    fi
    if [ "$needs_yay" -eq 1 ]; then
        echo "  + also run 1 yay (step 3 packages needs it)"
        SEL_STEPS=(1 "${SEL_STEPS[@]}")
    fi
    if [ "$needs_stow" -eq 1 ]; then
        echo "  + also run 5 stow (step 6 shell needs it)"
        SEL_STEPS=($(printf '%s\n' "${SEL_STEPS[@]}" 5 | sort -nu))
    fi
fi

SEL_ENABLE=($(dedup "${SEL_ENABLE[@]}"))
SEL_DISABLE=($(dedup "${SEL_DISABLE[@]}"))

if [ ${#SEL_STEPS[@]} -eq 0 ] && [ ${#SEL_ENABLE[@]} -eq 0 ] && [ ${#SEL_DISABLE[@]} -eq 0 ]; then
    echo "Nothing to run."
    exit 0
fi

for n in "${SEL_STEPS[@]}"; do
    run_step "$n"
done

for i in "${SEL_ENABLE[@]}"; do
    enable_feature "$i"
done

for i in "${SEL_DISABLE[@]}"; do
    disable_feature "$i"
done

print_summary
