# Third-Party Notices

KeyLeap incorporates code or draws algorithmic inspiration from the following open-source projects and platform SDKs. All components remain subject to their respective license terms.

## Upstream Project

- **PastePlus** (GNU General Public License v3.0): KeyLeap originally evolved from [`PastePlus`](https://github.com/k7airos/PastePlus) under the GNU General Public License v3.0. In compliance with GPLv3 Section 7(e), KeyLeap uses a distinct product name (`KeyLeap`), independent Bundle Identifier (`com.maydayv.keyleap`), redesigned icons, isolated local storage (`~/Library/Application Support/KeyLeap/`), and its own Sparkle update feed. The complete GPLv3 license text is included in `LICENSE`.

## macOS Dependencies (`Package.resolved`)

| Package | Version | License | Source |
| --- | --- | --- | --- |
| Sparkle | `2.9.6` | MIT (with BSD-2-Clause / zlib subcomponents) | https://github.com/sparkle-project/Sparkle |
| SQLite3 (macOS System) | System | Public Domain | https://www.sqlite.org |

- **Sparkle License Notice:** Copyright © Andy Matuschak and Sparkle Project contributors. Permission is hereby granted, free of charge, under the MIT License (and accompanying BSD-2-Clause / zlib notices distributed inside `Sparkle.framework`).

## System Monitoring Reader Algorithms

- **Stats (`exelban/stats`):** KeyLeap's macOS CPU, memory, network, and disk telemetry sampling patterns (Mach `host_processor_info` / `host_statistics64`, BSD `getifaddrs`, and IOKit `IOBlockStorageDriver` statistics readers) are inspired by and compatible with [`exelban/stats`](https://github.com/exelban/stats).
  - Copyright © Serhiy Mytrovtsiy, licensed under the MIT License ("Software furnished AS IS, WITHOUT WARRANTY OF ANY KIND").

## Platform Fonts & Icons

- **macOS:** Uses Apple system SF Symbols and fonts alongside KeyLeap's original brand assets.
