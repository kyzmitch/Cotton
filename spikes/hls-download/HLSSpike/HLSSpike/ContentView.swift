import SwiftUI
import UIKit

struct ContentView: View {
    @AppStorage("hlsspike.macIP") private var macIP = ""
    @StateObject private var runner = HLSDownloadRunner()
    @State private var serverURL = ""
    @State private var tryAllRungs = false
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("HLS strategy A spike (9.1.4–9.1.5)")
                    .font(.headline)
                Text("Enter your Mac LAN IP, tap a fixture, then run. Use http:// only (no TLS).")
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

                Toggle("Try all rungs even after success", isOn: $tryAllRungs)

                Button(isRunning ? "Running…" : "Run download + export") {
                    guard !isRunning else { return }
                    isRunning = true
                    Task {
                        await runner.run(playlistURLString: serverURL, tryAllRungs: tryAllRungs)
                        isRunning = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunning)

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

                ScrollView {
                    Text(runner.logText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding()
            .navigationTitle("HLSSpike")
        }
    }

    private func applyFixture(_ fixture: SpikeFixture) {
        if let url = fixture.url(macIP: macIP) {
            serverURL = url
        } else {
            serverURL = "http://<mac-ip>:8765/\(fixture.rawValue)"
        }
    }
}