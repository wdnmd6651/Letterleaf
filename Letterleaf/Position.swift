import AppKit
import ApplicationServices
import ServiceManagement
import OSLog

private let trace=Logger(subsystem:"local.letterleaf.position",category:"position")
private func mailAccess(_ prompt:Bool=false)->Bool {
    if #available(macOS 27.3, *) {
        let options:[String:Any]=[kAXTrustedCheckOptionTargetBundleIdentifier as String:"com.apple.mail",
                                 kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:prompt]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    return false
}
private let signalName="local.letterleaf.reader.willReload.v2"
private func attr(_ element:AXUIElement,_ name:String)->CFTypeRef? {
    var value:CFTypeRef?
    guard AXUIElementCopyAttributeValue(element,name as CFString,&value) == .success else{return nil}
    return value
}
private func element(_ e:AXUIElement,_ name:String)->AXUIElement? {
    guard let x=attr(e,name),CFGetTypeID(x)==AXUIElementGetTypeID() else{return nil}
    return (x as! AXUIElement)
}
private func text(_ e:AXUIElement,_ name:String)->String {
    let x=attr(e,name)
    return (x as? String) ?? (x as? NSAttributedString)?.string ?? ""
}
private func children(_ e:AXUIElement)->[AXUIElement] {attr(e,"AXChildren") as? [AXUIElement] ?? []}
private func position(_ bar:AXUIElement)->Double? {(attr(bar,"AXValue") as? NSNumber)?.doubleValue}

// Never traverse the HTML body or inbox rows. Compare the header only in memory.
private struct Snapshot {
    let window:AXUIElement
    let row:AXUIElement?
    let header:Int
    let action:String
    let bar:AXUIElement
    let fraction:Double
    func matches(_ other:Snapshot)->Bool {
        guard CFEqual(window,other.window),header==other.header else{return false}
        if let row {return other.row.map{CFEqual(row,$0)} ?? false}
        return other.row==nil
    }
    static func read(_ app:AXUIElement)->Snapshot? {
        guard let window=element(app,"AXFocusedWindow") else{return nil}
        var row:AXUIElement?,pane:AXUIElement?,message:AXUIElement?
        var multiple=false,budget=120
        func scan(_ node:AXUIElement,_ scroll:AXUIElement?,_ depth:Int) {
            guard depth<11,budget>0 else{return}
            budget-=1
            let role=text(node,"AXRole")
            if role=="AXTable" {
                if text(node,"AXIdentifier")=="Mail.messageList" {
                    let rows=attr(node,"AXSelectedRows") as? [AXUIElement] ?? []
                    if rows.count>1 {multiple=true}
                    row=rows.first
                }
                return
            }
            guard ["AXWindow","AXGroup","AXSplitGroup","AXScrollArea","AXLayoutArea","AXUnknown"].contains(role) else{return}
            if text(node,"AXIdentifier")=="message_view" {
                if message != nil {multiple=true}
                message=node;pane=scroll;return
            }
            for item in children(node){scan(item,role=="AXScrollArea" ? node:scroll,depth+1)}
        }
        scan(window,nil,0)
        guard !multiple,let pane,let message else{return nil}
        guard let bar=element(pane,"AXVerticalScrollBar") ?? children(pane).first(where:{text($0,"AXRole")=="AXScrollBar"}),
              let fraction=position(bar), (0...1).contains(fraction) else{return nil}
        var header="",action="",hasLeaf=false
        func details(_ node:AXUIElement,_ depth:Int) {
            guard depth<6,budget>0 else{return}
            budget-=1
            let role=text(node,"AXRole")
            if role=="AXScrollArea" || role=="AXWebArea" {return}
            let id=text(node,"AXIdentifier")
            if id=="message.header.content" {header=text(node,"AXValue");return}
            let desc=text(node,"AXDescription"), title=text(node,"AXTitle")
            if id=="SGBanner.actionButton" {action=desc.isEmpty ? title:desc}
            if [desc,title,text(node,"AXValue")].contains(where:{$0.contains("译叶 · ")}) {hasLeaf=true}
            if role=="AXButton" || role=="AXStaticText" {return}
            for child in children(node){details(child,depth+1)}
        }
        details(message,0)
        guard hasLeaf,!header.isEmpty,["翻译","显示原文","取消","重试翻译"].contains(action) else{
            trace.notice("Incomplete banner=\(hasLeaf) header=\(!header.isEmpty) button=\(!action.isEmpty)")
            return nil
        }
        return Snapshot(window:window,row:row,header:header.hashValue,action:action,bar:bar,fraction:fraction)
    }
}
private final class Keeper {
    let worker=DispatchQueue(label:"local.letterleaf.position.work",qos:.userInitiated)
    var generation=0
    func prepare() {
        generation+=1
        guard mailAccess(),let mail=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.mail").first else{return}
        let app=AXUIElementCreateApplication(mail.processIdentifier)
        AXUIElementSetMessagingTimeout(app,0.2)
        guard let before=Snapshot.read(app) else{trace.notice("No single readable pane");return}
        trace.notice("Captured position")
        follow(app,before,ProcessInfo.processInfo.systemUptime,generation,Track(before.fraction))
    }
    private struct Track {
        var last:Double
        var reset=false
        var changed=false
        var moved=false
        init(_ fraction:Double){last=fraction}
    }
    private func follow(_ app:AXUIElement,_ before:Snapshot,_ start:TimeInterval,_ id:Int,_ track:Track) {
        worker.asyncAfter(deadline:.now()+(track.changed ? 0.065:0.035)) { [self] in
            let age=ProcessInfo.processInfo.systemUptime-start
            guard generation==id,age<4 else{return}
            for event in [CGEventType.leftMouseDown,.keyDown] {
                if CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:event)<age {
                    trace.notice("Stopped for selection input");return
                }
            }
            var t=track
            guard let now=Snapshot.read(app) else{follow(app,before,start,id,t);return}
            guard before.matches(now) else{trace.notice("Selection changed");return}
            if now.fraction<=0.001 && t.last>0.001 {t.reset=true}
            if now.action==before.action {
                // Mail sometimes clears the scroll bar before changing the banner.
                if !t.reset && !t.changed {
                    if abs(now.fraction-t.last)>0.001 {t.moved=true}
                    t.last=now.fraction
                }
                follow(app,before,start,id,t)
                return
            }
            guard t.last>0.001 else{return}
            if !t.changed {t.changed=true;follow(app,before,start,id,t);return}
            guard let current=position(now.bar), (0...1).contains(current) else{return}
            // Inertia may already have carried the new view a little beyond zero.
            // Preserve that movement once, then leave subsequent scrolling alone.
            let dropped=current<t.last*0.65
            guard current<=0.001 || dropped else{return}
            let target=min(1,t.last+current)
            let result=AXUIElementSetAttributeValue(now.bar,"AXValue" as CFString,NSNumber(value:target))
            trace.notice("Restored scroll status=\(result.rawValue) moving=\(t.moved) offset=\(current>0.001)")
        }
    }
}
@MainActor final class ReadingSettings: ObservableObject {
    @Published private(set) var enabled=UserDefaults.standard.bool(forKey:"restoreReading")
    @Published private(set) var allowed=false
    @Published private(set) var login=false
    @Published var error=""
    private let keeper=Keeper()
    private var token:Int32?
    func refresh(){
        allowed=mailAccess()
        login=SMAppService.mainApp.status == .enabled
        if enabled && token==nil {
            var handle:Int32=0
            let worker=keeper
            let code=notify_register_dispatch(signalName,&handle,worker.worker){_ in worker.prepare()}
            if code==0 {token=handle} else {error="阅读位置服务未启动，请重新打开译叶。"}
        }
    }
    func setEnabled(_ value:Bool) {
        enabled=value
        UserDefaults.standard.set(value,forKey:"restoreReading")
        if !value,let handle=token {
            notify_cancel(handle)
            token=nil
            let worker=keeper
            worker.worker.async {worker.generation+=1}
        }
        if value {authorize()}
        refresh()
    }
    func authorize(){allowed=mailAccess(true)}
    func setLogin(_ value:Bool){
        error=""
        do {
            if value {
                if SMAppService.mainApp.status != .requiresApproval {try SMAppService.mainApp.register()}
                if SMAppService.mainApp.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
            } else {try SMAppService.mainApp.unregister()}
        } catch {self.error="请在系统设置的「登录项」中检查译叶。"}
        refresh()
    }
}
