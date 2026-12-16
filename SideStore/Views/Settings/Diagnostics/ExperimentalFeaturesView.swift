//
//  ExperimentalFeaturesView.swift
//  SideStore
//
//  Created by Magesh K on 8/2/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import SwiftUI

private extension Color {
    static let settingsRowBackground = Color.white.opacity(0.15)
    static let settingsDivider = Color.white.opacity(0.15)
}

extension UserDefaults
{
    /// Read once while the tab bar is built, so changing it applies on the next launch.
    var usesSidebarTabGroup: Bool
    {
        get { self.bool(forKey: "SideStore.usesSidebarTabGroup") }
        set
        {
            self.set(newValue, forKey: "SideStore.usesSidebarTabGroup")
            
            // Turning it on again should retry after an earlier fallback.
            if newValue
            {
                self.set(false, forKey: "SideStore.tabGroupCrashed.v4")
                self.set(false, forKey: "SideStore.tabGroupAttemptInProgress.v4")
            }
        }
    }
}

extension UserDefaults
{
    /// Whether the order set by dragging in the sidebar group is saved and reused by the flat tab bar. On by default.
    var sharesTabOrder: Bool
    {
        get { self.object(forKey: "SideStore.sharesTabOrder") as? Bool ?? true }
        set { self.set(newValue, forKey: "SideStore.sharesTabOrder") }
    }
}

struct ExperimentalFeaturesView: View {
    @State private var sharesTabOrder: Bool = UserDefaults.standard.sharesTabOrder
    @State private var usesSidebarTabGroup: Bool = UserDefaults.standard.usesSidebarTabGroup
    @State private var isMinimuxerBackendHotswapEnabled: Bool = UserDefaults.standard.isMinimuxerBackendHotswapEnabled

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Section 1: STANDALONE FEATURES
                VStack(alignment: .leading, spacing: 8) {
                    Text("STANDALONE FEATURES")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.6))
                        .padding(.horizontal, 16)
                    
                    VStack(spacing: 0) {
                        if #available(iOS 26.0, *) {
                            NavigationLink(destination: WirelessPairView()) {
                                HStack {
                                    Text("Wireless Pairing")
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(Color.white.opacity(0.4))
                                }
                                .padding(.horizontal, 16)
                                .frame(height: 50)
                            }
                            
                            divider
                        }
                        
                        NavigationLink(destination: CacheManagementView()) {
                            HStack {
                                Text("Cache Management")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color.white.opacity(0.4))
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 50)
                        }
                    }
                    .background(Color.settingsRowBackground)
                    .cornerRadius(14)
                }

                // Section: SIDEBAR
                VStack(alignment: .leading, spacing: 8) {
                    Text("SIDEBAR")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.6))
                        .padding(.horizontal, 16)
                    
                    VStack(spacing: 0) {
                        toggleRow(title: "Sidebar Tab Group (drag to reorder)", isOn: Binding(
                            get: { usesSidebarTabGroup },
                            set: { newValue in
                                usesSidebarTabGroup = newValue
                                UserDefaults.standard.usesSidebarTabGroup = newValue
                            }
                        ))
                        
                        divider
                        
                        toggleRow(title: "Share Tab Order With Tab Bar", isOn: Binding(
                            get: { sharesTabOrder },
                            set: { newValue in
                                sharesTabOrder = newValue
                                UserDefaults.standard.sharesTabOrder = newValue
                            }
                        ))
                    }
                    .background(Color.settingsRowBackground)
                    .cornerRadius(14)
                    
                    Text("Needs a relaunch. On: the sidebar rows can be dragged to reorder, but the tab bar shows a single SideStore group. Off: all tabs show in the tab bar.")
                        .font(.system(size: 13))
                        .foregroundColor(Color.white.opacity(0.6))
                        .padding(.horizontal, 16)
                }

                // Section 2: MINIMUXER
                VStack(alignment: .leading, spacing: 8) {
                    Text("MINIMUXER")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color.white.opacity(0.6))
                        .padding(.horizontal, 16)
                    
                    VStack(spacing: 0) {
                        toggleRow(title: "Enable Minimuxer Backend Hotswap", isOn: Binding(
                            get: { isMinimuxerBackendHotswapEnabled },
                            set: { newValue in
                                isMinimuxerBackendHotswapEnabled = newValue
                                UserDefaults.standard.isMinimuxerBackendHotswapEnabled = newValue
                            }
                        ))
                    }
                    .background(Color.settingsRowBackground)
                    .cornerRadius(14)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(Color(uiColor: .settingsBackground).ignoresSafeArea())
        .navigationTitle("Experimental Features")
        #if !os(tvOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(.green)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 50)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.settingsDivider)
            .frame(height: 1)
            .padding(.leading, 16)
    }
}
