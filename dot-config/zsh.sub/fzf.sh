# 실행 시점의 환경(tmux popup 포함)에 맞춰 클립보드 명령을 고르는 helper
_fzf_copy_cmd="$HOME/.local/bin/clipboard-copy"

# alias fzf='fzf-tmux'

export FZF_DEFAULT_OPTS="
  --multi
  --bind 'ctrl-g:jump'
  --bind 'ctrl-n:half-page-down'
  --bind 'ctrl-p:half-page-up'
  --bind 'alt-a:toggle-all'
  --bind 'alt-k:preview-half-page-up'
  --bind 'alt-j:preview-half-page-down'
  --bind 'alt-p:change-preview-window(right,70%|up,90%,border-horizontal|down,40%,border-horizontal|hidden|right)'
  --bind 'tab:toggle-up'
  --bind 'shift-tab:toggle-down'
  --bind 'ctrl-e:execute(printf \"%s\n\" {+} | tac | $_fzf_copy_cmd)+abort'
  --bind 'alt-e:execute(printf \"%s\n\" {+} | tac | $_fzf_copy_cmd)'
  --bind 'ctrl-alt-w:execute(echo {+} | xargs -d \" \" -I{} printf \"%s\\n\" {} | tac | $_fzf_copy_cmd)'
  --color='
    hl:#1e90ff,
    hl+:#1e90ff,
    bg:#000000,
    gutter:#000000
    bg+:#444444,
    scrollbar:#1e90ff,
    preview-bg:#222222,
    border:#222222,
    preview-scrollbar:#1e90ff,
    pointer:#1e90ff,
    marker:#1e90ff,
    header:#ffcc00,
  '
  --pointer=''
  --marker=' '
  --scrollbar='▉'
"
# √ 󰛂 󰜴   󰧂 

# reference by https://github.com/junegunn/fzf/blob/master/ADVANCED.md
# https://github.com/junegunn/fzf/wiki/Examples
  # --bind 'ctrl-u:half-page-up'
  # --bind 'ctrl-d:half-page-down'
