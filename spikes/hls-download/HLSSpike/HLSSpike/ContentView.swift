import SwiftUI

struct ContentView: View {
    @StateObject private var runner = HLSDownloadRunner()
    @State private var serverURL = "http://127.0.0.1:8765/smoke-ts/index.m3u8"
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("HLS strategy A spike (9.1.4–9.1.5)")
                    .font(.headline)
                Text("Point at the Mac server (`python3 server.py`). On device use your Mac LAN IP, not 127.0.0.1.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Master / media playlist URL", text: $serverURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                Button(isRunning ? "Running…" : "Run download + export") {
                    guard !isRunning else { return }
                    isRunning = true
                    Task {
                        await runner.run(playlistURLString: serverURL)
                        isRunning = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunning)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(runner.logLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(.caption, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding()
            .navigationTitle("HLSSpike")
        }
    }
}