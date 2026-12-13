import Foundation

struct StoredDownload: Codable, Identifiable, Equatable {
    let id: UUID
    let relativePath: String
    let fixtureName: String
    let variantLabel: String
    let sizeBytes: Int64
    let downloadedAt: Date

    var absoluteURL: URL? {
        let url = DownloadedPackageStore.absoluteURL(relativePath: relativePath)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

@MainActor
final class DownloadedPackageStore: ObservableObject {
    private static let storageKey = "hlsspike.downloadedPackages"

    @Published private(set) var downloads: [StoredDownload] = []

    init() {
        reload()
    }

    func reload() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([StoredDownload].self, from: data) else {
            downloads = []
            return
        }
        downloads = decoded.filter { $0.absoluteURL != nil }.sorted { $0.downloadedAt > $1.downloadedAt }
        if downloads.count != decoded.count {
            persist()
        }
    }

    func registerDownload(
        packageURL: URL,
        fixtureName: String,
        variantLabel: String,
        sizeBytes: Int64
    ) {
        guard let relativePath = Self.relativePath(from: packageURL) else { return }
        let entry = StoredDownload(
            id: UUID(),
            relativePath: relativePath,
            fixtureName: fixtureName,
            variantLabel: variantLabel,
            sizeBytes: sizeBytes,
            downloadedAt: Date()
        )
        downloads.removeAll { $0.relativePath == relativePath }
        downloads.insert(entry, at: 0)
        persist()
    }

    @discardableResult
    func deleteDownload(_ download: StoredDownload) -> Int64 {
        let url = Self.absoluteURL(relativePath: download.relativePath)
        var freed: Int64 = 0
        if FileManager.default.fileExists(atPath: url.path) {
            freed = directoryByteSize(at: url)
            try? FileManager.default.removeItem(at: url)
        }
        downloads.removeAll { $0.id == download.id }
        persist()
        return freed
    }

    nonisolated static func relativePath(from absoluteURL: URL) -> String? {
        let home = NSHomeDirectory()
        let path = absoluteURL.path
        guard path.hasPrefix(home) else { return nil }
        var relative = String(path.dropFirst(home.count))
        if relative.hasPrefix("/") {
            relative.removeFirst()
        }
        return relative.isEmpty ? nil : relative
    }

    nonisolated static func absoluteURL(relativePath: String) -> URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(relativePath)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(downloads) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    private func directoryByteSize(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: keys),
                  values.isRegularFile == true else {
                continue
            }
            if let allocated = values.totalFileAllocatedSize {
                total += Int64(allocated)
            } else if let fileSize = values.fileSize {
                total += Int64(fileSize)
            }
        }
        return total
    }
}