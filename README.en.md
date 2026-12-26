<p align="center"><a href="README.md">Русский</a> · <strong>English</strong> · <a href="README.es.md">Español</a> · <a href="README.zh-CN.md">简体中文</a></p>

<p align="center">
  <img src="docs/xdock.png" width="100%" alt="XDock with apps, playback controls, system stats and a clock">
</p>

<p align="center">
  <a href="https://github.com/akro63/XDock/releases/tag/v0.4.3"><img alt="Version 0.4.3" src="https://img.shields.io/badge/XDock-0.4.3-65e5ff?style=flat-square&labelColor=10233b"></a>
  <img alt="macOS 27 or later" src="https://img.shields.io/badge/macOS-27%2B-b6ccff?style=flat-square&logo=apple&labelColor=10233b">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple-Silicon-8cebd6?style=flat-square&labelColor=10233b">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-ccbcff?style=flat-square&labelColor=10233b"></a>
</p>

<p align="center">
  <strong><a href="https://github.com/akro63/XDock/releases/download/v0.4.3/XDock.pkg">Download XDock.pkg</a></strong> ·
  <a href="https://github.com/akro63/XDock/releases/download/v0.4.3/SHA256SUMS">SHA-256</a> ·
  <a href="https://github.com/akro63/XDock/releases">Releases</a> ·
  <a href="https://github.com/akro63/XDock/issues">Report a bug</a>
</p>

<p align="center">
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="docs/operations.md">Build and rollback</a> ·
  <a href="Tests/release.sh">Release checks</a> ·
  <a href="Release.md">Apple signing</a>
</p>

**XDock** is a customizable Dock for Apple Silicon Macs. Hover over an app to browse its windows, restore a minimized window or close one directly from its card. XDock imports pinned apps on first launch.

**Upgrading to 0.4.3.** Public builds now use a consistent signing certificate. When upgrading from 0.4.2 or earlier, macOS may ask you to grant Screen Recording and Accessibility again. Check **Доступ** in XDock settings and see the certificate name under **Диагностика**. Do not manually trust the certificate.

> [!IMPORTANT]
> This preview release requires macOS 27 or later. The installer has no Developer ID signature or Apple notarization. If macOS blocks installation, keep protection enabled and [build from source](#build).

## Get started

1. Quit other Dock replacements. Open **XDock.pkg** and launch XDock from Applications after installation.
2. Move the pointer to the bottom edge and click the sliders. The interface is in Russian. **Стиль** controls glass opacity, icon size, magnification and launch at login. **Панель** manages shortcuts and separators. Click **Применить** to apply.
3. Drag pinned apps to reorder them. Right-click and choose **Объединить с…** to create a folder.

## Window gallery

Hover over an icon and move onto the cards. Scroll horizontally for more windows. Click a preview to focus or restore its window. The × button appears only when XDock can identify the window. If the match is ambiguous, clicking activates the app.

Minimized windows can show the last image cached in memory. An app icon stands in for a missing image. Disabling previews clears the cache. To test capture, leave a Finder window visible on the current desktop and open **Диагностика** in XDock settings.

## Widgets and privacy

| Feature | Behavior |
| --- | --- |
| Window controls | Screen Recording allows previews. Accessibility lets XDock select and close individual windows and control playback. Grant only the access you need. |
| Music | Choose system media keys or Yandex Music under **Виджеты**. The first command opens a closed player. Leave the search field before testing playback in **Диагностика**. |
| System | Hover for CPU, memory, network and battery readings. Sampling pauses while the Dock is hidden. |
| Clock and weather | Click the clock to open Calendar. When weather is enabled, XDock sends the city name to [wttr.in](https://wttr.in) at launch, when applying settings and every 30 minutes. |
| Clipboard | Opt in to keep up to 15 text entries in memory until you quit or switch history off. Files and marked secrets are skipped. Unmarked text can include passwords. |
| Backups | **Копии** imports and exports JSON with local paths and the city. Clipboard history, permissions, login and update preferences stay on your Mac. |

## Updates and recovery

Choose **Проверить обновления…** in the menu bar. Since 0.4.2, background checks are optional and installation requires confirmation. Sparkle verifies the feed and ZIP signatures. Local signing can cause macOS to request access again. **Доступ** compares permissions before and after the update. Reconfirm access for XDock in Applications if needed.

Quit XDock or turn off **Заменять Dock** and apply to restore the native Dock. XDockRecovery restores auto-hide settings after a crash.

<a id="build"></a>
## Build from source

Install Apple Command Line Tools. The build downloads and verifies Sparkle 2.11.1. Tested with Swift 6.4 and macOS SDK 27.2. After the checks pass, move XDock.app to Applications. Use `make package` to build an installer. Forks should replace the feed URL and public key in Info.plist.

```sh
git clone --branch v0.4.3 --depth 1 https://github.com/akro63/XDock.git
cd XDock
make check
open build
```
