<p align="center"><a href="README.md">Русский</a> · <a href="README.en.md">English</a> · <a href="README.es.md">Español</a> · <strong>简体中文</strong></p>

<p align="center">
  <img src="docs/xdock.png" width="100%" alt="XDock 应用栏、音乐控制、系统状态和时钟">
</p>

<p align="center">
  <a href="https://github.com/akro63/XDock/releases/tag/v0.4.3"><img alt="版本 0.4.3" src="https://img.shields.io/badge/XDock-0.4.3-65e5ff?style=flat-square&labelColor=10233b"></a>
  <img alt="macOS 27 及以上版本" src="https://img.shields.io/badge/macOS-27%2B-b6ccff?style=flat-square&logo=apple&labelColor=10233b">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple-Silicon-8cebd6?style=flat-square&labelColor=10233b">
  <a href="LICENSE"><img alt="MIT 许可证" src="https://img.shields.io/badge/license-MIT-ccbcff?style=flat-square&labelColor=10233b"></a>
</p>

<p align="center">
  <strong><a href="https://github.com/akro63/XDock/releases/download/v0.4.3/XDock.pkg">下载 XDock.pkg</a></strong> ·
  <a href="https://github.com/akro63/XDock/releases/download/v0.4.3/SHA256SUMS">SHA-256</a> ·
  <a href="https://github.com/akro63/XDock/releases">所有版本</a> ·
  <a href="https://github.com/akro63/XDock/issues">报告问题</a>
</p>

<p align="center">
  <a href="CHANGELOG.md">更新日志</a> ·
  <a href="docs/operations.md">构建与回退</a> ·
  <a href="Tests/release.sh">发布校验</a> ·
  <a href="Release.md">Apple 签名</a>
</p>

**XDock** 是一款适用于 Apple 芯片 Mac 的自定义程序坞。将指针悬停在应用图标上，即可浏览、还原或关闭窗口。首次启动时，XDock 会导入已固定的应用。

**升级到 0.4.3。** 从此版本起，公开发布的构建使用固定的签名证书。从 0.4.2 或更早版本升级时，macOS 可能会再次请求屏幕录制和辅助功能权限。请在 XDock 设置的 **Доступ** 中检查权限，在 **Диагностика** 中查看证书名称。请勿手动将证书设为受信任。

> [!IMPORTANT]
> 此预览版需要 macOS 27 或更高版本。安装包尚未使用 Developer ID 签名，也未通过 Apple 公证。如果 macOS 阻止安装，请保留系统安全设置并[从源码构建](#build)。

## 快速上手

1. 退出其他替代程序坞的应用。打开 **XDock.pkg**，安装后从“应用程序”启动 XDock。
2. 将指针移到屏幕底部，点击右侧的滑块图标。界面语言为俄语。在 **Стиль** 中可调整透明度、图标大小、悬停放大效果和登录时启动选项。在 **Панель** 中可管理快捷方式和分隔线。点击 **Применить** 应用更改。
3. 拖动已固定的图标即可排序。右键点击图标并选择 **Объединить с…** 可创建文件夹。

## 窗口预览

将指针悬停在应用图标上，然后移到预览卡片。横向滚动可查看更多窗口。点击缩略图可切换到该窗口或将其还原。只有在能明确识别窗口时，才会显示关闭按钮 ×。无法确定具体窗口时，点击卡片会激活应用。

对于已最小化的窗口，XDock 可以显示内存中缓存的最后一张截图。没有截图时会显示应用图标。关闭预览功能会清空缓存。测试时，请在当前桌面保留一个可见的访达窗口，然后打开 XDock 设置中的 **Диагностика**。

## 小组件与隐私

| 功能 | 说明 |
| --- | --- |
| 窗口管理 | 预览需要屏幕录制权限。选择和关闭指定窗口以及控制音乐需要辅助功能权限。请按需授权。 |
| 音乐 | 在 **Виджеты** 中选择系统媒体键或 Yandex Music。如果播放器未运行，第一次操作会启动播放器。请先退出搜索框，再到 **Диагностика** 测试播放控制。 |
| 系统状态 | 查看 CPU、内存、网络和电池信息。程序坞隐藏时会暂停采样。 |
| 时钟与天气 | 点击时钟可打开日历。启用天气后，XDock 会在启动时、应用设置时及每隔 30 分钟向 [wttr.in](https://wttr.in) 发送城市名称。 |
| 剪贴板 | 可选的历史记录在内存中保留最多 15 条文本，退出或关闭该功能后会清空。文件和标记为机密的内容会被跳过。未标记的文本可能包含密码。 |
| 备份 | 通过 **Копии** 导入或导出 JSON 设置文件，其中包含本地路径和城市名称。剪贴板历史、系统权限、登录与更新设置仅保留在本机。 |

## 更新与恢复

在菜单栏中选择 **Проверить обновления…** 检查更新。从 0.4.2 开始，后台检查默认关闭，安装需要确认。Sparkle 会验证更新源和 ZIP 文件的签名。由于使用本地签名，macOS 可能会再次请求授权。在 **Доступ** 中可以对比更新前后的权限，必要时请为“应用程序”中的 XDock 重新授权。

退出 XDock，或取消勾选 **Заменять Dock** 并应用更改，即可恢复系统程序坞。如果 XDock 意外退出，XDockRecovery 会恢复自动隐藏设置。

<a id="build"></a>
## 从源码构建

请先安装 Apple 命令行工具。构建脚本会下载并校验 Sparkle 2.11.1。项目已在 Swift 6.4 和 macOS 27.2 SDK 上测试。检查通过后，将 XDock.app 移到“应用程序”。运行 `make package` 可生成安装包。维护自己的分支时，请替换 Info.plist 中的更新源地址和公钥。

```sh
git clone --branch v0.4.3 --depth 1 https://github.com/akro63/XDock.git
cd XDock
make check
open build
```
