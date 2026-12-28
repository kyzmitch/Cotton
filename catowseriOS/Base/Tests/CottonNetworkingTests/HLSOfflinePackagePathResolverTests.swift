import Foundation
import Testing
@testable import CottonNetworking

@Suite
struct HLSOfflinePackagePathResolverTests {
  private let containerID = "00000000-0000-0000-0000-000000000099"
  private var home: String {
    "/var/mobile/Containers/Data/Application/\(containerID)"
  }

  @Test func relativePathRoundTripsFromHomePrefixedAbsolutePath() {
    let relative = "Library/com.apple.UserManagedAssets/ABC/clip.movpkg"
    let absolute = URL.offlinePackageAbsoluteURL(relativePath: relative, homeDirectory: home)
    #expect(absolute.offlinePackageRelativePath(homeDirectory: home) == relative)
  }

  @Test func relativePathHandlesNofollowAndPrivatePrefixes() {
    let sample = """
    /.nofollow/private/var/mobile/Containers/Data/Application/\(containerID)/Library/com.apple.UserManagedAssets.A/HLSSpike smoke.movpkg
    """.trimmingCharacters(in: .whitespacesAndNewlines)
    let expected = "Library/com.apple.UserManagedAssets.A/HLSSpike smoke.movpkg"
    #expect(
      sample.offlinePackageRelativePath(homeDirectory: home) == expected
    )
    let resolved = URL.offlinePackageAbsoluteURL(relativePath: expected, homeDirectory: home)
    #expect(resolved.path == "\(home)/\(expected)")
  }

  @Test func backupExclusionCanBeSetOnPackageDirectory() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
      .appendingPathComponent("pkg.movpkg", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }

    try directory.setExcludedFromBackup()
    let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
    #expect(values.isExcludedFromBackup == true)
  }
}