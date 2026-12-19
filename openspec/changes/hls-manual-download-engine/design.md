# Design

## Context

See `proposal.md` for motivation. Strategy A (`AppleHLSDownloadStrategy`) is the only HLS engine today. It implements `VideoDownloadStrategy` (`qualityOptions`, `download`, `peakDiskUse`) and is registered in one place in `DownloadVideoSourceUseCase`. The spike showed Apple's API cannot export a `.movpkg` and has no public `Referer` option (`web-video-sniffer-and-downloads` Decisions 8 and 16).

Constraints: keep AVFoundation download types inside the Apple strategy; keep the use-case graph acyclic; Cotton licence is not GPL-compatible; `mux.js` is Apache-2.0.

## Goals / Non-Goals

**Goals:**
- A second `VideoDownloadStrategy` that writes a Documents file using Decision 6 headers.
- Menu setting and explicit failed-row retry without changing the quality picker contract.
- Same refusals as A.

**Non-Goals:**
- Replacing strategy A as the default.
- MSE / `blob:` capture, DASH, live HLS, DRM.
- Automatic fallback on 403.

## Decisions

### 1. Manual engine behind `VideoDownloadStrategy`
`ManualHLSDownloadStrategy` implements the existing protocol. `DownloadVideoSourceUseCase` picks A or B from `HLSDownloadEngine` at tap time. The picker, row, and file-name suffix stay engine-agnostic.

**Alternative:** a separate use case — rejected; the UI already talks only to `DownloadVideoSourceUseCase`.

### 2. Native parser, URLSession segments, CryptoKit AES-128
Master playlist → `VideoQualityOption`. Media playlist → segments, `EXT-X-MAP`, `EXT-X-BYTERANGE`, `EXT-X-KEY`, `EXT-X-ENDLIST`. Segment downloads use bounded concurrency and the page context. AES-128 IV comes from the playlist or the media sequence number.

**Alternative:** wrap a third-party downloader — rejected; request context and cancellation need to stay in-process.

### 3. Assembly
fMP4: concatenate init + segments. MPEG-TS: transmux with vendored `mux.js` in `JSContext` (no WKWebView). First version supports H.264 / AAC only; other codecs are dropped from the picker.

Separate audio renditions: download the audio playlist and mux with `AVMutableComposition` passthrough when both tracks are compatible; otherwise report unsupported.

### 4. Setting and retry
`HLSDownloadEngine` is an `Int` enum in `CoreBrowser/Models`, persisted as `ApplicationEnumFeature` key `ios.downloads.hls_engine`. Failed Apple rows show "Try built-in method"; no automatic retry (Decision 16 leaning).

### 5. Disk
`peakDiskUse` for B is estimated variant size × a factor covering segments + output (measure during implementation; start at 2.0× until measured). Reuse `EnsureFreeSpaceUseCase`.

## Risks / Trade-offs

- [mux.js in JSContext is slower than native transmux] → Acceptable for VOD; keep H.264/AAC only.
- [Peak disk ~2×] → Pre-tap free-space check uses B's factor; delete temps on cancel.
- [Separate audio mux fails on some streams] → Surface "unsupported" rather than a silent video-only file.
- [Built-in engine is easier to fingerprint] → Default remains Apple; Built-in is labelled experimental.

## Migration Plan

1. Land parser + downloader behind the setting, default Apple.
2. Vendor `mux.js` with its notice.
3. Rollback: hide the menu row and force Apple.

## Open Questions

- Exact HLS peak factor for strategy B (measure on device).
- Whether a later version should auto-retry 403 with B (not in v1).
