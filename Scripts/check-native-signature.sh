#!/bin/bash
# E6: keep the identifier constant so name checks cannot mask a broken signature check.
set -euo pipefail
cd "$(dirname "$0")/.."
fixture=build/native/demo.bellpull
temp=$(mktemp -d)
trap 'rm -f "$temp"/{cert*,adhoc,modified,Check.swift,check}; rmdir "$temp"' EXIT
cp "$fixture" "$temp/adhoc"
codesign --force --sign - --identifier com.cash.bellpull.native.demo "$temp/adhoc"
cp "$fixture" "$temp/modified"
printf '\x00\x00\x00\x00' | dd of="$temp/modified" bs=1 seek=4096 conv=notrunc 2>/dev/null
if codesign --verify --strict "$temp/modified" 2>/dev/null; then
    echo "Expected a damaged signature" >&2
    exit 1
fi
cat > "$temp/Check.swift" <<'SWIFT'
import Foundation

@main struct Check {
    static func main() throws {
        let files = CommandLine.arguments.dropFirst().map { URL(filePath: $0) }
        let id = try NativeSignature.verify(files[0])
        precondition(id == "demo")
        for file in files.dropFirst() {
            precondition((try? NativeSignature.verify(file)) == nil)
        }
    }
}
SWIFT
swiftc -swift-version 6 Bellpull/Features/NativeExtensions/NativeExtensionStore.swift "$temp/Check.swift" -o "$temp/check"
codesign -d --extract-certificates="$temp/cert" "build/DerivedData/Build/Products/Debug/Bellpull Dev.app"
codesign -fs "$(shasum -a 1 "$temp/cert0" | cut -d' ' -f1)" "$temp/check"
"$temp/check" "$fixture" "$temp/adhoc" "$temp/modified"
