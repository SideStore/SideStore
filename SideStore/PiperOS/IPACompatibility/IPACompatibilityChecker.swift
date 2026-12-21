import Foundation

/// Kiểm tra tương thích IPA theo thiết kế RESEARCH.md mục 4.
/// Đầu vào là dữ liệu đã đọc sẵn (Info.plist dạng dictionary, binary Mach-O chính,
/// entitlement gốc nếu lấy được) để logic thuần và test được không cần file IPA thật.
/// Lớp đọc zip nằm ở IPAArchiveReader; điểm móc trong fork: sau VerifyAppOperation,
/// trước FetchProvisioningProfilesOperation để IPA không tương thích không đốt App ID.
public enum IPACompatibilityChecker {

    /// Entitlement tài khoản Apple ID miễn phí không cấp được.
    static let freeAccountDeniedEntitlements: [(prefix: String, label: String)] = [
        ("aps-environment", "thông báo đẩy (push)"),
        ("com.apple.developer.icloud-", "iCloud"),
        ("com.apple.developer.networking.vpn", "VPN/NetworkExtension"),
        ("com.apple.developer.nfc", "NFC"),
        ("com.apple.developer.carplay", "CarPlay"),
        ("com.apple.developer.in-app-payments", "Apple Pay"),
    ]

    public static func check(infoPlist: [String: Any],
                             executableData: Data?,
                             extensionCount: Int,
                             hasWatchApp: Bool,
                             entitlements: [String: Any]?,
                             device: DeviceProfile) -> CompatibilityReport {
        var checks: [CompatibilityCheck] = []
        let name = (infoPlist["CFBundleDisplayName"] as? String)
            ?? (infoPlist["CFBundleName"] as? String) ?? "Ứng dụng"
        let bundleID = infoPlist["CFBundleIdentifier"] as? String ?? ""
        let version = infoPlist["CFBundleShortVersionString"] as? String ?? "?"

        // 1. Nền tảng Simulator
        if let platform = infoPlist["DTPlatformName"] as? String, platform.contains("simulator") {
            checks.append(.init(level: .blocked, title: "Bản Simulator",
                                detail: "IPA này build cho máy ảo Simulator, không cài được trên máy thật."))
        }

        // 2. Phiên bản iOS tối thiểu
        if let minOS = infoPlist["MinimumOSVersion"] as? String {
            if VersionCompare.isAtMost(minOS, device.osVersion) {
                checks.append(.init(level: .pass, title: "Phiên bản hệ điều hành",
                                    detail: "Cần iOS \(minOS) trở lên, máy đang chạy \(device.osVersion)."))
            } else {
                checks.append(.init(level: .blocked, title: "Phiên bản hệ điều hành",
                                    detail: "App cần iOS \(minOS) trở lên, máy đang chạy \(device.osVersion)."))
            }
        }

        // 3. Loại thiết bị
        let families = (infoPlist["UIDeviceFamily"] as? [Int]) ?? []
        if families.contains(device.deviceFamily) {
            checks.append(.init(level: .pass, title: "Loại thiết bị",
                                detail: device.deviceFamily == 2 ? "Có bản tối ưu cho iPad." : "Có bản tối ưu cho iPhone."))
        } else if families.contains(1) || families.contains(2) {
            checks.append(.init(level: .warning, title: "Loại thiết bị",
                                detail: device.deviceFamily == 2
                                    ? "App chỉ có bản iPhone, cài lên iPad sẽ chạy dạng phóng to."
                                    : "App chỉ có bản iPad, không tối ưu cho iPhone."))
        } else if !families.isEmpty {
            checks.append(.init(level: .blocked, title: "Loại thiết bị",
                                detail: "App không dành cho iPhone/iPad (chỉ Watch/TV)."))
        }

        // 4. Danh sách model cụ thể
        if let supported = infoPlist["UISupportedDevices"] as? [String], !supported.isEmpty,
           !supported.contains(where: { device.modelIdentifiers.contains($0) }) {
            checks.append(.init(level: .blocked, title: "Model máy",
                                detail: "App giới hạn model cụ thể và máy này không nằm trong danh sách."))
        }

        // 5. Phần cứng bắt buộc
        let caps = requiredCapabilities(infoPlist)
        if caps.contains("telephony") && !device.hasTelephony {
            checks.append(.init(level: .blocked, title: "Phần cứng",
                                detail: "App đòi chức năng điện thoại, máy này không có."))
        }
        if caps.contains("gps") && !device.hasGPS {
            checks.append(.init(level: .warning, title: "Định vị GPS",
                                detail: "App đòi GPS thật, máy Wi-Fi chỉ định vị qua mạng nên có thể sai lệch."))
        }

        // 6. Kiến trúc + FairPlay từ Mach-O
        if let data = executableData, let macho = MachOInspector.inspect(data) {
            if macho.isSimulatorOnly {
                checks.append(.init(level: .blocked, title: "Kiến trúc chip",
                                    detail: "Binary chỉ có bản Simulator (\(macho.architectures.joined(separator: ", ")))."))
            } else if macho.is32BitOnly {
                checks.append(.init(level: .blocked, title: "Kiến trúc chip",
                                    detail: "App 32-bit đời cũ, iPadOS hiện đại không chạy được."))
            } else if macho.hasArm64 {
                checks.append(.init(level: .pass, title: "Kiến trúc chip",
                                    detail: "Có bản arm64 khớp chip của máy."))
            } else {
                checks.append(.init(level: .blocked, title: "Kiến trúc chip",
                                    detail: "Không có bản arm64 cho chip của máy."))
            }
            if macho.arm64CryptID == 1 {
                checks.append(.init(level: .blocked, title: "Mã hoá FairPlay",
                                    detail: "IPA chưa giải mã (cryptid = 1), ký lại xong cũng không mở được. Cần bản IPA đã giải mã."))
            } else if macho.arm64CryptID == 0 {
                checks.append(.init(level: .pass, title: "Mã hoá FairPlay",
                                    detail: "Binary đã giải mã, ký lại được."))
            }
        } else {
            checks.append(.init(level: .warning, title: "Kiến trúc chip",
                                detail: "Không đọc được binary chính để kiểm tra kiến trúc."))
        }

        // 7. Extension tốn App ID + Watch app
        let cost = 1 + extensionCount
        if extensionCount > 0 {
            checks.append(.init(level: .warning, title: "App extension",
                                detail: "Có \(extensionCount) extension, tổng tốn \(cost) App ID trong hạn 10 App ID/7 ngày."))
        }
        if hasWatchApp {
            checks.append(.init(level: .warning, title: "App Apple Watch",
                                detail: "IPA kèm app Watch, phần này sẽ bị gỡ khi ký."))
        }
        if device.appIDsUsedLast7Days + cost > 10 {
            checks.append(.init(level: .blocked, title: "Hạn App ID",
                                detail: "Đã dùng \(device.appIDsUsedLast7Days)/10 App ID trong 7 ngày, app này cần thêm \(cost). Phải chờ hạn cũ hết."))
        }

        // 8. Suất 3 app sideload
        if device.installedSideloadedApps >= 3 {
            checks.append(.init(level: .blocked, title: "Suất ứng dụng",
                                detail: "Đã đủ 3 app ký bằng Apple ID miễn phí, gỡ một app trước khi cài thêm."))
        }

        // 9. Entitlement tài khoản miễn phí không cấp được
        if let ent = entitlements {
            for (prefix, label) in freeAccountDeniedEntitlements
            where ent.keys.contains(where: { $0.hasPrefix(prefix) }) {
                checks.append(.init(level: .warning, title: "Quyền \(label)",
                                    detail: "App đòi \(label), Apple ID miễn phí không cấp được nên tính năng này sẽ mất hoặc cài lỗi."))
            }
            let privateKeys = ent.keys.filter { $0.hasPrefix("com.apple.private.") }
            if !privateKeys.isEmpty {
                checks.append(.init(level: .blocked, title: "Quyền riêng tư của hệ thống",
                                    detail: "App dùng entitlement riêng tư, thường là app cho máy jailbreak. Cài thường nhiều khả năng không chạy."))
            }
        }

        return CompatibilityReport(appName: name, bundleID: bundleID, version: version,
                                   checks: checks, extensionCount: extensionCount)
    }

    static func requiredCapabilities(_ plist: [String: Any]) -> Set<String> {
        if let arr = plist["UIRequiredDeviceCapabilities"] as? [String] { return Set(arr) }
        if let dict = plist["UIRequiredDeviceCapabilities"] as? [String: Bool] {
            return Set(dict.filter { $0.value }.keys)
        }
        return []
    }
}
