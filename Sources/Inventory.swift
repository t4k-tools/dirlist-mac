import Foundation

final class InventoryItem: Identifiable {
    let url: URL
    let size: Int?
    let modified: Date?
    let name: String
    let fileExtension: String
    let isDirectory: Bool
    private var descendants: [InventoryItem] = []
    var children: [InventoryItem]? { descendants.isEmpty ? nil : descendants }

    init(url: URL, size: Int?, modified: Date?, isDirectory: Bool) {
        self.url = url
        self.size = size
        self.modified = modified
        self.isDirectory = isDirectory
        self.name = url.lastPathComponent
        self.fileExtension = isDirectory ? "" : url.pathExtension
    }

    func addChild(_ item: InventoryItem) {
        descendants.append(item)
    }

    var sortSize: Int { size ?? -1 }
    var sortDate: Date { modified ?? .distantPast }
    var id: URL { url }
    var folder: String { url.deletingLastPathComponent().path }
}

struct ScanResult {
    var cached: InventoryStamp?
    var storeError: String?
    var items: [InventoryItem] = []
    var roots: [InventoryItem] = []
    var issues: [String] = []

    mutating func sort(using primary: KeyPathComparator<InventoryItem>) throws {
        let byExtension = primary.keyPath == \InventoryItem.fileExtension
        let byPath = primary.keyPath == \InventoryItem.folder
        let byName = primary.keyPath == \InventoryItem.name
        let namePrecedes: ComparisonResult = primary.order == .forward ? .orderedAscending : .orderedDescending
        var flat: [InventoryItem] = []
        flat.reserveCapacity(items.count)

        func sortLevel(_ rows: [InventoryItem]) throws -> [InventoryItem] {
            var siblings = try rows.sorted { a, b in
                try Task.checkCancellation()
                // All siblings share their parent path. Equal extensions also need only the name comparison.
                if !byName && !byPath && !(byExtension && a.fileExtension == b.fileExtension) {
                    let comparison = primary.compare(a, b)
                    if comparison != .orderedSame { return comparison == .orderedAscending }
                }
                return a.name.localizedStandardCompare(b.name) == namePrecedes
            }
            for index in siblings.indices {
                try Task.checkCancellation()
                let row = siblings[index]
                if let children = row.children {
                    let branch = InventoryItem(url: row.url, size: row.size, modified: row.modified, isDirectory: true)
                    siblings[index] = branch
                    flat.append(branch)
                    for child in try sortLevel(children) { branch.addChild(child) }
                } else {
                    flat.append(row)
                }
            }
            return siblings
        }

        roots = try sortLevel(roots)
        items = flat
    }
}

struct InventorySearchResults {
    var rows: [InventoryItem] = []
    var depths: [URL: Int] = [:]
    private(set) var matchingItems: [InventoryItem] = []
    var matchCount: Int { matchingItems.count }

    init(roots: [InventoryItem], query: String) throws {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let suffixSearch = query.hasPrefix(".") && query.count > 1

        func visit(_ item: InventoryItem, depth: Int) throws {
            try Task.checkCancellation()
            let matches: Bool
            if suffixSearch {
                matches = !item.isDirectory && item.name.range(of: query, options: options.union([.anchored, .backwards])) != nil
            } else {
                matches = item.name.range(of: query, options: options) != nil
            }

            // Keep the parent before its matches, and discard whole branches with no match.
            let index = rows.count
            rows.append(item)
            if matches { matchingItems.append(item) }
            for child in item.children ?? [] { try visit(child, depth: depth + 1) }
            if matches || rows.count > index + 1 {
                depths[item.id] = depth
            } else {
                rows.removeLast()
            }
        }

        for root in roots { try visit(root, depth: 0) }
    }
}

enum Inventory {
    static func scan(folder: URL, recursive: Bool, hidden: Bool,
                     progress: (Int) -> Void = { _ in }) throws -> ScanResult {
        var result = ScanResult()
        let options: FileManager.DirectoryEnumerationOptions = hidden ? [] : [.skipsHiddenFiles]
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let requestedKeys = Array(keys)
        let clock = ContinuousClock()
        var nextProgress = clock.now.advanced(by: .milliseconds(200))

        func visit(_ directory: URL, parent: InventoryItem?) throws {
            try Task.checkCancellation()
            let entries: [URL]
            do {
                entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: requestedKeys, options: options)
            } catch {
                result.issues.append("\(directory.path) — \(error.localizedDescription)")
                return
            }
            for url in entries {
                try Task.checkCancellation()
                if InventoryStore.isStoreFile(url.lastPathComponent) { continue }
                let values: URLResourceValues
                do {
                    values = try url.resourceValues(forKeys: keys)
                } catch {
                    result.issues.append("\(url.path) — \(error.localizedDescription)")
                    continue
                }
                let isDir = values.isDirectory == true && values.isSymbolicLink != true
                let item = InventoryItem(url: url, size: isDir ? nil : values.fileSize, modified: values.contentModificationDate, isDirectory: isDir)
                result.items.append(item)
                if let parent {
                    parent.addChild(item)
                } else {
                    result.roots.append(item)
                }
                if clock.now >= nextProgress {
                    progress(result.items.count)
                    nextProgress = clock.now.advanced(by: .milliseconds(200))
                }
                if recursive && isDir {
                    do {
                        if try url.resourceValues(forKeys: [.isPackageKey]).isPackage != true {
                            try visit(url, parent: item)
                        }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        result.issues.append("\(url.path) — \(error.localizedDescription)")
                    }
                }
            }
        }
        try visit(folder, parent: nil)
        return result
    }

    static func saveCSV(_ items: [InventoryItem], to destination: URL, strings: AppStrings) throws {
        let dates = ISO8601DateFormatter()
        func field(_ value: String) -> String {
            "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let headers = ["name", "path", "extension", "type", "sizeBytes", "modifiedUTC"].map { strings[$0] }
        var csv = "\u{feff}" + headers.joined(separator: ";") + "\r\n"
        for item in items {
            let values = [item.name, item.folder, item.fileExtension, item.isDirectory ? strings["folder"] : strings["file"],
                          item.size.map(String.init) ?? "", item.modified.map(dates.string(from:)) ?? ""]
            csv += values.map(field).joined(separator: ";") + "\r\n"
        }
        try Data(csv.utf8).write(to: destination, options: .atomic)
    }
}
