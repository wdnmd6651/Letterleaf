import MailKit
import CryptoKit
import Foundation
import OSLog
private let log=Logger(subsystem:"local.letterleaf.reader.mail",category:"display")

@objc(LeafExtension)
final class LeafExtension:NSObject,MEExtension {
    let reader=Reader()
    func handlerForMessageSecurity() -> MEMessageSecurityHandler {reader}
}
final class Reader:NSObject, MEMessageSecurityHandler {
    func getEncodingStatus(for message:MEMessage, composeContext:MEComposeContext, completionHandler:@escaping (MEOutgoingMessageEncodingStatus)->Void){
        completionHandler(.init(canSign:false,canEncrypt:false,securityError:nil,addressesFailingEncryption:[]))
    }
    func encode(_ message:MEMessage, composeContext:MEComposeContext, completionHandler:@escaping (MEMessageEncodingResult)->Void){
        completionHandler(.init(encodedMessage:nil,signingError:nil,encryptionError:nil))
    }
    func extensionViewController(signers:[MEMessageSigner])->MEExtensionViewController? {nil}
    func extensionViewController(messageContext:Data)->MEExtensionViewController? {nil}
    // Mail may instantiate several handlers and supply different transport headers.
    // Never reuse MIME bytes across messages. Share only translations of identical text.
    private final class Output: NSObject {
        let map:[String:String]
        init(_ map:[String:String]) { self.map=map }
    }
    private static let store=NSCache<NSData,Output>()
    private struct Job {
        let key:Data
        let letter:Letter
        let source:Locale.Language
        let token=UUID()
    }
    private static var running:Job?
    private static var queue=[Job]()
    private static var visibleMessage:Data?
    private static var pendingBanner:UUID?
    private static var priority:Data?
    private static var latest:Data?
    private static func focus(_ key:Data?, message:Data?=nil) {
        if visibleMessage != message {pendingBanner=nil}
        visibleMessage=message
        latest=key
        queue.removeAll { !requested.values.contains($0.key) && $0.key != key }
    }
    private static var errors=[Data:String]()
    // UI state belongs to a message, never to a sender or a thread.
    private static var requested=[Data:Data]()
    private enum Action:UInt8 { case translate, original, retry }
    private static let mutex=NSLock()
    var jobs:Set<Data> { Self.mutex.withLock {Set(Self.queue.map(\.key) + [Self.running?.key].compactMap{$0})} }
    private static func refresh() {
        let selected=mutex.withLock {visibleMessage}
        // A payload-free signal gives the optional helper time to sample Mail.
        let result=notify_post("local.letterleaf.reader.willReload.v2")
        log.notice("Will refresh status=\(result)")
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16) {
            guard mutex.withLock({visibleMessage==selected}) else{return}
            MEExtensionManager.reloadVisibleMessages { error in
                if error != nil {log.notice("Refresh rejected")}
            }
        }
    }
    func primaryActionClicked(forMessageContext context:Data, completionHandler:@escaping (MEExtensionViewController?)->Void) {
        guard context.count==65,let action=Action(rawValue:context.last!) else {completionHandler(nil);return}
        let key=Data(context.prefix(32)), message=Data(context.dropFirst(32).prefix(32))
        let delay=Self.mutex.withLock { () -> UUID? in
            Self.pendingBanner=nil
            switch action {
            case .original:
                Self.requested.removeValue(forKey:message)
                if Self.priority==key { Self.priority=nil }
            case .translate,.retry:
                if Self.requested.count>=96 {Self.requested.removeAll()}
                Self.requested[message]=key
                Self.priority=key
                if action == .retry {Self.errors.removeValue(forKey:key)}
                // Let a nearly-finished job skip the extra reload for the busy banner.
                if Self.visibleMessage==message, Self.store.object(forKey:key as NSData)==nil,
                   Self.errors[key]==nil, Self.running?.key==key || Self.queue.contains(where:{$0.key==key}) {
                    let ticket=UUID()
                    Self.pendingBanner=ticket
                    return ticket
                }
            }
            return nil
        }
        completionHandler(nil)
        guard let delay else {Self.refresh();return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55) {
            let show=Self.mutex.withLock {
                guard Self.pendingBanner==delay, Self.visibleMessage==message,
                      Self.requested[message]==key else{return false}
                Self.pendingBanner=nil
                return true
            }
            if show {Self.refresh()}
        }
    }
    override init(){super.init();Self.store.totalCostLimit=16_000_000; Self.store.countLimit=48}
    func decodedMessage(forMessageData data:Data)->MEDecodedMessage? {
        guard data.count<12_000_000 else{Self.mutex.withLock {Self.focus(nil)};return nil}
        let letter=Letter(data)
        guard let best=letter.best, let source=try? sourceLanguage(letter) else{Self.mutex.withLock {Self.focus(nil)};return nil}
        let visible=letter.parts.filter{$0.html==best.html}
        var digest=SHA256()
        for item in visible {
            let fragment=Data(item.text.utf8)
            digest.update(data:Data("\(item.html):\(fragment.count):".utf8))
            digest.update(data:fragment)
        }
        let key=Data(digest.finalize())
        let id=letter.raw.get(#"(?im)^message-id:[ \t]*([^\r\n]+)"#) ?? ""
        let message=Data(SHA256.hash(data:key+Data(id.utf8)))
        let info=MEMessageSecurityInformation(signers:[],isEncrypted:false,signingError:nil,encryptionError:nil,shouldBlockRemoteContent:false,localizedRemoteContentBlockingReason:nil)
        func display(_ body:Data, _ title:String, _ button:String, _ action:Action)->MEDecodedMessage {
            let context=key+message+Data([action.rawValue])
            let banner=MEDecodedMessageBanner(title:"译叶 · "+title,primaryActionTitle:button,dismissable:false)
            return MEDecodedMessage(data:body,securityInformation:info,context:context,banner:banner)
        }
        func original()->MEDecodedMessage { display(data,"原文","翻译",.translate) }
        func pending()->MEDecodedMessage { display(data,"正在翻译，完成后自动显示中文","取消",.original) }
        Self.mutex.lock()
        Self.focus(key,message:message)
        let wants=Self.requested[message] == key
        if let found=Self.store.object(forKey:key as NSData) {
            Self.mutex.unlock()
            guard wants else{return original()}
            return display(letter.replace(found.map),"简体中文","显示原文",.original)
        }
        if let error=Self.errors[key] {
            Self.mutex.unlock()
            return wants ? display(data,error,"重试翻译",.retry) : original()
        }
        // Keep only the newest speculative job. Explicit requests survive a switch.

        if Self.running?.key==key {
            Self.mutex.unlock()
            return wants ? pending() : original()
        }
        if !Self.queue.contains(where:{$0.key==key}) {
            Self.queue.append(Job(key:key,letter:letter,source:source))
        }
        let next=Self.takeNext()
        Self.mutex.unlock()
        if let next {Self.start(next)}
        return wants ? pending() : original()
    }
    // Called under mutex. Mail can ask multiple handlers to decode the same body.
    private static func takeNext()->Job? {
        guard running==nil,!queue.isEmpty else{return nil}
        let i=queue.firstIndex{$0.key==priority} ?? queue.lastIndex{requested.values.contains($0.key)} ?? queue.count-1
        running=queue.remove(at:i)
        return running
    }
    private static func shouldYield(_ job:Job)->Bool {
        if running?.token != job.token {return true}
        if requested.values.contains(job.key) {
            return priority != job.key && queue.contains{$0.key==priority}
        }
        return latest != job.key || !queue.isEmpty
    }
    // reloadVisibleMessages affects other messages too. Never reload for an old selection.
    private static func needsDisplay(_ key:Data)->Bool {
        guard latest==key, let message=visibleMessage, requested[message]==key else{return false}
        pendingBanner=nil
        return true
    }
    private static func start(_ job:Job) {
        let key=job.key,token=job.token
        let task=Task(priority:.userInitiated) { @MainActor in
            var map=[String:String](), failure:String?,paused=false
            let activity=ProcessInfo.processInfo.beginActivity(options:[.userInitiatedAllowingIdleSystemSleep,.suddenTerminationDisabled],reason:"Translate message")
            defer {ProcessInfo.processInfo.endActivity(activity)}
            do {
                for _ in 0..<7 {
                    if try mutex.withLock({
                        if shouldYield(job) {throw CancellationError()}
                        return requested.values.contains(key)
                    }) {break}
                    try await Task.sleep(for:.milliseconds(50))
                }
                log.notice("Translation started")
                map=try await translate(job.letter,source:job.source) {
                    if mutex.withLock({shouldYield(job)}) {throw CancellationError()}
                }
            } catch is CancellationError {paused=true}
            catch let error as Issue {failure=error.localizedDescription}
            catch {failure="系统翻译暂不可用"}
            let notify=mutex.withLock { () -> Bool in
                guard running?.token==token else{return false}
                running=nil
                let wanted=requested.values.contains(key)
                if paused {
                    if wanted {queue.insert(Job(key:key,letter:job.letter,source:job.source),at:0)}
                } else if let failure {
                    if errors.count>64 {errors.removeAll()}
                    errors[key]=failure
                } else {
                    let cost=map.reduce(0){$0+$1.key.utf8.count+$1.value.utf8.count}
                    store.setObject(Output(map),forKey:key as NSData,cost:cost)
                }
                return !paused && needsDisplay(key)
            }
            if paused {log.notice("Translation paused")}
            else if failure==nil {log.notice("Translation ready")} else {log.notice("Translation unavailable")}
            if notify {refresh()}
            if let next=mutex.withLock({takeNext()}) {start(next)}
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+120) {
            let expired=mutex.withLock { () -> Bool in
                guard running?.token==token else{return false}
                running=nil
                errors[key]="翻译等待超时"
                return true
            }
            if expired {
                task.cancel()
                if mutex.withLock({needsDisplay(key)}) {refresh()}
                if let next=mutex.withLock({takeNext()}) {start(next)}
            }
        }
    }
}
