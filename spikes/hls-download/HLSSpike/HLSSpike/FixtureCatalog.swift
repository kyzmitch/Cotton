import Foundation

enum SpikeFixture: String, CaseIterable, Identifiable {
    case smokeTS = "smoke-ts/index.m3u8"
    case vodTS = "vod-ts/master.m3u8"
    case vodFMP4 = "vod-fmp4/master.m3u8"
    case vodSeparateAudio = "vod-separate-audio/master.m3u8"
    case gateCookie = "gate/cookie/smoke-ts/index.m3u8"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .smokeTS:
            return "smoke-ts"
        case .vodTS:
            return "vod-ts"
        case .vodFMP4:
            return "vod-fmp4"
        case .vodSeparateAudio:
            return "vod-separate-audio"
        case .gateCookie:
            return "gate/cookie"
        }
    }

    func url(macIP: String, port: Int = 8765) -> String? {
        let host = macIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return nil }
        return "http://\(host):\(port)/\(rawValue)"
    }
}