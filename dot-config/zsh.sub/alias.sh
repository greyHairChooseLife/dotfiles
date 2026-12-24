# File operations
alias ls='ls --color=auto'
alias lsd='lsd --group-directories-first --date "+%Y-%m-%d %H:%M"'
alias ll='lsd -lXFt'
alias lla='lsd -lAXtF'
alias cp='cp -i'
alias rm='trash'
alias tree='tree -C -I "node_modules/"'

# System info
alias df='df -h'
alias free='free -m'
alias p='ping'
ping() {
    if [ $# -eq 0 ]; then
        command ping 8.8.8.8 # google.com
    else
        command ping "$@"
    fi
}

# Navigation
alias .='cd $HOME/Systems/dotfiles'
alias ..='cd ..'
alias ...='cd ../..'

# Clipboard
alias m="pwd | tr -d '\n' | xclip -selection clipboard"
alias mm='cd "$(xclip -selection clipboard -o)"'
alias c='xclip -selection clipboard'
alias v='xclip -selection clipboard -o'

# Terminal
alias clear='clear_only_screen'
alias C='clear_only_screen'
alias ccc='clear_screen_and_scrollback && clear_only_screen'
alias e='exit'

# Editor & file manager
# Use `nvim -` to read piped stdin; plain `nvim` otherwise
vi() {
    if [[ -p /dev/stdin ]]; then
        nvim - "$@"
    else
        nvim "$@"
    fi
}
alias suvi='sudoedit'
alias x='xdg-open'
alias ee='nohup pcmanfm $PWD > /dev/null 2>&1 &'

# Package management
alias pacup='sudo pacman -Syyu'
alias yayup='yay -Syyu'

# Docker & containers
alias d='docker'
alias di='docker images'
alias dc='docker-compose'
alias lzd='lazydocker'
alias lza='lazyactions'

# Kubernetes
alias k='kubectl'

# System monitoring
alias b='btop'
alias h='htop'
alias ssz='sysz'
alias time='/usr/bin/time -f $"========== time report ==========\n실행시간: %E\nCPU: %P\n메모리: %M KB\n========== end =========="'

# Development tools
alias gdb='gdb --quiet'
alias mk='make -s'
alias xx='xargs '       # 이렇게 하면 alias를 뒤따르는 명령으로 사용가능 e.g. `fzf | xx my-alias`
alias fzf='fzf --ansi'

# Third-party tools
alias aws-tui='claws'     # github.com/clawscli/claws
alias regex='trex'        # github.com/samyakbardiya/trex
alias db='sqlit'
alias nnd='~/.local/bin/nnd'

# MEMO:: temperaliy
alias jg='~/Documents/dev-wiki/notes/Project/krafton_jungle'

alias mr='mise run'
alias wifi='wifitui'
alias volume='wiremix'

# aven: `av` is the short alias, `tw <ref>` opens a task (dot-config/zsh.sub/timew.sh)
alias av='aven'

# custom scripts are installed from ~/Systems/dotfiles/features/<name>/bin
alias cw='create_action_worktree_tmux_window'

# run multi-line commands in the clipboard
alias R='xclip -selection clipboard -o | bash'

# alias ai='pi'  # Pi-Bolt 테스트 중 잠시 비활성화 (ai는 아래 pi-bolt 함수)
alias aie='ai --no-session'
# pi 실행 중 pane 배경색 변경
pi() {
    if [ -n "$TMUX" ]; then
        # command tmux set -p -t "$TMUX_PANE" @mytitle "Pi-agent"
        command tmux select-pane -t "$TMUX_PANE" -P 'bg=#18181e'
    fi

    command pi "$@"

    if [ -n "$TMUX" ]; then
        # command tmux set -p -t "$TMUX_PANE" @mytitle ""
        command tmux select-pane -t "$TMUX_PANE" -P 'bg=#000000'
    fi
}

# pi-bolt 실행 중 pane 배경색 변경 (공식 pi와 ~/.pi/agent 공유)
ai() {
    if [ -n "$TMUX" ]; then
        command tmux select-pane -t "$TMUX_PANE" -P 'bg=#18181e'
    fi

    command pi-bolt "$@"

    if [ -n "$TMUX" ]; then
        command tmux select-pane -t "$TMUX_PANE" -P 'bg=#000000'
    fi
}

# pi-bolt 확장 업데이트 후 재컴파일 (self update 후에도 pi-bolt compile 필요)
aiu() {
    command pi-bolt update --extensions && command pi-bolt compile
}

# pi-bolt를 running 중인 aven 태스크(timew 추적 중, active 상태 무관) 이름으로 실행
# twr: running 태그, tw-title: 태그 → aven 제목 (어느 workspace든 DB에서 조회)
ain() {
    local tag title
    tag=$(twr)
    if [ -z "$tag" ] || [ "$tag" = "no running task" ]; then
        echo "ain: running 중인 태스크가 없다 (twr)" >&2
        return 1
    fi
    title=$(tw-title "$tag")
    ai --name "$title" "$@"
}

# Search
alias sg='ast-grep'
alias sgs='sg_fzf_search'
alias gr='rg'
alias rg='rg --ignore-case'
alias rgs='rg_fzf_search'
alias grep='grep --color'

d2h() { printf "%x\n" "$1"; }
h2d() { printf "%d\n" "0x$1"; }
alias d2b='python3 -c "import sys; print(bin(int(sys.argv[1]))[2:])"'
alias h2b='python3 -c "import sys; print(bin(int(sys.argv[1], 16))[2:])"'
alias b2d='python3 -c "import sys; print(int(sys.argv[1], 2))"'
alias b2h='python3 -c "import sys; print(hex(int(sys.argv[1], 2))[2:])"'

# alias enable_touchpad='xinput enable 7'
# alias disable_touchpad='xinput disable 7'
alias man="man " # This makes man works with alias.


# bluetooth
alias blue="bluetui"

# python
alias py='python'

# feature glue
alias f='find_file | xargs -r nvim -O'
alias w='rg_picker'
