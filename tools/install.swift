import Foundation
let src = CommandLine.arguments[1], dst = CommandLine.arguments[2]
if FileManager.default.fileExists(atPath:dst) {
    guard renamex_np(src, dst, UInt32(RENAME_SWAP)) == 0 else {
        perror("renamex_np")
        exit(1)
    }
} else {
    try FileManager.default.moveItem(atPath:src, toPath:dst)
}
