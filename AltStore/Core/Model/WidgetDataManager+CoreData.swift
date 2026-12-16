//
//  WidgetDataManager+CoreData.swift
//  AltStore
//
//  Created by Magesh K on 8/8/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

@preconcurrency import UIKit
import CoreData
import SideSign

extension WidgetDataManager {
    public static func publishCurrentInstalledAppsIfNeeded(in context: NSManagedObjectContext) async {
        guard WidgetDataManager.shared.hasWidgetData else {
            await publishCurrentInstalledApps(in: context)
            return
        }
        
        // Icons are only republished after an install or refresh, so an app that shipped a new icon
        // (or a cache written by an older build) kept its old widget icon. Compare on launch and foreground.
        if await installedAppIconsChanged(in: context) {
            await publishCurrentInstalledApps(in: context)
        }
    }

    private static func installedAppIconsChanged(in context: NSManagedObjectContext) async -> Bool {
        await context.performAsync {
            let allFetch = InstalledApp.fetchRequest()
            allFetch.returnsObjectsAsFaults = false
            let allApps = (try? context.fetch(allFetch)) ?? []
            
            for app in allApps {
                guard let icon = currentIcon(for: app) else { continue }
                if WidgetDataManager.shared.isCachedIconStale(icon, for: app.bundleIdentifier) {
                    return true
                }
            }
            return false
        }
    }

    private static func currentIcon(for app: InstalledApp) -> UIImage? {
        if app.bundleIdentifier == StoreApp.altstoreAppID {
            return ALTApplication(fileURL: Bundle.Info.activeBundleURL)?.icon ?? UIImage(named: "SideStore")
        }
        return ALTApplication(fileURL: app.fileURL)?.icon
    }

    public static func publishCurrentInstalledApps(in context: NSManagedObjectContext) async {
        await context.performAsync {
            let activeFetch = InstalledApp.activeAppsFetchRequest()
            activeFetch.returnsObjectsAsFaults = false
            let activeApps = (try? context.fetch(activeFetch)) ?? []

            let allFetch = InstalledApp.fetchRequest()
            allFetch.returnsObjectsAsFaults = false
            let allApps = (try? context.fetch(allFetch)) ?? []

            let sortedActiveApps = activeApps.sorted { $0.name < $1.name }
            let sortedAllApps = allApps.sorted { $0.name < $1.name }

            var icons: [String: UIImage] = [:]
            for app in sortedAllApps {
                if let icon = currentIcon(for: app) {
                    icons[app.bundleIdentifier] = icon
                }
            }

            let activeItems = sortedActiveApps.map { app in
                WidgetAppItem(
                    name: app.name,
                    bundleIdentifier: app.bundleIdentifier,
                    expirationDate: app.expirationDate,
                    refreshedDate: app.refreshedDate,
                    tintColorHex: app.storeApp?.tintColor?.hexString
                )
            }

            let allItems = sortedAllApps.map { app in
                WidgetAppItem(
                    name: app.name,
                    bundleIdentifier: app.bundleIdentifier,
                    expirationDate: app.expirationDate,
                    refreshedDate: app.refreshedDate,
                    tintColorHex: app.storeApp?.tintColor?.hexString
                )
            }

            WidgetDataManager.shared.publishWidgetData(activeItems: activeItems, allItems: allItems, icons: icons)
        }
    }
}
