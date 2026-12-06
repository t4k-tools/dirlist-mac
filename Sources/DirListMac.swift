import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let app = notification.object as? NSApplication,
              let iconURL = Bundle.main.url(forResource: "DirList", withExtension: "icns"),
              let icon = NSImage(contentsOf: iconURL) else { return }
        app.applicationIconImage = icon
    }
}

@main
struct DirListMac: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage("appLanguage") private var language: AppLanguage = .it

    var body: some Scene {
        WindowGroup("DirList Mac") {
            InventoryView(language: $language)
                .environment(\.locale, language.strings.locale)
        }
        .defaultSize(width: 940, height: 560)

        Window(Text(verbatim: language.strings["helpTitle"]), id: "guida") {
            HelpView(strings: language.strings)
                .environment(\.locale, language.strings.locale)
        }
        .defaultSize(width: 560, height: 520)
    }
}

struct HelpView: View {
    let strings: AppStrings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(strings["guideMarkdown"].components(separatedBy: "\n\n"), id: \.self) { paragraph in
                    if paragraph.hasPrefix("# ") {
                        Text(String(paragraph.dropFirst(2))).font(.title.bold())
                    } else if paragraph.hasPrefix("## ") {
                        Text(String(paragraph.dropFirst(3))).font(.headline).padding(.top, 6)
                    } else {
                        Text(.init(paragraph) as LocalizedStringKey)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .textSelection(.enabled)
        }
        .frame(minWidth: 360, minHeight: 240)
    }
}

struct InventoryView: View {
    @Binding var language: AppLanguage
    private var strings: AppStrings { language.strings }

    @Environment(\.openWindow) private var openWindow
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    @StateObject private var model = InventoryModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(strings["chooseFolder"], systemImage: "folder") { model.chooseFolder(strings) }
                    .keyboardShortcut("o")
                Text(model.folder?.path ?? strings["noFolder"])
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button {
                    language = language == .it ? .en : .it
                } label: {
                    HStack(spacing: 3) {
                        ForEach(AppLanguage.allCases, id: \.self) { choice in
                            if choice == .en { Text(verbatim: "/").foregroundStyle(.secondary) }
                            Text(verbatim: choice.rawValue.uppercased())
                                .fontWeight(choice == language ? .bold : .regular)
                                .foregroundStyle(choice == language ? .primary : .secondary)
                        }
                    }
                }
                .controlSize(.small)
                .accessibilityLabel(strings["switchLanguage"])
                .help(strings["switchLanguage"])
                Button {
                    openWindow(id: "guida")
                } label: {
                    Image(systemName: "questionmark.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(strings["helpTitle"])
                .help(strings["openHelp"])
                Text("v.\(version)").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 18) {
                Toggle(strings["recursive"], isOn: Binding(get: { model.recursive }, set: { model.recursive = $0; model.scan(reset: true) }))
                Toggle(strings["hidden"], isOn: Binding(get: { model.hidden }, set: { model.hidden = $0; model.scan(reset: true) }))
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(strings["search"], text: $model.searchText)
                        .textFieldStyle(.plain)
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(strings["clearSearch"])
                    }
                }
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                .frame(minWidth: 140, idealWidth: 190, maxWidth: 230)
                if let stamp = model.result?.cached {
                    Text(strings.format("cachedDate", stamp.date.formatted(Date.FormatStyle(date: .numeric, time: .shortened).locale(strings.locale))))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if model.worker != nil {
                    ProgressView().controlSize(.small)
                    Button(strings["stop"]) { model.stop() }
                } else if model.result?.cached != nil {
                    Button(strings["refresh"]) { model.scan() }
                        .buttonStyle(.borderedProminent).tint(.red)
                        .help(strings["cachedHint"])
                        .accessibilityHint(strings["cachedHint"])
                } else {
                    Button(strings["refresh"]) { model.scan() }.disabled(model.folder == nil)
                }
            }
            .toggleStyle(.checkbox)
            Table(of: InventoryItem.self, selection: $model.selectedItem,
                  sortOrder: Binding(get: { model.sortOrder }, set: model.updateSort)) {
                TableColumn(strings["name"], value: \.name, comparator: .localizedStandard) { item in
                    Label {
                        Text(item.name).lineLimit(1).truncationMode(.middle)
                    } icon: {
                        Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                            .foregroundStyle(item.isDirectory ? Color.accentColor : Color.secondary)
                    }
                    .padding(.leading, CGFloat(model.searchResults?.depths[item.id] ?? 0) * 14)
                }.width(min: 180, ideal: 300)
                TableColumn(strings["path"], value: \.folder, comparator: .localizedStandard) { Text($0.folder).lineLimit(1).truncationMode(.middle) }
                    .width(min: 120, ideal: 260)
                TableColumn(strings["extension"], value: \.fileExtension, comparator: .localizedStandard) { Text($0.fileExtension) }.width(75)
                TableColumn(strings["bytes"], value: \.sortSize) { Text($0.size.map(strings.number) ?? "—").monospacedDigit() }.width(90)
                TableColumn(strings["modified"], value: \.sortDate) {
                    Text($0.modified?.formatted(Date.FormatStyle(date: .numeric, time: .shortened).locale(strings.locale)) ?? "—")
                }.width(min: 110, ideal: 145)
            } rows: {
                if model.isFiltering {
                    ForEach(model.searchResults?.rows ?? []) { item in TableRow(item) }
                } else {
                    InventoryRows(items: model.result?.roots ?? [], expanded: $model.expandedFolders)
                }
            }
            .contextMenu(forSelectionType: URL.self) { targets in
                if let url = targets.first {
                    Button(strings["reveal"]) { model.revealInFinder(url) }
                    Button(strings["copyPath"]) { model.copyPath(url) }
                    Divider()
                }
                Button(strings["collapse"]) { model.collapseAll() }
                    .disabled(model.isFiltering || model.expandedFolders.isEmpty)
            }
            HStack {
                Text(model.statusText(strings))
                    .foregroundStyle(.secondary)
                if let result = model.result, !result.issues.isEmpty {
                    Button(strings.format("details", strings.number(result.issues.count))) { model.showIssues = true }
                }
                Spacer()
                Group {
                    if model.isFiltering {
                        Menu {
                            Button(strings["exportMatches"]) { model.export(strings, matchesOnly: true) }
                                .disabled((model.searchResults?.matchCount ?? 0) == 0)
                            Button(strings["exportAll"]) { model.export(strings) }
                        } label: {
                            Label(strings["export"], systemImage: "square.and.arrow.up")
                        }
                        .fixedSize()
                    } else {
                        Button(strings["export"], systemImage: "square.and.arrow.up") { model.export(strings) }
                    }
                }
                .disabled(model.result == nil || model.worker != nil)
            }
        }
        .padding(16)
        .frame(minWidth: 760, minHeight: 340)
        .onDisappear { model.stop() }
        .sheet(isPresented: $model.showIssues) {
            VStack(alignment: .leading) {
                Text(strings["unreadable"]).font(.headline)
                ScrollView { Text(model.result?.issues.joined(separator: "\n") ?? "").textSelection(.enabled) }
                Button(strings["close"]) { model.showIssues = false }
            }.padding().frame(width: 540, height: 300)
        }
        .alert(strings["failure"], isPresented: Binding(
            get: { model.errorText != nil }, set: { if !$0 { model.errorText = nil } }
        )) { Button(strings["ok"]) { model.errorText = nil } } message: { Text(model.errorText?(strings) ?? "") }
    }

}

private struct InventoryRows: TableRowContent {
    let items: [InventoryItem]
    @Binding var expanded: Set<URL>

    var tableRowBody: some TableRowContent<InventoryItem> {
        ForEach(items) { item in
            if let children = item.children {
                DisclosureTableRow(item, isExpanded: Binding(
                    get: { expanded.contains(item.id) },
                    set: { isOpen in
                        if isOpen { expanded.insert(item.id) } else { expanded.remove(item.id) }
                    }
                )) {
                    InventoryRows(items: children, expanded: $expanded)
                }
            } else {
                TableRow(item)
            }
        }
    }
}

@MainActor
final class InventoryModel: ObservableObject {
    @Published var selectedItem: URL?
    @Published var expandedFolders: Set<URL> = []
    @Published var folder: URL? {
        didSet {
            if oldValue != folder { expandedFolders.removeAll() }
        }
    }
    @Published var recursive = true
    @Published var hidden = false
    @Published var result: ScanResult? {
        didSet { refreshSearch() }
    }
    @Published var searchText = "" {
        didSet { refreshSearch() }
    }
    @Published private(set) var searchResults: InventorySearchResults?
    private var searchTask: Task<Void, Never>?
    private var searchID = UUID()

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isFiltering: Bool { !query.isEmpty }
    func statusText(_ strings: AppStrings) -> String {
        if isFiltering, let result, worker == nil {
            guard let found = searchResults else { return strings["searching"] }
            let matches: String
            switch found.matchCount {
            case 0: matches = strings["noMatches"]
            case 1: matches = strings["oneMatch"]
            default: matches = strings.format("manyMatches", strings.number(found.matchCount))
            }
            return strings.format("searchTotal", matches, strings.items(result.items.count))
                + (result.issues.isEmpty ? "" : strings["partial"])
        }
        return notice(strings)
    }

    private func refreshSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchResults = nil
        let token = UUID()
        searchID = token
        let text = query
        guard !text.isEmpty, let result else { return }
        searchTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(120))
                let matches = try InventorySearchResults(roots: result.roots, query: text)
                await self?.finishSearch(matches, token: token)
            } catch { /* A newer query or inventory superseded this search. */ }
        }
    }

    private func finishSearch(_ matches: InventorySearchResults, token: UUID) {
        guard token == searchID else { return }
        searchResults = matches
        searchTask = nil
    }

    @Published var worker: Task<ScanResult, Error>?
    private var request = UUID()
    private var sortingSource: ScanResult?
    private var rememberInventory = false
    @Published var notice: (AppStrings) -> String = { $0["initial"] }
    @Published var errorText: ((AppStrings) -> String)?
    @Published var showIssues = false

    @Published private(set) var sortOrder = [
        KeyPathComparator(\InventoryItem.fileExtension, comparator: .localizedStandard, order: .forward)
    ]

    func updateSort(_ requested: [KeyPathComparator<InventoryItem>]) {
        guard var primary = requested.first else { return }
        if primary.keyPath != sortOrder.first?.keyPath { primary.order = .forward }
        guard sortOrder != [primary] else { return }
        sortOrder = [primary]
        if worker == nil || sortingSource != nil, let source = sortingSource ?? result { sort(source) }
    }

    func collapseAll() {
        expandedFolders.removeAll()
        if let selectedItem, result?.roots.contains(where: { $0.id == selectedItem }) != true {
            self.selectedItem = nil
        }
    }

    func copyPath(_ url: URL, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        if !pasteboard.setString(url.path, forType: .string) {
            errorText = { $0["clipboardError"] }
        }
    }

    func revealInFinder(_ url: URL) {
        do {
            _ = try FileManager.default.attributesOfItem(atPath: url.path)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            errorText = { $0.format("revealError", url.lastPathComponent, error.localizedDescription) }
        }
    }

    func chooseFolder(_ strings: AppStrings) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = strings["select"]
        panel.title = strings["chooseFolder"]
        let remember = NSButton(checkboxWithTitle: strings["rememberInventory"], target: nil, action: nil)
        remember.sizeToFit()
        panel.accessoryView = remember
        panel.isAccessoryViewDisclosed = true
        if panel.runModal() == .OK, let url = panel.url {
            openFolder(url, remember: remember.state == .on)
        }
    }

    func openFolder(_ url: URL, remember: Bool) {
        folder = url
        rememberInventory = remember
        sortingSource = nil
        result = nil
        notice = { $0["openingInventory"] }
        let task = Task.detached(priority: .userInitiated) {
            do {
                return try InventoryStore.load(from: url) ?? ScanResult()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                var value = ScanResult()
                value.storeError = error.localizedDescription
                return value
            }
        }
        run(task, token: UUID()) { value in
            if let stamp = value.cached {
                self.rememberInventory = true
                self.recursive = stamp.recursive
                self.hidden = stamp.hidden
                self.sort(value)
            } else {
                if let message = value.storeError {
                    self.rememberInventory = false
                    self.errorText = { $0.format("cacheReadError", message) }
                }
                self.scan()
            }
        }
    }

    func stop() {
        worker?.cancel()
        worker = nil
        request = UUID()
        sortingSource = nil
        notice = { $0["stopped"] }
    }

    func scan(reset: Bool = false) {
        guard let folder else { return }
        sortingSource = nil
        if reset { result = nil }
        notice = { $0["scanning"] }
        let token = UUID()
        let stamp = InventoryStamp(date: Date(), recursive: recursive, hidden: hidden)
        let task = Task.detached(priority: .userInitiated) { [recursive, hidden, rememberInventory] in
            var scanned = try Inventory.scan(folder: folder, recursive: recursive, hidden: hidden) { count in
                Task { @MainActor in
                    guard self.request == token else { return }
                    self.notice = { count == 1 ? $0["readingOne"] : $0.format("reading", $0.number(count)) }
                }
            }
            if rememberInventory && scanned.issues.isEmpty {
                do {
                    try InventoryStore.save(scanned, to: folder, stamp: stamp)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    scanned.storeError = error.localizedDescription
                }
            }
            return scanned
        }
        run(task, token: token) { value in
            if let message = value.storeError { self.errorText = { $0.format("cacheWriteError", message) } }
            if !value.issues.isEmpty, var previous = self.result, previous.cached != nil {
                previous.issues = value.issues
                self.sort(previous)
            } else {
                self.sort(value)
            }
        }
    }

    private func sort(_ source: ScanResult) {
        guard let primary = sortOrder.first else { return }
        sortingSource = source
        let count = source.items.count
        notice = { count == 1 ? $0["sortingOne"] : $0.format("sorting", $0.number(count)) }
        let task = Task.detached(priority: .userInitiated) {
            var value = source
            try value.sort(using: primary)
            return value
        }
        run(task, token: UUID()) { value in
            self.sortingSource = nil
            self.result = value
            let partial = !value.issues.isEmpty
            self.notice = { $0.items(count) + (partial ? $0["partial"] : "") }
        }
    }

    private func run(_ task: Task<ScanResult, Error>, token: UUID, onSuccess: @escaping (ScanResult) -> Void) {
        worker?.cancel()
        worker = task
        request = token
        Task {
            let outcome = await task.result
            guard request == token else { return }
            worker = nil
            switch outcome {
            case .success(let value):
                onSuccess(value)
            case .failure(let error):
                sortingSource = nil
                notice = { $0["stopped"] }
                errorText = { _ in error.localizedDescription }
            }
        }
    }

    func export(_ strings: AppStrings, matchesOnly: Bool = false) {
        guard worker == nil, let result else { return }
        let items: [InventoryItem]
        if matchesOnly {
            guard isFiltering, let matches = searchResults?.matchingItems, !matches.isEmpty else { return }
            items = matches
        } else {
            items = result.items
        }
        let panel = NSSavePanel()
        panel.title = strings["export"]
        panel.prompt = strings["save"]
        panel.allowedContentTypes = [.commaSeparatedText]
        let baseName = folder?.lastPathComponent ?? strings["inventory"]
        panel.nameFieldStringValue = (matchesOnly ? strings.format("filteredFilename", baseName) : baseName) + ".csv"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try Inventory.saveCSV(items, to: destination, strings: strings)
            let partial = !result.issues.isEmpty
            notice = { $0.format("saved", destination.lastPathComponent) + (partial ? $0["partial"] : "") }
        } catch { errorText = { _ in error.localizedDescription } }
    }
}
