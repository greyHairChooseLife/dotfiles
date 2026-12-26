#!/usr/bin/env bash
# url_fzf.sh <pane_id> - pick URLs or file paths from a pane with fzf.
#
# Bind in tmux (prefix + u):
#   bind u display-popup -w 80% -h 80% -S "fg=#4169e1" -E \
#     "bash $TMUX_CONFIG_DIR/utils/url_fzf.sh #{pane_id}"
#
# Modes, cycled with Ctrl-r (the prompt shows the current one):
#   paths    path candidates on the visible screen, each with
#            an exists or missing status field; exists
#            entries come first. Previewed with bat; Enter
#            opens nvim in a new pane, Ctrl-f peeks in nvim
#            (quitting nvim returns to the picker)
#   visible  URLs on the visible screen; Enter opens in a new
#            browser window
#   all      URLs in the full scrollback
# Tab marks more entries. Copying uses the shared fzf binds from
# FZF_DEFAULT_OPTS (zsh.sub/fzf.sh): Ctrl-e copies and closes,
# Alt-e copies and stays.
#
# Internal modes used by the fzf binds:
#   --toggle-prompt-action <statefile>   cycle the scope in <statefile>
#                                        and print change-prompt/preview
#                                        actions for the new scope
#   --list-state <pane_id> <statefile>   print entries for the scope
#                                        recorded in <statefile>
#   --preview <pane_id> <statefile> <entry>
#                                        bat preview for a paths entry
#   --peek <statefile> <pane_id> <entry>...
#                                        peek at the entries in nvim
#                                        (paths mode only, via Ctrl-f)
set -uo pipefail

list_urls() {
    # $1 = pane id, $2 = visible|all
    local pane=$1 mode=$2
    local -a capture=(capture-pane -J -p)
    [[ $mode == all ]] && capture+=(-S -)

    # -J rejoins lines the terminal wrapped, so long URLs survive
    # extraction. Reverse first so the most recent occurrence wins
    # the dedupe. Drop trailing prose punctuation and unbalanced
    # closing brackets, keep balanced ones (e.g. page_(v1)).
    tmux "${capture[@]}" -t "$pane" \
        | grep -oE 'https?://[]A-Za-z0-9._~:/?#\[()@!$&*+,;=%-]+' \
        | tac \
        | awk '
            {
                sub(/[.,;:!?]+$/, "")
                o = gsub(/\(/, "(", $0); c = gsub(/\)/, ")", $0)
                while ($0 ~ /\)$/ && c > o) { sub(/\)$/, ""); c-- }
                ob = gsub(/\[/, "[", $0); cb = gsub(/\]/, "]", $0)
                while ($0 ~ /\]$/ && cb > ob) { sub(/\]$/, ""); cb-- }
                if ($0 ~ /^https?:\/\/[^/?#]+/ && !seen[$0]++) print
            }'
}

expand_path() {
    # $1 = path candidate, $2 = pane cwd. Prints the absolute path.
    local base=$1 cwd=$2

    case $base in
        '~/'*) printf '%s/%s' "$HOME" "${base#'~/'}" ;;
        '$HOME/'*) printf '%s/%s' "$HOME" "${base#\$HOME/}" ;;
        /*) printf '%s' "$base" ;;
        *) printf '%s/%s' "$cwd" "$base" ;;
    esac
}

strip_line_suffix() {
    # $1 = token, optionally prefixed by an exists/missing status
    # field plus a tab or space. Sets globals: base_path, line_no
    # (empty if none).
    case $1 in
        'exists '*|'exists'$'\t'*|'missing '*|'missing'$'\t'*) set -- "${1#*[[:space:]]}" ;;
    esac
    base_path=$1
    line_no=""
    if [[ $1 =~ ^(.*):([0-9]+)(:[0-9]+)?$ ]]; then
        base_path=${BASH_REMATCH[1]}
        line_no=${BASH_REMATCH[2]}
    fi
}

list_paths() {
    # $1 = pane id. Prints path candidates on the visible screen,
    # most recent first, each prefixed with a status field:
    # "exists<TAB>" when the expanded path exists relative to
    # the pane cwd, "missing<TAB>" when it does not. Existing
    # entries print first, missing ones after. A trailing
    # :line[:col] stays in
    # the token so the line number can be passed to nvim on open.
    # The awk pass tokenizes and trims surrounding punctuation;
    # the bash pass dedupes and classifies by existence.
    local pane=$1 cwd token
    local -A seen=()
    local -a existing=() missing=()
    cwd=$(tmux display-message -p -t "$pane" '#{pane_current_path}')

    while IFS= read -r token; do
        strip_line_suffix "$token"
        case $base_path in
            ''|'/'|'~/'|'$HOME/') continue ;;
        esac
        [[ -n ${seen["$token"]+x} ]] && continue
        seen["$token"]=1
        if [[ -e $(expand_path "$base_path" "$cwd") ]]; then
            existing+=("exists"$'\t'"$token")
        else
            missing+=("missing"$'\t'"$token")
        fi
    done < <(tmux capture-pane -J -p -t "$pane" | tac | awk '
        {
            for (i = 1; i <= NF; i++) {
                tok = $i
                sub(/^["\47`,(\[{<]+/, "", tok)
                sub(/[.,;:!?"`]+$/, "", tok)
                o = gsub(/\(/, "(", tok); c = gsub(/\)/, ")", tok)
                while (tok ~ /\)$/ && c > o) { sub(/\)$/, "", tok); c-- }
                ob = gsub(/\[/, "[", tok); cb = gsub(/\]/, "]", tok)
                while (tok ~ /\]$/ && cb > ob) { sub(/\]$/, "", tok); cb-- }
                sub(/[.,;:!?"`]+$/, "", tok)
                sub(/\47$/, "", tok)
                if (index(tok, "://")) continue
                if (tok ~ /\//) print tok
                else if (tok ~ /\./ && tok ~ /^[A-Za-z0-9._-]+(:[0-9]+(:[0-9]+)?)?$/) print tok
            }
        }')
    [[ ${#existing[@]} -gt 0 ]] && printf '%s\n' "${existing[@]}"
    [[ ${#missing[@]} -gt 0 ]] && printf '%s\n' "${missing[@]}"
    return 0
}

list_entries() {
    # $1 = pane id, $2 = paths|visible|all
    if [[ $2 == paths ]]; then
        list_paths "$1"
    else
        list_urls "$1" "$2"
    fi
}

open_new_window() {
    # $1 = url. Subshell exits at once, orphaning the browser command
    # into init with its own session, so it survives the popup pane
    # closing. A plain background job of this script is killed with
    # the pane before it can hand the URL to the browser.
    local url=$1 browser=${BROWSER:-firefox-developer-edition}
    browser=${browser%:*}

    if [[ -n $browser ]] && command -v "$browser" >/dev/null 2>&1; then
        ( setsid "$browser" --new-window "$url" >/dev/null 2>&1 & )
    else
        ( setsid xdg-open "$url" >/dev/null 2>&1 & )
    fi
}

open_path() {
    # $1 = token (path with optional :line[:col] suffix). Opens nvim
    # in a new pane split from the origin pane, at the pane's cwd,
    # falling back to a new window when the pane cannot be split.
    # Outside tmux there is no pane to split, so exec nvim here.
    local token=$1 cwd session abs cmd
    local -a nvim_args=(nvim)
    strip_line_suffix "$token"
    cwd=$(tmux display-message -p -t "$pane" '#{pane_current_path}')
    abs=$(expand_path "$base_path" "$cwd")
    [[ -n $line_no ]] && nvim_args+=("+$line_no")
    nvim_args+=("$abs")

    if [[ -z ${TMUX:-} ]]; then
        exec "${nvim_args[@]}"
    fi
    session=$(tmux display-message -p -t "$pane" '#{session_name}')
    cmd=$(printf '%q ' "${nvim_args[@]}")
    tmux split-window -t "$pane" -c "$cwd" "$cmd" \
        || tmux new-window -t "$session" -c "$cwd" "$cmd"
}

next_mode() {
    # $1 = current mode. Prints the next mode in the cycle.
    case $1 in
        paths) printf visible ;;
        visible) printf all ;;
        *) printf paths ;;
    esac
}

prompt_for() {
    # $1 = mode. Prints the fzf prompt text for it.
    case $1 in
        paths) printf '[paths] path> ' ;;
        all) printf '[all] url> ' ;;
        *) printf '[visible] url> ' ;;
    esac
}

prompt_action_for() {
    # $1 = mode. Prints fzf actions setting the prompt and the
    # preview visibility for it.
    if [[ $1 == paths ]]; then
        printf 'change-prompt(%s)+show-preview' "$(prompt_for "$1")"
    else
        printf 'change-prompt(%s)+hide-preview' "$(prompt_for "$1")"
    fi
}

case ${1:-} in
    --toggle-prompt-action)
        mode=$(next_mode "$(cat "$2" 2>/dev/null)")
        printf '%s' "$mode" > "$2"
        prompt_action_for "$mode"
        exit 0
        ;;
    --list-state)
        list_entries "$2" "$(cat "$3" 2>/dev/null)"
        exit 0
        ;;
    --preview)
        [[ $(cat "$3" 2>/dev/null) == paths ]] || exit 0
        strip_line_suffix "$4"
        cwd=$(tmux display-message -p -t "$2" '#{pane_current_path}')
        abs=$(expand_path "$base_path" "$cwd")
        if [[ ! -e $abs ]]; then
            printf 'missing: %s\n' "$abs"
            parent=$(dirname "$abs")
            [[ -d $parent ]] && ls -1 --group-directories-first "$parent"
            exit 0
        fi
        if [[ -d $abs ]]; then
            ls -1 --group-directories-first "$abs"
            exit 0
        fi
        bat_args=(--color=always --plain)
        if [[ -n $line_no ]]; then
            start=$(( line_no > 10 ? line_no - 10 : 1 ))
            bat_args+=(--highlight-line "$line_no" --line-range "$start:$((line_no + 40))")
        fi
        bat "${bat_args[@]}" "$abs"
        exit 0
        ;;
    --peek)
        [[ $(cat "$2" 2>/dev/null) == paths ]] || exit 0
        peek_pane=$3
        shift 3
        cwd=$(tmux display-message -p -t "$peek_pane" '#{pane_current_path}')
        files=()
        first_line=""
        for token in "$@"; do
            strip_line_suffix "$token"
            [[ ${#files[@]} == 0 ]] && first_line=$line_no
            files+=("$(expand_path "$base_path" "$cwd")")
        done
        nvim_args=()
        [[ $# -gt 1 ]] && nvim_args+=(-O)
        [[ -n $first_line ]] && nvim_args+=("+$first_line")
        exec nvim "${nvim_args[@]}" "${files[@]}"
        ;;
esac

pane=${1:-}
[[ -n $pane ]] || pane=$(tmux display-message -p '#{pane_id}')

state=$(mktemp "${TMPDIR:-/tmp}/url_fzf.XXXXXX") || exit 1
trap 'rm -f "$state"' EXIT

# paths first; fall back to visible URLs, then all URLs, when the
# visible screen has no path candidates.
mode=paths
entries=$(list_entries "$pane" paths)
if [[ -z $entries ]]; then
    mode=visible
    entries=$(list_entries "$pane" visible)
fi
if [[ -z $entries ]]; then
    mode=all
    entries=$(list_entries "$pane" all)
fi
if [[ -z $entries ]]; then
    tmux display-message 'url_fzf: no URLs or paths found in pane'
    exit 0
fi
printf '%s' "$mode" > "$state"

self=$(printf '%q' "$0")
pane_q=$(printf '%q' "$pane")
state_q=$(printf '%q' "$state")
# transform runs synchronously and flips the state file before reload
# reads it, so the prompt and the list always agree on the new scope.
toggle_bind="ctrl-r:transform(bash $self --toggle-prompt-action $state_q)+reload(bash $self --list-state $pane_q $state_q)"

# Ctrl-e aborts fzf (status 130) after its execute bind has already
# copied, and Esc/Ctrl-c abort with no output. Both end up here as empty.
preview_window='right:60%'
[[ $mode == paths ]] || preview_window='right:60%:hidden'
# The shared FZF_DEFAULT_OPTS copy binds copy the raw line; in
# paths mode that would include the status field. Override them
# to cut field 1 (no tab in URL lines, so cut passes them through).
copy_cmd="$HOME/.local/bin/clipboard-copy"
selected=$(printf '%s\n' "$entries" | fzf --multi \
    --delimiter=$'\t' --with-nth=1,2 --tiebreak=index \
    --prompt="$(prompt_for "$mode")" \
    --header='exists · missing (paths) | Enter: open | Ctrl-r: toggle mode' \
    --preview "bash $self --preview $pane_q $state_q {}" \
    --preview-window "$preview_window" \
    --bind "$toggle_bind" \
    --bind "ctrl-f:execute(bash $self --peek $state_q $pane_q {+})" \
    --bind "ctrl-e:execute(printf \"%s\\n\" {+} | cut -f2- | tac | $copy_cmd)+abort" \
    --bind "alt-e:execute(printf \"%s\\n\" {+} | cut -f2- | tac | $copy_cmd)" \
    --bind "ctrl-alt-w:execute(printf \"%s\\n\" {+} | cut -f2- | tac | $copy_cmd)")
[[ -n $selected ]] || exit 0

sel_mode=$(cat "$state" 2>/dev/null)
while IFS= read -r entry; do
    [[ -n $entry ]] || continue
    if [[ $sel_mode == paths ]]; then
        open_path "$entry"
    else
        open_new_window "$entry"
    fi
done <<< "$selected"
