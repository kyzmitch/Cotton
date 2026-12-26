# Proposal

## Why

HLS strategy A (`AVAssetDownloadURLSession`) can keep a `.movpkg` for offline playback inside Cotton, but it cannot export a standalone file, cannot send `Referer`, and cannot add per-request headers. Sites whose CDNs gate on `Referer`, and users who need a file in Documents / the Files app, still cannot save those videos. Strategy B is the planned opt-in fallback from `web-video-sniffer-and-downloads` design Decision 16; this change records that plan so it survives that change's archive.

## What Changes

- Add a built-in HLS download engine: native playlist parser, bounded-concurrency segment downloader with page cookies / `Referer` / `User-Agent`, AES-128 decryption, and assembly to a playable file (`mux.js` for MPEG-TS → MP4).
- Write the assembled file under Documents so it appears in the Files app and can be shared, unlike strategy A's in-app-only package.
- Add an "HLS download method" row in the Downloads menu section with `HLSDownloadEngine` (`apple` default, `builtIn` experimental). Read the setting at tap time.
- Keep strategy A as the default engine. Register strategy B next to A behind `VideoDownloadStrategy` so the quality picker, row, and use case stay unchanged.
- After an Apple-engine HLS download fails, start the built-in downloader. Default is automatic (no prompt). A Downloads menu row lets the user choose "start automatically" or "ask first". The row and its footer explain that the built-in downloader is Cotton's own HLS engine: it sends the page `Referer` and saves a file in Documents / the Files app.
- Reuse the same refusals as A: live playlists, `SAMPLE-AES`, `skd://`, and `protected` sources.
- Vendor `mux.js` at a pinned Apache-2.0 version with its notice. Do not add GPL components.
- Use a built-in HLS peak-disk factor of **2.01×**, the ratio measured on Apple bipbop streams in task 3.2 (separate-audio mux was the highest at 2.00×).

## Capabilities

### New Capabilities

- `hls-manual-download`: Built-in HLS engine — playlist parsing, segment download with page request context, AES-128, assembly to a standalone file, progress/cancel/cleanup, and the same live/DRM refusals as strategy A.

### Modified Capabilities

- `video-download`: HLS is no longer Apple-engine-only. The HLS download method read at tap time selects Apple (`.movpkg`, in-app playback) or Built-in (Documents / Files-app file, page `Referer`). Request context, completed-row actions, free-space peak factor, menu rows, and strategy dispatch follow the active engine.

## Impact

- **CottonNetworking**: new manual HLS strategy beside `AppleHLSDownloadStrategy`; playlist parser; segment `URLSession` downloader; AES-128; `JSContext` host for `mux.js`.
- **Domain / app**: `HLSDownloadEngine` enum, `ApplicationEnumFeature` key `ios.downloads.hls_engine`, `HLSBuiltInRetryPolicy` enum, key `ios.downloads.hls_builtin_retry`, menu rows, automatic or asked built-in retry after an Apple failure, Documents file naming that reuses the existing quality suffix.
- **Dependencies**: vendored `mux.js` (Apache-2.0). No `mux.js` in the current shipping change.
- **Disk**: peak use is segments plus the assembled file (higher than strategy A's ~1.0× package-only factor); free-space check must use the built-in strategy's own `peakDiskUse` (measured factor 2.01×).
- **Out of scope**: MSE / `blob:` capture, DASH download, live HLS, DRM circumvention.
