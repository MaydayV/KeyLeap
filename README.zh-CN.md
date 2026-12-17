<div align="center">
  <img src="Resources/AppIconSource.png" alt="KeyLeap 图标" width="96" height="96" />
  <h1>KeyLeap</h1>
  <p>从 Mac 菜单栏找回复制过的内容、截取并标注画面，或直接取色、录屏和翻译。</p>
  <p>
    <a href="README.md">English</a> | <strong>简体中文</strong>
  </p>
  <p>
    <a href="https://github.com/MaydayV/KeyLeap/releases/latest"><img src="https://img.shields.io/badge/macOS-15%2B%20Universal-111827?logo=apple&logoColor=white" alt="macOS 15+ Universal" /></a>
    <a href="https://github.com/MaydayV/KeyLeap/releases/latest"><img src="https://img.shields.io/github/v/release/MaydayV/KeyLeap?color=007AFF&label=Download" alt="Latest Release" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-blue" alt="GPLv3 License" /></a>
  </p>
</div>

## 安装

[**下载 KeyLeap 最新版**](https://github.com/MaydayV/KeyLeap/releases/latest) · macOS 15 或更高版本 · Apple Silicon 与 Intel

打开 DMG，将 KeyLeap 拖入「应用程序」，从菜单栏打开控制中心。安装包已通过 Developer ID 签名和 Apple 公证。已安装的用户可在「设置 → 通用」检查更新。

## 常用功能

| 功能 | 使用方式 |
| --- | --- |
| 剪贴历史 | 按内容或来源应用搜索，收藏常用片段，按顺序粘贴多条记录。 |
| 截图与贴图 | 框选、吸附窗口或滚动长截图，添加标注和马赛克，将参考图固定在屏幕上。 |
| 取色与拼图 | 从控制中心直接取色并复制颜色值，或将多张图片拼成一张。 |
| 录屏 | 录制选定区域，选择系统声音和麦克风，导出 MP4 或 GIF。 |
| 文字识别与翻译 | 识别截图文字、翻译选中文字或打开悬浮翻译窗。可按需配置 AI 翻译服务。 |
| 待办与监控 | 在屏幕边缘记录待办，在菜单栏查看 CPU、内存和实时网速。 |

在「设置 → 快捷键」按模块配置按键或查看内置操作。在「储存空间与统计」调整历史保留时长和容量上限。

<details>
<summary>界面预览（早期版本）</summary>

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/control-center.png" alt="KeyLeap 悬浮控制中心" width="100%" /><br />
      <sub><strong>Apple 原生悬浮控制中心</strong></sub>
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/todo-edge-dock.png" alt="KeyLeap 边缘贴片待办岛" width="100%" /><br />
      <sub><strong>边缘待办面板</strong></sub>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center" valign="top">
      <img src="docs/assets/settings-storage-stats.png" alt="KeyLeap 设置与 53 周用量热力图" width="100%" /><br />
      <sub><strong>原生设置与 53 周用量热力图</strong></sub>
    </td>
  </tr>
</table>

</details>

## 版本更新记录

| 版本 | 更新内容 |
| --- | --- |
| **v1.3.4** | 快捷键按功能模块分类，搜索可直接定位。调整侧栏间距，补齐网络图标并对齐上下行网速。 |
| **v1.3.3** | 控制中心新增独立取色和复制反馈。简化设置页，将快捷键分类固定在顶部，重新打开设置时窗口居中。 |
| **v1.3.2** | 修复拖动历史保留滑块时的保存冲突，支持关闭可恢复的错误提示。 |
| **v1.3.1** | 修正设置切页后的滚动位置和录屏按钮悬停反馈，精简空白页面。 |
| **v1.3.0** | 更新 macOS 15 和 26 的原生界面，修复 Sparkle 更新签名。 |
| **v1.2.2** | 修复 macOS 26 侧栏与背景显示问题，改善 Electron 应用的辅助功能兼容性。 |
| **v1.2.1** | 改进条码识别和相似图片去重，优化历史查询、截图拖动及系统监控采样，修复录屏崩溃。 |
| **v1.2.0** | 重组设置和快捷键，更新音效反馈、贴图控制和系统监控。 |
| **v1.1.0** | 新增悬浮翻译窗和功能模块开关，改进截图编号与鼠标操作。 |
| **v1.0.0** | 首个公开版本，提供剪贴板历史、截图标注、贴图、录屏、拼图、待办和系统监控。 |

## 本地构建

```bash
# 运行核心行为测试
swift run KeyLeapCoreBehaviorTests

# 编译调试版应用
swift build --product KeyLeap

# 本地无证书打包开发用 .app
Scripts/build-app.sh --adhoc

# Developer ID 签名与 Apple 公证打包 Universal 版本（需配置 .env）
KEYLEAP_SWIFT_ARGS="--arch arm64 --arch x86_64" Scripts/build-app.sh
Scripts/package-dmg.sh
```

## 致谢

KeyLeap（Bundle ID：`com.maydayv.keyleap`）的开发参考或基于以下优秀开源项目，在此致以诚挚感谢：

- **[PastePlus](https://github.com/k7airos/PastePlus)**（原作者 Kairos，GPLv3）—— 本项目的早期开源起点，KeyLeap 在其基础上完成了纯 macOS 原生重构、性能裁剪、视觉升级与功能扩展。
- **[Stats](https://github.com/exelban/stats)**（作者 Serhiy Mytrovtsiy，MIT License）—— KeyLeap 的 macOS 系统资源监控功能（CPU / 内存 / 网络 / 磁盘底层采集逻辑与菜单栏监控样式）参考并融合了该项目的开源代码与设计思路。
- **[Sparkle](https://github.com/sparkle-project/Sparkle)**（MIT License）—— 原生 macOS 应用自动更新框架。

更多详情请参阅 [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md) 与 [`docs/user-guide/README.md`](docs/user-guide/README.md)。

## 开源协议

本项目依据 [GNU General Public License v3.0](LICENSE) 发布。
