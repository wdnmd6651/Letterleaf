import Foundation
@main struct Test {
    static func main() async throws {
        let h="From: demo@example.com\r\nMIME-Version: 1.0\r\nContent-Type: multipart/related;\r\n boundary=\"leaf\"\r\n\r\n--leaf\r\n"
        let body="<html><head><style>td{color:red}</style></head><body><table><tr><td>Your monthly statement is ready.</td></tr></table><a href='https://example.com?a=1&amp;b=2'>View your statement</a><img src='cid:test'></body></html>"
        let tail="\r\n--leaf\r\nContent-Type: image/png\r\nContent-ID: <test>\r\nContent-Transfer-Encoding: base64\r\n\r\nAQID\r\n--leaf--\r\n"
        let data=Data((h+"Content-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n"+body.replacingOccurrences(of:"=",with:"=3D")+tail).utf8)
        let letter=Letter(data)
        precondition(letter.best?.text.contains(body)==true)
        let fake=letter.replace(["View your statement":"查看 <明细>"])
        precondition(Letter(fake).best!.text.contains("查看 &lt;明细&gt;"))
        precondition(latin(fake).hasSuffix(tail))
        precondition(Letter(Data("Content-Type: multipart/signed; boundary=x\r\n\r\nabc".utf8)).parts.isEmpty)
        precondition(Letter(Data("Content-Disposition: attachment\n\nsecret".utf8)).parts.isEmpty)
        let plain=Letter(Data("Content-Type: text/plain\n\nHello world\n".utf8))
        precondition(Letter(plain.replace(["Hello world":"你好"])).best?.text=="你好\n")
        print("MIME checks OK")
        let result=try await translate(letter)
        let t=Letter(letter.replace(result)).best!.text
        print(t)
        precondition(t.contains("cid:test") && t.contains("https://example.com?a=1&amp;b=2") && !t.contains("Your monthly"))
    }
}
