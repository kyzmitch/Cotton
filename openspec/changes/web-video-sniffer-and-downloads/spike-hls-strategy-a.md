# Spike 9.1: does HLS strategy A hold up?

Part of the change `web-video-sniffer-and-downloads`. Linked from `design.md` (Open Question 1, Decision 8) and `tasks.md` (task 9.1).

**Status:** not run.

## Question

Strategy A downloads HLS with Apple's `AVAssetDownloadURLSession` and exports the result to one file (design Decision 8). The question is whether, on a real device, it passes the six criteria below, and which limits it has.

**What the spike is.** A time-boxed experiment of at most two working days (including the tooling below) whose output is evidence, not shipping code. Tasks 9.3–9.7 build on its findings, so it can run at any time before 9.3 starts; the other task groups do not wait for it.

**Why it matters.** A is a small amount of Apple API code, but it is a black box that fetches every playlist, key, and segment itself. If the export is refused, the chosen variant is ignored, or cookies are not sent, that must be known before the strategy is built around it, and any limit it has becomes the documented reason to schedule B (design Decision 16). The spike does not build or prototype B (a playlist parser, a segment downloader, AES-128 decryption, a TS-to-MP4 transmuxer); that work waits for the follow-up change.

## Setup

- Fixtures generated with `ffmpeg` on the developer Mac (a tool, not shipped; `brew install ffmpeg`): a **smoke fixture**, which is the simplest possible stream (10 seconds, one rendition, MPEG-TS, unencrypted) and is what "the smoke fixture" means below, and the full set: a 60-second VOD with 360p, 720p, and 1080p variants in two packagings (MPEG-TS and fMP4), an AES-128-encrypted copy (`-hls_key_info_file`), and a copy with a separate audio rendition (`#EXT-X-MEDIA:TYPE=AUDIO`).
- A small local HTTP server that serves the fixtures, logs method, path, `Cookie`, `Referer`, `User-Agent`, and `Range` of every request, and has paths that answer 403 unless a given cookie, `Referer`, or `User-Agent` is present. It must support `Range` requests (AVFoundation uses them); `python3` is installed, but the stdlib `http.server` handler has no `Range` support, so the script needs a small handler for it.
- One public stream with several variants and no authentication from Apple's HLS examples (for example the "bipbop" advanced streams).
- A real iPhone on the minimum supported iOS (16) and on the current iOS. Older reports say `AVAssetDownloadURLSession` fails in the Simulator (error −12780), while Apple's current HLSCatalog sample says it runs on simulators with iOS 18 or later. The spike records which is true, because that decides whether strategy A can be tested in CI.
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

- Criteria 2, 3, 4, and 5 are blockers. If A fails one of them, HLS rows stay disabled with a "not supported yet" reason until the cause is fixed, or until the owner pulls B forward from Decision 16.
- Criterion 1 gaps are limitations, not blockers. A pass for cookies and the UA is expected. A failure for `Referer` is documented, shown to the user as a specific failure message (task 9.7), and counted in the manual matrix (task 12.1); it is the main input for scheduling B. If cookies or the UA also fail, the owner decides whether HLS ships with that limitation or waits for B.
- **Owner decision needed if only rung 4 of the export ladder works:** whether a re-encoded file is acceptable for A, or whether that counts as a criterion 2 failure. The spike reports the numbers; it does not decide this.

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
- Where the HLS code lives is task 9.2: it needs `@available` annotations in `CottonNetworking` (iOS 15 for `AVAssetDownloadConfiguration`, iOS 16 for `AVURLAssetHTTPUserAgentKey`), or the `Base` package platform raised from iOS 13 to the app's minimum, iOS 16. The harness's deployment target (iOS 16) matches the second option.

## Results

Not run yet.

| # | Criterion | Result | Evidence (device, iOS, fixture, log) |
|---|---|---|---|
| 1 | Request context | | |
| 2 | Playable single file | | |
| 3 | Progress | | |
| 4 | Chosen quality | | |
| 5 | Separate audio | | |
| 6 | Cost (peak factor) | | |

Export ladder outcome (which rung worked per fixture): not run.

Simulator runs HLS downloads: not checked.
