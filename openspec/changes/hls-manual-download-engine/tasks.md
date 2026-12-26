## 1. Playlist parser and refusals

- [x] 1.1 Add a native HLS playlist parser that turns a master playlist into `VideoQualityOption` values and a media playlist into segments, `EXT-X-MAP`, `EXT-X-BYTERANGE`, `EXT-X-KEY`, and `EXT-X-ENDLIST`; Swift Testing covers master, media, byte-range, and AES-128 fixtures
- [x] 1.2 Reuse the Apple-engine refusal rules (live, `SAMPLE-AES`, `skd://`, `protected`) and verify tests that no segment request is made

## 2. Segment download, AES-128, and assembly

- [x] 2.1 Implement a bounded-concurrency segment downloader that sends cookies, `Referer`, and `User-Agent` on playlist, key, and segment requests; tests with a stub protocol prove the headers and that cancel deletes temporary files
- [x] 2.2 Decrypt AES-128 segments with the playlist IV or media sequence number; tests cover both IV sources
- [x] 2.3 Assemble fMP4 by concatenating the init segment and media segments into one Documents file; tests play or at least parse the result
- [x] 2.4 Vendor pinned `mux.js` (Apache-2.0) with its notice and transmux MPEG-TS to MP4 in `JSContext`; tests cover an H.264/AAC fixture and drop other codecs from the picker
- [x] 2.5 Handle a separate audio rendition by downloading the audio playlist and muxing when compatible, otherwise report unsupported; tests cover both outcomes

## 3. Strategy, disk, and registration

- [x] 3.1 Implement `ManualHLSDownloadStrategy` as a `VideoDownloadStrategy` (`qualityOptions`, `download`, `peakDiskUse`) and verify it never exposes Apple download types
- [x] 3.2 Start the built-in peak factor at 2.0×; measure peak disk use on a known stream, replace 2.0 with the measured ratio used by `EnsureFreeSpaceUseCase`; tests prove the check uses that factor
- [x] 3.3 Register the manual strategy next to `AppleHLSDownloadStrategy` in `DownloadVideoSourceUseCase` and verify strategy selection tests for both engines

## 4. Setting, menu, and built-in retry

- [x] 4.1 Add `HLSDownloadEngine` (`apple`, `builtIn`) persisted as `ios.downloads.hls_engine` with default Apple; Swift Testing covers default and persistence
- [x] 4.2 Add the "HLS download method" menu row and footer (`en`, `ru`) that explain Built-in is Cotton's own HLS downloader (sends `Referer`, saves a Files-app file); verify the row appears only with the video-download flag
- [x] 4.3 Read the setting at tap time so Built-in writes a Documents file and Apple still writes a `.movpkg`; tests cover both paths
- [x] 4.4 Add `HLSBuiltInRetryPolicy` (`automatic`, `ask`) persisted as `ios.downloads.hls_builtin_retry` with default `automatic`; Swift Testing covers default and persistence
- [x] 4.5 Add the Apple-failure retry menu row and footer (`en`, `ru`) with "Start the built-in downloader automatically" and "Ask before starting the built-in downloader"; the copy explains what the built-in downloader is
- [x] 4.6 On Apple-engine failure, start Built-in automatically when the policy is `automatic`, and show "Try built-in downloader" only when the policy is `ask`; tests cover automatic start, asked start, cancel, shared refusal, and no second retry after Built-in fails

## 5. Integration verification

- [x] 5.1 Run SwiftLint, CottonNetworking / use-case / app tests for this change, and a device check of a `Referer`-gated HLS page plus Files-app visibility of the assembled file

## Workflow follow-up

- [x] After `web-video-sniffer-and-downloads` is archived, add a `video-download` delta so HLS is no longer specified as Apple-engine-only.
- Archive this change after review.
