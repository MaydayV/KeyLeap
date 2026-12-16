# Repository Guidelines

## Project Structure & Module Organization

This is a native macOS desktop repository for **KeyLeap** (a standalone GPLv3 macOS productivity suite):

- **macOS (Swift 6, macOS 15+ Universal):**
  - `Sources/KeyLeap/` — AppKit/SwiftUI menu bar app: panels, hotkeys, clipboard monitoring, paste, screenshots, collage, pin-to-screen, edge-docked todos, recording, system monitor, login items.
  - `Sources/KeyLeapCore/` — Domain models, identity (`AppIdentity`), persistence, migration, search, presentation policies (no app UI).
  - `Sources/KeyLeapCoreBehaviorTests/main.swift` — Behavior checks for core logic.
  - `Sources/KeyLeapCLI/` — Debug-only local control-plane CLI (`#if KEYLEAP_DEBUG_TOOLS`).
  - `Resources/` — KeyLeap app icon, menu bar template icon, and `InfoPlist.strings`.
  - `Scripts/` — Local app construction (`build-app.sh`), DMG/notarization/Sparkle packaging (`package-dmg.sh`), and verification helpers.
  - `docs/user-guide/` — User guide linked from in-app help.
- Treat `.build/`, `dist/`, `Resources/AppIcon.iconset/`, and `Resources/AppIcon.icns` as generated output (gitignored).

**Naming & Isolation:** Package, targets, executable, and app display name are unified as `KeyLeap` / `KeyLeapCore` (`com.maydayv.keyleap`; `com.maydayv.keyleap.debug` for debug-tools builds). User data lives in `~/Library/Application Support/KeyLeap/`.

## Build, Test, and Development Commands

- `swift run KeyLeapCoreBehaviorTests`: build and run the core behavior test suite.
- `swift build --product KeyLeap`: compile a debug build of the app executable.
- `Scripts/build-app.sh --adhoc`: build an unsigned/ad-hoc `dist/KeyLeap.app` for local development (disables update feeds).
- `Scripts/build-app.sh --self-signed <identity>`: sign `dist/KeyLeap.app` with a local Keychain self-signed Code Signing certificate (preserves macOS TCC permissions across rebuilds; disables update feeds).
- `Scripts/build-app.sh --debug-tools`: build `dist/KeyLeap Debug.app` (`com.maydayv.keyleap.debug`, isolated data dir, no Sparkle feed) plus `dist/keyleap-cli`.
- `KEYLEAP_SWIFT_ARGS="--arch arm64 --arch x86_64" Scripts/build-app.sh && Scripts/package-dmg.sh`: Developer ID signed & Apple-notarized Universal release DMG and Sparkle `.tar.xz` (configured via `.env` with `KEYLEAP_SIGNING_IDENTITY` and `KEYLEAP_NOTARY_PROFILE`).

### Self-debug tools (debug builds only)

The local control plane (`--control-plane`), demo data (`--demo-seed`), self-capture (`capture.self`), and `keyleap-cli` are compiled only when `KEYLEAP_DEBUG_TOOLS` is defined. Release builds never define it, and `Scripts/build-app.sh` refuses to package a release binary that contains debug markers.

## Coding Style & Naming Conventions

- **Swift:** 4-space indentation, `UpperCamelCase` types, `lowerCamelCase` methods/properties, `View` suffix for SwiftUI screens, `Manager`/`Controller` for system integrations, `@MainActor` for UI mutations, reusable logic in `KeyLeapCore`.
- **Bilingual UI:** All user-facing strings must be localized in both Simplified Chinese (`zh-Hans`) and English (`en`) via `L(zh, en)`.

## Testing & Commit Guidelines

- Develop directly on `main` (single-branch repository; keep only `main` without feature branches or `git worktree`s).
- Add focused regression tests for changed core behavior.
- Use Conventional Commit subjects (`feat:`, `fix:`, `test:`, `docs:`, `chore:`).
- Keep generated bundles, local databases, `.env`, and diagnostic logs out of commits.
