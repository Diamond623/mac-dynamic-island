#!/bin/bash
set -euo pipefail
ROOT="$MAC_DYNAMIC_ISLAND_ROOT"
TOOLCHAIN_DIR="$(xcode-select -p 2>/dev/null)/Toolchains/XcodeDefault.xctoolchain"
INTENTS_TOOL="$TOOLCHAIN_DIR/usr/bin/appintentsmetadataprocessor"
if [ -x "$INTENTS_TOOL" ]; then
    echo "==> generating App Intents metadata"
    INTENTS_WORK="$2"
    rm -rf "$INTENTS_WORK"
    mkdir -p "$INTENTS_WORK"
    SDK_ROOT="$(xcrun --sdk macosx --show-sdk-path)"
    TRIPLE="$(uname -m)-apple-macosx15.0"
    printf '%s' '["AnyResolverProviding","AppEntity","AppEnum","AppExtension","AppIntent","AppIntentsPackage","AppShortcutProviding","AppShortcutsProvider","AppUnionValue","AppUnionValueCasesProviding","DynamicOptionsProvider","EntityQuery","ExtensionPointDefining","IntentValueQuery","Resolver","TransientEntity","_AssistantIntentsProvider","_GenerativeFunctionExtractable","_IntentValueRepresentable"]' \
        > "$INTENTS_WORK/protocols.json"
    find "$ROOT/Sources/MacDynamicIslandKit" -name '*.swift' > "$INTENTS_WORK/kit-sources.txt"
    # MacDynamicIslandKit is where the intents live. `-swift-version 5` matches the
    # package's language mode, so the pass sees the code as the build did.
    if swiftc -disable-sandbox -typecheck -module-cache-path "$INTENTS_WORK/modules" -wmo -parse-as-library -swift-version 5 \
        -module-name MacDynamicIslandKit \
        -target "$TRIPLE" \
        -sdk "$SDK_ROOT" \
        -emit-const-values-path "$INTENTS_WORK/MacDynamicIslandKit.swiftconstvalues" \
        -Xfrontend -const-gather-protocols-file -Xfrontend "$INTENTS_WORK/protocols.json" \
        @"$INTENTS_WORK/kit-sources.txt" \
        && [ -s "$INTENTS_WORK/MacDynamicIslandKit.swiftconstvalues" ]; then
        find "$ROOT/Sources/MacDynamicIsland" "$ROOT/Sources/MacDynamicIslandKit" -name '*.swift' > "$INTENTS_WORK/sources.txt"
        echo "$INTENTS_WORK/MacDynamicIslandKit.swiftconstvalues" > "$INTENTS_WORK/constvalues.txt"
        "$INTENTS_TOOL" \
            --output "$1" \
            --toolchain-dir "$TOOLCHAIN_DIR" \
            --module-name MacDynamicIslandKit \
            --sdk-root "$SDK_ROOT" \
            --xcode-version "$(xcodebuild -version 2>/dev/null | sed -n 's/Build version //p')" \
            --platform-family macOS \
            --deployment-target 15.0 \
            --target-triple "$TRIPLE" \
            --source-file-list "$INTENTS_WORK/sources.txt" \
            --swift-const-vals-list "$INTENTS_WORK/constvalues.txt" \
            || echo "!!! App Intents metadata failed — Shortcuts will not see MAC灵动岛" >&2
    else
        echo "!!! could not extract App Intents const values — Shortcuts will not see MAC灵动岛" >&2
    fi
else
    echo "==> skipping App Intents metadata (needs full Xcode, not just the CLT)"
fi
