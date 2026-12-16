<div align="center">
  <img src="Resources/AppIconSource.png" alt="KeyLeap Icon" width="96" height="96" />
  <h1>KeyLeap</h1>
  <p>
    <strong>All-in-one native macOS productivity suite: clipboard history, pixel-accurate screenshot &amp; scrolling capture, AI OCR &amp; translation, auto-zoom recording, edge-docked 8-bit pixel todo island, floating Control Center &amp; menu bar telemetry, pin-to-screen, and collage studio.</strong><br />
    Built cleanly in native <strong>Swift 6</strong> for <strong>macOS 15.0+</strong> (Universal Apple Silicon &amp; Intel) with macOS 26 Liquid Glass support. Zero Electron. 100% local by default (cloud AI translation is opt-in only).
  </p>
  <p>
    <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
  </p>
  <p>
    <a href="https://github.com/MaydayV/KeyLeap/releases"><img src="https://img.shields.io/badge/macOS-15%2B%20Universal-111827?logo=apple&logoColor=white" alt="macOS 15+ Universal" /></a>
    <a href="https://github.com/MaydayV/KeyLeap/releases"><img src="https://img.shields.io/github/v/release/MaydayV/KeyLeap?color=007AFF&label=Download" alt="Latest Release" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-blue" alt="GPLv3 License" /></a>
  </p>
</div>

---

## Preview

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/control-center.png" alt="KeyLeap Control Center" width="100%" /><br />
      <sub><strong>Apple-Native Floating Control Center</strong><br />Quick actions, clipboard monitoring &amp; sound toggles, and live CPU/RAM/Network/Disk telemetry</sub>
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/todo-edge-dock.png" alt="KeyLeap Edge-Docked Todo Island" width="100%" /><br />
      <sub><strong>Edge-Docked Concave-Ear Todo Island</strong><br />Hover-reveal side/top notch drawer with GPU 8-bit pixel shimmer, quick-add bar, and drag-and-drop creation</sub>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center" valign="top">
      <img src="docs/assets/settings-storage-stats.png" alt="KeyLeap Settings & 53-Week Usage Heatmap" width="100%" /><br />
      <sub><strong>Native Settings &amp; 53-Week Usage Heatmap</strong><br />Storage summary, daily copy/paste/screenshot activity graph, and 5-tier retention slider</sub>
    </td>
  </tr>
</table>

<div align="center">
  <img src="docs/assets/clipboard-history.png" alt="KeyLeap Clipboard History" width="100%" /><br />
  <sub><strong>Paste-Style Horizontal Clipboard Dock</strong><br />Brand-colored card headers with full-bleed color swatches, transparency-checkerboard image cards with resolution pills, and instant search</sub>
</div>

---

## Core Features

- **Paste-Style Clipboard History & Native Fidelity**
  - Bottom horizontal card dock with vibrant source-app brand headers, large corner app badges, full-bleed color swatches, full-bleed image previews (transparency checkerboard + pixel-dimension capsule), link cards, favorite collections, collecting mode, sequential paste queue, and customizable quick actions.
  - **Design-App Native Pasteboard Preservation**: Preserves multi-format source payloads from Figma, Sketch, Adobe Illustrator (`AICB` + `PDF`), Affinity, and Microsoft Office without downgrading editable vector/layer data to flat bitmaps.
- **Edge-Docked Todo Island & 8-Bit Pixel Shimmer**
  - Concave-ear screen-edge island (right/left/top dockable) that rests unobtrusively as a hairline GPU-animated 8-bit pixel strip with zero CPU wakeups and opens cleanly on hover or shortcut.
  - Inline Quick-Add input, priority & due-date expanders, drag-and-drop URL/text/file task creation, and bottom-anchored collapsible completed history.
- **Floating Control Center & Menu Bar System Monitor**
  - Arrowless frosted/Liquid Glass floating Control Center anchored cleanly beneath the menu bar.
  - Live CPU, memory, network throughput, and disk I/O + capacity widgets with expandable Top Processes details and crisp `@2x` Retina menu bar indicators (`Icon + Value`, `Mini Charts`, `Compact`).
- **Pixel-Accurate Screenshot, Annotation, AI OCR & Long Capture**
  - Switchable **Freehand** vs. **Smart Snap** selection modes, configurable **Element Snap Delay** (`0–1000 ms`) with scroll-wheel hierarchy locking, and **Capture Occluded Windows** (live x-ray preview and unoccluded capture of underlying windows without altering system window order).
  - Vector arrows/shapes, custom typography & numbered step stamps, blur/mosaic, magnifier color picker, HDR tone mapping, offline `VisionKit` OCR, on-device Apple Translate (or opt-in cloud/local AI translation), and Vision-aligned scrolling capture.
- **Auto-Zoom Screen Recording, Pins, Collage & Storage Stats**
  - MP4 & GIF recording with system audio + microphone mixdown, cursor/click/keystroke overlays, and automatic camera zoom.
  - Always-on-top floating screen pins (zoom, opacity, click-through), 10-layout collage studio, QR tools, and a 53-week **Usage Heatmap** in `Settings → Storage & Stats`.

## Installation & Build

Download signed and Apple-notarized Universal `.dmg` builds directly from [**GitHub Releases**](https://github.com/MaydayV/KeyLeap/releases).

```bash
# Run core behavior tests
swift run KeyLeapCoreBehaviorTests

# Build release binary
swift build --product KeyLeap

# Package unsigned local .app for development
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
