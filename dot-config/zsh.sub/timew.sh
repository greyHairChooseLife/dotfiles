# Timewarrior helpers.

# Open the task being tracked right now, or the todo/active list when nothing is
# running. aven resolves refs per workspace, so the owning workspace key is
# passed explicitly. The idle case is tw-open's fallback, shared with `z r`.
twn() {
    local ref ws
    ref=$(timew get dom.active.tags.1 2>/dev/null)
    if [ -z "$ref" ]; then
        tw-open
        return
    fi
    ws=$(tw-workspace "$ref" 2>/dev/null)
    if [ -n "$ws" ]; then
        aven --workspace "$ws" tui "$ref"
    else
        aven tui "$ref"
    fi
}
