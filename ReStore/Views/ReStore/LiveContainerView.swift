#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

struct LiveContainerView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var container = BuiltInLiveContainer()
    @State private var search = ""
    @State private var importing = false
    @State private var deleting: ContainerApp?
    private let columns = [GridItem(.adaptive(minimum: 135), spacing: 12)]

    private var apps: [ContainerApp] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return container.apps.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) ||
                $0.bundleIdentifier.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                overview
                if apps.isEmpty {
                    emptyState
                } else if dynamicTypeSize.isAccessibilitySize {
                    LazyVStack(spacing: 12) {
                        ForEach(apps) { app in appCard(app, horizontal: true) }
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(apps) { app in appCard(app, horizontal: false) }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Library")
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
        .alert("LiveContainer", isPresented: Binding(get: { container.errorMessage != nil }, set: { if !$0 { container.errorMessage = nil } })) {
            SwiftUI.Button("OK", role: .cancel) { container.errorMessage = nil }
        } message: { Text(container.errorMessage ?? "") }
        .confirmationDialog("Delete \(deleting?.name ?? "app") and its data?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            SwiftUI.Button("Delete app and data", role: .destructive) { if let deleting { container.delete(deleting) }; deleting = nil }
            SwiftUI.Button("Cancel", role: .cancel) { deleting = nil }
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("LiveContainer", systemImage: "square.stack.3d.up")
                .font(.headline)
                .foregroundStyle(Color.accentColor)
            Text("Apps in your library")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text("These apps open inside ReStore and are kept separate from My Apps.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 20))
    }

    private var emptyState: some View {
        let isSearching = !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(spacing: 12) {
            Image(systemName: isSearching ? "magnifyingglass" : "square.stack")
                .font(.title)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(isSearching ? "No matching apps" : "Your library is empty")
                .font(.headline)
            Text(isSearching ? "Try a different name or bundle ID." : "Choose an IPA from Files to add it to LiveContainer.")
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
        .accessibilityHint(Text("Opens in LiveContainer"))
        .contextMenu {
            SwiftUI.Button { container.open(app) } label: { Label("Open", systemImage: "play.fill") }
            Text(app.bundleIdentifier)
            Text("Version \(app.version)")
            SwiftUI.Button(role: .destructive) { deleting = app } label: {
                Label("Delete app and data", systemImage: "trash")
            }
        }
        .accessibilityAction(named: Text("Delete app and data")) { deleting = app }
    }

    private func appIcon(_ app: ContainerApp) -> some View {
        Group {
            if let icon = app.icon {
                Image(uiImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "app.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
            }
        }
        .frame(width: 56, height: 56)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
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
