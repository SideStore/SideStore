#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

struct LiveContainerView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var container = BuiltInLiveContainer()
    @State private var search = ""
    @State private var importing = false
    @State private var deleting: ContainerApp?
    @State private var selectedApp: ContainerApp?
    @AppStorage("restore.container.prefersList") private var prefersList = false
    @AppStorage("restore.container.sortDescending") private var sortsDescending = false
    private var columns: [GridItem] {
        if horizontalSizeClass == .compact {
            return Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4)
        }
        return [GridItem(.adaptive(minimum: 82), spacing: 12, alignment: .top)]
    }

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
            if visibleApps.isEmpty {
                emptyState
            } else if showsList {
                alphabeticalList(visibleApps)
            } else {
                iconGrid(visibleApps)
            }
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("ReContainer")
        .navigationBarTitleDisplayMode(.large)
        .tint(Color(uiColor: ReStoreBrand.cobalt))
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Apps")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                viewOptions
                SwiftUI.Button { importing = true } label: {
                    Label("Import IPA", systemImage: "plus")
                        .labelStyle(.iconOnly)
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

    private func iconGrid(_ apps: [ContainerApp]) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            appCount(apps.count)
                .padding(.horizontal, 4)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                ForEach(apps) { app in
                    appButton(app) {
                        VStack(spacing: 6) {
                            appIcon(app, size: 57)
                            Text(app.name)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func alphabeticalList(_ apps: [ContainerApp]) -> some View {
        let sections = Dictionary(grouping: apps, by: sectionTitle(for:))
        let titles = sections.keys.sorted { first, second in
            if first == "#" { return false }
            if second == "#" { return true }
            switch first.localizedStandardCompare(second) {
            case .orderedAscending: return !sortsDescending
            case .orderedDescending: return sortsDescending
            case .orderedSame: return first < second
            }
        }

        return LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
            appCount(apps.count)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            ForEach(titles, id: \.self) { title in
                Section {
                    ForEach(sections[title] ?? []) { app in
                        appButton(app) {
                            HStack(spacing: 14) {
                                appIcon(app, size: 42)
                                Text(app.name)
                                    .font(.body)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 54)
                            .padding(.horizontal, 20)
                        }
                        Divider()
                            .padding(.leading, 76)
                    }
                } header: {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Color(uiColor: .secondarySystemBackground))
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }

    private func sectionTitle(for app: ContainerApp) -> String {
        let name = app.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: .current)
        guard let initial = name.first, initial.isLetter else { return "#" }
        return String(initial).uppercased(with: .current)
    }

    private func appCount(_ count: Int) -> some View {
        Group {
            if count == 1 {
                Text("1 app")
            } else {
                Text("\(count) apps")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private var viewOptions: some View {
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
            Label("View Options", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("restore.container.viewOptions")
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
            Image(systemName: isSearching ? "magnifyingglass" : "square.grid.2x2")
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
        .padding(.horizontal, 24)
        .padding(.vertical, 56)
    }

    private func appButton<Content: View>(_ app: ContainerApp, @ViewBuilder label: () -> Content) -> some View {
        SwiftUI.Button { container.open(app) } label: {
            label()
                .contentShape(Rectangle())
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

    private func appIcon(_ app: ContainerApp, size: CGFloat = 56) -> some View {
        Group {
            if let icon = app.icon {
                Image(uiImage: icon).resizable().scaledToFill()
            } else {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: size * 0.39, weight: .semibold))
                    .foregroundStyle(Color(uiColor: ReStoreBrand.cobalt))
            }
        }
        .frame(width: size, height: size)
        .background(Color(uiColor: .secondarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .accessibilityHidden(true)
    }
}
#endif
