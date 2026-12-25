<p align="center"><img src="Resources/ClipHistory.png" width="96" alt="ClipHistory"></p>
<h1 align="center">ClipHistory</h1>
<p align="center">按 <kbd>⇧ ⌘ V</kbd> 找到历史记录，点一下就能粘贴回编辑区。</p>
<p align="center"><a href="https://github.com/jhln22/ClipHistory/releases/latest"><b>下载 Mac 版</b></a> · <a href="README.md">English</a> · <a href="PRIVACY.md">隐私说明</a> · <a href="CHANGELOG.md">更新日志</a></p>

本项目引用了 **Nico Banegas** 开发的 [ClipHistory v1.2](https://github.com/Banegasn/clip-history/tree/v1.2) 源代码，由 **[jhln22](https://github.com/jhln22)** 二次开发并独立维护。感谢原作者的开源贡献。[原版 MIT 许可](LICENSES/MIT-upstream.txt) · [新增部分 MITNC-1.0](LICENSE)

![左侧置顶、中间搜索历史、右侧按需显示长文本预览](docs/screenshots/hero.png)

## 在一个面板里找回剪贴板内容

- **搜索历史**　支持文本、图片和文件路径。普通记录默认保留 200 条，可选 100、200、500 或 1,000 条。
- **置顶常用内容**　置顶条目显示在左侧，独立于普通记录上限。点 × 取消置顶，原记录仍然保留。
- **预览再粘贴**　鼠标扫过条目即可高亮，长文本、多行内容和图片会按需展开预览。点击粘贴，按住 Option 点击只复制。

本分支新增独立置顶栏、悬停预览、紧凑布局、类型过滤和自定义快捷键，改进粘贴目标校验及列表刷新。后台新增记录时，列表不再自动滚回选中行。界面包含中英文。

<details>
<summary>查看深色模式、紧凑布局、预览和设置</summary>

![深色模式](docs/screenshots/dark-mode.png)
![长文本预览](docs/screenshots/preview.png)
<img src="docs/screenshots/compact.png" width="46%" alt="紧凑布局"> <img src="docs/screenshots/settings.png" width="46%" alt="设置">

以上截图通过应用实际 SwiftUI 视图和模拟数据生成。
</details>

## 安装

1. **Apple 芯片、macOS 14 及以上**用户可下载 [DMG 或 ZIP](https://github.com/jhln22/ClipHistory/releases/latest)。用 `shasum -a 256 文件路径` 核对发布页 SHA256SUMS.txt 中的校验值。
2. 退出其他 ClipHistory 版本。若已安装同名应用，请先备份。将应用拖入“应用程序”后打开。
3. 此版本使用临时签名，未经 Apple 公证。若系统阻止运行，请仅在确认来源可信后，在“系统设置 → 隐私与安全性”中检查提示。也可以自行编译。
4. 在“隐私与安全性 → 辅助功能”中开启 ClipHistory，允许自动粘贴。未授权时，选中记录后可手动按 ⌘V。

**旧版用户请注意**　本分支使用独立的应用标识、偏好设置和数据库，不会自动迁移旧历史。旧记录保留在原目录。首次运行请重新检查排除应用，更新后可能需要重新授权。

## 快捷键

| 操作 | 按键 |
|---|---|
| 打开历史 | 默认 ⇧⌘V |
| 上下移动 / 跳过五行 | ↑ ↓ / ⌥↑ ⌥↓ |
| 切换列表 / 切换置顶 | Tab / ⌘P |
| 展开详情 / 返回 | → / ← |
| 粘贴 / 仅复制 | 回车或点击 / Option 点击 |
| 删除 / 退出当前视图 | ⌘⌫ / Esc |

## 隐私

历史记录存放在本地 SQLite 数据库中，没有应用层加密。可暂停监听、排除指定应用或关闭部分记录类型。敏感内容标记无法识别所有秘密信息。详见[隐私与清理说明](PRIVACY.md)。

## 源码构建

需要 macOS 14 及以上和 Swift 6 工具链。发布包仅验证 Apple 芯片架构。

```sh
git clone https://github.com/jhln22/ClipHistory.git
cd ClipHistory
swift test
./scripts/build-app.sh
open ClipHistory.app
```

默认只构建，不自动安装。可通过 `CODE_SIGN_IDENTITY` 指定本地签名身份。执行 `./scripts/make-dmg.sh` 将安装包输出到 `dist/`。

[架构](docs/ARCHITECTURE.md) · [性能实测](docs/PERFORMANCE.md) · [参与贡献](CONTRIBUTING.md) · [报告安全问题](SECURITY.md)

## 致谢与许可

原作者 Nico Banegas 的代码保留 [MIT 许可](LICENSES/MIT-upstream.txt)。jhln22 新增部分采用 [MITNC-1.0](LICENSE)，该许可公开源码，对 Anthropic 及相关主体设有限制，符合条件的使用者可以按条款商用。详见 [NOTICE](NOTICE)。
