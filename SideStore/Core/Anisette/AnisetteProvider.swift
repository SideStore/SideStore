//
//  AnisetteProvider.swift
//  SideStore
//
//  Created by Magesh K on 8/9/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import SideSign

enum AnisetteProvider {
    static func fetch(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        if UserDefaults.standard.useOnDeviceAnisette {
            debugLog("[AnisetteProvider] Fetching anisette via On-Device Anisette (ODA)...")
            do {
                return try await OnDeviceAnisetteManager.shared.fetchAnisetteData()
            } catch {
                // On-device anisette provisioning can fail on Apple's PTM/TK endpoint (HTTP 401 / -45063);
                // fall back to configured remote servers rather than blocking sign-in outright.
                debugLog("[AnisetteProvider] ODA fetch failed (\(error.localizedDescription)); falling back to remote anisette servers...")
            }
        }
        debugLog("[AnisetteProvider] Fetching anisette via remote server...")
        return try await fetchRemote(handler: handler)
    }

    private static func fetchRemote(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        var serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        if serverUrlStrings.isEmpty {
            debugLog("[AnisetteProvider] No active local anisette servers; syncing from remote source...")
            _ = try? await AnisetteServersManager.shared.syncWithRemote()
            serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        }
        var servers = serverUrlStrings.compactMap { URL(string: $0) }
        if servers.isEmpty {
            servers = AppConstants.Anisette.Servers.builtInFallbackServers.compactMap { URL(string: $0.address) }
        }
        guard !servers.isEmpty else {
            throw AnisetteError.noServersConfigured
        }

        let lastServer = UserDefaults.standard.menuAnisetteURL
        let startIndex = servers.firstIndex(where: { $0.absoluteString == lastServer }) ?? 0

        let provider = SideSign.AnisetteDataManager.shared
        let identifier = await AnisetteConfigManager.shared.resolveDeviceIdentifier()
        let headers = await AnisetteConfigManager.shared.makeRequestHeaders()
        let targetServers = UserDefaults.standard.disableAnisetteRotation ? [servers[startIndex]] : servers
        let targetStartIndex = UserDefaults.standard.disableAnisetteRotation ? 0 : startIndex

        func attempt(existingAdiBlob: Data?) async throws -> (ALTAnisetteData, Data?) {
            try await provider.fetchAnisetteDataWithFailover(
                servers: targetServers,
                startIndex: targetStartIndex,
                identifier: identifier,
                existingAdiBlob: existingAdiBlob,
                headers: headers,
                onError: { error in
                    if let anisetteError = error as? SideSign.AnisetteError,
                       case .outdatedV1Server(let serverURL, _) = anisetteError {
                        if UserDefaults.standard.defaultServerURL == serverURL.absoluteString {
                            return true
                        }
                        if let handler = handler {
                            let shouldContinue = try await handler.warnOutdatedAnisetteServer()
                            if shouldContinue {
                                UserDefaults.standard.defaultServerURL = serverURL.absoluteString
                            }
                            return shouldContinue
                        }
                    }
                    return false
                },
                onSuccess: { successfulServer in
                    UserDefaults.standard.menuAnisetteURL = successfulServer.absoluteString
                    debugLog("[AnisetteProvider] Successfully fetched Anisette data from \(successfulServer.absoluteString)")
                }
            )
        }

        do {
            let existingBlob = AnisetteConfigManager.shared.anisetteAdiBlob.flatMap { Data(base64Encoded: $0) }
            let (anisetteData, newAdiBlob) = try await attempt(existingAdiBlob: existingBlob)
            if let freshBlob = newAdiBlob {
                AnisetteConfigManager.shared.anisetteAdiBlob = freshBlob.base64EncodedString()
            }
            return anisetteData
        } catch {
            // Stale adi.pb blobs can trigger Apple provisioning errors (HTTP 401 / -45063 / -22410);
            // clear the cached blob and retry once (needs proper testing across network conditions).
            guard AnisetteConfigManager.shared.anisetteAdiBlob != nil else { throw error }
            debugLog("[AnisetteProvider] Remote anisette fetch failed (\(error.localizedDescription)); clearing stale adi.pb and retrying once...")
            AnisetteConfigManager.shared.anisetteAdiBlob = nil
            let (anisetteData, newAdiBlob) = try await attempt(existingAdiBlob: nil)
            if let freshBlob = newAdiBlob {
                AnisetteConfigManager.shared.anisetteAdiBlob = freshBlob.base64EncodedString()
            }
            return anisetteData
        }
    }
}
