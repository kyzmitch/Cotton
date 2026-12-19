## 1. Playlist parser and refusals

- [ ] 1.1 Add a native HLS playlist parser that turns a master playlist into `VideoQualityOption` values and a media playlist into segments, `EXT-X-MAP`, `EXT-X-BYTERANGE`, `EXT-X-KEY`, and `EXT-X-ENDLIST`; Swift Testing covers master, media, byte-range, and AES-128 fixtures
- [ ] 1.2 Reuse the Apple-engine refusal rules (live, `SAMPLE-AES`, `skd://`, `protected`) and verify tests that no segment request is made

## 2. Segment download, AES-128, and assembly

- [ ] 2.1 Implement a bounded-concurrency segment downloader that sends cookies, `Referer`, and `User-Agent` on playlist, key, and segment requests; tests with a stub protocol prove the headers and that cancel deletes temporary files
- [ ] 2.2 Decrypt AES-128 segments with the playlist IV or media sequence number; tests cover both IV sources
- [ ] 2.3 Assemble fMP4 by concatenating the init segment and media segments into one Documents file; tests play or at least parse the result
- [ ] 2.4 Vendor pinned `mux.js` (Apache-2.0) with its notice and transmux MPEG-TS to MP4 in `JSContext`; tests cover an H.264/AAC fixture and drop other codecs from the picker
- [ ] 2.5 Handle a separate audio rendition by downloading the audio playlist and muxing when compatible, otherwise report unsupported; tests cover both outcomes

## 3. Strategy, disk, and registration

- [ ] 3.1 Implement `ManualHLSDownloadStrategy` as a `VideoDownloadStrategy` (`qualityOptions`, `download`, `peakDiskUse`) and verify it never exposes Apple download types
- [ ] 3.2 Measure peak disk use on a fixture and set the strategy B factor used by `EnsureFreeSpaceUseCase`; tests prove the check uses that factor
- [ ] 3.3 Register the manual strategy next to `AppleHLSDownloadStrategy` in `DownloadVideoSourceUseCase` and verify strategy selection tests for both engines

## 4. Setting, menu, and failed-row action

- [ ] 4.1 Add `HLSDownloadEngine` (`apple`, `builtIn`) persisted as `ios.downloads.hls_engine` with default Apple; Swift Testing covers default and persistence
- [ ] 4.2 Add the "HLS download method" menu row and footer (`en`, `ru`) and verify the row appears only with the video-download flag
- [ ] 4.3 Read the setting at tap time so Built-in writes a Documents file and Apple still writes a `.movpkg`; tests cover both paths
- [ ] 4.4 On Apple-engine failure, show "Try built-in method" and start B only when chosen; tests prove there is no automatic retry

## 5. Integration verification

- [ ] 5.1 Run SwiftLint, CottonNetworking / use-case / app tests for this change, and a device check of a `Referer`-gated HLS page plus Files-app visibility of the assembled file

## Workflow follow-up

- After `web-video-sniffer-and-downloads` is archived, add a `video-download` delta so HLS is no longer specified as Apple-engine-only.
- Archive this change after review.
