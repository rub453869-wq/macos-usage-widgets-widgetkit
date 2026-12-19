# Native macOS Usage Widgets

This is the WidgetKit migration of the three desktop panels. It builds one small menu-bar host app and one WidgetKit extension with three native widgets:

- OpenCode Go: 5-hour, weekly, and monthly usage, with time remaining until each reset when the API provides a reset time.
- ChatGPT: membership status and a link to ChatGPT → Settings → Usage. ChatGPT membership limits have no public query API, so the widget does not invent a quota value.
- DeepSeek API: official account balance and a clearly labeled local OpenCode daily-cost estimate.

## Important WidgetKit differences

- macOS places and sizes these widgets through the system widget gallery; they no longer behave like floating windows.
- WidgetKit controls timeline refreshes and enforces a per-widget budget. The timeline requests an update after 15 minutes, but the system may refresh later. The host app also refreshes data every 5 minutes while it is running and asks WidgetKit to reload.
- API keys stay in the host app's local credential sources. Only quota summaries are written to the shared App Group container.
- DeepSeek daily usage is limited to this Mac's OpenCode `providerID=deepseek` records; it excludes OpenCode Go, other devices, and other clients.

## Build and install

Requires macOS 14+ and Xcode 16.3+. XcodeGen is optional; the generated `.xcodeproj` is included.

```bash
./install.sh
```

Open `MacOSUsageWidgets.xcodeproj` in Xcode, choose the same Apple Development Team for both targets, and ensure the shared App Group entitlement is valid. The app group ID uses the signing Team ID prefix. Both the containing app and the widget extension must be signed for macOS to authorize their shared container.

To regenerate the project after editing `project.yml`, install XcodeGen and run:

```bash
brew install xcodegen
REGENERATE_PROJECT=1 ./build.sh
```

The host app is a menu-bar app. Launch it, then add the three widgets from macOS's **Edit Widgets** gallery and place them on the desktop under the battery widget. Keep the host app running for its 5-minute data polling; WidgetKit still decides when to render refreshed snapshots.

Without a valid Apple Development Team, an unsigned build can compile but WidgetKit registration and the shared App Group will not work. The install script checks for matching host/extension signing and App Group IDs before installing.

## Automatic publishing

This repository includes a local Git hook that pushes each commit to its configured GitHub upstream after the commit is created. Enable it once in a clone with:

```bash
./scripts/enable-auto-push.sh
```

Before pushing, the hook checks outgoing source files for likely credentials, personal paths, and email addresses. Only committed changes are uploaded; uncommitted edits are not. If a push fails, the commit remains local and can be retried with `git push`.

## Credentials and privacy

- OpenCode Go uses the existing local OpenCode auth file.
- DeepSeek uses `DEEPSEEK_API_KEY`, an OpenCode `deepseek` auth entry, or `~/.config/deepseek-widget/config.json`.
- No API key, browser cookie, conversation text, or account identifier is written to the shared widget snapshot.
- ChatGPT sign-ins and cookies are not read.
