<div align="center">
  <img src="Resources/AppIconSource.png" alt="KeyLeap Icon" width="96" height="96" />
  <h1>KeyLeap</h1>
  <p>Find a previous copy, annotate a screenshot, pick a color, record your screen or translate text from the Mac menu bar.</p>
  <p>
    <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
  </p>
  <p>
    <a href="https://github.com/MaydayV/KeyLeap/releases/latest"><img src="https://img.shields.io/badge/macOS-15%2B%20Universal-111827?logo=apple&logoColor=white" alt="macOS 15+ Universal" /></a>
    <a href="https://github.com/MaydayV/KeyLeap/releases/latest"><img src="https://img.shields.io/github/v/release/MaydayV/KeyLeap?color=007AFF&label=Download" alt="Latest Release" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-blue" alt="GPLv3 License" /></a>
  </p>
</div>

## Installation

[**Download the latest KeyLeap release**](https://github.com/MaydayV/KeyLeap/releases/latest) · macOS 15 or later · Apple Silicon and Intel

Open the DMG and drag KeyLeap to Applications. Open Control Center from the menu bar. The app is signed with Developer ID and notarized by Apple. To check for updates, open Settings → General.

## Features

| Tool | What you can do |
| --- | --- |
| Clipboard history | Search by content or source app, save favorites and paste several items in sequence. |
| Screenshots and pins | Select a region, snap to a window or capture a scrolling page. Annotate, redact and pin images for reference. |
| Color picker and collages | Copy a color value directly from the screen or combine several images in Control Center. |
| Screen recording | Record a region with optional system and microphone audio. Export MP4 or GIF. |
| OCR and translation | Extract text from screenshots, translate a selection or type in a floating window. Configure an AI translation service if needed. |
| Tasks and monitoring | Keep tasks at the screen edge and check CPU, memory and network speeds in the menu bar. |

Open Settings → Shortcuts to configure keys by feature and look up built-in controls. Adjust history retention and capacity in Storage & Stats.

<details>
<summary>Screenshots from an earlier version</summary>

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/control-center.png" alt="KeyLeap Control Center" width="100%" /><br />
      <sub><strong>Apple-Native Floating Control Center</strong></sub>
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/todo-edge-dock.png" alt="KeyLeap Edge-Docked Todo Island" width="100%" /><br />
      <sub><strong>Edge-Docked Tasks</strong></sub>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center" valign="top">
      <img src="docs/assets/settings-storage-stats.png" alt="KeyLeap Settings & 53-Week Usage Heatmap" width="100%" /><br />
      <sub><strong>Native Settings &amp; 53-Week Usage Heatmap</strong></sub>
    </td>
  </tr>
</table>

</details>

## Release history

| Version | Changes |
| --- | --- |
| **v1.3.4** | Grouped shortcuts by feature and linked search results to settings. Refined sidebar spacing and aligned upload and download rates with the network icon. |
| **v1.3.3** | Added a screen color picker with copy confirmation. Simplified Settings, kept shortcut tabs visible while scrolling and centered the window on reopen. |
| **v1.3.2** | Fixed save conflicts when dragging the history retention slider and made recoverable warnings dismissible. |
| **v1.3.1** | Fixed scroll position when switching settings and hover feedback on recording controls. Simplified empty states. |
| **v1.3.0** | Refreshed native controls for macOS 15 and 26 and fixed Sparkle update signing. |
| **v1.2.2** | Fixed sidebar and background rendering on macOS 26 and improved accessibility compatibility with Electron apps. |
| **v1.2.1** | Improved barcode detection, image deduplication, history queries, capture dragging and monitor sampling. Fixed recording crashes. |
| **v1.2.0** | Reorganized settings and shortcuts. Updated sound feedback, pin controls and system monitoring. |
| **v1.1.0** | Added a floating translation window and feature switches. Refined numbered annotations and mouse actions. |
| **v1.0.0** | Initial release with clipboard history, screenshot annotation, pins, recording, collages, tasks and system monitoring. |

## Local build

```bash
# Run core behavior tests
swift run KeyLeapCoreBehaviorTests

# Build the debug executable
swift build --product KeyLeap

# Package ad-hoc signed local .app for development
Scripts/build-app.sh --adhoc

# Package Developer ID signed & notarized Universal DMG (configured via .env)
KEYLEAP_SWIFT_ARGS="--arch arm64 --arch x86_64" Scripts/build-app.sh
Scripts/package-dmg.sh
```

## Acknowledgements

KeyLeap (`com.maydayv.keyleap`) builds upon and gratefully acknowledges the following open-source projects:

- **[PastePlus](https://github.com/k7airos/PastePlus)** (created by Kairos, GPLv3) — Upstream open-source project from which KeyLeap originally evolved into a standalone macOS-native suite.
- **[Stats](https://github.com/exelban/stats)** (created by Serhiy Mytrovtsiy, MIT License) — Informed KeyLeap's macOS CPU, memory, network, and disk telemetry readers (`host_processor_info`, `host_statistics64`, `getifaddrs`, IOKit) and menu bar monitoring widgets.
- **[Sparkle](https://github.com/sparkle-project/Sparkle)** (MIT License) — Native macOS application update framework.

See [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md) and [`docs/user-guide/README.md`](docs/user-guide/README.md) for license notices and usage documentation.

## License

Licensed under the [GNU General Public License v3.0](LICENSE).
