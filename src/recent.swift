import Foundation
import CoreServices

func warn(_ text:String) { FileHandle.standardError.write(Data(("recent: "+text+"\n").utf8)) }
func usage(_ code:Int32) -> Never {
    print("""
    recent [N | -n N] [扩展名] [--time | -0] [--scan [目录]]
    默认快查全机 Spotlight 和常用目录，输出最近 20 个文件的绝对路径。
    recent pdf 或 recent 1 .PDF 查最新一个，recent 5 sgf 查最新五个。
    --time 显示本地时间及排序依据。-0 用 NUL 分隔原始路径。
    --scan 增加本地磁盘遍历，可能较慢且受权限限制。指定目录时仅递归该目录。
    """)
    exit(code)
}
var limit=20, timed=false, nul=false, scan=false, root:URL?
var suffix:String?, explicitCount=false
var args=Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    var arg=args.removeFirst()
    switch arg {
    case "-h","--help": usage(0)
    case "--time": timed=true
    case "-0","--null": nul=true
    case "--scan":
        scan=true
        if let next=args.first,!next.hasPrefix("-"),Int(next)==nil {
            root=URL(fileURLWithPath:(args.removeFirst() as NSString).expandingTildeInPath).standardizedFileURL
        }
    default:
        let countFlag=["-n","--limit"].contains(arg)
        if countFlag && !args.isEmpty { arg=args.removeFirst() }
        if let n=Int(arg) {
            guard (1...10000).contains(n) else { usage(2) }
            limit=n
            explicitCount=true
        } else {
            if arg.hasPrefix(".") {arg.removeFirst()}
            guard !countFlag, suffix==nil, !arg.isEmpty,
                  arg.allSatisfy({$0.isLetter || $0.isNumber || "_+-".contains($0)}),
                  !arg.hasPrefix("-") else {usage(2)}
            suffix=arg.lowercased()
        }
    }
}
if suffix != nil && !explicitCount { limit=1 }
if timed && nul { usage(2) }
let fm=FileManager.default
let keys:Set<URLResourceKey>=[.isRegularFileKey,.isSymbolicLinkKey,.isDirectoryKey,
    .contentModificationDateKey,.creationDateKey,.addedToDirectoryDateKey]
struct Hit {
    let path:String
    let date:Date
    let why:String
}
var hits=[String:Hit]()
var denied=0
func newer(_ a:Hit,_ b:Hit)->Bool { a.date == b.date ? a.path < b.path : a.date > b.date }
func trim() {
    hits=Dictionary(uniqueKeysWithValues:hits.values.sorted(by:newer).prefix(limit).map{($0.path,$0)})
}
// Some download agents preserve both the original modification and creation dates.
func downloadDate(_ path:String)->Date? {
    let attr="com.apple.metadata:kMDItemDownloadedDate"
    var bytes=[UInt8](repeating:0,count:1024)
    let count=getxattr(path,attr,&bytes,1024,0,XATTR_NOFOLLOW)
    if count>0,let plist=try? PropertyListSerialization.propertyList(from:Data(bytes.prefix(count)),format:nil) {
        return (plist as? [Date])?.max() ?? (plist as? Date)
    }
    return nil
}
func collect(_ url:URL, indexed:Bool=false) {
    if let ext=suffix, url.pathExtension.lowercased() != ext { return }
    guard let v=try? url.resourceValues(forKeys:keys) else { denied+=1; return }
    guard v.isRegularFile==true,v.isSymbolicLink != true else { return }
    let path=url.path
    var date=v.contentModificationDate ?? .distantPast, why="修改"
    func update(_ value:Date?,_ kind:String) {
        if let value=value,value>date { date=value;why=kind }
    }
    update(v.creationDate,"创建")
    update(v.addedToDirectoryDate,"加入")
    update(downloadDate(path),"下载")
    if indexed,let item=MDItemCreate(nil,path as CFString) {
        let dates=MDItemCopyAttribute(item,kMDItemDownloadedDate)
        update((dates as? [Date])?.max() ?? (dates as? Date),"下载")
        update(MDItemCopyAttribute(item,kMDItemDateAdded) as? Date,"加入")
    }
    if let old=hits[path],old.date>=date {return}
    hits[path]=Hit(path:path,date:date,why:why)
    if hits.count>=max(1024,limit*2){trim()}
}

func spotlight(_ seconds:Int)->Bool {
    let task=Process(), pipe=Pipe()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/mdfind")
    let attrs=["kMDItemFSContentChangeDate","kMDItemDateAdded","kMDItemDownloadedDate","kMDItemFSCreationDate"]
    let dates=attrs.map{"\($0) >= $time.now(-\(seconds))"}.joined(separator:" || ")
    var query=dates
    if let ext=suffix {
        let name="kMDItemFSName == \"*.\(ext)\"c"
        query=seconds==0 ? name : "(\(dates)) && \(name)"
    }
    task.arguments=["-0",query]
    task.standardOutput=pipe
    task.standardError=FileHandle.nullDevice
    do { try task.run() } catch {return false}
    let data=pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationStatus==0 else {return false}
    for bytes in data.split(separator:0) {
        autoreleasepool {
            let path=String(decoding:bytes,as:UTF8.self)
            collect(URL(fileURLWithPath:path),indexed:true)
        }
    }
    return true
}
if root==nil {
    let home=fm.homeDirectoryForCurrentUser
    let dirs=[home,URL(fileURLWithPath:fm.currentDirectoryPath)] +
        ["Downloads","Desktop","Documents"].map{home.appendingPathComponent($0)}
    for dir in Set(dirs) {
        guard let urls=try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:Array(keys)) else {
            denied+=1;continue
        }
        for url in urls {collect(url)}
    }
    let windows = suffix == nil ? [900,21600,604800] : [900,21600,604800,0]
    for seconds in windows {
        if !spotlight(seconds) {warn("Spotlight 不可用，结果可能不完整");break}
        if hits.values.filter({$0.date >= Date(timeIntervalSinceNow: -Double(seconds))}).count>=limit {break}
    }
}
if scan {
    let start=root ?? URL(fileURLWithPath:"/")
    guard (try? start.resourceValues(forKeys:[.isDirectoryKey]))?.isDirectory==true else {
        warn("扫描目录无效或不可访问");exit(2)
    }
    let skip:Set<String>=["/dev","/net","/Network","/System/Volumes/Data"]
    let remote=Set((fm.mountedVolumeURLs(includingResourceValuesForKeys:[.volumeIsLocalKey]) ?? [])
        .filter{(try? $0.resourceValues(forKeys:[.volumeIsLocalKey]))?.volumeIsLocal==false}.map{$0.path})
    guard let iter=fm.enumerator(at:start,includingPropertiesForKeys:Array(keys),options:[],
        errorHandler:{_,_ in denied+=1;return true}) else {warn("无法遍历");exit(1)}
    while let file=iter.nextObject() as? URL {
        autoreleasepool {
            if root==nil && (skip.contains(file.path) || remote.contains(file.path)) { iter.skipDescendants();return }
            collect(file)
        }
    }
}
if denied>0 {warn("有 \(denied) 项不可访问或已变化，结果可能不完整")}
let format=DateFormatter()
format.dateFormat="yyyy-MM-dd HH:mm:ss"
for hit in hits.values.sorted(by:newer).prefix(limit) {
    if nul {FileHandle.standardOutput.write(Data((hit.path+"\0").utf8))}
    else {
        let safe=hit.path.components(separatedBy:.controlCharacters).joined(separator:"�")
        print((timed ? format.string(from:hit.date)+" "+hit.why+"  " : "")+safe)
    }
}
