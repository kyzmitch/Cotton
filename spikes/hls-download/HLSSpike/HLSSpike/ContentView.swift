import SwiftUI
import UIKit

struct ContentView: View {
    @AppStorage("hlsspike.macIP") private var macIP = ""
    @StateObject private var runner = HLSDownloadRunner()
    @StateObject private var downloadStore = DownloadedPackageStore()
    @StateObject private var playbackSession = OfflinePlaybackSession()
    @State private var serverURL = ""
    @State private var variantPreference: VariantPreference = .highest
    @State private var runExportLadder = false
    @State private var tryAllExportRungs = false
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("HLS strategy A spike — offline playback")
                        .font(.headline)
                    Text("Download the .movpkg for in-app playback. Use http:// only (no TLS).")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField("192.168.x.x", text: $macIP)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)
                        .textFieldStyle(.roundedBorder)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(SpikeFixture.allCases) { fixture in
                                Button(fixture.label) {
                                    applyFixture(fixture)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }

                    TextField("http://<mac-ip>:8765/smoke-ts/index.m3u8", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textFieldStyle(.roundedBorder)

                    Picker("Variant", selection: $variantPreference) {
                        ForEach(VariantPreference.allCases) { preference in
                            Text(preference.label).tag(preference)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("Run export ladder (rungs 1–5)", isOn: $runExportLadder)
                    if runExportLadder {
                        Toggle("Try all export rungs even after success", isOn: $tryAllExportRungs)
                    }

                    HStack(spacing: 8) {
                        Button(isRunning ? "Running…" : "Run download") {
                            guard !isRunning else { return }
                            isRunning = true
                            Task {
                                await runner.run(
                                    playlistURLString: serverURL,
                                    variantPreference: variantPreference,
                                    runExportLadder: runExportLadder,
                                    tryAllExportRungs: tryAllExportRungs,
                                    downloadStore: downloadStore
                                )
                                isRunning = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isRunning)

                        Button("Play downloaded") {
                            guard let url = downloadStore.mostRecentPackageURL else { return }
                            Task {
                                await playPackage(at: url)
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(downloadStore.mostRecentPackageURL == nil)
                    }

                    downloadedSection

                    HStack(spacing: 12) {
                        Button("Copy log") {
                            UIPasteboard.general.string = runner.logText
                        }
                        .buttonStyle(.bordered)
                        .disabled(runner.logLines.isEmpty)

                        ShareLink(item: runner.logText) {
                            Label("Share log", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                        .disabled(runner.logLines.isEmpty)
                    }

                    Text(runner.logText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .padding()
            }
            .navigationTitle("HLSSpike")
            .onAppear {
                downloadStore.runPathSelfCheck { runner.logLine($0) }
            }
            .sheet(isPresented: $playbackSession.isPresentingPlayer, onDismiss: {
                playbackSession.dismissPlayer()
                runner.persistLog()
            }) {
                if let player = playbackSession.player {
                    AVPlayerViewControllerRepresentable(player: player)
                        .ignoresSafeArea()
                }
            }
        }
    }

    @ViewBuilder
    private var downloadedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Downloaded")
                    .font(.subheadline.bold())
                Spacer()
                Button("Rescan disk") {
                    _ = downloadStore.rescanDisk { runner.logLine($0) }
                    runner.persistLog()
                }
                .buttonStyle(.bordered)
            }
            if downloadStore.downloads.isEmpty {
                Text("No saved downloads yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(downloadStore.downloads) { download in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(download.fixtureName)
                            .font(.caption.bold())
                        Text("\(download.variantLabel) · \(byteLabel(download.sizeBytes))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            Button("Play") {
                                guard let url = download.absoluteURL else { return }
                                Task {
                                    await playPackage(at: url)
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("Delete", role: .destructive) {
                                let freed = downloadStore.deleteDownload(download)
                                runner.logLine("deleted \(download.fixtureName): freed \(byteLabel(freed))")
                                runner.persistLog()
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(8)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private func playPackage(at url: URL) async {
        await playbackSession.play(packageURL: url) { runner.logLine($0) }
        runner.persistLog()
    }

    private func applyFixture(_ fixture: SpikeFixture) {
        if let url = fixture.url(macIP: macIP) {
            serverURL = url
        } else {
            serverURL = "http://<mac-ip>:8765/\(fixture.rawValue)"
        }
    }

    private func byteLabel(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}