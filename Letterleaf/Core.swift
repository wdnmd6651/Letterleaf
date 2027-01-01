import Foundation
import Translation
import NaturalLanguage

extension String {
    func hits(_ pattern:String) -> [NSTextCheckingResult] {
        guard let re = try? NSRegularExpression(pattern:pattern) else { return [] }
        return re.matches(in:self,range:NSRange(startIndex...,in:self))
    }
    func get(_ pattern:String, _ index:Int = 1) -> String? {
        guard let m = hits(pattern).first, m.range(at:index).location != NSNotFound else {return nil}
        return (self as NSString).substring(with:m.range(at:index))
    }
    var escaped:String {replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;")}
    var readable:String {
        let s = NSMutableString(string:self)
        for m in hits(#"&#(x[0-9a-fA-F]+|\d+);"#).reversed() {
            let v = s.substring(with:m.range(at:1))
            if let n = v.first == "x" ? UInt32(v.dropFirst(),radix:16) : UInt32(v), let u = UnicodeScalar(n) {s.replaceCharacters(in:m.range,with:String(u))}
        }
        return (s as String).replacingOccurrences(of:"&nbsp;",with:" ").replacingOccurrences(of:"&quot;",with:"\"").replacingOccurrences(of:"&apos;",with:"'").replacingOccurrences(of:"&lt;",with:"<").replacingOccurrences(of:"&gt;",with:">").replacingOccurrences(of:"&amp;",with:"&")
    }
}
func latin(_ data:Data)->String {String(String.UnicodeScalarView(data.map { UnicodeScalar($0) }))}
func bytes(_ str:String)->Data {Data(str.unicodeScalars.map{UInt8(truncatingIfNeeded:$0.value)})}
func qp(_ input:String)->Data {
    let a = Array(bytes(input)); var out=Data(),i=0
    while i<a.count {
        if a[i]==61 && i+1<a.count {
            if a[i+1]==10 {i+=2;continue}
            if i+2<a.count {
                if a[i+1]==13 && a[i+2]==10 {i+=3;continue}
                if let n=UInt8(String(decoding:a[i+1...i+2],as:UTF8.self),radix:16) {out.append(n); i+=3;continue}
            }
        }
        out.append(a[i]);i+=1
    }
    return out
}
struct Body {
    let range:NSRange, headers:String, text:String, html:Bool
    func encode(_ result:String)->String {
        let clean=headers.replacingOccurrences(of:#"(?im)^Content-(Type|Transfer-Encoding|Length|MD5):[^\r\n]*(?:\r?\n[ \t][^\r\n]*)*\r?\n"#,with:"",options:.regularExpression)
        let part=clean+"Content-Type: text/"+(html ? "html":"plain")+"; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n"+Data(result.utf8).base64EncodedString(options:.lineLength76Characters)+"\r\n"
        return headers.hasSuffix("\r\n") ? part : part.replacingOccurrences(of:"\r\n",with:"\n")
    }
    func preview(_ value:String)->String {html ? value : "<pre style='white-space:pre-wrap;font:16px -apple-system'>"+value.escaped+"</pre>"}
}
struct Letter {
    let raw:String
    var parts=[Body]()
    init(_ data:Data) {
        guard data.count<12_000_000 else {raw="";return}
        raw=latin(data)
        scan(raw,0,0)
    }
    mutating func scan(_ chunk:String,_ base:Int,_ depth:Int) {
        guard depth<10,parts.count<16,let cut=chunk.range(of:"\r\n\r\n") ?? chunk.range(of:"\n\n") else{return}
        let h=String(chunk[..<cut.lowerBound])+(chunk[cut]=="\n\n" ? "\n":"\r\n"), payload=String(chunk[cut.upperBound...])
        let flat=h.replacingOccurrences(of:#"\r?\n[ \t]+"#,with:" ",options:.regularExpression)
        let ct=flat.get(#"(?im)^content-type:[ \t]*([^\r\n]+)"#) ?? "text/plain"
        let kind=ct.lowercased().components(separatedBy:";")[0].trimmingCharacters(in:.whitespaces)
        guard flat.get(#"(?im)^content-disposition:\s*(attachment|.*filename\s*=)"#)==nil,ct.get(#"(?i);\s*(name)\s*="#)==nil else{return}
        if ["multipart/alternative","multipart/mixed","multipart/related"].contains(kind) {
            guard let b=ct.get(#"(?i)boundary\s*=\s*"([^"]+)""#) ?? ct.get(#"(?i)boundary\s*=\s*([^;\s]+)"#),b.count<=100 else{return}
            let markers=payload.hits("(?m)^--"+NSRegularExpression.escapedPattern(for:b)+#"(?:--)?[ \t]*\r?(?:\n|$)"#)
            guard markers.count<=128 else{return}
            for (m,next) in zip(markers,markers.dropFirst()){
                let lo=NSMaxRange(m.range), hi=next.range.location
                scan((payload as NSString).substring(with:NSRange(location:lo,length:hi-lo)),base+chunk.utf16.count-payload.utf16.count+lo,depth+1)
            }
            return
        }
        guard ["text/plain","text/html"].contains(kind),payload.utf16.count<1_500_000,!payload.contains("-----BEGIN PGP") else{return}
        let enc=flat.get(#"(?im)^content-transfer-encoding:\s*([\w-]+)"#)?.lowercased() ?? "8bit"
        let data:Data
        switch enc {
        case "base64": guard let d=Data(base64Encoded:payload,options:.ignoreUnknownCharacters) else{return};data=d
        case "quoted-printable": data=qp(payload)
        case "7bit","8bit","binary": data=bytes(payload)
        default:return
        }
        let charset=ct.get(#"(?i)charset\s*=\s*"?([^";\s]+)"#) ?? "utf-8"
        let id=CFStringConvertIANACharSetNameToEncoding(charset as CFString)
        guard id != kCFStringEncodingInvalidId, let s=String(data:data,encoding:String.Encoding(rawValue:CFStringConvertEncodingToNSStringEncoding(id))),!s.contains("-----BEGIN PGP") else{return}
        parts.append(Body(range:NSRange(location:base,length:chunk.utf16.count),headers:h,text:s,html:kind=="text/html"))
    }
    var best:Body? {parts.first(where:{$0.html}) ?? parts.first}
    func replace(_ results:[String:String])->Data {
        let s=NSMutableString(string:raw)
        for p in parts.reversed() {
            let new=Segments(p).apply(results)
            if new != p.text {s.replaceCharacters(in:p.range,with:p.encode(new))}
        }
        return bytes(s as String)
    }
}
struct Segments {
    let body:Body
    var items=[(NSRange,String)]()
    init(_ p:Body){
        body=p
        let text=p.text as NSString
        let pattern = p.html ? #"(?is)<!--.*?-->|<(head|script|style|code|pre|svg|textarea|noscript)\b[^>]*>.*?</\1\s*>|<(?:[^>"']|"[^"]*"|'[^']*')*>|([^<]+)"# : #"()([^\r\n]+)"#
        for m in p.text.hits(pattern) where m.range(at:2).location != NSNotFound {
            let r=m.range(at:2), val=text.substring(with:r)
            let trim=val.trimmingCharacters(in:.whitespacesAndNewlines)
            let t=p.html ? trim.readable : trim
            guard !t.isEmpty,t.count<12000,t.rangeOfCharacter(from:.letters) != nil,t.get(#"(?i)^((?:https?://|www\.|mailto:)\S+|\S+@\S+)$"#)==nil else{continue}
            let a=(val as NSString).range(of:trim)
            items.append((NSRange(location:r.location+a.location,length:a.length),t))
        }
    }
    func apply(_ map:[String:String])->String {
        let s=NSMutableString(string:body.text)
        for (r,v) in items.reversed() {
            if let x=map[v],!x.isEmpty,x != v {s.replaceCharacters(in:r,with:body.html ? x.escaped:x)}
        }
        return s as String
    }
}
enum Issue:LocalizedError {
    case unsupported, model(String), empty
    var errorDescription:String? {
        switch self {
        case .unsupported:return "未找到可翻译正文，或邮件受保护、过大。"
        case .model(let code):return "请在系统设置 → 通用 → 语言与地区 → 翻译语言，下载 \(code) 和简体中文。"
        case .empty:return "未检测到可翻译的外语正文。"
        }
    }
}
func sourceLanguage(_ letter:Letter) throws -> Locale.Language {
    guard let best=letter.best else{throw Issue.unsupported}
    let sample=Segments(best).items.prefix(80).map{$0.1}.joined(separator:" ")
    guard !sample.isEmpty else{throw Issue.empty}
    let language=NLLanguageRecognizer.dominantLanguage(for:String(sample.prefix(3000))) ?? .english
    guard language != .simplifiedChinese && language != .traditionalChinese else{throw Issue.empty}
    return Locale.Language(identifier:language.rawValue)
}
// Fixed target and strategy. Never persist message text or reuse MIME containers.
private let phrases:NSCache<NSString,NSString> = {
    let cache=NSCache<NSString,NSString>()
    cache.countLimit=2048
    cache.totalCostLimit=2_000_000
    return cache
}()
func translate(_ letter:Letter, source:Locale.Language?=nil,
               checkPriority:() throws -> Void = {}) async throws -> [String:String] {
    let src=try source ?? sourceLanguage(letter),dst=Locale.Language(identifier:"zh-Hans")
    let visible=letter.parts.contains(where:{$0.html}) ? letter.parts.filter{$0.html} : letter.parts
    var seen=Set<String>()
    let list=visible.flatMap{Segments($0).items.map{$0.1}}.filter{seen.insert($0).inserted}
    guard list.count<=1200,list.reduce(0,{$0+$1.count})<120000 else{throw Issue.unsupported}
    let prefix=String(describing:src)+"\u{0}"
    var map=[String:String](),missing=[String]()
    for text in list {
        if let cached=phrases.object(forKey:(prefix+text) as NSString) {map[text]=cached as String}
        else {missing.append(text)}
    }
    guard !missing.isEmpty else {return map}
    try checkPriority()
    guard await LanguageAvailability(preferredStrategy:.highFidelity).status(from:src,to:dst) == .installed else{throw Issue.model(src.languageCode?.identifier ?? "源语言")}
    let session=TranslationSession(installedSource:src,target:dst,preferredStrategy:.highFidelity)
    // Keep the system queue short. A submitted batch may run even after cancellation.
    for start in stride(from:0,to:missing.count,by:2) {
        try Task.checkCancellation()
        try checkPriority()
        let requests=missing[start..<min(start+2,missing.count)].map{TranslationSession.Request(sourceText:$0)}
        for response in try await session.translations(from:requests) {
            let text=response.sourceText, result=response.targetText
            map[text]=result
            if !result.isEmpty {
                phrases.setObject(result as NSString,forKey:(prefix+text) as NSString,cost:prefix.utf8.count+text.utf8.count+result.utf8.count)
            }
        }
    }
    guard !map.isEmpty else{throw Issue.empty}
    return map
}
