#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="$(cd .. && pwd)"
stage=$(mktemp -d /private/tmp/LeafShare.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage"/{root,resources,disk}
export COPYFILE_DISABLE=1
ditto --norsrc --noextattr --noacl "$out/译叶.app" "$stage/root/译叶.app"
cd "$stage"
for app in root/*.app; do
  codesign --verify --strict --deep "$app"
done
pkgbuild --analyze --root root bundles.plist
python3 - <<'PY'
import plistlib
p='bundles.plist'
a=plistlib.load(open(p,'rb'))
for item in a:
    item['BundleIsRelocatable']=False
    item['BundleOverwriteAction']='upgrade'
plistlib.dump(a,open(p,'wb'))
PY
pkgbuild --root root --component-plist bundles.plist --install-location /Applications --ownership recommended --identifier local.letterleaf.install --version 2.0.0 leaf.pkg
cat > distribution.xml <<'XML'
<installer-gui-script minSpecVersion="2">
<title>译叶 · 邮件全文翻译</title>
<options customize="never" require-scripts="false" hostArchitectures="arm64"/>
<domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
<allowed-os-versions><os-version min="27.3"/></allowed-os-versions>
<welcome file="welcome.html" mime-type="text/html"/>
<conclusion file="finish.html" mime-type="text/html"/>
<choices-outline><line choice="leaf"/></choices-outline>
<choice id="leaf" title="译叶" visible="false"><pkg-ref id="local.letterleaf.install"/></choice>
<pkg-ref id="local.letterleaf.install" version="2.0.0" onConclusion="none">leaf.pkg</pkg-ref>
</installer-gui-script>
XML
cat > resources/welcome.html <<'HTML'
<!doctype html><meta charset="utf-8"><style>body{font:14px -apple-system;line-height:1.55}h2{color:#16786b}</style>
<h2>译叶 2.0 · 在苹果「邮件」里读中文</h2>
<p>适用于 Apple 芯片 Mac，需 macOS 27.3 或更高版本。安装前请退出「邮件」和旧版译叶。</p>
<p>安装后从「应用程序」打开译叶。邮件扩展和阅读位置恢复均已内置。</p>
<p>启用邮件扩展时系统会请求邮件访问权限。恢复阅读位置和登录启动可在译叶窗口中单独开启。安装器不会代你授权。</p>
<p>此分享版未经过 Apple 公证。请仅安装来源可信的副本。</p>
HTML
cat > resources/finish.html <<'HTML'
<!doctype html><meta charset="utf-8"><style>body{font:14px -apple-system;line-height:1.55}h2{color:#16786b}</style>
<h2>还需在「邮件」中启用译叶</h2>
<p>1. 在「应用程序」打开「译叶」。到「系统设置 → 通用 → 语言与地区 → 翻译语言」，下载英语和简体中文。</p>
<p>2. 打开「邮件 → 设置 → 扩展」，勾选「译叶」。重新打开「邮件」，选一封英文邮件，点正文上方的「翻译」。</p>
<p>3. 如需恢复阅读进度，在译叶窗口开启「恢复阅读位置」，只授权「邮件」。详细步骤见安装盘中的《使用说明》。</p>
HTML
productbuild --distribution distribution.xml --package-path . --resources resources disk/译叶安装.pkg
cat > disk/使用说明.txt <<'TXT'
译叶 2.0 使用说明

适用 Apple 芯片 Mac，macOS 27.3 及以上。需系统支持对应的本地高保真翻译语言。
本安装包未使用 Developer ID 签名，未经 Apple 公证。请核实来源。系统提示可参考 https://support.apple.com/zh-cn/102445 。

安装与升级
1. 退出邮件和已打开的译叶，双击「译叶安装.pkg」，安装后从「应用程序」打开译叶。
2. 系统设置 → 通用 → 语言与地区 → 翻译语言，下载英语与简体中文。
3. 邮件 → 设置 → 扩展，启用译叶。若尚未出现，退出再打开邮件。系统会提示该扩展能访问邮件和处理发件。译叶只翻译阅读视图，不改写原件和发件。
4. 打开已下载正文的英文邮件，点击「翻译」，完成后显示中文，点击「显示原文」切回。图片文字、附件和签名或加密邮件不处理。请对照原文核实重要信息。

阅读位置和后台启动
在译叶窗口开启「恢复阅读位置」。如未自动弹出提示，在系统设置 → 隐私与安全 → 系统与 App 保护覆盖 → 添加译叶 → 选取 App → 添加邮件 → 始终。只需允许控制邮件。回译叶点「检查权限」。此功能在刷新时短暂读取邮件窗口、标头及滚动条，按百分比恢复位置，快速滑动或切换窗口时可能有偏差。
如希望重启后继续生效，开启「登录时启动」。关闭窗口后译叶会在后台运行，没有菜单栏图标。再次打开译叶即可更改设置，⌘Q 退出。
从 1.x 升级的用户请在验证新版位置恢复生效后，关闭旧版「译叶阅读位置」的登录项，退出并移除旧助手。旧授权不会自动转移。

卸载
在邮件的扩展设置里停用译叶，在译叶窗口关闭登录启动和恢复阅读位置，退出译叶与邮件，移除应用及对应的邮件控制授权。

TXT
pkgutil --expand-full disk/译叶安装.pkg check
for f in root/*.app; do
  dest=$(find check -name "$(basename "$f")" -type d | head -1)
  codesign --verify --strict --deep "$dest"
  diff -qr "$f" "$dest"
done
installer -showChoicesXML -pkg disk/译叶安装.pkg -target / > choices.xml
hdiutil create -quiet -volname '译叶 2.0' -srcfolder disk -format UDZO -fs HFS+ share.dmg
hdiutil verify share.dmg | tail -1
cp share.dmg "$out/译叶-2.0.0-Apple芯片.dmg"
cp disk/译叶安装.pkg "$out/译叶-2.0.0.pkg"
