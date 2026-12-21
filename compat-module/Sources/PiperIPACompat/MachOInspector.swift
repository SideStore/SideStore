import Foundation

/// Đọc header Mach-O (fat/thin) để biết kiến trúc và trạng thái mã hoá FairPlay.
/// Logic thuần trên Data, không phụ thuộc nền tảng, test được bằng dữ liệu tổng hợp.
public struct MachOInfo: Equatable {
    public var architectures: [String] = []
    /// cryptid của slice arm64 (nil nếu không có LC_ENCRYPTION_INFO_64). 1 = còn mã hoá FairPlay.
    public var arm64CryptID: UInt32? = nil
    public var isSimulatorOnly: Bool {
        !architectures.isEmpty && architectures.allSatisfy { $0 == "x86_64" || $0 == "i386" }
    }
    public var hasArm64: Bool { architectures.contains("arm64") || architectures.contains("arm64e") }
    public var is32BitOnly: Bool {
        !architectures.isEmpty && architectures.allSatisfy { $0.hasPrefix("armv") || $0 == "i386" }
    }
}

public enum MachOInspector {
    // CPU type/subtype theo <mach/machine.h>
    private static func archName(cpuType: UInt32, cpuSubtype: UInt32) -> String {
        switch cpuType {
        case 0x0100_000C: return (cpuSubtype & 0x00FF_FFFF) == 2 ? "arm64e" : "arm64" // CPU_TYPE_ARM64
        case 12: return "armv\((cpuSubtype & 0x00FF_FFFF))"                            // CPU_TYPE_ARM
        case 0x0100_0007: return "x86_64"                                              // CPU_TYPE_X86_64
        case 7: return "i386"                                                          // CPU_TYPE_I386
        default: return "cpu-\(cpuType)"
        }
    }

    private static func u32(_ d: Data, _ off: Int, bigEndian: Bool) -> UInt32? {
        guard off >= 0, off + 4 <= d.count else { return nil }
        let b = [UInt8](d[d.startIndex + off ..< d.startIndex + off + 4])
        return bigEndian
            ? UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3])
            : UInt32(b[3]) << 24 | UInt32(b[2]) << 16 | UInt32(b[1]) << 8 | UInt32(b[0])
    }

    /// Phân tích một binary Mach-O. Trả nil nếu không phải Mach-O.
    public static func inspect(_ data: Data) -> MachOInfo? {
        guard data.count >= 4, let magic = u32(data, 0, bigEndian: false) else { return nil }
        var info = MachOInfo()
        switch magic {
        case 0xBEBA_FECA, 0xCAFE_BABE: // FAT_MAGIC (big-endian fields) / FAT_CIGAM
            let be = magic == 0xBEBA_FECA ? false : true
            // Đọc theo đúng endian của fat header: magic lưu big-endian trên đĩa.
            let nfat = u32(data, 4, bigEndian: true) ?? 0
            _ = be
            guard nfat > 0, nfat < 32 else { return nil }
            for i in 0..<Int(nfat) {
                let base = 8 + i * 20 // fat_arch: cputype, cpusubtype, offset, size, align
                guard let cpu = u32(data, base, bigEndian: true),
                      let sub = u32(data, base + 4, bigEndian: true),
                      let off = u32(data, base + 8, bigEndian: true) else { continue }
                let name = archName(cpuType: cpu, cpuSubtype: sub)
                info.architectures.append(name)
                if name.hasPrefix("arm64") {
                    info.arm64CryptID = cryptID(in: data, sliceOffset: Int(off))
                }
            }
            return info
        case 0xFEED_FACF, 0xCFFA_EDFE, 0xFEED_FACE, 0xCEFA_EDFE: // thin 64/32
            let is64 = magic == 0xFEED_FACF || magic == 0xCFFA_EDFE
            let be = magic == 0xCFFA_EDFE || magic == 0xCEFA_EDFE
            guard let cpu = u32(data, 4, bigEndian: be),
                  let sub = u32(data, 8, bigEndian: be) else { return nil }
            let name = archName(cpuType: cpu, cpuSubtype: sub)
            info.architectures = [name]
            if name.hasPrefix("arm64") { info.arm64CryptID = cryptID(in: data, sliceOffset: 0, is64: is64, bigEndian: be) }
            return info
        default:
            return nil
        }
    }

    /// Tìm LC_ENCRYPTION_INFO (0x21) / LC_ENCRYPTION_INFO_64 (0x2C) trong load commands của slice.
    private static func cryptID(in data: Data, sliceOffset: Int, is64: Bool = true, bigEndian: Bool = false) -> UInt32? {
        guard let magic = u32(data, sliceOffset, bigEndian: bigEndian) else { return nil }
        let sliceIs64 = magic == 0xFEED_FACF || magic == 0xCFFA_EDFE || is64
        let headerSize = sliceIs64 ? 32 : 28
        // ncmds nằm ở offset 16 trong mach_header(_64)
        guard let ncmds = u32(data, sliceOffset + 16, bigEndian: bigEndian), ncmds < 512 else { return nil }
        var cursor = sliceOffset + headerSize
        for _ in 0..<Int(ncmds) {
            guard let cmd = u32(data, cursor, bigEndian: bigEndian),
                  let cmdSize = u32(data, cursor + 4, bigEndian: bigEndian), cmdSize >= 8 else { return nil }
            if cmd == 0x2C || cmd == 0x21 { // LC_ENCRYPTION_INFO_64 / _INFO: cmd, cmdsize, cryptoff, cryptsize, cryptid
                return u32(data, cursor + 16, bigEndian: bigEndian)
            }
            cursor += Int(cmdSize)
        }
        return nil
    }
}
