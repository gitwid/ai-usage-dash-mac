# AIUsageDash

AIUsageDash is a macOS menu bar app for keeping an eye on AI assistant usage and recent local agent work.

It currently tracks:

- Claude Code usage from a local `~/.claude/usage_log.jsonl` hook log.
- OpenAI API usage from the legacy per-day usage endpoint.
- Cursor usage by signing in through an embedded `WKWebView` and reading the dashboard usage table.
- Recent Claude Code conversation history from local `~/.claude/projects/**/*.jsonl` transcripts, with a small searchable fold-out and browser-friendly HTML previews.

## Notes

- The app stores the OpenAI API key in Keychain.
- Cursor requires signing in once from Settings so the app's persistent web view can read the usage dashboard.
- Claude Code history and usage are read locally from your machine; no transcript data is uploaded by the app.
- The app sandbox is disabled so it can read local Claude files and use shared web view session state.

## Build

Open `AIUsageDash.xcodeproj` in Xcode and run the `AIUsageDash` scheme.
