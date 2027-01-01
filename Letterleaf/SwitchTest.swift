import Foundation
import MailKit
@main struct Speed {
 @MainActor static func main() async throws {
 func mail(_ lines:[String])->Data {Data(("Content-Type: text/plain; charset=utf-8\r\n\r\n"+lines.joined(separator:"\r\n")).utf8)}
 _=try await translate(Letter(mail(["Your order was shipped."])))
 let a=mail((1...16).map{"Your package number \($0) has been shipped."})
 let b=mail(["Order confirmation","Thank you for placing your order.","Please check your shipping address.","Payment method","Open the receipt","Contact customer support"])
 let r=Reader()
 _=r.decodedMessage(forMessageData:a)
 try await Task.sleep(for:.milliseconds(1100))
 let start=ContinuousClock.now
 let d=r.decodedMessage(forMessageData:b)!
 r.primaryActionClicked(forMessageContext:d.context!){_ in}
 var first=true
 for _ in 0..<600 {
  let x=r.decodedMessage(forMessageData:b)!
  if x.banner?.primaryActionTitle != "显示原文" {precondition(x.rawData==b,"partial body caused a redraw")}
  if x.rawData != b && first { print("first",start.duration(to:.now));first=false }
  if x.banner?.primaryActionTitle=="显示原文" { print("full",start.duration(to:.now));return }
  try await Task.sleep(for:.milliseconds(50))
 }
 exit(1)
 }
}
