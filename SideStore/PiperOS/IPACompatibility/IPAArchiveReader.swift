import Foundation
#if canImport(Compression)
import Compression
#endif

/// Đọc IPA (zip) tối thiểu: liệt kê mục trong central directory, trích xuất
/// Info.plist, binary chính và đếm extension mà không giải nén toàn bộ.
/// Hỗ trợ nén stored (0) và deflate (8, qua Compression trên Apple platforms).
/// TODO khi tích hợp vào fork: nếu SideStore đã có ZIPFoundation/minizip thì
/// thay lớp này bằng thư viện sẵn có, giữ nguyên IPACompatibilityChecker.
public struct IPAContents {
    public var infoPlist: [String: Any]
    public var executableData: Data?
    public var extensionCount: Int
    public var hasWatchApp: Bool
    public var uncompressedSize: Int64
}

public enum IPAArchiveError: Error {
    case notAZip, appBundleNotFound, infoPlistUnreadable, unsupportedCompression(UInt16)
}

public enum IPAArchiveReader {
    struct Entry { var name: String; var method: UInt16; var compressedSize: Int
                   var uncompressedSize: Int; var localHeaderOffset: Int }

    public static func read(ipaData: Data) throws -> IPAContents {
        let entries = try centralDirectory(ipaData)
        guard let plistEntry = entries.first(where: {
            $0.name.hasPrefix("Payload/") && $0.name.hasSuffix(".app/Info.plist")
                && $0.name.split(separator: "/").count == 3
        }) else { throw IPAArchiveError.appBundleNotFound }
        let appPrefix = String(plistEntry.name.dropLast("Info.plist".count))
        let plistData = try extract(plistEntry, from: ipaData)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil),
              let dict = plist as? [String: Any] else { throw IPAArchiveError.infoPlistUnreadable }

        var executable: Data? = nil
        if let exeName = dict["CFBundleExecutable"] as? String,
           let exeEntry = entries.first(where: { $0.name == appPrefix + exeName }) {
            executable = try? extract(exeEntry, from: ipaData)
        }
        let extensions = Set(entries.compactMap { e -> String? in
            guard e.name.hasPrefix(appPrefix + "PlugIns/"), e.name.contains(".appex/") else { return nil }
            return e.name.components(separatedBy: ".appex/").first
        }).count
        let hasWatch = entries.contains { $0.name.hasPrefix(appPrefix + "Watch/") && $0.name.contains(".app/") }
        return IPAContents(infoPlist: dict, executableData: executable, extensionCount: extensions,
                           hasWatchApp: hasWatch,
                           uncompressedSize: entries.reduce(0) { $0 + Int64($1.uncompressedSize) })
    }

    // MARK: - Zip tối thiểu

    static func centralDirectory(_ d: Data) throws -> [Entry] {
        // Tìm End Of Central Directory (chữ ký PK\x05\x06) từ cuối file.
        guard d.count >= 22 else { throw IPAArchiveError.notAZip }
        var eocd: Int? = nil
        let scanStart = max(0, d.count - 22 - 65536)
        var i = d.count - 22
        while i >= scanStart {
            if d[d.startIndex + i] == 0x50, d[d.startIndex + i + 1] == 0x4B,
               d[d.startIndex + i + 2] == 0x05, d[d.startIndex + i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard let eocdPos = eocd else { throw IPAArchiveError.notAZip }
        func u16(_ off: Int) -> Int { Int(d[d.startIndex + off]) | Int(d[d.startIndex + off + 1]) << 8 }
        func u32(_ off: Int) -> Int { u16(off) | u16(off + 2) << 16 }
        let count = u16(eocdPos + 10)
        var cursor = u32(eocdPos + 16)
        var entries: [Entry] = []
        for _ in 0..<count {
            guard cursor + 46 <= d.count, u32(cursor) == 0x0201_4B50 else { break }
            let method = UInt16(u16(cursor + 10))
            let comp = u32(cursor + 20), uncomp = u32(cursor + 24)
            let nameLen = u16(cursor + 28), extraLen = u16(cursor + 30), commentLen = u16(cursor + 32)
            let localOff = u32(cursor + 42)
            let nameData = d[d.startIndex + cursor + 46 ..< d.startIndex + cursor + 46 + nameLen]
            entries.append(Entry(name: String(decoding: nameData, as: UTF8.self), method: method,
                                 compressedSize: comp, uncompressedSize: uncomp, localHeaderOffset: localOff))
            cursor += 46 + nameLen + extraLen + commentLen
        }
        return entries
    }

    static func extract(_ entry: Entry, from d: Data) throws -> Data {
        let off = entry.localHeaderOffset
        func u16(_ o: Int) -> Int { Int(d[d.startIndex + o]) | Int(d[d.startIndex + o + 1]) << 8 }
        guard off + 30 <= d.count else { throw IPAArchiveError.notAZip }
        let dataStart = off + 30 + u16(off + 26) + u16(off + 28)
        let raw = Data(d[d.startIndex + dataStart ..< d.startIndex + dataStart + entry.compressedSize])
        switch entry.method {
        case 0: return raw
        case 8:
            #if canImport(Compression)
            var out = Data(count: entry.uncompressedSize)
            let written = out.withUnsafeMutableBytes { dst in
                raw.withUnsafeBytes { src in
                    compression_decode_buffer(dst.baseAddress!.assumingMemoryBound(to: UInt8.self),
                                              entry.uncompressedSize,
                                              src.baseAddress!.assumingMemoryBound(to: UInt8.self),
                                              raw.count, nil, COMPRESSION_ZLIB)
                }
            }
            guard written == entry.uncompressedSize else { throw IPAArchiveError.notAZip }
            return out
            #else
            throw IPAArchiveError.unsupportedCompression(entry.method)
            #endif
        default: throw IPAArchiveError.unsupportedCompression(entry.method)
        }
    }
}
