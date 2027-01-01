import Foundation
import MailKit
@main struct Regression {
    @MainActor static func main() async throws {
        func check(_ ok:Bool,_ label:String){if !ok {print("FAIL",label);exit(1)};print("PASS",label)}
        let src="Please review your monthly statement."
        func plain(_ text:String)->Data {Data(("Content-Type: text/plain; charset=utf-8\r\n\r\n"+text).utf8)}
        let enc=Data(("Content-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nCaf=E9=\r\n day").utf8)
        check(Letter(enc).best?.text=="Café day","latin1 quoted printable")
        check(Letter(plain("中文🙂")).best?.text=="中文🙂","utf8")
        let alt=Letter(try Data(contentsOf:URL(fileURLWithPath:"../排版测试.eml")))
        check(alt.parts.count==2 && alt.best?.html==true,"multipart alternative")
        let map=try await translate(alt)
        let lf=Letter(bytes(alt.raw.replacingOccurrences(of:"\r\n",with:"\n")))
        let lfData=lf.replace(map)
        check(!lfData.contains(13) && Letter(lfData).best?.text.contains("账单")==true,"Mail LF only and translated body")
        let result=Letter(alt.replace(map))
        check(!result.raw.replacingOccurrences(of:"\r\n",with:"").contains("\n"),"SMTP CRLF preserved")
        check(result.best!.text.contains("$12.00") && result.best!.text.contains("https://example.com") && result.best!.text.contains("<table") && result.best!.text.contains("账单"),"table amount href")
        check(alt.replace([:]) == bytes(alt.raw),"no changes if empty map")
        for ct in ["multipart/encrypted","multipart/signed","application/pkcs7-mime","application/pdf","message/rfc822"] {
            check(Letter(Data(("Content-Type: "+ct+"\r\n\r\n"+src).utf8)).best==nil,ct)
        }
        check(Letter(plain("-----BEGIN PGP MESSAGE-----")).best==nil,"PGP")
        check(Letter(Data(repeating:65,count:12_000_000)).best==nil,"size guard")
        check(Letter(Data("Bad input".utf8)).best==nil,"incomplete headers")
        let html="<style>p{color:red}</style><!-- Comment --><p>Hi &amp; hello</p><code>let x = 0</code><p>https://example.com</p><p>hello@example.com</p><p>$12.00</p>"
        let segment=Segments(Body(range:NSRange(),headers:"",text:html,html:true))
        check(segment.items.map{$0.1}==["Hi & hello"],"skip markup code numbers urls addresses")
        for text in ["这是一封用于检查中文邮件是否会被重复翻译的测试邮件。","$12.00",""] {
            do {_ = try await translate(Letter(plain(text)));check(false,"skip")} catch Issue.empty {check(true,"no translation needed")}
        }
        let many=Letter(plain((1...38).map{"This is monthly statement number \($0)."}.joined(separator:"\r\n")))
        let translations=try await translate(many)
        check(translations.count==38,"batch >32")
        let reader=Reader()
        let messages=(1...4).map{plain(src+" Your reference is \($0).")}
        for message in messages {_=reader.decodedMessage(forMessageData:message)}
        check(reader.jobs.count<=2,"bounded prefetch")
        for _ in 0..<240 {
            if reader.jobs.isEmpty {break}
            try await Task.sleep(nanoseconds:250_000_000)
        }
        for message in messages.reversed() {
            let original=reader.decodedMessage(forMessageData:message)!
            check(original.rawData==message && original.banner?.primaryActionTitle=="翻译","silent prefetch")
            reader.primaryActionClicked(forMessageContext:original.context!){_ in}
            let immediate=reader.decodedMessage(forMessageData:message)!
            check((immediate.banner?.primaryActionTitle=="显示原文") == (message==messages.last),"only newest prefetched")
            for _ in 0..<200 {
                if reader.jobs.isEmpty {break}
                try await Task.sleep(for:.milliseconds(100))
            }
            guard let value=reader.decodedMessage(forMessageData:message),let key=value.context,let d=value.rawData else{check(false,"parallel");return}
            check(value.banner?.primaryActionTitle=="显示原文" && d != message && !value.securityInformation.shouldBlockRemoteContent && value.securityInformation.localizedRemoteContentBlockingReason == nil,"translation banner & no extension remote block")
            reader.primaryActionClicked(forMessageContext:key){_ in}
            check(reader.decodedMessage(forMessageData:message)?.rawData==message,"original byte equality")
            reader.primaryActionClicked(forMessageContext:original.context!){_ in}
            check(reader.decodedMessage(forMessageData:message)?.rawData==d,"translated again")
        }
    }
}
