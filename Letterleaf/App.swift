import UniformTypeIdentifiers
import SwiftUI
import Combine
import WebKit
import AppKit

@main @MainActor final class LeafApp:NSObject,NSApplicationDelegate,NSWindowDelegate {
    private let settings=ReadingSettings()
    private var window:NSWindow?
    static func main(){
        let app=NSApplication.shared,delegate=LeafApp()
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        settings.refresh()
        let event=NSAppleEventManager.shared().currentAppleEvent
        let background=event?.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
            || event?.paramDescriptor(forKeyword:AEKeyword(keyAELaunchedAsLogInItem)) != nil
            || event?.paramDescriptor(forKeyword:AEKeyword(keyAELaunchedAsServiceItem)) != nil
        if !background {show()}
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        show()
        return false
    }
    func applicationDidBecomeActive(_ notification:Notification){settings.refresh()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
    func windowWillClose(_ notification:Notification){
        window=nil
        NSApp.setActivationPolicy(.accessory)
    }
    func show(){
        NSApp.setActivationPolicy(.regular)
        if window==nil {
            let menu=NSMenu()
            let group=menu.addItem(withTitle:"译叶",action:nil,keyEquivalent:"")
            let appMenu=NSMenu(title:"译叶")
            appMenu.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
            appMenu.addItem(withTitle:"退出译叶",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            group.submenu=appMenu
            NSApp.mainMenu=menu
            let w=NSWindow(contentRect:NSRect(x:0,y:0,width:850,height:640),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            w.title="译叶"
            w.contentView=NSHostingView(rootView:ReaderView(settings:settings).frame(minWidth:680,minHeight:500))
            w.setContentSize(NSSize(width:850,height:640))
            w.isReleasedWhenClosed=false
            w.delegate=self
            w.center()
            window=w
        }
        settings.refresh()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
}
struct Preview:NSViewRepresentable {
    let html:String
    class Guard:NSObject,WKNavigationDelegate {
        var last=""
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
            decisionHandler(action.request.url?.absoluteString=="about:blank" && action.navigationType == .other ? .allow:.cancel)
        }
    }
    func makeCoordinator()->Guard{Guard()}
    func makeNSView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript=false
        let w=WKWebView(frame:.zero,configuration:config)
        w.navigationDelegate=context.coordinator
        return w
    }
    func updateNSView(_ w:WKWebView,context:Context){
        guard context.coordinator.last != html else{return}
        context.coordinator.last=html
        w.loadHTMLString("""
        <!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; form-action 'none'; base-uri 'none'">
        <style>body{padding:24px;font:16px -apple-system;color:#203230;background:white} img{max-width:100%}</style>
        \(html)
        """,baseURL:nil)
    }
}
final class ViewModel: ObservableObject {
    @Published var source=""
    @Published var target=""
    @Published var notice=""
    @Published var showOriginal=false
    @Published var busy=false
}
struct ReaderView:View {
    @StateObject private var model=ViewModel()
    @ObservedObject var settings:ReadingSettings
    let teal=Color(red:0.04,green:0.46,blue:0.39)
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:12){
                Image(systemName:"envelope.open.fill").font(.title).foregroundStyle(teal)
                Text("译叶").font(.title2.bold())
                Spacer()
                if !model.target.isEmpty {
                    Picker("",selection:$model.showOriginal){Text("译文").tag(false);Text("原文").tag(true)}.pickerStyle(.segmented).frame(width:144)
                    Button("清空"){model.source="";model.target="";model.notice=""}
                }
                Button("打开 .eml"){choose()}
                Button("翻译选中邮件"){selected()}.buttonStyle(.borderedProminent).keyboardShortcut("t",modifiers:.command)
            }.disabled(model.busy).padding(18)
            Divider()
            VStack(alignment:.leading,spacing:9){
                HStack(spacing:24){
                    Toggle("恢复阅读位置",isOn:Binding(get:{settings.enabled},set:settings.setEnabled))
                    Toggle("登录时启动",isOn:Binding(get:{settings.login},set:settings.setLogin))
                    Spacer()
                    if settings.enabled {
                        if settings.allowed {Label("邮件已授权",systemImage:"checkmark.circle.fill").foregroundStyle(teal)}
                        else {Button("请求邮件授权"){settings.authorize()};Button("检查权限"){settings.refresh()}}
                    }
                }.toggleStyle(.switch).controlSize(.small)
                if settings.enabled && !settings.allowed {
                    Text("系统设置 → 隐私与安全 → 系统与 App 保护覆盖 → 添加译叶 → 选取 App → 邮件 → 始终").font(.callout)
                }
                if !settings.error.isEmpty {Text(settings.error).foregroundStyle(.orange)}
                Text("关闭窗口后译叶在后台运行。重新打开译叶可更改设置，⌘Q 完全退出。").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal,18).padding(.vertical,12)
            Divider()
            if model.target.isEmpty {
                VStack(spacing:18){
                    Spacer()
                    Image(systemName:"character.bubble.fill").font(.system(size:48)).foregroundStyle(teal)
                    Text("在「邮件」里读中文译文").font(.system(size:24,weight:.semibold))
                    Text("打开「邮件」→ 设置 → 扩展，勾选「译叶」。\n打开英文邮件后先看原文。点顶部「翻译」查看中文，再点「显示原文」切回。")
                        .multilineTextAlignment(.center).lineSpacing(5)
                    Text("如果扩展未出现，在「邮件」选中一封，再回到这里按 ⌘T。").foregroundStyle(.secondary)
                    HStack{
                        Button("打开邮件"){NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Applications/Mail.app"))}
                        Button("试译示例邮件"){run(Data(demo.utf8))}
                    }.disabled(model.busy)
                    Spacer()
                }.frame(maxWidth:.infinity)
            } else {
                Preview(html:model.showOriginal ? model.source:model.target)
            }
            Divider()
            HStack {
                if model.busy {ProgressView().controlSize(.small)}
                Label(model.notice.isEmpty ? "本机翻译 · 简体中文 · 无需登录" : model.notice,systemImage:"lock.shield")
                    .foregroundStyle(.secondary).font(.callout)
                Spacer()
            }.padding(14)
        }.tint(teal)
    }
    func choose(){
        let p=NSOpenPanel()
        p.allowedContentTypes=[.init(filenameExtension:"eml") ?? .data]
        if p.runModal() == .OK,let file=p.url,let data=try? Data(contentsOf:file){run(data)}
    }
    func selected(){
        var error:NSDictionary?
        let script=NSAppleScript(source:"""
        tell application "Mail"
            set picked to selection
            if (count of picked) is 0 then return ""
            return source of item 1 of picked
        end tell
        """)
        let raw=script?.executeAndReturnError(&error).stringValue ?? ""
        guard !raw.isEmpty else{model.notice=error == nil ? "请在「邮件」中选中一封邮件。":"读取失败，请检查隐私与安全性 → 自动化，或打开 .eml 文件。";return}
        run(Data(raw.utf8))
    }
    func run(_ data:Data){
        model.busy=true;model.notice="正在本机翻译…";model.source="";model.target=""
        Task {
            defer{model.busy=false}
            do{
                let letter=Letter(data)
                guard let part=letter.best else{throw Issue.unsupported}
                let map=try await translate(letter)
                model.source=part.preview(part.text)
                model.target=part.preview(Segments(part).apply(map))
                model.showOriginal=false;model.notice="本机译文 · 独立预览已阻止外部资源和跳转 · 请对照原文核实重要信息"
            }catch{model.notice=error.localizedDescription}
        }
    }
    let demo="""
    From: Demo <demo@example.com>
    Content-Type: text/html; charset=UTF-8

    <div style="max-width:580px;margin:10px auto;border:1px solid #cddbd5;border-radius:16px;overflow:hidden">
    <div style="background:#114c46;padding:28px;color:white"><small>FIELD NOTES</small><h1>Your monthly statement is ready.</h1></div>
    <div style="padding:28px"><p>Thank you for your continued support. Please review the details below.</p>
    <table width="100%" cellpadding="14" bgcolor="#eef6f2"><tr><td>Subscription</td><td>Monthly</td></tr><tr><td>Total amount</td><td>$12.00</td></tr></table>
    <p><a href="https://example.com" style="color:#006654">View your statement</a></p></div></div>
    """
}
