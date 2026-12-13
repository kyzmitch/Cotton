import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var runner = HLSDownloadRunner()
    @State private var serverURL = ""
    @State private var tryAllRungs = false
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("HLS strategy A spike (9.1.4–9.1.5)")
                    .font(.headline)
                Text("Point at the Mac server (`python3 server.py`). On device use your Mac LAN IP, not 127.0.0.1.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
}