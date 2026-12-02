# Timewarrior helpers.

# Open the task being tracked right now, or the candidate screen when nothing is
# running. Same as the `z n` keybinding.
twn() { tw-open }

# Open a task by display ref, ref suffix, or full id.
#   tw MISC-EJBH
#   tw EJBH
#   tw EJBH3DANWF9X9KRZ
# A suffix survives a project prefix rename, and the full id never changes.
tw() { tw-open "$@"; }
