#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
release=0
[[ "${1:-}" != "--release" ]] || release=1
# --test builds a separate app (own identifier, settings, data folder and quota agent)
# so trying a change never touches the installed app.
identifier="dev.scarlabeboy.aiusageradar"
name="AI Usage Radar"
if [[ "${1:-}" == "--test" ]]; then identifier+=".test"; name+=" Test"; fi
version="$(tr -d '\n' < Config/version)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then echo "Invalid version" >&2; exit 1; fi
# SwiftPM stamps the binary with the minimum macOS as its SDK, so macOS would run the app in
# compatibility mode (old toolbar and sidebar, no Liquid Glass). Stamp the real SDK instead.
sdk="$(xcrun --sdk macosx --show-sdk-version)"
swift_args=(--disable-keychain -c release
  -Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$sdk")
if [[ "$release" == 1 ]]; then
  swift build "${swift_args[@]}" --triple arm64-apple-macosx14.0
  swift build "${swift_args[@]}" --triple x86_64-apple-macosx14.0
  cargo build --manifest-path ../../rust/Cargo.toml --release --bin ai-usage-radar-cli --target aarch64-apple-darwin
  cargo build --manifest-path ../../rust/Cargo.toml --release --bin ai-usage-radar-cli --target x86_64-apple-darwin
  bin="$(swift build "${swift_args[@]}" --triple arm64-apple-macosx14.0 --show-bin-path)"
  intel="$(swift build "${swift_args[@]}" --triple x86_64-apple-macosx14.0 --show-bin-path)"
else
  if [[ -z "${AGENT_BURN_CLI:-}" ]]; then
    cargo build --manifest-path ../../rust/Cargo.toml --release --bin ai-usage-radar-cli
  fi
  cli="${AGENT_BURN_CLI:-../../rust/target/release/ai-usage-radar-cli}"
  swift build "${swift_args[@]}"
  bin="$(swift build "${swift_args[@]}" --show-bin-path)"
fi
collector="$PWD/.build/AgentBurnQuotaCollector"
if [[ "$release" == 1 ]]; then
  swiftc -O -target arm64-apple-macosx14.0 -o "$collector-arm64" \
    Sources/AgentBurn/{AppMessage,CLIClient,QuotaCollector,QuotaHistory,QuotaJournal}.swift Tools/QuotaTypes.swift Tools/QuotaCollectorMain.swift
  swiftc -O -target x86_64-apple-macosx14.0 -o "$collector-x86_64" \
    Sources/AgentBurn/{AppMessage,CLIClient,QuotaCollector,QuotaHistory,QuotaJournal}.swift Tools/QuotaTypes.swift Tools/QuotaCollectorMain.swift
  lipo -create "$collector-arm64" "$collector-x86_64" -output "$collector"
else
  # The app's own minimum, macOS 14, not the version of the Mac that builds it.
  swiftc -O -target "$(uname -m)-apple-macosx14.0" -o "$collector" \
    Sources/AgentBurn/{AppMessage,CLIClient,QuotaCollector,QuotaHistory,QuotaJournal}.swift Tools/QuotaTypes.swift Tools/QuotaCollectorMain.swift
fi
# Assemble in a new directory so obsolete frameworks cannot survive a rebuild.
staging="$(mktemp -d "$PWD/dist-staging.XXXXXX")"
trap 'trash "$staging"' EXIT
app="$staging/$name.app"
mkdir -p "$app/Contents/"{MacOS,Resources,Frameworks} dist
mkdir -p "$app/Contents/Library/LaunchAgents"
sed "s/dev\.scarlabeboy\.aiusageradar\.quota/$identifier.quota/" \
  Config/dev.scarlabeboy.aiusageradar.quota.plist \
  > "$app/Contents/Library/LaunchAgents/$identifier.quota.plist"
if [[ "$release" == 1 ]]; then
  lipo -create "$bin/AgentBurn" "$intel/AgentBurn" -output "$app/Contents/MacOS/AgentBurn"
  lipo -create ../../rust/target/{aarch64-apple-darwin,x86_64-apple-darwin}/release/ai-usage-radar-cli -output "$app/Contents/Resources/ai-usage-radar-cli"
  cp "$collector" "$app/Contents/MacOS/AgentBurnQuotaCollector"
else
  cp "$bin/AgentBurn" "$app/Contents/MacOS/AgentBurn"
  cp "$cli" "$app/Contents/Resources/ai-usage-radar-cli"
  cp "$collector" "$app/Contents/MacOS/AgentBurnQuotaCollector"
fi
ditto "$bin/AgentBurn_AgentBurn.bundle" "$app/Contents/Resources/AgentBurn_AgentBurn.bundle"
ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath '@executable_path/../Frameworks' "$app/Contents/MacOS/AgentBurn"
# Finder and the running app use the exact same packaged artwork.
# Swift Build (the default since Xcode 27) nests resources in Contents/Resources;
# the deprecated native build system put them at the bundle root.
resources="$app/Contents/Resources/AgentBurn_AgentBurn.bundle"
icon="$resources/Contents/Resources/AppIcon.icns"
[[ -f "$icon" ]] || icon="$resources/AppIcon.icns"
cp "$icon" "$app/Contents/Resources/AppIcon.icns"
cp ../../LICENSE "$app/Contents/Resources/LICENSE.txt"
cp .build/checkouts/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
# Updates: the GitHub releases' feed, checked by default as on Windows. The feed must be signed
# with our key (generate_appcast signs it, as it reads this Info.plist), and an update archive is
# checked before it is opened. The test app has none, so it never replaces itself with a release.
updates=""
if [[ "${1:-}" != "--test" ]]; then
  updates="<key>SUFeedURL</key><string>https://github.com/scarlabeboy/ai-usage-radar/releases/download/macos/appcast.xml</string>
<key>SUPublicEDKey</key><string>$(tr -d '\n' < Config/sparkle-public-key)</string>
<key>SURequireSignedFeed</key><true/>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>SUEnableAutomaticChecks</key><true/>"
fi
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$identifier</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>CFBundleExecutable</key><string>AgentBurn</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>fr</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
<key>LSUIElement</key><false/>
<key>NSHighResolutionCapable</key><true/>
$updates
</dict></plist>
PLIST
identity="${AGENT_BURN_SIGN_IDENTITY:--}"
flags=(--force --sign "$identity")
if [[ "$release" == 1 ]]; then
  if [[ "$identity" == - ]]; then echo "Set AGENT_BURN_SIGN_IDENTITY to a Developer ID identity" >&2; exit 1; fi
  flags+=(--options runtime --timestamp)
fi
codesign "${flags[@]}" "$app/Contents/Resources/ai-usage-radar-cli"
codesign "${flags[@]}" "$app/Contents/MacOS/AgentBurnQuotaCollector"
# Sign Sparkle's nested helpers before the enclosing framework and application.
find "$app/Contents/Frameworks" -type f -perm +111 -print0 | while IFS= read -r -d '' executable; do
  if file "$executable" | grep -q 'Mach-O'; then codesign "${flags[@]}" "$executable"; fi
done
find "$app/Contents/Frameworks" -depth \( -name '*.xpc' -o -name '*.app' -o -name '*.framework' \) -print0 | while IFS= read -r -d '' bundle; do
  codesign "${flags[@]}" "$bundle"
done
codesign "${flags[@]}" "$app"
codesign --verify --deep --strict "$app"
if [[ -e "dist/$name.app" ]]; then trash "dist/$name.app"; fi
mv "$app" "dist/$name.app"
echo "Built $PWD/dist/$name.app ($version)"
