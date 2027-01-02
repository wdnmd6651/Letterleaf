<div align="center">

<img src="docs/icon.png" width="96" alt="译叶图标">

# 译叶 · Letterleaf

**在 Mac 自带的「邮件」里，一键读懂英文邮件。**

本机翻译 · 保留图文排版 · 随时切回原文

[**下载 v2.0.0 安装包**](https://github.com/wdnmd6651/Letterleaf-Downloads/raw/refs/heads/main/Letterleaf-2.0.0-arm64.dmg)　·　[最新版](https://github.com/wdnmd6651/Letterleaf/releases/latest)　·　[更新日志](CHANGELOG.md)　·　[参与开发](CONTRIBUTING.md)

Apple 芯片　｜　macOS 27.3+　｜　Swift + MailKit　｜　[GPL-3.0-only](LICENSE)

</div>

## 同一封邮件，两种语言

打开邮件后先看英文，译叶在后台预译当前邮件。点击发件人上方的 **翻译**，已完成的译文会立即显示。若仍在翻译，正文保持英文，完成后一次切换为简体中文。点击 **显示原文** 即可对照。

| 英文原文 | 简体中文译文 |
| :---: | :---: |
| [![英文账单，包含订阅周期、金额和链接](docs/original.png)](docs/original.png) | [![中文账单，保留表格和金额](docs/translated.png)](docs/translated.png) |

上图来自译叶的独立预览窗口，使用内置虚构账单。点击图片可查看大图。在「邮件」内使用时，翻译按钮位于邮件顶部横幅。

## 安装与使用

1. **安装译叶**　下载上方 DMG，打开其中的 PKG，安装后从「应用程序」启动译叶。使用安装包无需 Xcode。
2. **准备离线语言包**　在「系统设置」→「通用」→「语言与地区」→「翻译语言」中下载英语和简体中文。
3. **启用扩展**　在「邮件」→「设置」→「扩展」中勾选译叶。如果列表中没有译叶，请退出并重新打开「邮件」。
4. **试译一封邮件**　打开英文邮件，点击「译叶 · 原文」横幅右侧的「翻译」。也可以先在译叶主窗口点击「试译示例邮件」，无需打开收件箱。

> 当前安装包采用本地临时签名，未经 Apple 公证，macOS 可能阻止安装。请核实下载来源，保留系统安全保护。

<details>
<summary>查看 2.0.0 安装包的 SHA-256 校验值</summary>

```text
3fba6d090851d27e66d2bd98b72aa303313893944d46b0247cc739885806fdef
```

</details>

### 阅读长邮件

在主窗口打开「恢复阅读位置」，按提示授权译叶控制「邮件」。正文刷新后，译叶会尝试恢复原来的滚动百分比。翻译前后行高会变化，位置可能略有偏差。需要重启后自动运行时，打开「登录时启动」。

<p align="center"><img src="docs/welcome.png" width="680" alt="译叶主窗口中的阅读位置、登录启动和试译示例邮件选项"></p>

### 常见问题

**没有翻译按钮怎么办？** 等待正文下载完成，切换邮件后再试。也可以在「邮件」中选中单封邮件，切回译叶按 **⌘T**。首次读取选中项时需要自动化授权。加密邮件、图片文字、主题和附件不在翻译范围内。

**邮件会上传吗？** 译叶使用 Apple 本机翻译，不将正文发送到第三方翻译服务。邮件扩展需要读取邮件内容，译文仅用于显示。远程图片仍由「邮件」自身的隐私设置管理。已有邮件加密扩展时，请避免同时启用。

[更多使用说明](Letterleaf/README.md) · [反馈问题](https://github.com/wdnmd6651/Letterleaf/issues) · [提交改进](CONTRIBUTING.md)

## 从源码构建

使用 Apple 芯片 Mac、macOS 27.3 或更新的 SDK、Swift 命令行工具和 Python 3。在本文件所在目录打开终端。

    cd Letterleaf
    bash build.sh
    bash package.sh

两个脚本依次生成应用、PKG 和 DMG，输出在本文件旁。采用本地临时签名，未经 Apple 公证。重新构建的应用可能需要重新授权。

## 源码导航

- App.swift 包含主窗口、后台运行和独立预览。
- Core.swift 负责邮件解析、苹果翻译、缓存和排版。
- Extension.swift 负责 MailKit 插件、按钮和翻译调度。
- Position.swift 负责阅读位置恢复、授权和登录启动。
- Notify.h、sandbox.plist 和 Leaf.icns 是构建所需文件。

## 测试

在 Letterleaf 子目录运行。需要本地英语与简体中文翻译模型。排版测试.eml 是虚构样本，请保留在上一级目录。

    swiftc -import-objc-header Notify.h Core.swift Extension.swift Regression.swift -o /tmp/leaf-regression
    /tmp/leaf-regression

其他测试和使用说明见 [Letterleaf/README.md](Letterleaf/README.md)。

## 开源许可

译叶采用 [GNU General Public License v3.0](LICENSE)（GPL-3.0-only）。欢迎自行编译、修改和按许可条款再分发。软件按现状提供，不附带担保。
