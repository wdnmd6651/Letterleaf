import Foundation
import MailKit
@main struct Integration {
    @MainActor static func main() async {
        let ext=LeafExtension()
        let reader=ext.handlerForMessageSecurity()
        let data=Data("From: demo@example.com\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<p>Please check your monthly statement.</p>".utf8)
        let first=reader.decodedMessage(forMessageData:data)
        precondition(first?.rawData == data && first?.banner?.primaryActionTitle == "翻译")
        precondition(first?.securityInformation.shouldBlockRemoteContent == false && first?.securityInformation.localizedRemoteContentBlockingReason == nil)
        let variant=Data("X-Example: two\r\n".utf8)+data
        let second=Reader()
        precondition(second.decodedMessage(forMessageData:variant)?.context == first?.context)
        precondition(second.jobs.count==1)
        ext.reader.primaryActionClicked(forMessageContext:first!.context!){_ in}
        let waiting=reader.decodedMessage(forMessageData:data)!
        precondition(!waiting.securityInformation.shouldBlockRemoteContent && waiting.securityInformation.localizedRemoteContentBlockingReason == nil)
        precondition(waiting.rawData==data && waiting.banner!.title.contains("正在翻译"))
        ext.reader.primaryActionClicked(forMessageContext:waiting.context!){_ in}
        precondition(reader.decodedMessage(forMessageData:data)?.banner?.primaryActionTitle=="翻译")
        ext.reader.primaryActionClicked(forMessageContext:first!.context!){_ in}
        print("pending, cancel and deduplication OK")
        for _ in 0..<40 {
            try? await Task.sleep(nanoseconds:300_000_000)
            if let result=reader.decodedMessage(forMessageData:data),let d=result.rawData,d != data,let key=result.context {
                print(Letter(d).best!.text)
                precondition(d != data && !result.securityInformation.shouldBlockRemoteContent && result.securityInformation.localizedRemoteContentBlockingReason == nil)
                ext.reader.primaryActionClicked(forMessageContext:key){_ in}
                precondition(reader.decodedMessage(forMessageData:data)?.rawData == data)
                let sibling=Data("Message-ID: <different@example.com>\r\n".utf8)+data
                precondition(second.decodedMessage(forMessageData:sibling)?.rawData==sibling)
                ext.reader.primaryActionClicked(forMessageContext:first!.context!){_ in}
                precondition(second.decodedMessage(forMessageData:sibling)?.rawData==sibling)
                let updated=second.decodedMessage(forMessageData:variant)!.rawData!
                precondition(latin(updated).hasPrefix("X-Example: two") && Letter(updated).best!.text==Letter(d).best!.text)
                print("original restored and separate headers preserved")
                return
            }
        }
        print("timeout")
        exit(1)
    }
}
