# Timewarrior helpers.

# A stale alias would make the function definition a parse error, and zsh would
# refuse to load the rest of this file.
unalias tw twn twr 2>/dev/null

# Open the task being tracked right now in this terminal, or the candidate
# screen when nothing is running.
twn() { tw-open --inline }

# tw            plain aven
# tw <target>   open that task: display ref, ref suffix, or full task id
#   tw
#   tw MISC-EJBH
#   tw EJBH
#   tw EJBH3DANWF9X9KRZ
tw() {
    if [ $# -eq 0 ] || [[ $1 == -* ]]; then
        aven "$@"
        return
    fi
    tw-open --inline "$@"
}
