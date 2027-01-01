# 译叶 · Letterleaf 2.0.0

在 macOS 自带的「邮件」里使用 Apple 本地翻译，将英文邮件译成简体中文，尽量保留原有排版。打开邮件时先显示原文，点击翻译按钮查看译文。

[下载最新版本](https://github.com/wdnmd6651/Letterleaf/releases/latest) · [报告问题](https://github.com/wdnmd6651/Letterleaf/issues) · [参与开发](CONTRIBUTING.md) · [GPL-3.0](LICENSE)

## 安装与使用

适用于 Apple 芯片 Mac，macOS 27.3 或更高版本。打开 DMG，运行其中的 PKG。

[备用下载 · 2.0.0 DMG](downloads/Letterleaf-2.0.0-arm64.dmg?raw=true)

此版本采用本地临时签名，未经 Apple 公证，macOS 可能阻止安装。请仅使用可信来源的安装包。

安装后打开「译叶」，在「邮件」的「设置」→「扩展」中启用译叶。请准备好英语和简体中文离线翻译语言包。如需恢复阅读位置，可按应用提示授权控制「邮件」。

打开英文邮件，点击发件人上方「译叶 · 原文」横幅中的「翻译」。预译尚未完成时会提示「正在翻译」，完成后显示译文。点「显示原文」切回英文。图片内文字、附件和邮件主题不翻译。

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
