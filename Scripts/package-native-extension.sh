#!/bin/bash
set -euo pipefail
if [[ $# != 2 || ! $2 =~ ^[a-z][a-z0-9-]{0,62}$ || ! $1 =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]]; then
    echo 'Usage: Scripts/package-native-extension.sh SwiftProduct command-id' >&2
    exit 2
fi
config="$(dirname "$0")/../Config/Local.xcconfig"
team=""
if [[ -r "$config" ]]; then
    team=$(awk '
        /^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=/ {
            sub(/^[^=]*=[[:space:]]*/, "")
            sub(/[[:space:]]*(\/\/.*)?$/, "")
            id = $0
        }
        END { print id }
    ' "$config")
fi
[[ $team =~ ^[A-Z0-9]{10}$ ]] || {
    echo 'Set DEVELOPMENT_TEAM = <Team ID> in Config/Local.xcconfig' >&2
    exit 1
}
identity=${SIGN_IDENTITY:-}
if [[ -z "$identity" ]]; then
    app="$(dirname "$0")/../build/DerivedData/Build/Products/Debug/Bellpull Dev.app"
    certs=$(mktemp -d)
    trap 'rm -f "$certs"/cert*; rmdir "$certs"' EXIT
    codesign -d --extract-certificates="$certs/cert" "$app"
    identity=$(shasum -a 1 "$certs/cert0" | cut -d" " -f1)
    rm -f "$certs"/cert*
    rmdir "$certs"
    trap - EXIT
fi
[[ -n "$identity" ]] || { echo "No Apple Development identity" >&2; exit 1; }
swift build -c release --product "$1"
mkdir -p build/native
temp=$(mktemp build/native/package.XXXXXXXX)
trap 'rm -f "$temp"' EXIT
cp "$(swift build -c release --show-bin-path)/$1" "$temp"
chmod 755 "$temp"
codesign --force --options runtime --sign "$identity" --identifier "com.cash.bellpull.native.$2" "$temp"
codesign --verify --strict "$temp"
codesign -dvvv "$temp" 2>&1 | grep -Fx "TeamIdentifier=$team" >/dev/null || { echo 'Signing team mismatch' >&2; exit 1; }
mv "$temp" "build/native/$2.bellpull"
