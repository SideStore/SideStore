import XCTest
@testable import PiperIPACompat

final class PiperIPACompatTests: XCTestCase {
    // Dựng Mach-O arm64 tối thiểu: header 32 byte + LC_ENCRYPTION_INFO_64.
    func makeArm64MachO(cryptID: UInt32) -> Data {
        var d = Data(count: 32 + 24)
        func put32(_ v: UInt32, _ off: Int) {
            d[off] = UInt8(v & 0xFF); d[off + 1] = UInt8((v >> 8) & 0xFF)
            d[off + 2] = UInt8((v >> 16) & 0xFF); d[off + 3] = UInt8((v >> 24) & 0xFF)
        }
        put32(0xFEED_FACF, 0)       // MH_MAGIC_64
        put32(0x0100_000C, 4)       // CPU_TYPE_ARM64
        put32(0, 8)                 // subtype arm64
        put32(1, 16)                // ncmds
        put32(0x2C, 32)             // LC_ENCRYPTION_INFO_64
        put32(24, 36)               // cmdsize
        put32(cryptID, 32 + 16)     // cryptid
        return d
    }

    func basePlist() -> [String: Any] {
        ["CFBundleDisplayName": "App Mẫu", "CFBundleIdentifier": "com.example.app",
         "CFBundleShortVersionString": "1.0", "MinimumOSVersion": "15.0",
         "UIDeviceFamily": [1, 2], "DTPlatformName": "iphoneos",
         "CFBundleExecutable": "App"]
    }

    func testVersionCompare() {
        XCTAssertTrue(VersionCompare.isAtMost("15.0", "27.4"))
        XCTAssertTrue(VersionCompare.isAtMost("27.4", "27.4"))
        XCTAssertFalse(VersionCompare.isAtMost("28.0", "27.4"))
        XCTAssertFalse(VersionCompare.isAtMost("27.4.1", "27.4"))
    }

    func testMachOArm64CryptID() {
        XCTAssertEqual(MachOInspector.inspect(makeArm64MachO(cryptID: 0))?.arm64CryptID, 0)
        XCTAssertEqual(MachOInspector.inspect(makeArm64MachO(cryptID: 1))?.arm64CryptID, 1)
        XCTAssertTrue(MachOInspector.inspect(makeArm64MachO(cryptID: 0))?.hasArm64 == true)
        XCTAssertNil(MachOInspector.inspect(Data([1, 2, 3, 4])))
    }

    func testGoodAppInstallable() {
        let r = IPACompatibilityChecker.check(infoPlist: basePlist(),
                                              executableData: makeArm64MachO(cryptID: 0),
                                              extensionCount: 0, hasWatchApp: false,
                                              entitlements: nil, device: DeviceProfile())
        XCTAssertTrue(r.isInstallable)
    }

    func testBlockedCases() {
        var p = basePlist(); p["MinimumOSVersion"] = "99.0"
        XCTAssertFalse(IPACompatibilityChecker.check(infoPlist: p, executableData: makeArm64MachO(cryptID: 0),
                                                     extensionCount: 0, hasWatchApp: false,
                                                     entitlements: nil, device: DeviceProfile()).isInstallable)
        // FairPlay chưa giải mã
        XCTAssertFalse(IPACompatibilityChecker.check(infoPlist: basePlist(), executableData: makeArm64MachO(cryptID: 1),
                                                     extensionCount: 0, hasWatchApp: false,
                                                     entitlements: nil, device: DeviceProfile()).isInstallable)
        // Hết suất 3 app
        var dev = DeviceProfile(); dev.installedSideloadedApps = 3
        XCTAssertFalse(IPACompatibilityChecker.check(infoPlist: basePlist(), executableData: makeArm64MachO(cryptID: 0),
                                                     extensionCount: 0, hasWatchApp: false,
                                                     entitlements: nil, device: dev).isInstallable)
        // Entitlement riêng tư (app jailbreak)
        XCTAssertFalse(IPACompatibilityChecker.check(infoPlist: basePlist(), executableData: makeArm64MachO(cryptID: 0),
                                                     extensionCount: 0, hasWatchApp: false,
                                                     entitlements: ["com.apple.private.foo": true],
                                                     device: DeviceProfile()).isInstallable)
    }

    func testWarnings() {
        var p = basePlist(); p["UIDeviceFamily"] = [1] // iPhone-only trên iPad
        let r = IPACompatibilityChecker.check(infoPlist: p, executableData: makeArm64MachO(cryptID: 0),
                                              extensionCount: 1, hasWatchApp: true,
                                              entitlements: ["aps-environment": "production"],
                                              device: DeviceProfile())
        XCTAssertTrue(r.isInstallable)
        XCTAssertTrue(r.hasWarnings)
        XCTAssertEqual(r.appIDCost, 2)
    }
}
