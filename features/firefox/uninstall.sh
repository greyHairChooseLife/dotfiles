#!/bin/bash
# Removes the Firefox AutoConfig symlinks.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

sudo_remove /usr/lib/firefox-developer-edition/mozilla.cfg
sudo_remove /usr/lib/firefox-developer-edition/defaults/pref/local-settings.js
