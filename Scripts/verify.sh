#!/bin/bash
# Offline checks. Do not start the app or query a signed-in account.
source "$(dirname "$0")/common.sh" || exit 1
for script in Scripts/*.sh Tools/*.sh; do /bin/bash -n "$script"; done
plutil -lint Shared/*.lproj/Localizable.strings
./Scripts/test-model.sh
./Scripts/test-bridge.sh
./Scripts/test-widget.sh
./Scripts/test-install.sh
./Scripts/test-widget-login.sh
./Scripts/build.sh --staged -quiet
