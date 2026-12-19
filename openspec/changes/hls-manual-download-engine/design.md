# Design

## Context

See `proposal.md` for motivation. Strategy A (`AppleHLSDownloadStrategy`) is the only HLS engine today. It implements `VideoDownloadStrategy` (`qualityOptions`, `download`, `peakDiskUse`) and is registered in one place in `DownloadVideoSourceUseCase`. The spike showed Apple's API cannot export a `.movpkg` and has no public `Referer` option (`web-video-sniffer-and-downloads` Decisions 8 and 16).

Constraints: keep AVFoundation download types inside the Apple strategy; keep the use-case graph acyclic; Cotton licence is not GPL-compatible; `mux.js` is Apache-2.0.

## Goals / Non-Goals

**Goals:**
- A second `VideoDownloadStrategy` that writes a Documents file using Decision 6 headers.
- Menu settings for the HLS engine and for built-in retry after an Apple failure, without changing the quality picker contract.
- Same refusals as A.

**Non-Goals:**
- Replacing strategy A as the default.
- MSE / `blob:` capture, DASH, live HLS, DRM.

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

### 4. Engine setting
`HLSDownloadEngine` is an `Int` enum in `CoreBrowser/Models`, persisted as `ApplicationEnumFeature` key `ios.downloads.hls_engine`. Default remains Apple.

### 5. Built-in retry after an Apple failure
When an Apple-engine HLS download fails, Cotton starts the built-in downloader for the same source and quality. The default policy is automatic: no prompt. A second Downloads menu row, `HLSBuiltInRetryPolicy`, persisted as `ios.downloads.hls_builtin_retry`, has two values:

- `automatic` (default): start the built-in downloader without asking.
- `ask`: show "Try built-in downloader" on the failed row and start B only when the user chooses it.

The menu row title and footer name what the built-in downloader is: Cotton's own HLS engine, which sends the page `Referer` and saves a file in Documents / the Files app. The UI never labels it "strategy B".

Retry runs only after an Apple download attempt fails. It does not run when the user cancels, when the pre-tap free-space check already refused the download, or when the source was refused as live, `SAMPLE-AES`, `skd://`, or `protected` (the built-in engine uses the same refusals). Before an automatic retry, run the free-space check again with the built-in `peakDiskUse`, because B needs more room than A. A failed built-in download does not start a third attempt.

**Alternative:** retry only HTTP 403 — rejected for this change; Apple can also fail for other header or CDN reasons that the built-in engine can satisfy, and the menu already lets the user require a prompt.

### 6. Disk
`peakDiskUse` for the built-in engine is estimated variant size × a factor covering temporary segments plus the assembled file. Implementation starts at **2.0×**. Task 3.2 downloads a known stream, records the maximum disk used, and replaces 2.0 with that measured ratio. Reuse `EnsureFreeSpaceUseCase`.

## Risks / Trade-offs

- [mux.js in JSContext is slower than native transmux] → Acceptable for VOD; keep H.264/AAC only.
- [Peak disk ~2×] → Pre-tap free-space check uses B's factor; delete temps on cancel.
- [Separate audio mux fails on some streams] → Surface "unsupported" rather than a silent video-only file.
- [Built-in engine is easier to fingerprint] → Default remains Apple; Built-in is labelled experimental.
- [Automatic built-in retry sends a second burst of requests] → Default prefers finishing the download; the menu can require a prompt. Shared refusals and cancel skip retry.

## Migration Plan

1. Land parser + downloader behind the setting, default Apple.
2. Vendor `mux.js` with its notice.
3. Rollback: hide the menu rows and force Apple.

## Open Questions

None. The built-in peak factor starts at 2.0× and is replaced by the task 3.2 measurement. Built-in retry after an Apple failure is automatic by default, with a menu choice to ask first.
