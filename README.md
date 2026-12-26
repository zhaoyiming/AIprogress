# AIprogress

**English** · [简体中文](README_zh.md)

See remaining Codex and Antigravity quotas, reset times and your DeepSeek API balance on the Mac desktop. Small and medium widgets use SwiftUI and WidgetKit.

[Install](#install)　·　[Data sources](#data-sources)　·　[Credentials and privacy](#credentials-and-privacy)　·　[Development](#development)

![Small and medium widgets with simulated quotas and balances](docs/images/widget-preview.png)

*The preview uses simulated data. Percentages show the remaining quota. A dash means the service did not report that time window.*

## Data sources

| Service | Display | Requirements |
|---|---|---|
| OpenAI Codex | Five-hour and weekly quotas with reset times | Sign in to Codex locally. The app queries `account/rateLimits/read`. |
| Google Antigravity | Separate Gemini and shared Claude/GPT quotas | Sign in with `agy` and verify `agy usage --json`. |
| DeepSeek | API account balance | Set your API key in the app. |

The shared Claude/GPT pool belongs to Antigravity. No separate Claude subscription is required. Optional providers include Cursor, Qwen Token Plan, Volcengine and Qoder.

## Install

Build from source with macOS 14 or later and a full Xcode installation that includes Swift 6.

```sh
git clone https://github.com/zhaoyiming/AIprogress.git
cd AIprogress
open AIprogress.xcodeproj
```

1. In **Signing & Capabilities**, choose the same development team for `AIprogress` and `QuotaWidget`. No team is preset.
2. Quit an older copy before updating. From the repository root, run `LOCAL_COMPACT=1 ./scripts/install.sh`. The script builds for your Mac, verifies signatures and installs to `/Applications`.
3. Enable providers in the app. Right-click the desktop, select **Edit Widgets**, then search for **AIprogress**.

With Codex or Antigravity enabled, closing the window keeps the app running in the background. It attempts to refresh about every five minutes. Pressing ⌘Q pauses both queries. macOS schedules visible widget updates.

## Credentials and privacy

- Codex and Antigravity use authenticated local command-line tools. The widget reads quota snapshots.
- For signed builds, add **Keychain Sharing** in Xcode to both the app and the widget. Use the same group `$(AppIdentifierPrefix)io.github.zhaoyiming.AIprogress.shared` and matching profiles. Quit old copies and open the app first. It imports the manual credentials, verifies the Keychain readback, then removes matching JSON files. Conflicting copies are preserved. Restore the same signing group on updates.
- Builds without this entitlement retain the local file backend. After Keychain activation the app refuses to fall back to file writes. The app stores manually entered API keys and cookies in **unencrypted JSON** in the widget container's `credentials.json`, mode `0600`. Other programs running as your account may read it. Keep credentials and real balance screenshots out of commits and issues.
- Each provider contacts its service. The preview script uses simulated data and requires no login.

## Development

```sh
./scripts/test.sh
swift build
LOCAL_COMPACT=1 NO_SIGN=1 ./scripts/build.sh
./scripts/widget-preview.sh
```

`swift build` compiles QuotaCore. `build.sh` builds the app and extension in `dist/AIprogress.app`. Unsigned builds only check compilation. Installing the widget requires signing. [Preview source](scripts/WidgetPreview/main.swift)

## Credits and license

Based on [ModelQuotaBar](https://github.com/skysh3n/ModelQuotaBar/tree/19b668a6009c0762392c54df67d8596349a5c44e) by Shen Kai (skysh3n). This version adds Codex and Antigravity queries, combined widgets and compact builds. Original copyright notices are retained under the [MIT license](LICENSE).
