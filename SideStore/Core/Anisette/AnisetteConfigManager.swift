//  AnisetteConfigManager.swift
//  SideStore
//
//  Created by Magesh K on 31/7/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import AnisetteKit
import SideSign

public enum AnisetteEnvironmentPreset: String, CaseIterable, Identifiable, Sendable {
    case macOS26Xcode26
    case macOS27iLoader
    case legacyMacOS1012

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .macOS26Xcode26:
            return "macOS 26.6 / Xcode 26 (Recommended)"
        case .macOS27iLoader:
            return "macOS 27.2 / iLoader"
        case .legacyMacOS1012:
            return "Legacy macOS 10.12 (Sierra)"
        }
    }

    public var subtitle: String {
        switch self {
        case .macOS26Xcode26:
            return "MacBookPro18,3 · Mac OS X 26.6 · \(serialNumber)"
        case .macOS27iLoader:
            return "MacBookPro17,1 · Mac OS X 27.2.1 · \(serialNumber)"
        case .legacyMacOS1012:
            return "MacBookPro13,3 · Mac OS X 10.12.6 · \(serialNumber)"
        }
    }

    public var clientInfo: String {
        switch self {
        case .macOS26Xcode26:
            return AppConstants.Anisette.defaultClientInfo
        case .macOS27iLoader:
            return "<MacBookPro17,1> <Mac OS X;27.2.1;26B131> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"
        case .legacyMacOS1012:
            return "<MacBookPro13,3> <Mac OS X;10.12.6;16G29> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"
        }
    }

    public var userAgent: String {
        switch self {
        case .macOS26Xcode26:
            return AppConstants.Anisette.defaultUserAgent
        case .macOS27iLoader:
            return "akd/1.0 CFNetwork/3896.200.61 Darwin/27.2.0"
        case .legacyMacOS1012:
            return "akd/1.0 CFNetwork/811.5.4 Darwin/16.7.0"
        }
    }

    public var serialNumber: String {
        AppConstants.Anisette.defaultDeviceSerialNumber
    }

    public var xcodeVersion: String {
        switch self {
        case .macOS26Xcode26, .legacyMacOS1012:
            return "26.0 (26A242)"
        case .macOS27iLoader:
            return "27.0 (27A5218g)"
        }
    }

    public static func matching(clientInfo: String, userAgent: String, serialNumber: String?) -> AnisetteEnvironmentPreset? {
        let normalizedClientInfo = AnisetteConfigManager.sanitizeClientInfo(clientInfo.trimmingCharacters(in: .whitespacesAndNewlines))
        let normalizedUserAgent = userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSerial = AnisetteConfigManager.resolvedSerialNumber(serialNumber)
        return allCases.first { preset in
            preset.clientInfo == normalizedClientInfo
                && preset.userAgent == normalizedUserAgent
                && preset.serialNumber == normalizedSerial
        }
    }
}

public struct AnisetteConfig: Codable, Equatable {
    public var clientInfo: String
    public var userAgent: String
    public var customDeviceID: String?
    public var customLocalUserID: String?
    public var customLocale: String?
    public var customTimeZone: String?
    public var customXcodeVersion: String?
    public var customSerialNumber: String?
    public var customRoutingInfo: String?
    
    public init(
        clientInfo: String,
        userAgent: String,
        customDeviceID: String? = nil,
        customLocalUserID: String? = nil,
        customLocale: String? = nil,
        customTimeZone: String? = nil,
        customXcodeVersion: String? = nil,
        customSerialNumber: String? = nil,
        customRoutingInfo: String? = nil
    ) {
        self.clientInfo = clientInfo
        self.userAgent = userAgent
        self.customDeviceID = customDeviceID
        self.customLocalUserID = customLocalUserID
        self.customLocale = customLocale
        self.customTimeZone = customTimeZone
        self.customXcodeVersion = customXcodeVersion
        self.customSerialNumber = customSerialNumber
        self.customRoutingInfo = customRoutingInfo
    }
}

public actor AnisetteConfigManager {
    public static let shared = AnisetteConfigManager()
    
    public nonisolated var anisetteIdentifier: String? {
        get { Keychain.shared.identifier }
        set { Keychain.shared.identifier = newValue }
    }
    
    public nonisolated var anisetteAdiBlob: String? {
        get { Keychain.shared.adiPb }
        set { Keychain.shared.adiPb = newValue }
    }
    
    public func resolveDeviceIdentifier() -> UUID {
        if let storedId = anisetteIdentifier, !storedId.isEmpty {
            if let parsed = UUID(uuidString: storedId) {
                return parsed
            }
            if let data = Data(base64Encoded: storedId), data.count == 16 {
                let uuid = data.withUnsafeBytes { UUID(uuid: $0.load(as: uuid_t.self)) }
                return uuid
            }
        }
        let generated = UUID()
        anisetteIdentifier = generated.uuidString
        return generated
    }
    
    private nonisolated var configFileURL: URL {
        let libraryDirectory = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return libraryDirectory.appendingPathComponent("anisette-config.json")
    }
    
    private nonisolated var serverHeadersFileURL: URL {
        let libraryDirectory = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return libraryDirectory.appendingPathComponent("anisette-server-headers.json")
    }
    
    public func saveServerHeaders(_ headers: [String: String]) {
        var existing = loadServerHeaders()
        for (key, val) in headers {
            existing[key] = val
        }
        let encoder = Foundation.JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(existing) {
            try? data.write(to: serverHeadersFileURL, options: .atomic)
        }
    }
    
    public func loadServerHeaders() -> [String: String] {
        if let data = try? Data(contentsOf: serverHeadersFileURL),
           let headers = try? Foundation.JSONDecoder().decode([String: String].self, from: data) {
            return headers
        }
        return [:]
    }
    
    public nonisolated var isOfflineMode: Bool {
        get {
            UserDefaults.standard.isAnisetteOfflineMode
        }
        set {
            UserDefaults.standard.isAnisetteOfflineMode = newValue
        }
    }
    
    /// Apple's GSA edge rejects X-Mme-Client-Info values whose OS label is `macOS;`
    /// (HTTP 503 since late 2026). Normalize to `Mac OS X;` using iOS 15-safe split/join.
    nonisolated static func sanitizeClientInfo(_ clientInfo: String) -> String {
        let parts = clientInfo.components(separatedBy: "<macOS;")
        guard parts.count > 1 else { return clientInfo }
        let sanitized = parts.joined(separator: "<Mac OS X;")
        debugLog("[AnisetteConfigManager] Sanitized client info OS label '<macOS;' -> '<Mac OS X;'.")
        return sanitized
    }

    /// Ensures ADI provisioning and GrandSlam authentication share the exact same non-zero serial number.
    nonisolated static func resolvedSerialNumber(_ serialNumber: String?) -> String {
        let trimmed = serialNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (trimmed.isEmpty || trimmed == "0") ? AppConstants.Anisette.defaultDeviceSerialNumber : trimmed
    }

    public func loadConfig() -> AnisetteConfig {
        let ud = UserDefaults.standard
        let udClientInfo   = ud.customAnisetteClientInfo
        let udUserAgent    = ud.customAnisetteUserAgent
        let udDeviceID     = ud.customAnisetteDeviceID
        let udLocalUserID  = ud.customAnisetteLocalUserID
        let udLocale       = ud.customAnisetteLocale
        let udTimeZone     = ud.customAnisetteTimeZone
        let udXcodeVersion = ud.customAnisetteXcodeVersion
        let udSerialNumber = ud.customAnisetteSerialNumber
        let udRoutingInfo  = ud.customAnisetteRoutingInfo

        let fileConfig: AnisetteConfig? = {
            guard let data = try? Data(contentsOf: configFileURL),
                  let config = try? Foundation.JSONDecoder().decode(AnisetteConfig.self, from: data) else {
                return nil
            }
            return config
        }()

        let resolvedClientInfo   = Self.sanitizeClientInfo((udClientInfo?.isEmpty == false ? udClientInfo : fileConfig?.clientInfo) ?? AppConstants.Anisette.defaultClientInfo)
        let resolvedUserAgent    = (udUserAgent?.isEmpty == false ? udUserAgent : fileConfig?.userAgent) ?? AppConstants.Anisette.defaultUserAgent
        let resolvedDeviceID     = (udDeviceID?.isEmpty == false ? udDeviceID : fileConfig?.customDeviceID)
        let resolvedLocalUserID  = (udLocalUserID?.isEmpty == false ? udLocalUserID : fileConfig?.customLocalUserID)
        let resolvedLocale       = (udLocale?.isEmpty == false ? udLocale : fileConfig?.customLocale)
        let resolvedTimeZone     = (udTimeZone?.isEmpty == false ? udTimeZone : fileConfig?.customTimeZone)
        let resolvedXcode        = (udXcodeVersion?.isEmpty == false ? udXcodeVersion : fileConfig?.customXcodeVersion)
        let rawSerialNumber      = (udSerialNumber?.isEmpty == false ? udSerialNumber : fileConfig?.customSerialNumber)
        let resolvedSerialNumber = Self.resolvedSerialNumber(rawSerialNumber)
        let resolvedRoutingInfo  = (udRoutingInfo?.isEmpty == false ? udRoutingInfo : fileConfig?.customRoutingInfo)

        return AnisetteConfig(
            clientInfo: resolvedClientInfo,
            userAgent: resolvedUserAgent,
            customDeviceID: resolvedDeviceID,
            customLocalUserID: resolvedLocalUserID,
            customLocale: resolvedLocale,
            customTimeZone: resolvedTimeZone,
            customXcodeVersion: resolvedXcode,
            customSerialNumber: resolvedSerialNumber,
            customRoutingInfo: resolvedRoutingInfo
        )
    }

    public func makeRequestHeaders() -> AnisetteRequestHeaders {
        let config = loadConfig()
        let clientInfo = Self.sanitizeClientInfo(config.clientInfo.isEmpty ? AppConstants.Anisette.defaultClientInfo : config.clientInfo)
        return AnisetteRequestHeaders().with {
            $0.clientInfo = clientInfo
            $0.userAgent  = config.userAgent.isEmpty ? AppConstants.Anisette.defaultUserAgent : config.userAgent
            if let customLU = config.customLocalUserID, !customLU.isEmpty { $0.localUserID = customLU }
            if let customDev = config.customDeviceID, !customDev.isEmpty { $0.deviceID = customDev }
            if let loc = config.customLocale, !loc.isEmpty { $0.locale = loc }
            if let tz = config.customTimeZone, !tz.isEmpty { $0.timeZone = tz }
            $0.serialNumber = Self.resolvedSerialNumber(config.customSerialNumber)
            if let routing = config.customRoutingInfo, !routing.isEmpty { $0.routingInfo = routing }
        }
    }

    public func resolvedXcodeVersion() async -> String {
        return loadConfig().customXcodeVersion ?? "26.0 (26A242)"
    }

    @discardableResult
    public func saveConfig(_ config: AnisetteConfig, resetAdiIfIdentityChanged: Bool = false) -> Bool {
        let previous = loadConfig()
        var normalized = config
        normalized.clientInfo = Self.sanitizeClientInfo(
            config.clientInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? AppConstants.Anisette.defaultClientInfo
                : config.clientInfo.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        normalized.userAgent = config.userAgent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? AppConstants.Anisette.defaultUserAgent
            : config.userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.customSerialNumber = Self.resolvedSerialNumber(config.customSerialNumber)

        let identityChanged = previous.clientInfo != normalized.clientInfo
            || previous.userAgent != normalized.userAgent
            || Self.resolvedSerialNumber(previous.customSerialNumber) != Self.resolvedSerialNumber(normalized.customSerialNumber)

        let encoder = Foundation.JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(normalized) {
            try? data.write(to: configFileURL, options: .atomic)
        }
        let ud = UserDefaults.standard
        ud.customAnisetteClientInfo   = normalized.clientInfo
        ud.customAnisetteUserAgent    = normalized.userAgent
        ud.customAnisetteDeviceID     = normalized.customDeviceID
        ud.customAnisetteLocalUserID  = normalized.customLocalUserID
        ud.customAnisetteLocale       = normalized.customLocale
        ud.customAnisetteTimeZone     = normalized.customTimeZone
        ud.customAnisetteXcodeVersion = normalized.customXcodeVersion
        ud.customAnisetteSerialNumber = normalized.customSerialNumber
        ud.customAnisetteRoutingInfo  = normalized.customRoutingInfo

        if resetAdiIfIdentityChanged && identityChanged {
            anisetteAdiBlob = nil
            AnisetteDataManager.shared.clearCache()
            debugLog("[AnisetteConfigManager] Anisette identity headers changed; cleared cached adi.pb while keeping headers.")
            return true
        }
        return false
    }

    public func clearProvisioningCache() {
        anisetteAdiBlob = nil
        AnisetteDataManager.shared.clearCache()
        debugLog("[AnisetteConfigManager] Cleared cached adi.pb and in-memory Anisette cache.")
    }
    
    public func importFromFile(url: URL) throws -> AnisetteConfig {
        let data = try Data(contentsOf: url)
        
        // Flexible decoding supporting both camelCase and snake_case
        let config: AnisetteConfig
        if let direct = try? Foundation.JSONDecoder().decode(AnisetteConfig.self, from: data) {
            config = direct
        } else {
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let json = json else {
                throw NSError(domain: "AnisetteConfigManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON format."])
            }
            
            let clientInfo = (json["clientInfo"] as? String) ?? (json["client_info"] as? String)
            let userAgent = (json["userAgent"] as? String) ?? (json["user_agent"] as? String)
            
            let customDeviceID = (json["customDeviceID"] as? String) ?? (json["custom_device_id"] as? String) ?? (json["deviceUniqueIdentifier"] as? String)
            let customLocalUserID = (json["customLocalUserID"] as? String) ?? (json["custom_local_user_id"] as? String) ?? (json["localUserID"] as? String)
            let customLocale = (json["customLocale"] as? String) ?? (json["custom_locale"] as? String) ?? (json["locale"] as? String)
            let customTimeZone = (json["customTimeZone"] as? String) ?? (json["custom_time_zone"] as? String) ?? (json["timeZone"] as? String)
            
            let customSerialNumber = (json["customSerialNumber"] as? String) ?? (json["custom_serial_number"] as? String) ?? (json["serialNumber"] as? String)
            let customRoutingInfo = (json["customRoutingInfo"] as? String) ?? (json["custom_routing_info"] as? String) ?? (json["routingInfo"] as? String)
            let customXcodeVersion = (json["customXcodeVersion"] as? String) ?? (json["custom_xcode_version"] as? String) ?? (json["xcodeVersion"] as? String)
            
            guard let finalClientInfo = clientInfo, !finalClientInfo.isEmpty,
                  let finalUserAgent = userAgent, !finalUserAgent.isEmpty else {
                throw NSError(domain: "AnisetteConfigManager", code: -2, userInfo: [NSLocalizedDescriptionKey: "Missing or empty required keys (clientInfo, userAgent)."])
            }
            
            config = AnisetteConfig(
                clientInfo: finalClientInfo,
                userAgent: finalUserAgent,
                customDeviceID: customDeviceID,
                customLocalUserID: customLocalUserID,
                customLocale: customLocale,
                customTimeZone: customTimeZone,
                customXcodeVersion: customXcodeVersion,
                customSerialNumber: customSerialNumber,
                customRoutingInfo: customRoutingInfo
            )
        }
        
        saveConfig(config, resetAdiIfIdentityChanged: true)
        return loadConfig()
    }
    
    public func exportConfigData() -> Data? {
        let config = loadConfig()
        let encoder = Foundation.JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        return try? encoder.encode(config)
    }
    
    @discardableResult
    public nonisolated func resetToDefaults() -> AnisetteConfig {
        let ud = UserDefaults.standard
        ud.customAnisetteClientInfo   = nil
        ud.customAnisetteUserAgent    = nil
        ud.customAnisetteDeviceID     = nil
        ud.customAnisetteLocalUserID  = nil
        ud.customAnisetteLocale       = nil
        ud.customAnisetteTimeZone     = nil
        ud.customAnisetteXcodeVersion = nil
        ud.customAnisetteSerialNumber = nil
        ud.customAnisetteRoutingInfo  = nil
        deleteConfigFile()

        let config = AnisetteConfig(
            clientInfo: AppConstants.Anisette.defaultClientInfo,
            userAgent: AppConstants.Anisette.defaultUserAgent,
            customSerialNumber: AppConstants.Anisette.defaultDeviceSerialNumber
        )
        return config
    }
    
    public nonisolated func deleteConfigFile() {
        try? FileManager.default.removeItem(at: configFileURL)
    }
    
    public nonisolated func hasConfigFile() -> Bool {
        return FileManager.default.fileExists(atPath: configFileURL.path)
    }
}
