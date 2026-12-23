# Native macOS Usage Widgets

This is the WidgetKit migration of the three desktop panels. It builds one small menu-bar host app and one WidgetKit extension with three native widgets:

- OpenCode Go: 5-hour, weekly, and monthly usage, with time remaining until each reset when the API provides a reset time.
- ChatGPT: the 5-hour and weekly remaining quota, plus a direct link to ChatGPT → Settings → Usage. Quota lookup uses the internal ChatGPT usage endpoint and is not an official public API; it may stop working if OpenAI changes it.
- DeepSeek API: official account balance and a clearly labeled local OpenCode daily-cost estimate.

## Important WidgetKit differences

- macOS places and sizes these widgets through the system widget gallery; they no longer behave like floating windows.
- WidgetKit controls timeline refreshes and enforces a per-widget budget. The timeline requests an update after 15 minutes, but the system may refresh later. The host app also refreshes data every 5 minutes while it is running and asks WidgetKit to reload.
- API keys stay in the host app's local credential sources. Only quota summaries are written to the shared App Group container.
- DeepSeek daily usage is limited to this Mac's OpenCode `providerID=deepseek` records; it excludes OpenCode Go, other devices, and other clients.
- ChatGPT quota refreshes with the host app. It requires a compatible OpenAI Codex OAuth login in OpenCode; API keys and the newer `chatgpt-token-sharing` login are not sufficient for the usage endpoint.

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

## Connect ChatGPT quota

1. In OpenCode, run `/connect` and choose **OpenAI**.
2. Sign in with a compatible **Codex browser/device-code (legacy)** OAuth method. The newer `chatgpt-token-sharing` sign-in and API keys cannot query the usage endpoint.
3. Keep the menu-bar host app running. It refreshes quota data every five minutes; use **立即刷新** to request an immediate update.

The ChatGPT widget shows the 5-hour and weekly windows when a compatible OAuth credential is present. If not, it shows the connection steps and retains the direct link to the official Usage page.

## Automatic publishing

This repository includes a local Git hook that pushes each commit to its configured GitHub upstream after the commit is created. Enable it once in a clone with:

```bash
./scripts/enable-auto-push.sh
```

Before pushing, the hook checks outgoing source files for likely credentials, personal paths, and email addresses. Only committed changes are uploaded; uncommitted edits are not. If a push fails, the commit remains local and can be retried with `git push`.

## Credentials and privacy

- OpenCode Go uses the existing local OpenCode auth file.
- ChatGPT reads only the active OpenAI OAuth access token from OpenCode's local credential database (with a legacy `auth.json` fallback) and sends it to `chatgpt.com` for the quota request. The token is not logged or written to the Widget App Group snapshot.
- DeepSeek uses `DEEPSEEK_API_KEY`, an OpenCode `deepseek` auth entry, or `~/.config/deepseek-widget/config.json`.
- No API key, OAuth token, browser cookie, conversation text, or account identifier is written to the shared widget snapshot. The snapshot contains only plan label, quota percentages, reset times, and status text.
- ChatGPT browser cookies are not read. The usage endpoint is internal and undocumented; use the official Usage page if it becomes unavailable.
