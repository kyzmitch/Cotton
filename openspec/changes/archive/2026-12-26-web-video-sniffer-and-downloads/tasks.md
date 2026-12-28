## 1. Reproduce and set up the JS toolchain

- [x] 1.1 Add a Swift Testing harness in `Base/Tests/CottonPluginsTests` that loads fixture HTML into a `WKWebView` (served by a test `WKURLSchemeHandler` on `cotton-test://` with correct `Content-Type`s), injects the current `__cotton__.js` via `JSPluginFactory`, and captures `cottonHandler` messages; add a **failing** test showing that a `<video>` nested in a dynamically added `<div>` is never reported (proves defects #1/#2 from the design)
- [x] 1.2 Add fixtures under `Scripts/html/`: nested video, `<source>` child, `<base href>` page, JS-assigned `src`, `fetch` HLS manifest, XHR with `arraybuffer`, iframe player, `pushState` SPA, page that wraps `fetch` itself, EME (`requestMediaKeySystemAccess`) page, `blob:` video
- [x] 1.3 Add `esbuild` (dev dependency) and an `npm run build` script in `Scripts/package.json` bundling `Scripts/src/index.js` to an IIFE at `Scripts/js/__cotton__.js`; add `npm test` running `node --test Scripts/test`; update `Scripts/README.md`
- [x] 1.4 Add a CI/Makefile check that runs the build and fails when `Scripts/js/__cotton__.js` differs from the committed output
- [x] 1.5 Update the ESLint config just enough to lint ES modules and the browser globals used by the sniffer

## 2. Sniffer JS: pure logic (unit-tested with `node --test`)

- [x] 2.1 `src/classify.js`: `classify({url, contentType, bodyPrefix})` → `hls | dash | progressive | blob | null`, excluding segments (`.ts`, `.m4s`, init segments) and non-media; tests for every scenario in `video-source-detection` "Source classification"
- [x] 2.2 `src/url.js`: absolutise against the document base URL, strip fragments, reject non-`http(s)/blob` schemes; tests
- [x] 2.3 `src/registry.js`: de-duplicate by URL merging `via`, cap 200 URLs per document, batch with 250 ms debounce and ≤ 50 sources per message, build the v1 envelope; tests with fake timers
- [x] 2.4 `src/bridge.js`: capture `webkit.messageHandlers.cottonHandler.postMessage` into a closure at start, serialise with `JSON.stringify`, swallow errors, `log` side channel

## 3. Sniffer JS: channels (verified with the WKWebView fixtures)

- [x] 3.1 DOM channel: initial `querySelectorAll('video, audio, source')`, `MutationObserver` (`childList`, `subtree`, `attributes: ['src']`), open shadow roots, capture-phase `loadstart`/`loadedmetadata`/`play` listeners; read `currentSrc || src || first source`, `poster`, size, `duration`; case-insensitive tag handling
- [x] 3.2 Media-element hooks: `HTMLMediaElement.prototype.src` setter, `Element.prototype.setAttribute` for media/source `src`, `new Audio(url)`; observational only (no suppression)
- [x] 3.3 Network hooks: `Proxy`-wrapped `fetch` and `XMLHttpRequest.open/send`; classify at call time and at response time; clone/read body prefix only for manifest-like candidates with length ≤ 2 MB; never read `responseText` for non-text `responseType`
- [x] 3.4 Resource Timing channel: `PerformanceObserver({type: 'resource', buffered: true})` with `initiatorType` filter and URL classification
- [x] 3.5 SPA support: re-evaluate `page.url`/`title` per report so `pushState` navigations carry the new page URL
- [x] 3.6 EME flag: hook `navigator.requestMediaKeySystemAccess` and mark document sources `protected: true`
- [x] 3.7 Instagram coexistence: preserve `window.__cotton__.ig` (`enabled`, `setEnabled`, `httpResponsHandler`, `isHandledHost`); skip sniffer channels on `instagram.com`; fix the XHR relay (JSON content types only, one `try/catch` parse, call once, only when handler exists)
- [x] 3.8 Runtime switch `window.__cotton__.sniffer.setEnabled(bool)` and idempotency guard; expose only the non-enumerable `__cotton__` global (wrap everything in an IIFE)
- [x] 3.9 Markup snapshot (`src/markup.js`): top frame only, one `html` message 1 s after `load`; clone the document element, remove `script`/`style`/`noscript`/`template`/`svg` from the clone only, serialise; include `v`, `pageURL`, `baseURI`, `title`; skip when no `video`/`audio`/`source` exists, when longer than 1,000,000 characters, on `instagram.com`, or when the runtime switch is off; replaces the old `cottonHandleIgHtml`/`outerHTML` code
- [x] 3.10 Make all fixture tests from 1.2 pass, including the "page already wraps fetch", "XHR arraybuffer must not throw", and `<base href>` snapshot cases; confirm test 1.1 now passes
- [x] 3.11 Measure page-load overhead on a heavy page with and without the script; record the numbers in the PR description

## 4. Swift: injection plumbing

- [x] 4.1 Add an injection-time property to `JavaScriptPlugin` (in addition to `isMainFrameOnly`); implement for `BasePlugin` (`.atDocumentStart`, `false`) and `InstagramContentPlugin` (unchanged values)
- [x] 4.2 Change `WKUserContentController+Visitor` to use the plugin's own injection time and frame scope instead of hard-coded values; keep `removeScriptMessageHandler` before `add`
- [x] 4.3 Add unit tests that the visitor produces `WKUserScript`s with the expected time/scope for both plugins
- [x] 4.4 Gate injection of the sniffer behind the new `FeatureFlagsKit` flag (flag off ⇒ script not added; add the flag with debug-on / release-off default)

## 5. Swift: bridge, model, aggregation

- [x] 5.1 Add `DetectedVideoSource` (public, `Sendable`, `Equatable`, `Decodable`) with `kind`, `mimeType`, `posterURL`, `title`, `pageURL`, `via`, `isProtected`; per-source tolerant decoding so one bad entry does not drop the batch
- [x] 5.2 Add the `MediaSourcesMessage` v1 decoder (version check, unknown-key tolerance) as an extension of `Data`/the message type rather than a static helper
- [x] 5.3 Rewrite `BaseJSHandler`: handle `mediaSources` (JSON string, ≤ 256 KB) and `html` (JSON string, ≤ 1 MB), enforce limits (50/batch, 2048-char URL, `http(s)` scheme), pass `message.webView` and `frameInfo`; log-and-ignore `domVideos` and unknown keys
- [x] 5.4 Change `BasePluginContentDelegate` to `didReceiveVideoSources(_:in:)` carrying the web view; update `PluginsProxy`, `AppCoordinator`, `MainBrowserViewModel`, `AppAssembler`
- [x] 5.5 Add a per-web-view `DetectedSourcesStore` (merge by URL, 200-source cap, reset on main-frame `didCommit` to a different document, keep on same-document changes); wire reset into `WebViewController`'s navigation delegate
- [x] 5.6 Replace `TagsSiteDataSource.htmlVideos(HTMLVideoTag)` with `.videoSources([DetectedVideoSource])`; update `LinkTagsCoordinator`, `FilesGridViewController`, and show the Downloads affordance only for the selected tab with ≥ 1 source
- [x] 5.7 Fix `HTMLContentMessage`: decode `v`, `pageURL`, `baseURI`, `title`, `htmlString`; parse with `SwiftSoup.parse(htmlString, baseURI)` (currently called without a base URI); drop the `hostname`-only contract and the YouTube-specific `mainPosterURL` branch (the host is deny-listed, so it is dead code)
- [x] 5.8 Replace `HTMLVideoTag.init(Element…)` and `HTMLVideoTagsContainer` with an `extension Element` in `CottonPlugins` returning `DetectedVideoSource?` per the `video-source-bridge` "Static markup channel" rules: `hasAttr("src")` instead of `try? attr("src")`, `absUrl` instead of `URL(string:)` on the raw value, `source[src]` fallback with iOS-playable `type` preference, drop empty and non-`http(s)/blob` candidates, `blob:` kept as a non-downloadable marker; then delete `HTMLVideoTag` and `HTMLVideoTagsContainer`. SwiftSoup stays a dependency of the `CottonPlugins` target
- [x] 5.9 Swift Testing tests for the markup extraction: every row of the design Decision 5b table (absolute, `<source>` child, root-relative, path-relative, protocol-relative, `blob:`, `data-src`/empty, upper-case) plus `<base href>` and multiple `<source>` alternatives, and a regression guard asserting that SwiftSoup `attr(_:)` returns `""` for an absent attribute (so a library upgrade that changes this is noticed)
- [x] 5.10 Swift Testing tests: decoder (valid, bad version, partial failure, extra keys), limits (`mediaSources` 256 KB, `html` 1 MB), scheme rejection, store merge/reset/cap (including `via` merging of `dom` + `markup`), tab-scoped listing

## 6. Swift: UI rows and states

- [x] 6.1 Row presentation: title, poster, kind badge (MP4/HLS/DASH), size, duration; disabled rows with reasons for `blob`, `dash`, and `protected` sources
- [x] 6.2 Deny-list (`youtube.com`, `youtu.be`, `youtube-nocookie.com`, `googlevideo.com` → "YouTube"; `music.apple.com` → "Apple Music"; subdomains included) matched against the page host, the reporting frame host, and the source host before sources are published to the UI; the per-tab store keeps only the denied display names and clears them with the sources on navigation; unit tests for host matching including subdomains and an embedded player
- [x] 6.3 Localised strings (`en`, `ru`) for all new labels, menu entries, and error messages
- [x] 6.4 Make the deny-list visible (design Decision 14): for a tab with only denied sources, enable the Downloads button (`BrowserToolbarView` on iPhone, `TabletSearchBarViewController` on iPad) without showing the link-tags bar automatically, and show the "Cotton doesn't download videos from <service>." alert on tap; for a tab that also has allowed sources, add one non-interactive information row per denied service at the top of `FilesGridViewController`

## 7. Progressive download with page context

- [x] 7.1 Add `requestHeaders` (default empty) and optional `fileExtension` (default `nil`) to `Downloadable`; keep Instagram naming and `fileAtDestination()` behaviour unchanged (regression test)
- [x] 7.2 Add `DownloadContextProviding` (main actor) in the Base/app boundary; implement in the app using the owning web view: cookies for the exact URL from `WKHTTPCookieStore` (non-persistent store for private tabs), `Referer` = page URL, cached `navigator.userAgent`
- [x] 7.3 Apply headers in `download(file:)` (`AF.download(url, headers:)`), restrict redirects to `http(s)`, write to a temporary path and move to the final path only on success (no partial files)
- [x] 7.4 Rework `fetchRemoteResourceInfo`: `HEAD`, fall back to `GET` with `Range: bytes=0-0` and `Content-Range`; unknown size is not an error
- [x] 7.5 File extension resolution (`Content-Disposition` → URL extension → MIME map → `mp4`) as an extension on the response/URL types; tests
- [x] 7.6 Tests with a local test server or stubbed `URLProtocol` for Alamofire sessions: cookie-required, Referer-required, HEAD rejected, 403/404 failure leaves no file, redirect to custom scheme refused
- [x] 7.7 Update `FileDownloadViewModel` to take the context provider and to surface HTTP status in `DownloadState.error`

## 8. Strategy-based dispatch and free-space guard (prepares HLS)

- [x] 8.1 Define `VideoDownloadStrategy` and `ProgressiveDownloadStrategy` (wraps task 7); define `DownloadVideoSourceUseCase` that selects a strategy by `kind`, returns "not supported" for `dash`/`blob`, and depends only on abstractions (acyclic use-case graph)
- [x] 8.2 Switch `FileDownloadViewModel` to the use case; Swift Testing tests for strategy selection and unsupported kinds
- [x] 8.3 Free-space data service (design Decision 17): `DiskSpaceProviding` protocol plus an implementation that reads `.volumeAvailableCapacityForImportantUsageKey` of the Documents directory through an extension on `URL`, falls back to `.volumeAvailableCapacityKey`, and returns "unknown" when both fail; `DiskSpacePolicy.reserveBytes` constant (initial 100 MB); mock for tests
- [x] 8.4 `EnsureFreeSpaceUseCase(requiredBytes: Int64?)` throwing `InsufficientSpaceError` (required, available, amount to free = required + reserve − available); unknown requirement checks the reserve only; unknown capacity lets the download proceed (logged locally); Swift Testing tests: plenty, short by one byte, exactly enough, unknown size, unknown capacity
- [x] 8.5 Add `peakDiskUse(for:option:) -> Int64?` (default `nil`) to `VideoDownloadStrategy`; `ProgressiveDownloadStrategy` returns the probed size; `DownloadVideoSourceUseCase` calls `EnsureFreeSpaceUseCase` once per tap after the quality is chosen and before any media request; `FileDownloadViewModel` does the same for Instagram nodes with their probed size; the capacity is read on every call (no caching); tests that no request is made when the check fails
- [x] 8.6 Out-of-space mapping: `NSFileWriteOutOfSpaceError` (640), POSIX `ENOSPC`, and `AVError.diskFull` (−11807, including when wrapped as an underlying error or in `AFError.downloadedFileMoveFailed`) become the same "not enough storage" state as the pre-check, with no partial file left (task 7.3); tests with synthetic `NSError`s
- [x] 8.7 UI for the insufficient-space state: the alert presented by `FilesGridViewController` (title, needed / available / amount to free via `ByteCountFormatter`, "iPhone Storage" or "iPad Storage", the lower-quality hint when the ask toggle is off and a lower option fits), and the retryable row line ("Needs 700 MB · 280 MB free") with the Download button kept enabled; `en` and `ru` strings; view-model tests for every transition, including retry after the alert
- [x] 8.8 Privacy manifest: declare `NSPrivacyAccessedAPICategoryDiskSpace` with reason `E174.1` for the app target (there is no `PrivacyInfo.xcprivacy` in the repository today, so create one); flag in the PR that the app's other required-reason API usage has not been audited by this change; confirm that no capacity or size value goes to analytics or uploaded logs

## 9. HLS download (offline in-app playback via strategy A)

Strategy A (`AVAssetDownloadURLSession`) downloads a `.movpkg` for **offline playback inside Cotton** — no export to Files app (spike result; design Decision 8). Strategy B remains deferred for standalone files (Decision 16).

- [x] 9.1 **Validation spike for strategy A** (full plan in [`spike-hls-strategy-a.md`](spike-hls-strategy-a.md)): iPhone15,2 / iOS 27.2.1, runs 1–9 recorded. Export ladder failed; offline in-app playback **passed** (run 9, Airplane Mode). **Gaps:** Referer gate, AES-128 fixture, iOS 17 minimum device (app target; spike harness was iOS 16), Simulator HLS, vod-fmp4 Lowest playback log, Rescan log — see spike Gaps table.
  - [x] 9.1.1 Mac fixtures script `spikes/hls-download/mac/make-fixtures.sh` (throwaway, outside every shipping target; generated media is git-ignored): first the **smoke fixture** (10 s, one rendition, MPEG-TS, unencrypted), then the full set from `spike-hls-strategy-a.md` (60 s; 360p/720p/1080p; TS and fMP4; an AES-128 copy; a copy with a separate audio rendition)
  - [x] 9.1.2 Mac logging server `spikes/hls-download/mac/server.py` (`python3`, stdlib only): serves the fixtures with `Range` support and correct `Content-Type`s, appends one JSON line per request (time, method, path, `Range`, `Cookie`, `Referer`, `User-Agent`, status), and has paths that answer 403 unless a given cookie, `Referer`, or `User-Agent` is present; verify from Safari on the iPhone that the smoke fixture plays and the log shows the requests
  - [x] 9.1.3 iPhone harness project `spikes/hls-download/HLSSpike`: a new SwiftUI app with its own Xcode project (deployment target iOS 16, not part of `catowser.xcodeproj`; throwaway, so no unit tests or SwiftLint); `Info.plist` keys `NSAllowsLocalNetworking`, `NSLocalNetworkUsageDescription`, `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`; one screen with a server URL field, a Run button, and a scrolling log
  - [x] 9.1.4 Downloader: cookie + UA + variant qualifier logged (runs 3–8). **`Referer` gated path not tested**; **AES-128 not run**.
  - [x] 9.1.5 Export ladder (all fail) + offline playback (**pass**, run 9). **vod-fmp4 Lowest playback not logged**; export rungs 1–5 documented.
- [x] 9.2 Decide where the Apple HLS code lives — **Decision 8, Option B (owner 2026-12-13):** raise Base + Domain to iOS 16; `AppleHLSDownloadStrategy` in `CottonNetworking`; `.hls` registered in `DownloadVideoSourceUseCaseImpl` (implementation stub until 9.3).
- [x] 9.3 Implement `AppleHLSDownloadStrategy` (`VideoDownloadStrategy`): `AVFoundationHLSAssetDownloadSession` (one background `AVAssetDownloadURLSession` + delegate); `HLSAssetURLRequestContext` applies cookie + UA from `ConfiguredDownload.requestHeaders`; `AVAssetDownloadConfiguration` + `AVAssetVariantQualifier` for chosen rendition (`HLSVariantPreference` until task 10); **`asset.load(.preferredMediaSelection)`** copied into `primaryContentConfiguration.mediaSelections` (explicit audio); legacy `makeAssetDownloadTask(asset:)` uses the system default selection. HLSCatalog completion via `HLSAssetDownloadTaskCompletionCoordinator`; stale tasks cancelled only from the pre-launch `getAllTasks` snapshot (`HLSAssetDownloadCleanupGate` gates new downloads); orphan packages deleted on cancel/failure. **HLS in-app setting:** `HLSInAppPlaybackGating` / `allowHLSInAppPlayback` closure on `DownloadVideoSourceUseCaseImpl` (wired to `AllowHLSInAppPlayback` in task **10.3**, not implemented yet). Session hidden behind `HLSAssetDownloadSessioning` for unit tests. Package persistence (9.4) / refusals (9.5) / player (9.10) deferred.
- [x] 9.4 Offline package persistence (replaces export): on HLS success `SaveOfflineHLSPackageUseCase` stores `OfflineHLSPackageRecord` (**relative to `NSHomeDirectory`**) via `JSONOfflineHLSPackageStore` in Application Support (`cotton-offline-hls-packages.json` — chosen over UserDefaults so records scale and stay out of plist defaults); `isExcludedFromBackup` on the `.movpkg`; pre-finish verify package exists (delete package + throw only if backup exclusion or record save fails — **no** post-download free-space check; free space is enforced **before** download starts per 8.5/9.9, and a finished package is never deleted for lack of space); `DeleteOfflineHLSPackageUseCase` on user/cancel delete; launch `ReconcileOfflineHLSPackagesUseCase` after `HLSAssetDownloadCleanupGate` (drop stale records, delete orphan `.movpkg`, skip `protectedOfflinePackageRelativePaths`); packages only under `Library/com.apple.UserManagedAssets*`, not Documents/Files app
- [x] 9.5 Refusals with specific messages before any media request: live playlist, `SAMPLE-AES`, `skd://` key, `protected` flag; use the pre-flight signals that the spike found reliable (`AVURLAsset` properties such as an indefinite duration and `hasProtectedContent`, and a small text scan of the playlist for `#EXT-X-ENDLIST`, `METHOD=SAMPLE-AES`, `skd://`); tests proving no segment request is made
- [x] 9.6 Variants per design Decision 13 — folded into **10.2** / `VideoQualityOption`: `AVURLAsset.load(.variants)` via `AVFoundationHLSVariantLister`, undecodable/I-frame/audio-only filtering, exact `chosenVideoQuality.variantIndex` download, `preferredMediaSelection` for audio (9.3)
- [x] 9.7 Failure reporting: map system downloader errors to `DownloadState.error` with the HTTP status when known (no export errors); for an HLS failure that looks like a request rejection (403, or no playable stream returned) add the hint that the site may accept requests only from its own pages (the known `Referer` limitation); tests for the mapping and for "no package left behind" on failure/cancel
- [x] 9.8 Keep the seam for strategy B (design Decision 16): no AVFoundation download type is visible outside `AppleHLSDownloadStrategy` (the picker, row, and use case use only `VideoQualityOption`, `DownloadState`, and `VideoDownloadStrategy`), and the HLS strategy is registered in one place in the use-case registry; write no parser, segment downloader, or `mux.js` code and add no HLS-engine setting or menu row
- [x] 9.9 HLS free-space requirement (design Decision 17): `AppleHLSDownloadStrategy.peakDiskUse(for:option:)` = the option's `estimatedBytes` × the HLS peak factor from spike criterion 6 (**~1.0×**, no export copy), `nil` when the duration is unknown; test with the "HLS counts the package size" scenario in the spec
- [x] 9.10 In-app HLS player: screen or modal that plays a completed offline package with `AVPlayer` (no network required); entry from the Downloads row **Play** action; handle missing/deleted packages with a clear error
- [x] 9.11 Downloads row UX for completed HLS: finished state shows **Play** and **Delete** (not Open/Share); optional subtitle "Plays in Cotton only" when the in-app setting is on; **Delete** calls through to package removal (task 9.4)

## 10. Video quality selection and download settings (design Decision 13)

- [x] 10.1 `VideoQualityOption` + `[HLSVariantDescriptor].videoQualityOptions(durationSeconds:)` in CottonNetworking: filters, merge, sort, estimate, `.highest`/`.lowest` via `option(matching:durationSeconds:)`; Swift Testing in `VideoQualityOptionTests`
- [x] 10.2 `VideoDownloadStrategy.qualityOptions(for:context:)` (default `[]`); `AppleHLSDownloadStrategy` implements; download reads `ConfiguredDownload.chosenVideoQuality` (fallback `hlsVariantPreference`); `DownloadVideoSourceUseCase.qualityOptions(for:configured:durationSeconds:)`; progressive returns `[]` — **public API for cotton-2 row (10.5)**
- [x] 10.3 Settings storage: `VideoQualityPreference` (`highest`, `lowest`; `Int` raw value) in `CoreBrowser/Models` with `EnumDefaultValueSupportable` (`.highest`), `CustomStringConvertible`, `Identifiable`; `ApplicationEnumFeature.videoQualityPreference` (key `ios.downloads.video_quality`) and its getter in `FeatureManager+SpecificEnums` (including the `enumValue(_:)` switch); `AskVideoQuality` basic feature (key `ios.downloads.ask_quality`, default `true`); `AllowHLSInAppPlayback` basic feature (key `ios.downloads.hls_in_app_playback`, default `true`)
- [x] 10.4 Menu: "Downloads" section in `BrowserMenuView`, shown only with the video-download flag, with the "Allow downloads that play only in Cotton" toggle (footer: HLS plays offline inside Cotton, not in Files app yet), the "Choose quality for each download" toggle, a `CottonMenuItem.videoQuality` row opening `BaseMenuView<VideoQualityPreference>`, and the quality footer text; extend `MenuViewModel` (published values, `load()`, setters)
- [x] 10.5 Row: memoised master-playlist probe in the row view model when the row is first shown, quality range label ("HLS · 360p–1080p"); when the HLS in-app setting is off, HLS rows disabled with a reason pointing to the menu toggle; when on, mark HLS rows (for example "Plays in Cotton only"); `UIMenu` on the Download button backed by `UIDeferredMenuElement.uncached`, default option checked, options that would not fit the free space (task 8.3) marked "Not enough space" in the subtitle but left selectable, `showsMenuAsPrimaryAction` from the ask setting read at tap time; remove `FileDownloadViewDelegate.didPressDownload(callback:)` and the vestigial branch in `DownloadButtonCellView`
- [x] 10.8 Localised strings (`en`, `ru`) for the HLS in-app toggle (title + footer), the disabled-row reason when the toggle is off, and the "Plays in Cotton only" row label; Swift Testing tests for setting default/read and row enablement when the toggle changes
- [x] 10.6 File naming per quality (`_<height>p`, or `_<kbps>k` without a resolution) and `fileAtDestination()` matching any quality of an HLS source; tests
- [x] 10.7 View-model tests for every scenario of the `video-download` "Video quality selection" and "Download settings in the app menu" requirements (ask on/off × one/several options, touch-and-hold, probe failure and retry)

## 11. Web view User-Agent setting (design Decision 15)

- [x] 11.1 `WebUserAgent` enum in `CoreBrowser/Models` resolving each option to `applicationNameForUserAgent`, `customUserAgent`, and `preferredContentMode`; Safari version formatted from `ProcessInfo.operatingSystemVersion` (patch omitted when 0); iPhone/iPad suffixes; preset strings in one file with a "last reviewed" date; Swift Testing tests for every option and the version formatting
- [x] 11.2 Persist as `ApplicationEnumFeature` (key `ios.browser.user_agent`, default "Safari (this device)") with a getter in `FeatureManager+SpecificEnums`; add a `featureChangesPublisher` overload for `ApplicationEnumFeature`
- [x] 11.3 Apply: `Site.Settings.webViewConfig` takes the resolved option (application name and `defaultWebpagePreferences.preferredContentMode`); `WebViewController.createWebView(with:)` sets `customUserAgent`; on change, recreate and reload the visible web view through the same path as the global JavaScript toggle
- [x] 11.4 Menu: "User-Agent" row in the global section of `BrowserMenuView` (not gated by the video-download flag) opening `BaseMenuView<WebUserAgent>` with the compatibility note
- [x] 11.5 Make `DownloadContextProviding` (task 7.2) return `customUserAgent` when set, otherwise the cached `navigator.userAgent` of that web view instance; WKWebView tests that `navigator.userAgent` matches each option and that the download context returns the same value
- [x] 11.6 Document in the `docs` note of task 12.3 how to refresh the preset versions and that it is done when a release is prepared (the repo has no release checklist yet)

## 12. Cleanup, documentation, verification

- [ ] 12.1 Manual verification matrix (≈ 10 pages across: direct MP4, HLS native, hls.js with `ManagedMediaSource` on iOS ≥ 17.1, iframe embed, SPA, cookie-protected, hotlink-protected, EME, blob-only, Instagram) on a real iPhone and an iPad with the default User-Agent; add a multi-variant HLS page for the quality picker (toggle on and off), a YouTube page and a page with a YouTube embed for the deny-list message, and record for every HLS page whether its CDN requires a `Referer` and whether the Apple engine downloaded it (input for scheduling the deferred strategy B, design Decision 16); paste the results table in the PR

  **Interim results (2026-12-26).** Real iPhone 14 Pro (`iPhone15,2`, iOS 27.2.1), Cotton Dev debug build, default User-Agent "Safari (this device)". Local pages served from `http://AEM4Max32MacStudio.local/`. YouTube and Instagram were opened with VPN on. This is detection evidence only: downloads, the quality picker, Referer/Apple-engine results, Instagram videos, and the iPad pass are still open, so 12.1 stays unchecked.

  | Page | Detected | UI | `via` | Notes |
  |---|---|---|---|---|
  | Direct MP4 | progressive `sample.mp4` | 1 видео | `dom+markup+resource` | Pass |
  | HLS native | HLS `smoke-ts/index.m3u8` | 1 видео | `dom+markup+resource` | Pass; download / Referer / Apple engine not recorded |
  | hls.js | blob + HLS manifest | 2 видео | blob `dom+markup`; HLS `network+resource` | Counted separately from blob-only |
  | iframe embed | progressive MP4 from child frame | 1 видео | `dom+resource` | Pass |
  | SPA | progressive MP4 after route change | 1 видео | `dom+markup+media-hook+resource` | Pass |
  | Cookie-protected MP4 | progressive gated MP4 | 1 видео | `dom+markup+resource` | Detected; download not tried |
  | Hotlink-protected MP4 | progressive gated MP4 | 1 видео | `dom+markup+resource` | Player stayed black |
  | EME | progressive `sample.mp4` | 1 видео | `dom+markup+resource` | Protected flag not recorded in logs |
  | Blob-only | blob + underlying MP4 | 2 видео | blob `dom+markup+media-hook`; MP4 `network+resource` | MP4 fetch was also visible |
  | Multi-variant HLS | master + `stream_0.m3u8` | 2 видео | master `dom+markup+resource`; variant `resource` | Quality picker not opened |
  | Hotlink-protected HLS | gated HLS playlist | 1 видео | `dom+markup+resource` | Fixture requires Referer; Apple download not tried; player stayed black |
  | YouTube watch | none | deny alert | `denied=["YouTube"]` | "Скачивание недоступно / Cotton не скачивает видео с YouTube." |
  | YouTube embed only | none | deny alert | `denied=["YouTube"]` | Same alert after play |
  | MP4 + YouTube embed | MP4 only | 1 видео | MP4 `dom+markup+resource` | YouTube source omitted |
  | Instagram | none | cookie dialog stuck | — | Page loaded, `ig` plugin injected; consent buttons do nothing in Cotton and Safari |
  | W3Schools HTML5 video | MP4 + OGG | 2 видео | MP4 `dom+markup+resource`; OGG `dom` | Extra public page |

- [ ] 12.2 Record which blob/MSE-only sites matter in the matrix to decide the follow-up change (design Decision 9 and Open Question 2), counting hls.js pages separately because they expose a manifest; also record, for every listed source, its `via` set as diagnostics (which channels found it; the `markup` channel is kept regardless, design Decision 5b)

  **Interim 12.2 notes (same iPhone run).** hls.js is downloadable-as-HLS because the manifest is found (`network+resource`) even though the element is `blob:`. The blob-only fixture is not purely blob-only in the list, because the underlying MP4 fetch is also reported. No public MSE-only site was checked. 12.2 stays unchecked until the remaining matrix pages and the MSE follow-up decision are recorded.
- [x] 12.3 Update `Scripts/README.md` and add a short `docs` note on the message contract (v1) and how to rebuild the bundle; add third-party notices (esbuild, dev-only; `mux.js` is not bundled by this change)
- [x] 12.4 Run SwiftLint (`catowseriOS/.swiftlint.yml`), the full Swift test suites for `Base`, `Domain`, and the app, and `npm test`
- [x] 12.5 Run `graphify update .` so the knowledge graph reflects the new files and removed types
- [x] 12.6 Hand over strategy B: before archiving this change, create the follow-up OpenSpec change `hls-manual-download-engine` from design Decision 16 (proposal, design, tasks: parser, segment downloader, AES-128, assembly with `mux.js`, the "HLS download method" menu row and `HLSDownloadEngine` setting, failed-row "Try built-in method" decision), so the plan outlives this change's archive
- [ ] 12.7 Low-storage check on a real iPhone and iPad (design Decision 17): with free space brought below the size of a known progressive file and of a known HLS stream (for example by filling the device with a large file), verify the alert text and numbers, the retry after freeing space, the "Not enough space" mark in the picker, and that a download that runs out of space mid-way leaves no partial file and no `.movpkg`; record the measured HLS peak factor and whether the 100 MB reserve is sensible
