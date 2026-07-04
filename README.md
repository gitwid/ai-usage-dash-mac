# AIUsageDash

AIUsageDash is a macOS menu bar app for keeping an eye on AI assistant usage and recent local agent work.

It currently tracks:

- Claude Code usage from a local `~/.claude/usage_log.jsonl` hook log.
- OpenAI API usage from the legacy per-day usage endpoint.
- Cursor usage by signing in through an embedded `WKWebView` and reading the dashboard usage table.
- Recent Claude Code conversation history from local `~/.claude/projects/**/*.jsonl` transcripts, with a small searchable fold-out and browser-friendly HTML previews.
- AgentRouter prompt analysis for choosing between Codex, Claude Code, Cursor, and ChatGPT before launching work.

## Notes

- The app stores the OpenAI API key in Keychain.
- Cursor requires signing in once from Settings so the app's persistent web view can read the usage dashboard.
- Claude Code history and usage are read locally from your machine; no transcript data is uploaded by the app.
- AgentRouter analyses are local-only and are saved to `~/Library/Application Support/AIUsageDash/router_history.jsonl` after using Copy & Open (disable in Settings).
- AgentRouter uses detect-only Caveman previews: compression appears only when Caveman is active and its installed compress script is available.
- Run unit tests with `xcodebuild -scheme AIUsageDash -only-testing:AIUsageDashTests test`.
- The app sandbox is disabled so it can read local Claude files and use shared web view session state.

## Requirements

- macOS 26.5 or newer.
- Xcode with the macOS 26.5 SDK.

## Build From Source

Open `AIUsageDash.xcodeproj` in Xcode and run the `AIUsageDash` scheme.

From the command line:

```sh
xcodebuild \
  -project AIUsageDash.xcodeproj \
  -scheme AIUsageDash \
  -configuration Release \
  -derivedDataPath ./DerivedData \
  build
```

The release app will be written to:

```text
DerivedData/Build/Products/Release/AIUsageDash.app
```

## Release Artifact

This repository's first local release artifact is:

```text
dist/AIUsageDash-1.0-adhoc-arm64.zip
```

SHA-256:

```text
4b22b0bf5b117260077fba7974cb9090fcd63afde616978d7274e478f605aae6
```

It contains `AIUsageDash.app` built in Release configuration and ad-hoc signed with the app entitlements:

```sh
xcodebuild \
  -project AIUsageDash.xcodeproj \
  -scheme AIUsageDash \
  -configuration Release \
  -derivedDataPath ./DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  build

codesign \
  --force \
  --deep \
  --sign - \
  --entitlements AIUsageDash/AIUsageDash.entitlements \
  DerivedData/Build/Products/Release/AIUsageDash.app

codesign \
  --verify \
  --deep \
  --strict \
  --verbose=2 \
  DerivedData/Build/Products/Release/AIUsageDash.app

mkdir -p dist
ditto \
  -c \
  -k \
  --keepParent \
  DerivedData/Build/Products/Release/AIUsageDash.app \
  dist/AIUsageDash-1.0-adhoc-arm64.zip
```

The current artifact is signed, but not Developer ID signed or notarized. This machine does not currently have a valid Developer ID Application signing identity installed, so macOS Gatekeeper may warn when opening the downloaded app.

## Developer ID Release

For public distribution without Gatekeeper warnings, install an Apple Developer ID Application certificate, then sign, notarize, and staple the app:

```sh
codesign \
  --force \
  --deep \
  --options runtime \
  --sign "Developer ID Application: Your Name (TEAMID)" \
  --entitlements AIUsageDash/AIUsageDash.entitlements \
  DerivedData/Build/Products/Release/AIUsageDash.app

ditto \
  -c \
  -k \
  --keepParent \
  DerivedData/Build/Products/Release/AIUsageDash.app \
  dist/AIUsageDash-1.0-developer-id-arm64.zip

xcrun notarytool submit \
  dist/AIUsageDash-1.0-developer-id-arm64.zip \
  --keychain-profile "<notarytool-profile>" \
  --wait

xcrun stapler staple DerivedData/Build/Products/Release/AIUsageDash.app
```
