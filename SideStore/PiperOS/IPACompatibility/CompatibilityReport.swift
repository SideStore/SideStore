import Foundation

/// Mức độ của một mục kiểm tra: đạt ✓ / cảnh báo ⚠ / chặn ✗.
public enum CheckLevel: String, Codable, Equatable {
    case pass, warning, blocked
    public var symbol: String {
        switch self { case .pass: return "✓"; case .warning: return "⚠"; case .blocked: return "✗" }
    }
}

public struct CompatibilityCheck: Codable, Equatable {
    public let level: CheckLevel
    public let title: String
    public let detail: String
    public init(level: CheckLevel, title: String, detail: String) {
        self.level = level; self.title = title; self.detail = detail
    }
}

/// Thông tin thiết bị đích để đối chiếu. Mặc định: iPad Gen 9 của Phi.
public struct DeviceProfile: Equatable {
    public var osVersion: String          // ví dụ "27.4"
    public var deviceFamily: Int          // 1 = iPhone, 2 = iPad
    public var modelIdentifiers: [String] // ví dụ ["iPad12,1", "iPad12,2"]
    public var hasTelephony: Bool
    public var hasGPS: Bool
    public var installedSideloadedApps: Int
    public var appIDsUsedLast7Days: Int
    public var freeSpaceBytes: Int64

    public init(osVersion: String = "27.4", deviceFamily: Int = 2,
                modelIdentifiers: [String] = ["iPad12,1", "iPad12,2"],
                hasTelephony: Bool = false, hasGPS: Bool = false,
                installedSideloadedApps: Int = 1, appIDsUsedLast7Days: Int = 0,
                freeSpaceBytes: Int64 = 0) {
        self.osVersion = osVersion; self.deviceFamily = deviceFamily
        self.modelIdentifiers = modelIdentifiers; self.hasTelephony = hasTelephony
        self.hasGPS = hasGPS; self.installedSideloadedApps = installedSideloadedApps
        self.appIDsUsedLast7Days = appIDsUsedLast7Days; self.freeSpaceBytes = freeSpaceBytes
    }
}

public struct CompatibilityReport: Equatable {
    public var appName: String
    public var bundleID: String
    public var version: String
    public var checks: [CompatibilityCheck]
    public var extensionCount: Int

    public var isInstallable: Bool { !checks.contains { $0.level == .blocked } }
    public var hasWarnings: Bool { checks.contains { $0.level == .warning } }
    /// Số App ID sẽ tốn: 1 cho app chính + 1 cho mỗi extension.
    public var appIDCost: Int { 1 + extensionCount }

    public var summaryVietnamese: String {
        if !isInstallable { return "Không cài được trên máy này, xem các mục ✗ bên dưới." }
        if hasWarnings { return "Cài được, nhưng có cảnh báo ⚠ cần đọc trước." }
        return "Tương thích tốt với máy của bạn."
    }
}

/// So sánh phiên bản dạng "27.4" / "15.0.1" theo từng thành phần số. Logic thuần, test được.
public enum VersionCompare {
    public static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }
    public static func isAtMost(_ version: String, _ limit: String) -> Bool {
        compare(version, limit) != .orderedDescending
    }
}
