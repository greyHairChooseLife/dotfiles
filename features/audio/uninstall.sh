#!/bin/bash
# Audio feature has nothing safe to undo: disabling the PipeWire units
# would kill all sound, so this intentionally leaves units and links alone.
# To fully revert, remove the pipewire packages manually and reinstall
# pulseaudio, then reboot.
set -euo pipefail

echo "audio: nothing to unlink (PipeWire units left running on purpose)"
