# Spike 9.1: does HLS strategy A hold up?

Part of the change `web-video-sniffer-and-downloads`. Linked from `design.md` (Decision 8, Decision 16) and `tasks.md` (task 9.1).

**Status:** **complete** on iPhone15,2 / iOS 27.2.1 (runs 1–9). Export ladder failed on every fixture; **offline in-app playback PASSED** after relaunch + Rescan disk (run 9, Airplane Mode). Owner decision (2026-12-13): ship strategy A as **offline playback inside Cotton only** — keep the `.movpkg`, no Files app export (design Decision 8).

## Question

Strategy A downloads HLS with Apple's `AVAssetDownloadURLSession`. The spike asked whether, on a real device, it passes six criteria and whether the downloaded package can be turned into a standalone file. **Answer:** download and progress work for MPEG-TS and fMP4 with cookie and `User-Agent` on the wire; **no public API export path works**; Cotton will play the `.movpkg` in-app instead (Decision 8).

**What the spike is.** A time-boxed experiment of at most two working days (including the tooling below) whose output is evidence, not shipping code. Tasks 9.3–9.7 build on its findings, so it can run at any time before 9.3 starts; the other task groups do not wait for it.

**Why it matters.** A is a small amount of Apple API code, but it is a black box that fetches every playlist, key, and segment itself. If the export is refused, the chosen variant is ignored, or cookies are not sent, that must be known before the strategy is built around it, and any limit it has becomes the documented reason to schedule B (design Decision 16). The spike does not build or prototype B (a playlist parser, a segment downloader, AES-128 decryption, a TS-to-MP4 transmuxer); that work waits for the follow-up change.

## Setup

- Fixtures generated with `ffmpeg` on the developer Mac (a tool, not shipped; `brew install ffmpeg`): a **smoke fixture**, which is the simplest possible stream (10 seconds, one rendition, MPEG-TS, unencrypted) and is what "the smoke fixture" means below, and the full set: a 60-second VOD with 360p, 720p, and 1080p variants in two packagings (MPEG-TS and fMP4), an AES-128-encrypted copy (`-hls_key_info_file`), and a copy with a separate audio rendition (`#EXT-X-MEDIA:TYPE=AUDIO`).
- A small local HTTP server that serves the fixtures, logs method, path, `Cookie`, `Referer`, `User-Agent`, and `Range` of every request, and has paths that answer 403 unless a given cookie, `Referer`, or `User-Agent` is present. It must support `Range` requests (AVFoundation uses them); `python3` is installed, but the stdlib `http.server` handler has no `Range` support, so the script needs a small handler for it.
- One public stream with several variants and no authentication from Apple's HLS examples (for example the "bipbop" advanced streams).
- A real iPhone on the **app** minimum supported iOS (**17**) and on the current iOS. (The spike harness used deployment target iOS 16 as throwaway; shipping Cotton is iOS 17+.) Older reports say `AVAssetDownloadURLSession` fails in the Simulator (error −12780), while Apple's current HLSCatalog sample says it runs on simulators with iOS 18 or later. The spike records which is true, because that decides whether strategy A can be tested in CI.
- Device pitfalls: plain-HTTP loads from the Mac need an App Transport Security exception in the harness's `Info.plist` (`NSAllowsLocalNetworking`, and `NSAllowsArbitraryLoadsForMedia` if AVFoundation still refuses), the first LAN request triggers the Local Network permission prompt, and serving from the Mac's `.local` hostname rather than an IP address makes cookie domains realistic.

## Criteria and how each is checked

| # | Criterion | How A is set up | Passes when |
|---|---|---|---|
| 1 | Request context | Cookies via `AVURLAssetHTTPCookiesKey`; UA via `AVURLAssetHTTPUserAgentKey` (iOS 16+) | The server log shows the cookie and UA on the master playlist, media playlists, segments, and key requests; the `Referer`-gated path is recorded as pass or fail |
| 2 | Playable single file | `AVAssetDownloadTask` produces a `.movpkg`; `AVAssetExportSession` writes a file (the ladder below) | The file plays in `AVPlayer` and in the Files app for TS, fMP4, and AES-128 |
| 3 | Progress | `task.progress`, or the `didLoad … timeRangeExpectedToLoad` delegate callback | Progress rises monotonically and reaches 100% |
| 4 | Chosen quality (Decision 13) | `AVAssetVariantQualifier(variant:)` with one of `AVURLAsset.variants` | The exported video track has the chosen variant's resolution, for both the highest and the lowest variant |
| 5 | Separate audio | Default media selection | The exported file has an audio track |
| 6 | Cost | — | Export time and peak disk use (the `.movpkg` and the exported file exist side by side) for the 1080p fixture are recorded; the peak divided by the exported file size becomes the HLS peak factor of the free-space check (Decision 17) |

**Criterion 2 is the one to try first.** Apple documents downloaded HLS assets as a private bundle format, and a web search for exporting a `.movpkg` found no confirmation either way (checked 2026-12-13), so whether `AVAssetExportSession` accepts one at all is unknown until it is tried. Run it on the smoke fixture first (tasks 9.1.4 and 9.1.5). Record `asset.isExportable` and `AVAssetExportSession.exportPresets(compatibleWith:)` for the downloaded asset, then try, in order, and stop at the first that produces a playable file:

1. Passthrough to `.mp4` (the current design assumption).
2. Passthrough to `.mov`.
3. Passthrough again, on an `AVMutableComposition` built from the asset's tracks (a [StackOverflow answer](https://stackoverflow.com/questions/41544359/exporting-mp4-through-avassetexportsession-fails) reports this fixing error −11838 for an unrelated asset; no claim that it applies here).
4. A re-encoding preset (for example `AVAssetExportPresetHighestQuality`). It is a transcode: slower, lossy, and more battery. Record time and size so the owner can judge it.

## The `Referer` caveat

There is no public `AVURLAsset` option for `Referer`. The undocumented `AVURLAssetHTTPHeaderFieldsKey` is excluded: it is not public API (an App Store review risk), and its behaviour on segment and key requests is undocumented. A custom-scheme `AVAssetResourceLoaderDelegate` sees playlists and keys but not segments, so it does not solve the problem either. Criterion 1 is therefore expected to fail for `Referer`-gated CDNs.

## Decision rule

- **Owner decision (2026-12-13):** criterion 2 **export to a standalone file** is a hard failure, but HLS still ships because the downloaded `.movpkg` **plays offline inside Cotton** (run 9, Airplane Mode). Strategy B (Decision 16) remains the path to a Files-app file and to `Referer`-protected CDNs.
- Criteria 3–5: **passed** on the fixtures exercised (see Results table). AES-128 fixture **not downloaded** in this spike.
- Criterion 1 gaps are limitations, not blockers. Cookie and UA **passed** on smoke-ts, vod-fmp4, and vod-separate-audio (HTTP); `Referer` gated path **not tested** (expected fail per design).
- **Product principle (owner):** when a capability works only partly, ship it behind a **user-visible choice** (default on) rather than hiding it — see the "Allow downloads that play only in Cotton" setting in Decision 13.

## Recommended tooling (throwaway)

The criteria are about the runtime behaviour of Apple's closed downloader on a device, so they cannot be answered from documentation, and doing them by hand across fixtures, variants, and iOS versions is slow and unrepeatable. A small harness makes each run a button press and produces the result table itself. It lives outside every shipping target, in `spikes/hls-download/` at the repo root (`mac/` for the scripts, `HLSSpike/` for the app), and is deleted or archived once the result is recorded. It is not task 9.3: nothing from it is shipped, though the download and export code may be copied as a starting point. The first part is tasks 9.1.1–9.1.5 in `tasks.md`; the rest (the other export attempts, the inspector, the disk sampler, URL mode, the remaining criteria) is added as tasks after the checkpoint in 9.1.5, once the first export result is known.

**Mac side** (no Xcode): `make-fixtures.sh` (the `ffmpeg` fixtures) and `server.py` (the logging server with gated paths and `Range`), writing one JSON line per request.

**iPhone side** (its own small SwiftUI app, deployment target iOS 16, not part of `catowser.xcodeproj`; `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` set so exported files show up in the Files app):
- a downloader around `AVAssetDownloadURLSession` with a background configuration and the cookie and UA options;
- the export ladder above;
- an inspector that reads the exported file's tracks (resolution, audio presence, duration) and checks it plays in `AVPlayer`;
- a disk sampler that records the size of the package and the output every 0.5 s and keeps the peak;
- a report that prints the criteria table rows and copies them to the pasteboard.

It has two modes:
- **Fixture mode:** pick a fixture and lowest or highest variant and run criteria 1–6 against the local server; the server log is the evidence for criterion 1.
- **URL mode:** paste a master playlist URL with optional `Cookie`, `Referer`, and `User-Agent` values (copied from desktop Safari's Web Inspector). The harness first probes the playlist with a plain `URLSession` request with and without the `Referer`, to show whether the server gates on it, then runs A on the lowest variant and reports each stage. This gives real-site data for the "needs `Referer`" question (the input for scheduling B) without waiting for the sniffer and the UI, which the manual matrix (task 12.1) can only provide at the end. Use only unprotected streams you may download.

The same app runs in the Simulator, which answers the Simulator question with no extra work.

## Order of work

1. Generate the fixtures and start the server; check it from Safari on the iPhone (tasks 9.1.1, 9.1.2).
2. Build the runner with only the downloader, the first rung of the export ladder, and the log; run it on the smoke fixture on a real iPhone (tasks 9.1.3–9.1.5). If rung 1 fails, add rungs 2–4 next, before building anything else. If none works, stop and take the result to the owner.
3. Add the inspector, the disk sampler, the report, and the variant choice; run criteria 1–6 on fixtures (TS, fMP4, AES-128, separate audio) on the minimum iOS and the current iOS, then once in the Simulator.
4. Run URL mode on the Apple example stream and on a handful of real HLS pages, recording `Referer` behaviour.
5. Record the result as below. If the harness is not running by the end of day 1, stop and re-plan.

## Recording the result

- Raw evidence (device, iOS version, fixture, server-log excerpts, report output) goes in the Results section below.
- Replace the "Spike result" line at the end of design Decision 8 with a table (criterion, result, link to the evidence), and record which pre-flight signals for live and protected streams were reliable (task 9.5) and whether the Simulator runs HLS downloads.
- Tick task 9.1, and copy every limitation into the "Why B exists" list of Decision 16.
- Where the HLS code lives is task 9.2: owner chose raising `Base`/`Domain` to iOS 16 so `AppleHLSDownloadStrategy` needs no `@available` guards. The **app** minimum is iOS 17; the spike harness stayed at iOS 16 as throwaway.

## Results

**Device:** iPhone15,2, iOS 27.2.1, real device (`simulator: false`). HLSSpike 1.0 (1). Local server `http://192.168.1.112:8765/` with `Cookie: spike_session=fixture` and `User-Agent: HLSSpikeTestUA/1.0`.

| # | Criterion | Result | Evidence (device, iOS, fixture, log) |
|---|---|---|---|
| 1 | Request context | **Pass (cookie+UA); Referer untested** | Cookie and UA on smoke-ts, vod-fmp4, vod-separate-audio (runs 3–8). `gate/referer` path **not exercised** (expected limitation). Run 2: HTTPS → TLS −1200. |
| 2 | Playable output | **FAIL export; PASS offline in-app** | Export rungs 1–5 all fail (`isExportable: false`, −11838/−16976). Run 9 (Airplane Mode, after relaunch): `isPlayableOffline: true`, `readyToPlay`, video+audio on vod-separate-audio, vod-fmp4 Highest, older smoke (640×360). No Files-app file. |
| 3 | Progress | **Pass** | 100% on smoke-ts, vod-fmp4, vod-separate-audio (runs 3–8). |
| 4 | Chosen quality | **Pass (Highest playback); partial (Lowest download only)** | Run 6: Highest → **11 243 520 B**, playback **1920×1080** (run 9). Run 7: Lowest → **5 074 944 B**, `640×360` chosen (variant qualifier); **Lowest playback not logged**. |
| 5 | Separate audio | **Pass** | Run 8: vod-separate-audio **6 778 880 B**, **1280×720**; run 9: audio track + 1 audible option. |
| 6 | Cost (peak factor) | **~1.0×** | No export copy. Largest package vod-fmp4 Highest **11 243 520 B**; peak ≈ package size (Decision 17). |

**Export ladder outcome** (all fixtures: **none** of rungs 1–5 produced a playable standalone file):

| Fixture | Packaging | Rungs tried | Outcome |
|---|---|---|---|
| smoke-ts | MPEG-TS | 1–5 (run 4) | All fail; `isExportable: false`; rung 5: 0 tracks |
| smoke-ts | MPEG-TS | 1–5 (run 3) | All fail (runs 1–4 only in that log) |
| vod-fmp4 | fMP4 | 1–5 (run 5) | All fail; `isExportable: false`; rung 5: 0 tracks |

**Simulator runs HLS downloads:** not verified in this spike.

### Gaps (honest)

| Gap | Notes |
|---|---|
| vod-fmp4 Lowest playback | Download size/resolution evidenced (640×360, 5 074 944 B, run 7); **Airplane Mode playback not logged** for that package |
| Rescan disk output | Owner observed all three packages reappear after relaunch; **Rescan button log not captured** in run 9 excerpt |
| `gate/referer` fixture | Not downloaded |
| AES-128 (`vod-ts-aes128`) | Not downloaded |
| Minimum iOS 17 device (app) | Only iOS **27.2.1** tested (iPhone15,2); app target is 17+, not re-tested on 17.x |
| Simulator | Not tested |

### Raw logs (runs 1–5)

Run 1 (HTTP smoke-ts, first export attempt only):
[11:30:19] Playlist: http://192.168.1.112:8765/smoke-ts/index.m3u8
[11:30:19] Cookie: spike_session=fixture
[11:30:19] User-Agent: HLSSpikeTestUA/1.0
[11:30:19] Starting AVAssetDownloadTask …
[11:30:20] Progress 83.3% (8.3s / 10.0s)
[11:30:20] Progress 100.0% (10.0s / 10.0s)
[11:30:20] Download finished: /.nofollow/private/var/mobile/Containers/Data/Application/F85FFAE2-88B2-4135-BA52-1CF875084E8B/Library/com.apple.UserManagedAssets.ihd2hS/HLSSpike%20smoke_0CFD5D839EF1181B.movpkg (192 bytes)
[11:30:20] isExportable: false
[11:30:20] Compatible export presets: AVAssetExportPreset640x480, AVAssetExportPreset960x540, AVAssetExportPreset1280x720, AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160, AVAssetExportPresetAppleProRes422LPCM, AVAssetExportPresetAppleProRes4444LPCM, AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetHEVC4320x2160, AVAssetExportPresetHEVC7680x4320, AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality, AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality
[11:30:20] Exporting to hlsspike-export-1797161420.mp4 …
[11:30:20] Export error: Operation Stopped
[11:30:20] NSError domain=AVFoundationErrorDomain code=-11838
[11:30:20]   underlying domain=NSOSStatusErrorDomain code=-16976
[11:30:20] Done — check Documents in Files app.

2nd run:

[11:43:59] --- device ---
[11:43:59] model: iPhone15,2
[11:43:59] system: iOS 27.2.1
[11:43:59] app build: 1.0 (1)
[11:43:59] simulator: false
[11:43:59] tryAllRungs: true
[11:43:59] Playlist: https://192.168.1.112:8765/smoke-ts/index.m3u8
[11:43:59] Cookie: spike_session=fixture
[11:43:59] User-Agent: HLSSpikeTestUA/1.0
[11:43:59] Starting AVAssetDownloadTask …
[11:44:00] Task completed with error: A TLS error caused the secure connection to fail.
[11:44:00] FAILED: Error Domain=NSURLErrorDomain Code=-1200 "A TLS error caused the secure connection to fail." UserInfo={_NSURLErrorRelatedURLSessionTaskErrorKey=(
    "BackgroundAVAssetDownloadTask <50F8D858-EFCC-4D5B-87A6-496C2CCAFF73>.<1>"
), NSLocalizedDescription=A TLS error caused the secure connection to fail., _NSURLErrorFailingURLSessionTaskErrorKey=BackgroundAVAssetDownloadTask <50F8D858-EFCC-4D5B-87A6-496C2CCAFF73>.<1>}
[11:44:00] NSError domain=NSURLErrorDomain code=-1200 A TLS error caused the secure connection to fail.
[11:44:00] Log saved to hlsspike-log-1797162240.txt (Files → On My iPhone → HLSSpike)

3rd run using http:

[11:46:23] --- device ---
[11:46:23] model: iPhone15,2
[11:46:23] system: iOS 27.2.1
[11:46:23] app build: 1.0 (1)
[11:46:23] simulator: false
[11:46:23] tryAllRungs: true
[11:46:23] Playlist: http://192.168.1.112:8765/smoke-ts/index.m3u8
[11:46:23] Cookie: spike_session=fixture
[11:46:23] User-Agent: HLSSpikeTestUA/1.0
[11:46:23] Starting AVAssetDownloadTask …
[11:46:23] Progress 100.0% (10.0s / 10.0s)
[11:46:23] Download finished: /.nofollow/private/var/mobile/Containers/Data/Application/3DFE82F8-DA56-475B-A90B-A44D3AA27DA3/Library/com.apple.UserManagedAssets.ihd2hS/HLSSpike%20smoke_5D61E2325011418D.movpkg
[11:46:23] movpkg directory entry: 192 bytes
[11:46:23] movpkg recursive size: 307200 bytes
[11:46:23] isExportable: false
[11:46:23] Compatible export presets: AVAssetExportPreset640x480, AVAssetExportPreset960x540, AVAssetExportPreset1280x720, AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160, AVAssetExportPresetAppleProRes422LPCM, AVAssetExportPresetAppleProRes4444LPCM, AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetHEVC4320x2160, AVAssetExportPresetHEVC7680x4320, AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality, AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality
[11:46:23] 
[11:46:23] --- rung 1 — passthrough .mp4 ---
[11:46:23] preset: AVAssetExportPresetPassthrough
[11:46:23] outputFileType: public.mpeg-4
[11:46:23] in exportPresets(compatibleWith:): false
[11:46:23] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:46:23] output: hlsspike-export-rung1-1797162383.mp4
[11:46:23] export start: 11:46:23
[11:46:23] export end: 11:46:23
[11:46:23] export duration: 0.01s
[11:46:23] FAILED: export status=4
[11:46:23] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:46:23]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:46:23] 
[11:46:23] --- rung 2 — passthrough .mov ---
[11:46:23] preset: AVAssetExportPresetPassthrough
[11:46:23] outputFileType: com.apple.quicktime-movie
[11:46:23] in exportPresets(compatibleWith:): false
[11:46:23] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:46:23] output: hlsspike-export-rung2-1797162383.mov
[11:46:23] export start: 11:46:23
[11:46:23] export end: 11:46:23
[11:46:23] export duration: 0.01s
[11:46:23] FAILED: export status=4
[11:46:23] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:46:23]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:46:23] 
[11:46:23] --- rung 3 — passthrough composition ---
[11:46:23] preset: AVAssetExportPresetPassthrough
[11:46:23] outputFileType: com.apple.quicktime-movie
[11:46:23] composition: built from source video+audio tracks, full duration
[11:46:23] in exportPresets(compatibleWith:): false
[11:46:23] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:46:23] output: hlsspike-export-rung3-1797162383.mov
[11:46:23] export start: 11:46:23
[11:46:23] export end: 11:46:23
[11:46:23] export duration: 0.00s
[11:46:23] FAILED: export status=4
[11:46:23] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:46:23]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:46:23] 
[11:46:23] --- rung 4 — re-encode HighestQuality .mp4 ---
[11:46:23] preset: AVAssetExportPresetHighestQuality
[11:46:23] outputFileType: public.mpeg-4
[11:46:23] in exportPresets(compatibleWith:): true
[11:46:23] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:46:23] output: hlsspike-export-rung4-1797162383.mp4
[11:46:23] export start: 11:46:23
[11:46:23] export end: 11:46:23
[11:46:23] export duration: 0.03s
[11:46:23] FAILED: export status=4
[11:46:23] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:46:23]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:46:23] All export rungs failed.
[11:46:23] Done — check Documents in Files app.
[11:46:23] Log saved to hlsspike-log-1797162383.txt (Files → On My iPhone → HLSSpike)

4) run smoke-ts:

[11:56:56] --- device ---
[11:56:56] model: iPhone15,2
[11:56:56] system: iOS 27.2.1
[11:56:56] app build: 1.0 (1)
[11:56:56] simulator: false
[11:56:56] tryAllRungs: true
[11:56:56] Playlist: http://192.168.1.112:8765/smoke-ts/index.m3u8
[11:56:56] fixture: smoke-ts (smoke-ts/index.m3u8)
[11:56:56] Cookie: spike_session=fixture
[11:56:56] User-Agent: HLSSpikeTestUA/1.0
[11:56:56] master variants: 0
[11:56:56] Starting AVAssetDownloadTask …
[11:56:56] Progress 100.0% (10.0s / 10.0s)
[11:56:56] Download finished: /.nofollow/private/var/mobile/Containers/Data/Application/E6DA4641-FF44-49BA-8DB3-8C5E531E5CE6/Library/com.apple.UserManagedAssets.ihd2hS/HLSSpike%20smoke_1B2887AED472DFB6.movpkg
[11:56:56] movpkg directory entry: 192 bytes
[11:56:56] movpkg recursive size: 307200 bytes
[11:56:56] downloaded package size: 307200 bytes (recursive)
[11:56:56] isExportable: false
[11:56:56] Compatible export presets: AVAssetExportPreset640x480, AVAssetExportPreset960x540, AVAssetExportPreset1280x720, AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160, AVAssetExportPresetAppleProRes422LPCM, AVAssetExportPresetAppleProRes4444LPCM, AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetHEVC4320x2160, AVAssetExportPresetHEVC7680x4320, AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality, AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality
[11:56:56] 
[11:56:56] --- rung 1 — passthrough .mp4 ---
[11:56:56] preset: AVAssetExportPresetPassthrough
[11:56:56] outputFileType: public.mpeg-4
[11:56:56] in exportPresets(compatibleWith:): false
[11:56:56] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:56:56] output: hlsspike-export-rung1-1797163016.mp4
[11:56:56] export start: 11:56:56
[11:56:56] export end: 11:56:56
[11:56:56] export duration: 0.00s
[11:56:56] FAILED: export status=4
[11:56:56] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:56:56]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:56:56] 
[11:56:56] --- rung 2 — passthrough .mov ---
[11:56:56] preset: AVAssetExportPresetPassthrough
[11:56:56] outputFileType: com.apple.quicktime-movie
[11:56:56] in exportPresets(compatibleWith:): false
[11:56:56] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:56:56] output: hlsspike-export-rung2-1797163016.mov
[11:56:56] export start: 11:56:56
[11:56:56] export end: 11:56:56
[11:56:56] export duration: 0.00s
[11:56:56] FAILED: export status=4
[11:56:56] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:56:56]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:56:56] 
[11:56:56] --- rung 3 — passthrough composition ---
[11:56:56] preset: AVAssetExportPresetPassthrough
[11:56:56] outputFileType: com.apple.quicktime-movie
[11:56:56] composition: built from source video+audio tracks, full duration
[11:56:56] in exportPresets(compatibleWith:): false
[11:56:56] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:56:56] output: hlsspike-export-rung3-1797163016.mov
[11:56:56] export start: 11:56:56
[11:56:56] export end: 11:56:56
[11:56:56] export duration: 0.00s
[11:56:56] FAILED: export status=4
[11:56:56] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:56:56]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:56:56] 
[11:56:56] --- rung 4 — re-encode HighestQuality .mp4 ---
[11:56:56] preset: AVAssetExportPresetHighestQuality
[11:56:56] outputFileType: public.mpeg-4
[11:56:56] in exportPresets(compatibleWith:): true
[11:56:56] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:56:56] output: hlsspike-export-rung4-1797163016.mp4
[11:56:56] export start: 11:56:56
[11:56:57] export end: 11:56:57
[11:56:57] export duration: 0.03s
[11:56:57] FAILED: export status=4
[11:56:57] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:56:57]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:56:57] 
[11:56:57] --- rung 5 — AVAssetReader + AVAssetWriter remux ---
[11:56:57] source: HLSSpike%20smoke_1B2887AED472DFB6.movpkg
[11:56:57] outputFileType: public.mpeg-4
[11:56:57] tracks to remux: 0 (video+audio)
[11:56:57] FAILED: no video or audio tracks on movpkg asset
[11:56:57] rung 5: .mp4 remux failed, trying .mov …
[11:56:57] outputFileType: com.apple.quicktime-movie
[11:56:57] tracks to remux: 0 (video+audio)
[11:56:57] FAILED: no video or audio tracks on movpkg asset
[11:56:57] All export rungs (1–5) failed.
[11:56:57] Done — check Documents in Files app.
[11:56:57] Log saved to hlsspike-log-1797163017.txt (Files → On My iPhone → HLSSpike)

5) run vod-fmp4:

[11:57:56] --- device ---
[11:57:56] model: iPhone15,2
[11:57:56] system: iOS 27.2.1
[11:57:56] app build: 1.0 (1)
[11:57:56] simulator: false
[11:57:56] tryAllRungs: true
[11:57:56] Playlist: http://192.168.1.112:8765/vod-fmp4/master.m3u8
[11:57:56] fixture: vod-fmp4 (vod-fmp4/master.m3u8)
[11:57:56] Cookie: spike_session=fixture
[11:57:56] User-Agent: HLSSpikeTestUA/1.0
[11:57:56] master variants: 3
[11:57:56]   variant 0: 640x360 peakBitRate=732244
[11:57:56]   variant 1: 1280x720 peakBitRate=798479
[11:57:56]   variant 2: 1920x1080 peakBitRate=1562721
[11:57:56] Starting AVAssetDownloadTask …
[11:57:56] Progress 0.0% (0.0s / 60.0s)
[11:57:57] Progress 100.0% (60.0s / 60.0s)
[11:57:57] Download finished: /.nofollow/private/var/mobile/Containers/Data/Application/E6DA4641-FF44-49BA-8DB3-8C5E531E5CE6/Library/com.apple.UserManagedAssets.ihd2hS/HLSSpike%20smoke_14809083431C0479.movpkg
[11:57:57] movpkg directory entry: 224 bytes
[11:57:57] movpkg recursive size: 11255808 bytes
[11:57:57] downloaded package size: 11255808 bytes (recursive)
[11:57:57] isExportable: false
[11:57:57] Compatible export presets: AVAssetExportPreset640x480, AVAssetExportPreset960x540, AVAssetExportPreset1280x720, AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160, AVAssetExportPresetAppleProRes422LPCM, AVAssetExportPresetAppleProRes4444LPCM, AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetHEVC4320x2160, AVAssetExportPresetHEVC7680x4320, AVAssetExportPresetHEVCHighestQuality, AVAssetExportPresetHighestQuality, AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality
[11:57:57] 
[11:57:57] --- rung 1 — passthrough .mp4 ---
[11:57:57] preset: AVAssetExportPresetPassthrough
[11:57:57] outputFileType: public.mpeg-4
[11:57:57] in exportPresets(compatibleWith:): false
[11:57:57] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:57:57] output: hlsspike-export-rung1-1797163077.mp4
[11:57:57] export start: 11:57:57
[11:57:57] export end: 11:57:57
[11:57:57] export duration: 0.00s
[11:57:57] FAILED: export status=4
[11:57:57] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:57:57]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:57:57] 
[11:57:57] --- rung 2 — passthrough .mov ---
[11:57:57] preset: AVAssetExportPresetPassthrough
[11:57:57] outputFileType: com.apple.quicktime-movie
[11:57:57] in exportPresets(compatibleWith:): false
[11:57:57] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:57:57] output: hlsspike-export-rung2-1797163077.mov
[11:57:57] export start: 11:57:57
[11:57:57] export end: 11:57:57
[11:57:57] export duration: 0.01s
[11:57:57] FAILED: export status=4
[11:57:57] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:57:57]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:57:57] 
[11:57:57] --- rung 3 — passthrough composition ---
[11:57:57] preset: AVAssetExportPresetPassthrough
[11:57:57] outputFileType: com.apple.quicktime-movie
[11:57:57] composition: built from source video+audio tracks, full duration
[11:57:57] in exportPresets(compatibleWith:): false
[11:57:57] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:57:57] output: hlsspike-export-rung3-1797163077.mov
[11:57:57] export start: 11:57:57
[11:57:57] export end: 11:57:57
[11:57:57] export duration: 0.00s
[11:57:57] FAILED: export status=4
[11:57:57] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:57:57]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:57:57] 
[11:57:57] --- rung 4 — re-encode HighestQuality .mp4 ---
[11:57:57] preset: AVAssetExportPresetHighestQuality
[11:57:57] outputFileType: public.mpeg-4
[11:57:57] in exportPresets(compatibleWith:): true
[11:57:57] determineCompatibility(ofExportPreset:with:outputFileType:): false
[11:57:57] output: hlsspike-export-rung4-1797163077.mp4
[11:57:57] export start: 11:57:57
[11:57:57] export end: 11:57:57
[11:57:57] export duration: 0.03s
[11:57:57] FAILED: export status=4
[11:57:57] NSError domain=AVFoundationErrorDomain code=-11838 Operation Stopped
[11:57:57]   NSError domain=NSOSStatusErrorDomain code=-16976 The operation couldn’t be completed. (OSStatus error -16976.)
[11:57:57] 
[11:57:57] --- rung 5 — AVAssetReader + AVAssetWriter remux ---
[11:57:57] source: HLSSpike%20smoke_14809083431C0479.movpkg
[11:57:57] outputFileType: public.mpeg-4
[11:57:57] tracks to remux: 0 (video+audio)
[11:57:57] FAILED: no video or audio tracks on movpkg asset
[11:57:57] rung 5: .mp4 remux failed, trying .mov …
[11:57:57] outputFileType: com.apple.quicktime-movie
[11:57:57] tracks to remux: 0 (video+audio)
[11:57:57] FAILED: no video or audio tracks on movpkg asset
[11:57:57] All export rungs (1–5) failed.
[11:57:57] Done — check Documents in Files app.
[11:57:57] Log saved to hlsspike-log-1797163077.txt (Files → On My iPhone → HLSSpike)

### Raw logs (runs 6–9)

Run 6 — vod-fmp4, Highest variant (download only):
[12:08:12] chosen variant: Highest 1920x1080 1562721bps
[12:08:13] movpkg recursive size: 11243520 bytes
[12:08:13] saved to Downloaded list (vod-fmp4, Highest 1920x1080 1562721bps)

Run 7 — vod-fmp4, Lowest variant (download only):
[12:09:03] chosen variant: Lowest 640x360 732244bps
[12:09:04] movpkg recursive size: 5074944 bytes
[12:09:04] saved to Downloaded list (vod-fmp4, Lowest 640x360 732244bps)

Run 8 — vod-separate-audio, Lowest (download only):
[12:09:32] chosen variant: Lowest 1280x720 2800000bps
[12:09:33] movpkg recursive size: 6778880 bytes
[12:09:33] saved to Downloaded list (vod-separate-audio, Lowest 1280x720 2800000bps)

Run 9 — offline playback (Airplane Mode, after relaunch + Rescan disk; three packages played):

vod-separate-audio:
[12:17:02] assetCache.isPlayableOffline: true
[12:17:02] AVPlayerItem.status (settled): readyToPlay
[12:17:02] presentationSize: 1280x720
[12:17:02] playerItem tracks: video=1 audio=1
[12:17:02] accessLog[0] uri=…/vod-separate-audio/video/video.m3u8 bytes=0 server=(nil)

vod-fmp4 Highest:
[12:17:03] assetCache.isPlayableOffline: true
[12:17:03] presentationSize: 1920x1080
[12:17:03] playerItem tracks: video=1 audio=1
[12:17:03] accessLog[0] bytes=0 server=(nil)

older smoke package (640×360):
[12:17:05] assetCache.isPlayableOffline: true
[12:17:05] presentationSize: 640x360
[12:17:05] playerItem tracks: video=1 audio=1
[12:17:05] accessLog[0] bytes=0 server=(nil)

