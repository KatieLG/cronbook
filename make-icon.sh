#!/bin/bash
# Renders Resources/AppIcon.swift into Resources/AppIcon.icns
set -euo pipefail
cd "$(dirname "$0")"
SET="$(mktemp -d)/AppIcon.iconset"
swift Resources/AppIcon.swift "$SET"
iconutil -c icns "$SET" -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
