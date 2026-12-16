<div align="center">
  <img src="Resources/AppIconSource.png" alt="KeyLeap 图标" width="96" height="96" />
  <h1>KeyLeap</h1>
  <p>
    <strong>macOS 原生一体化效率套件：剪贴板历史、像素级截图标注与滚动长截图、AI 识别与翻译、自动运镜录屏、边缘贴片 8-bit 像素待办岛、悬浮控制中心与菜单栏监控、屏幕钉图与拼图工作台。</strong><br />
    基于纯原生 <strong>Swift 6</strong> 构建，适配 <strong>macOS 15.0+</strong>（Apple Silicon 与 Intel 通用架构）及 macOS 26 液态玻璃。零 Electron，默认 100% 本地运行（云端 AI 翻译需手动开启）。
  </p>
  <p>
    <a href="README.md">English</a> | <strong>简体中文</strong>
  </p>
  <p>
    <a href="https://github.com/MaydayV/KeyLeap/releases"><img src="https://img.shields.io/badge/macOS-15%2B%20Universal-111827?logo=apple&logoColor=white" alt="macOS 15+ Universal" /></a>
    <a href="https://github.com/MaydayV/KeyLeap/releases"><img src="https://img.shields.io/github/v/release/MaydayV/KeyLeap?color=007AFF&label=Download" alt="Latest Release" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-blue" alt="GPLv3 License" /></a>
  </p>
</div>

---

## 界面预览

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/control-center.png" alt="KeyLeap 悬浮控制中心" width="100%" /><br />
      <sub><strong>Apple 原生悬浮控制中心</strong><br />高频快捷入口、剪贴板监听与音效开关、CPU / 内存 / 网络 / 磁盘实时监控</sub>
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/assets/todo-edge-dock.png" alt="KeyLeap 边缘贴片待办岛" width="100%" /><br />
      <sub><strong>屏幕边缘内凹耳待办岛</strong><br />GPU 零唤醒 8-bit 像素呼吸贴边条，悬停丝滑展开、顶部快录与拖放新建待办</sub>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center" valign="top">
      <img src="docs/assets/settings-storage-stats.png" alt="KeyLeap 设置与 53 周用量热力图" width="100%" /><br />
      <sub><strong>原生设置与 53 周用量热力图</strong><br />存储配额概览、每日复制/粘贴/截图活跃度热力图与 5 档保留时长滑块</sub>
    </td>
  </tr>
</table>

<div align="center">
  <img src="docs/assets/clipboard-history.png" alt="KeyLeap 剪贴板记录栏" width="100%" /><br />
  <sub><strong>Paste 风格横向剪贴板记录栏</strong><br />来源品牌色顶栏配大图标、全幅颜色卡、棋盘格全幅图片卡与像素尺寸胶囊、居中搜索与分类切换</sub>
</div>

---

## 核心功能

- **Paste 风格剪贴板历史与设计软件原生保真**
  - 底部横向滑动卡片栏：鲜活来源应用品牌顶栏配大图标、全幅色块卡片、无边距透明棋盘格图片预览（含像素尺寸胶囊）、收藏夹与收集模式、顺序粘贴队列与自定义快速操作。
  - **设计软件原生剪贴板保真**：完整保留 Figma、Sketch、Adobe Illustrator（`AICB` + `PDF`）、Affinity、Office 等应用的多格式原生剪贴板数据，不降级为普通位图，再次粘贴仍可编辑图层与矢量路径。
- **屏幕边缘贴片待办岛与 8-bit 像素微光**
  - 支持贴靠屏幕右侧、左侧或顶部刘海区，收起时为零 CPU 唤醒的 CoreAnimation GPU 8-bit 像素呼吸细条，鼠标悬停或按快捷键丝滑展开为内凹耳原生玻璃浮层。
  - 极简单栏快速录入、优先级与截止日期行内展开、支持拖入文本/网页链接/本地文件一键建待办，以及底部可折叠的「已完成」抽屉。
- **Apple 原生悬浮控制中心与菜单栏系统监控**
  - 无箭头磨砂 / 液态玻璃悬浮控制中心，集成高频快捷操作、独立静音/暂停控制及待办/拼图方格。
  - 支持 CPU、内存、网络上下行速率与磁盘读写/剩余容量监控，可点击展开 Top 进程与本机 IP；菜单栏支持 Retina `@2x` 图标+数值、迷你曲线图与极简模式。
- **像素级截图、智能吸附透视、AI 识别翻译与滚动长截图**
  - 支持在 **自定义自由框选** 与 **智能吸附** 间一键切换；开启智能吸附后支持调节 **元素吸附延迟**（`0–1000 ms`）与鼠标滚轮锁定父/子控件层级，以及 **穿透截取被遮挡窗口**（悬停透视预览并截取下层窗口无遮挡实际画面，不打乱系统窗口前后顺序）。
  - 内置矢量图形、编号印章、马赛克/荧光笔、像素取色放大镜、HDR 色调映射、离线 `VisionKit` OCR、系统离线翻译（支持按需切换 AI 大模型翻译）及 Vision 滚动拼接长截图。
- **自动运镜录屏、屏幕贴图、拼图与存储统计**
  - MP4 / GIF 区域录屏（系统声音 + 麦克风混音、点击波纹、按键 HUD、自动平滑运镜）。
  - 置顶屏幕贴图（缩放、透明度、鼠标穿透与再编辑）、10 套拼图模板、本地二维码工具，并在 **设置 → 存储与统计** 中提供 **53 周每日用量热力图**。

## 下载与本地构建

前往 [**GitHub Releases**](https://github.com/MaydayV/KeyLeap/releases) 下载经 Developer ID 签名与 Apple 公证的 Universal `.dmg` 安装包。

```bash
# 运行核心行为测试
swift run KeyLeapCoreBehaviorTests

# 编译正式版二进制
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
