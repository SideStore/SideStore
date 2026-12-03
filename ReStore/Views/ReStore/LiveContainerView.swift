#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

struct LiveContainerView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var container = BuiltInLiveContainer()
    @State private var search = ""
    @State private var importing = false
    @State private var deleting: ContainerApp?
    @State private var selectedApp: ContainerApp?
    @AppStorage("restore.container.prefersList") private var prefersList = false
    @AppStorage("restore.container.sortDescending") private var sortsDescending = false
    private let columns = [GridItem(.adaptive(minimum: 135), spacing: 12)]

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var showsList: Bool { prefersList || dynamicTypeSize.isAccessibilitySize }

    private var apps: [ContainerApp] {
        let query = self.query
        return container.apps.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) ||
                $0.bundleIdentifier.localizedCaseInsensitiveContains(query)
        }.sorted { first, second in
            switch first.name.localizedStandardCompare(second.name) {
            case .orderedAscending: return !sortsDescending
            case .orderedDescending: return sortsDescending
            case .orderedSame: return first.bundleIdentifier < second.bundleIdentifier
            }
        }
    }

    var body: some View {
        let visibleApps = apps
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                overview
                if visibleApps.isEmpty {
                    emptyState
                } else {
                    libraryToolbar(count: visibleApps.count)
                    if showsList {
                        LazyVStack(spacing: 12) {
                            ForEach(visibleApps) { app in appCard(app, horizontal: true) }
                        }
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(visibleApps) { app in appCard(app, horizontal: false) }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("ReContainer")
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(uiColor: ReStoreBrand.cobalt))
        .searchable(text: $search, prompt: "Name or bundle ID")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SwiftUI.Button { importing = true } label: {
                    Label("Import IPA", systemImage: "plus")
                }
                .accessibilityIdentifier("restore.library.import")
            }
        }
        .disabled(container.isBusy)
        .overlay {
            if container.isBusy {
                ProgressView("Preparing app…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .onAppear { container.reload() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .archive]) { result in
            switch result {
            case .success(let url): Task { await container.importApp(from: url) }
            case .failure(let error): container.errorMessage = error.localizedDescription
            }
        }
        .sheet(item: $selectedApp) { app in
            appInformation(app)
        }
        .alert("ReContainer", isPresented: Binding(get: { container.errorMessage != nil }, set: { if !$0 { container.errorMessage = nil } })) {
            SwiftUI.Button("OK", role: .cancel) { container.errorMessage = nil }
        } message: { Text(container.errorMessage ?? "") }
        .confirmationDialog("Delete \(deleting?.name ?? "app") and its data?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            SwiftUI.Button("Delete app and data", role: .destructive) { if let deleting { container.delete(deleting) }; deleting = nil }
            SwiftUI.Button("Cancel", role: .cancel) { deleting = nil }
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("ReStore / ReContainer", systemImage: "shippingbox.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ReStoreBrand.mint)
            Text("Your app library")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Text("Apps here open inside ReContainer. Apps installed on your iPhone appear in My Apps.")
                .font(.subheadline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(
            LinearGradient(colors: [ReStoreBrand.navy, ReStoreBrand.deepBlue],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24)
        )
    }

    private func libraryToolbar(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(query.isEmpty ? "Library" : "Search results")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if count == 1 {
                    Text("1 app").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("\(count) apps").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Menu {
                if !dynamicTypeSize.isAccessibilitySize {
                    Picker("Layout", selection: $prefersList) {
                        Label("Grid", systemImage: "square.grid.2x2").tag(false)
                        Label("List", systemImage: "list.bullet").tag(true)
                    }
                }
                Picker("Sort by Name", selection: $sortsDescending) {
                    Text("Name: A to Z").tag(false)
                    Text("Name: Z to A").tag(true)
                }
            } label: {
                Label("View Options", systemImage: "line.3.horizontal.decrease.circle")
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("restore.container.viewOptions")
        }
    }

    private func appInformation(_ app: ContainerApp) -> some View {
        NavigationView {
            List {
                VStack(alignment: .leading, spacing: 10) {
                    appIcon(app)
                    Text(app.name).font(.title2.bold())
                }
                Section {
                    Text(app.version).textSelection(.enabled)
                } header: {
                    Text("Version")
                }
                Section {
                    Text(app.bundleIdentifier).textSelection(.enabled)
                } header: {
                    Text("Bundle Identifier")
                }
            }
            .navigationTitle("App Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SwiftUI.Button("Done") { selectedApp = nil }
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(Color(uiColor: ReStoreBrand.cobalt))
    }

    private var emptyState: some View {
        let isSearching = !query.isEmpty
        return VStack(spacing: 12) {
            Image(systemName: isSearching ? "magnifyingglass" : "square.stack")
                .font(.title)
                .foregroundStyle(Color(uiColor: ReStoreBrand.cobalt))
                .accessibilityHidden(true)
            Text(isSearching ? "No matching apps" : "Your library is empty")
                .font(.headline)
            Text(isSearching ? "Try a different name or bundle ID." : "Choose an IPA from Files to add it to ReContainer.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if isSearching {
                SwiftUI.Button("Clear Search") { search = "" }
                    .buttonStyle(.bordered)
            } else {
                SwiftUI.Button { importing = true } label: {
                    Label("Import IPA", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private func appCard(_ app: ContainerApp, horizontal: Bool) -> some View {
        SwiftUI.Button { container.open(app) } label: {
            Group {
                if horizontal {
                    HStack(spacing: 16) {
                        appIcon(app)
                        appDetails(app)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        appIcon(app)
                        appDetails(app)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Open \(app.name)"))
        .accessibilityHint(Text("Opens in ReContainer"))
        .contextMenu {
            SwiftUI.Button { container.open(app) } label: { Label("Open", systemImage: "play.fill") }
            SwiftUI.Button { selectedApp = app } label: { Label("App Details", systemImage: "info.circle") }
            SwiftUI.Button(role: .destructive) { deleting = app } label: {
                Label("Delete app and data", systemImage: "trash")
            }
        }
        .accessibilityAction(named: Text("App Details")) { selectedApp = app }
        .accessibilityAction(named: Text("Delete app and data")) { deleting = app }
    }

    private func appIcon(_ app: ContainerApp) -> some View {
        Group {
            if let icon = app.icon {
                Image(uiImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "app.fill")
                    .font(.title2)
                    .foregroundStyle(Color(uiColor: ReStoreBrand.cobalt))
            }
        }
        .frame(width: 56, height: 56)
        .background(Color(uiColor: ReStoreBrand.cobalt).opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityHidden(true)
    }

    private func appDetails(_ app: ContainerApp) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(app.name)
                .font(.headline)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .foregroundStyle(.primary)
            Text("Version \(app.version)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
#endif
