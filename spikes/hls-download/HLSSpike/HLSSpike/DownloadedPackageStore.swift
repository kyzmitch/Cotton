import Foundation

struct StoredDownload: Codable, Identifiable, Equatable {
    let id: UUID
    let relativePath: String
    let fixtureName: String
    let variantLabel: String
    let sizeBytes: Int64
    let downloadedAt: Date

    func resolvedURL() -> URL {
        DownloadedPackageStore.absoluteURL(relativePath: relativePath)
    }

    var absoluteURL: URL? {
        let url = resolvedURL()
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

enum DownloadRegisterResult {
    case success(StoredDownload)
    case failure(String)
}

@MainActor
final class DownloadedPackageStore: ObservableObject {
    private static let storageKey = "hlsspike.downloadedPackages"

    @Published private(set) var downloads: [StoredDownload] = []

    var mostRecentPackageURL: URL? {
        downloads.first?.absoluteURL
    }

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

    @discardableResult
    func registerDownload(
        packageURL: URL,
        fixtureName: String,
        variantLabel: String,
        sizeBytes: Int64
    ) -> DownloadRegisterResult {
        let home = NSHomeDirectory()
        guard let relativePath = Self.relativePath(from: packageURL) else {
            return .failure(
                "could not compute relative path; download=\(packageURL.path) home=\(home)"
            )
        }
        let resolved = Self.absoluteURL(relativePath: relativePath)
        guard FileManager.default.fileExists(atPath: resolved.path) else {
            return .failure(
                "resolved path missing; relative=\(relativePath) resolved=\(resolved.path) download=\(packageURL.path)"
            )
        }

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
        return .success(entry)
    }

    func rescanDisk(log: (String) -> Void) -> Int {
        log("rescan disk: searching Library/com.apple.UserManagedAssets.* for .movpkg")
        let packageURLs = Self.discoverManagedAssetPackages()
        log("rescan disk: found \(packageURLs.count) .movpkg bundle(s)")
        var added = 0
        for packageURL in packageURLs {
            guard let relativePath = Self.relativePath(from: packageURL) else {
                log("rescan skip (no relative path): \(packageURL.path)")
                continue
            }
            if downloads.contains(where: { $0.relativePath == relativePath }) {
                continue
            }
            let resolved = Self.absoluteURL(relativePath: relativePath)
            guard FileManager.default.fileExists(atPath: resolved.path) else {
                log("rescan skip (resolved missing): \(relativePath)")
                continue
            }
            let size = Self.directoryByteSize(at: packageURL)
            let label = packageURL.deletingPathExtension().lastPathComponent
            let entry = StoredDownload(
                id: UUID(),
                relativePath: relativePath,
                fixtureName: label,
                variantLabel: "rescanned",
                sizeBytes: size,
                downloadedAt: Date()
            )
            downloads.append(entry)
            added += 1
            log("rescan added: \(label) (\(size) bytes)")
            log("  relative path: \(relativePath)")
            log("  resolved path: \(resolved.path)")
        }
        downloads.sort { $0.downloadedAt > $1.downloadedAt }
        if added > 0 {
            persist()
        }
        log("rescan disk: added \(added) package(s)")
        return added
    }

    func runPathSelfCheck(log: (String) -> Void) {
        let containerID = "00000000-0000-0000-0000-000000000099"
        let home = "/var/mobile/Containers/Data/Application/\(containerID)"
        let sampleDownload = """
        /.nofollow/private/var/mobile/Containers/Data/Application/\(containerID)/Library/com.apple.UserManagedAssets.5B4B9BFE-86F9-42DF-B044-4704F1879FCE/HLSSpike smoke.movpkg
        """.trimmingCharacters(in: .whitespacesAndNewlines)

        let relative = Self.relativePath(fromAbsolutePath: sampleDownload, homeDirectory: home)
        let expected = "Library/com.apple.UserManagedAssets.5B4B9BFE-86F9-42DF-B044-4704F1879FCE/HLSSpike smoke.movpkg"
        log("path self-check sample download: \(sampleDownload)")
        log("path self-check sample home: \(home)")
        log("path self-check relative: \(relative ?? "nil")")
        log("path self-check expected: \(expected)")
        let passed = relative == expected
        log("path self-check: \(passed ? "PASSED" : "FAILED")")
        #if DEBUG
        assert(passed, "DownloadedPackageStore path self-check failed")
        #endif
    }

    @discardableResult
    func deleteDownload(_ download: StoredDownload) -> Int64 {
        let url = Self.absoluteURL(relativePath: download.relativePath)
        var freed: Int64 = 0
        if FileManager.default.fileExists(atPath: url.path) {
            freed = Self.directoryByteSize(at: url)
            try? FileManager.default.removeItem(at: url)
        }
        downloads.removeAll { $0.id == download.id }
        persist()
        return freed
    }

    // MARK: - Path helpers

    nonisolated static func relativePath(from absoluteURL: URL) -> String? {
        relativePath(fromAbsolutePath: absoluteURL.path, homeDirectory: NSHomeDirectory())
    }

    nonisolated static func relativePath(fromAbsolutePath absolutePath: String, homeDirectory: String) -> String? {
        let normalizedAbsolute = normalizePath(absolutePath, resolveSymlinks: false)
        let normalizedHome = normalizePath(homeDirectory, resolveSymlinks: false)

        if normalizedAbsolute == normalizedHome {
            return nil
        }

        let homePrefix = normalizedHome.hasSuffix("/") ? normalizedHome : normalizedHome + "/"
        if normalizedAbsolute.hasPrefix(homePrefix) {
            let relative = String(normalizedAbsolute.dropFirst(homePrefix.count))
            return relative.isEmpty ? nil : relative
        }

        let containerID = (normalizedHome as NSString).lastPathComponent
        guard !containerID.isEmpty else { return nil }
        let anchor = "/Application/\(containerID)/"
        if let range = normalizedAbsolute.range(of: anchor) {
            let relative = String(normalizedAbsolute[range.upperBound...])
            return relative.isEmpty ? nil : relative
        }

        return nil
    }

    nonisolated static func absoluteURL(relativePath: String) -> URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(relativePath)
    }

    nonisolated private static func normalizePath(_ path: String, resolveSymlinks: Bool) -> String {
        var normalized = (path as NSString).standardizingPath
        if normalized.hasPrefix("/.nofollow") {
            normalized = String(normalized.dropFirst("/.nofollow".count))
        }
        if normalized.hasPrefix("/private/var/") {
            normalized = "/var/" + normalized.dropFirst("/private/var/".count)
        } else if normalized == "/private/var" {
            normalized = "/var"
        }
        if resolveSymlinks, FileManager.default.fileExists(atPath: path) {
            normalized = normalizePath((path as NSString).resolvingSymlinksInPath, resolveSymlinks: false)
        }
        return normalized
    }

    nonisolated private static func discoverManagedAssetPackages() -> [URL] {
        let libraryURL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: libraryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var packages: [URL] = []
        for entry in entries where entry.lastPathComponent.hasPrefix("com.apple.UserManagedAssets") {
            guard let enumerator = FileManager.default.enumerator(
                at: entry,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for case let item as URL in enumerator {
                if item.pathExtension == "movpkg" || item.lastPathComponent.hasSuffix(".movpkg") {
                    packages.append(item)
                }
            }
        }
        return packages
    }

    nonisolated static func directoryByteSize(at url: URL) -> Int64 {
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

    private func persist() {
        guard let data = try? JSONEncoder().encode(downloads) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}