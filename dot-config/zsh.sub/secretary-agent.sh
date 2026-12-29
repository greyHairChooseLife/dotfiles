# secretary-agent 화면 모드 실행 함수
#   secretary        현재 전용 세션을 화면으로 연다
#   secretary-new    새 세션 식별자로 교체하고 화면으로 연다 (음성 쪽도 새 세션)
_secretary_state_home="${XDG_STATE_HOME:-$HOME/.local/state}/secretary-agent"
_secretary_session_dir="$_secretary_state_home/sessions"
_secretary_pointer="$_secretary_state_home/current-session"
_secretary_prompt_file="$HOME/.local/libexec/secretary-agent/system-prompt.md"
_secretary_runtime_dir="${XDG_RUNTIME_DIR:-/tmp}/secretary-agent"

_secretary_current_id() {
    local id=""
    [[ -r "$_secretary_pointer" ]] && id=$(<"$_secretary_pointer")
    id="${id//[$'\n\r\t ']/}"
    [[ "$id" =~ ^[A-Za-z0-9._-]+$ ]] || id="secretary-agent"
    print -r -- "$id"
}

_secretary_stop_resident() {
    local pidfile="$_secretary_runtime_dir/pid" pid=""
    [[ -r "$pidfile" ]] || return 0
    pid=$(<"$pidfile")
    [[ "$pid" =~ ^[0-9]+$ ]] || return 0
    kill -0 "$pid" 2>/dev/null || return 0
    secretary-agent cancel >/dev/null 2>&1
}

_secretary_launch() {
    local id="$1"
    shift
    mkdir -p "$_secretary_session_dir"
    _secretary_stop_resident
    # 화면 세션이 열려 있는 동안 음성 입력이 같은 파일을 쓰지 못하게 표시한다
    print -r -- "$$" > "$_secretary_state_home/tui.pid"
    pi --session-id "$id" \
        --session-dir "$_secretary_session_dir" \
        --system-prompt "$(cat "$_secretary_prompt_file")" \
        --model "${SECRETARY_PI_MODEL:-opencode-go/muse-ember-1.1:xhigh}" \
        --auto-approve "$@"
    local rc=$?
    [[ "$(<"$_secretary_state_home/tui.pid" 2>/dev/null)" == "$$" ]] && rm -f "$_secretary_state_home/tui.pid"
    return $rc
}

secretary() {
    _secretary_launch "$(_secretary_current_id)" "$@"
}

secretary-new() {
    local id="secretary-agent-$(date +%Y%m%d-%H%M%S)-$$"
    mkdir -p "$_secretary_state_home"
    print -r -- "$id" > "$_secretary_pointer"
    _secretary_launch "$id" "$@"
}
