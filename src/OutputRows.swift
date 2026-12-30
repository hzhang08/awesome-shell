import Foundation

// Owned by the PTY reader. Capture before rendering, never from visual rows.
final class OutputRows {
    private let prefix: Data
    private let fifo: String
    private var tail = Data()
    private var current: Data?
    private var previous = Data()
    private let replies = DispatchQueue(label:"shell.outputRows")
    private let cap = 512 * 1024

    init(nonce: String, folder: URL) {
        prefix = Data("\u{1b}]780;\(nonce):".utf8)
        fifo = folder.appendingPathComponent("lines").path
        mkfifo(fifo, 0o600)
    }

    func receive(_ chunk: Data) {
        tail.append(chunk)
        while let range = tail.range(of:prefix) {
            record(tail[..<range.lowerBound])
            tail.removeSubrange(tail.startIndex..<range.upperBound)
            if tail.count < 2 {
                tail = prefix + tail
                return
            }
            let code = tail.first!
            if tail[tail.startIndex+1] != 7 {continue}
            tail.removeFirst(2)
            switch code {
            case 66: current = Data() // B: preexec
            case 69: finish()        // E: precmd
            case 82: reply()         // R: interactive argument requested
            default: break
            }
        }
        // A PTY read can split a marker anywhere.
        var keep = min(prefix.count-1,tail.count)
        while keep>0 && !tail.suffix(keep).elementsEqual(prefix.prefix(keep)) {keep-=1}
        record(tail.dropLast(keep))
        tail = Data(tail.suffix(keep))
    }

    private func record(_ data: Data) {
        guard let count=current?.count else {return}
        if count+data.count>cap {current=nil;return}
        current?.append(data)
    }

    private func finish() {
        defer {current=nil}
        guard let bytes=current, !bytes.contains(0),
              var s=String(data:bytes,encoding:.utf8) else {return}
        // Ignore REPL sessions, full-screen applications and inline SGF payloads.
        if ["\u{1b}]777;","\u{1b}]779;","\u{1b}[?1049h","\u{1b}[?47h","\u{1b}[?1047h"].contains(where:s.contains) {return}
        func strip(_ pattern:String){
            s=s.replacingOccurrences(of:pattern,with:"",options:.regularExpression)
        }
        // zsh's PROMPT_SP draws a reverse-video % and a row of padding.
        strip(#"\x1b\[[0-9;]*m(?:\x1b\[[0-9;]*m)*[%#](?:\x1b\[[0-9;]*m)* +\r(?: +\r)?$"#)
        strip(#"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)"#)
        strip(#"\x1b\[[0-?]*[ -/]*[@-~]"#)
        s=s.replacingOccurrences(of:"\r\n",with:"\n")
        if s.contains("\u{1b}") || s.contains("\r") || s.contains("\u{8}") {return}
        if s.hasSuffix("\n"){s.removeLast()}
        if !s.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            previous=Data(s.utf8)
        }
    }

    private func reply(){
        // Only open a writer once the requesting widget has opened the reader.
        let fd=open(fifo,O_WRONLY | O_NONBLOCK | O_NOFOLLOW)
        guard fd>=0 else {return}
        var st=stat()
        guard fstat(fd,&st)==0,st.st_mode & S_IFMT == S_IFIFO else {close(fd);return}
        _=fcntl(fd,F_SETFL,0)
        _=fcntl(fd,F_SETNOSIGPIPE,1)
        var data=previous
        data.append(0)
        replies.async { [data] in
            defer {close(fd)}
            data.withUnsafeBytes { bytes in
                var i=0
                while i<bytes.count {
                    let n=write(fd,bytes.baseAddress!+i,bytes.count-i)
                    if n<0 && errno==EINTR {continue}
                    if n<=0 {break}
                    i+=n
                }
            }
        }
    }
}
