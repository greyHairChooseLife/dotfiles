#!/bin/bash
# Installs Firefox AutoConfig symlinks (root):
#   /usr/lib/firefox-developer-edition/mozilla.cfg
#       -> autoconfig/features/00-loader.js
#   /usr/lib/firefox-developer-edition/defaults/pref/local-settings.js
#       -> autoconfig/local-settings.js
#
# The source files stay in this repo. Editing them here is enough;
# reinstalling is only needed when a link is missing.
# Restart Firefox after installing (o/n shortcuts in confirm dialogs).
# Pass --status to exit 0 when both links point at this repo.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

MOZ_CFG=/usr/lib/firefox-developer-edition/mozilla.cfg
LOCAL_SETTINGS=/usr/lib/firefox-developer-edition/defaults/pref/local-settings.js

sudo_symlink() { sudo ln -sfn "$1" "$2" && echo "[ok] $2"; }

status() {
    [ -L "$MOZ_CFG" ] && [ "$(readlink "$MOZ_CFG")" = "$DIR/autoconfig/features/00-loader.js" ] && [ -e "$MOZ_CFG" ] && \
    [ -L "$LOCAL_SETTINGS" ] && [ "$(readlink "$LOCAL_SETTINGS")" = "$DIR/autoconfig/local-settings.js" ] && [ -e "$LOCAL_SETTINGS" ]
}

if [ "${1:-}" = "--status" ]; then
    status
    exit $?
fi

sudo_symlink "$DIR/autoconfig/features/00-loader.js" "$MOZ_CFG"
sudo_symlink "$DIR/autoconfig/local-settings.js" "$LOCAL_SETTINGS"

echo ""
echo "Restart Firefox to enable o/c shortcuts in confirm dialogs."
