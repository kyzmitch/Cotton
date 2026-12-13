## 1. Reproduce and set up the JS toolchain

- [ ] 1.1 Add a Swift Testing harness in `Base/Tests/CottonPluginsTests` that loads fixture HTML into a `WKWebView` (served by a test `WKURLSchemeHandler` on `cotton-test://` with correct `Content-Type`s), injects the current `__cotton__.js` via `JSPluginFactory`, and captures `cottonHandler` messages; add a **failing** test showing that a `<video>` nested in a dynamically added `<div>` is never reported (proves defects #1/#2 from the design)
- [ ] 1.2 Add fixtures under `Scripts/html/`: nested video, `<source>` child, `<base href>` page, JS-assigned `src`, `fetch` HLS manifest, XHR with `arraybuffer`, iframe player, `pushState` SPA, page that wraps `fetch` itself, EME (`requestMediaKeySystemAccess`) page, `blob:` video
- [ ] 1.3 Add `esbuild` (dev dependency) and an `npm run build` script in `Scripts/package.json` bundling `Scripts/src/index.js` to an IIFE at `Scripts/js/__cotton__.js`; add `npm test` running `node --test Scripts/test`; update `Scripts/README.md`
- [ ] 1.4 Add a CI/Makefile check that runs the build and fails when `Scripts/js/__cotton__.js` differs from the committed output
- [ ] 1.5 Update the ESLint config just enough to lint ES modules and the browser globals used by the sniffer

## 2. Sniffer JS: pure logic (unit-tested with `node --test`)

- [ ] 2.1 `src/classify.js`: `classify({url, contentType, bodyPrefix})` → `hls | dash | progressive | blob | null`, excluding segments (`.ts`, `.m4s`, init segments) and non-media; tests for every scenario in `video-source-detection` "Source classification"
- [ ] 2.2 `src/url.js`: absolutise against the document base URL, strip fragments, reject non-`http(s)/blob` schemes; tests
- [ ] 2.3 `src/registry.js`: de-duplicate by URL merging `via`, cap 200 URLs per document, batch with 250 ms debounce and ≤ 50 sources per message, build the v1 envelope; tests with fake timers
- [ ] 2.4 `src/bridge.js`: capture `webkit.messageHandlers.cottonHandler.postMessage` into a closure at start, serialise with `JSON.stringify`, swallow errors, `log` side channel

## 3. Sniffer JS: channels (verified with the WKWebView fixtures)

- [ ] 3.1 DOM channel: initial `querySelectorAll('video, audio, source')`, `MutationObserver` (`childList`, `subtree`, `attributes: ['src']`), open shadow roots, capture-phase `loadstart`/`loadedmetadata`/`play` listeners; read `currentSrc || src || first source`, `poster`, size, `duration`; case-insensitive tag handling
- [ ] 3.2 Media-element hooks: `HTMLMediaElement.prototype.src` setter, `Element.prototype.setAttribute` for media/source `src`, `new Audio(url)`; observational only (no suppression)
- [ ] 3.3 Network hooks: `Proxy`-wrapped `fetch` and `XMLHttpRequest.open/send`; classify at call time and at response time; clone/read body prefix only for manifest-like candidates with length ≤ 2 MB; never read `responseText` for non-text `responseType`
- [ ] 3.4 Resource Timing channel: `PerformanceObserver({type: 'resource', buffered: true})` with `initiatorType` filter and URL classification
- [ ] 3.5 SPA support: re-evaluate `page.url`/`title` per report so `pushState` navigations carry the new page URL
- [ ] 3.6 EME flag: hook `navigator.requestMediaKeySystemAccess` and mark document sources `protected: true`
- [ ] 3.7 Instagram coexistence: preserve `window.__cotton__.ig` (`enabled`, `setEnabled`, `httpResponsHandler`, `isHandledHost`); skip sniffer channels on `instagram.com`; fix the XHR relay (JSON content types only, one `try/catch` parse, call once, only when handler exists)
- [ ] 3.8 Runtime switch `window.__cotton__.sniffer.setEnabled(bool)` and idempotency guard; expose only the non-enumerable `__cotton__` global (wrap everything in an IIFE)
- [ ] 3.9 Markup snapshot (`src/markup.js`): top frame only, one `html` message 1 s after `load`; clone the document element, remove `script`/`style`/`noscript`/`template`/`svg` from the clone only, serialise; include `v`, `pageURL`, `baseURI`, `title`; skip when no `video`/`audio`/`source` exists, when longer than 1,000,000 characters, on `instagram.com`, or when the runtime switch is off; replaces the old `cottonHandleIgHtml`/`outerHTML` code
- [ ] 3.10 Make all fixture tests from 1.2 pass, including the "page already wraps fetch", "XHR arraybuffer must not throw", and `<base href>` snapshot cases; confirm test 1.1 now passes
- [ ] 3.11 Measure page-load overhead on a heavy page with and without the script; record the numbers in the PR description

## 4. Swift: injection plumbing

- [ ] 4.1 Add an injection-time property to `JavaScriptPlugin` (in addition to `isMainFrameOnly`); implement for `BasePlugin` (`.atDocumentStart`, `false`) and `InstagramContentPlugin` (unchanged values)
- [ ] 4.2 Change `WKUserContentController+Visitor` to use the plugin's own injection time and frame scope instead of hard-coded values; keep `removeScriptMessageHandler` before `add`
- [ ] 4.3 Add unit tests that the visitor produces `WKUserScript`s with the expected time/scope for both plugins
- [ ] 4.4 Gate injection of the sniffer behind the new `FeatureFlagsKit` flag (flag off ⇒ script not added; add the flag with debug-on / release-off default)

## 5. Swift: bridge, model, aggregation

- [ ] 5.1 Add `DetectedVideoSource` (public, `Sendable`, `Equatable`, `Decodable`) with `kind`, `mimeType`, `posterURL`, `title`, `pageURL`, `via`, `isProtected`; per-source tolerant decoding so one bad entry does not drop the batch
- [ ] 5.2 Add the `MediaSourcesMessage` v1 decoder (version check, unknown-key tolerance) as an extension of `Data`/the message type rather than a static helper
- [ ] 5.3 Rewrite `BaseJSHandler`: handle `mediaSources` (JSON string, ≤ 256 KB) and `html` (JSON string, ≤ 1 MB), enforce limits (50/batch, 2048-char URL, `http(s)` scheme), pass `message.webView` and `frameInfo`; log-and-ignore `domVideos` and unknown keys
- [ ] 5.4 Change `BasePluginContentDelegate` to `didReceiveVideoSources(_:in:)` carrying the web view; update `PluginsProxy`, `AppCoordinator`, `MainBrowserViewModel`, `AppAssembler`
- [ ] 5.5 Add a per-web-view `DetectedSourcesStore` (merge by URL, 200-source cap, reset on main-frame `didCommit` to a different document, keep on same-document changes); wire reset into `WebViewController`'s navigation delegate
- [ ] 5.6 Replace `TagsSiteDataSource.htmlVideos(HTMLVideoTag)` with `.videoSources([DetectedVideoSource])`; update `LinkTagsCoordinator`, `FilesGridViewController`, and show the Downloads affordance only for the selected tab with ≥ 1 source
- [ ] 5.7 Fix `HTMLContentMessage`: decode `v`, `pageURL`, `baseURI`, `title`, `htmlString`; parse with `SwiftSoup.parse(htmlString, baseURI)` (currently called without a base URI); drop the `hostname`-only contract and the YouTube-specific `mainPosterURL` branch (the host is deny-listed, so it is dead code)
- [ ] 5.8 Replace `HTMLVideoTag.init(Element…)` and `HTMLVideoTagsContainer` with an `extension Element` in `CottonPlugins` returning `DetectedVideoSource?` per the `video-source-bridge` "Static markup channel" rules: `hasAttr("src")` instead of `try? attr("src")`, `absUrl` instead of `URL(string:)` on the raw value, `source[src]` fallback with iOS-playable `type` preference, drop empty and non-`http(s)/blob` candidates, `blob:` kept as a non-downloadable marker; then delete `HTMLVideoTag` and `HTMLVideoTagsContainer`. SwiftSoup stays a dependency of the `CottonPlugins` target
- [ ] 5.9 Swift Testing tests for the markup extraction: every row of the design Decision 5b table (absolute, `<source>` child, root-relative, path-relative, protocol-relative, `blob:`, `data-src`/empty, upper-case) plus `<base href>` and multiple `<source>` alternatives, and a regression guard asserting that SwiftSoup `attr(_:)` returns `""` for an absent attribute (so a library upgrade that changes this is noticed)
- [ ] 5.10 Swift Testing tests: decoder (valid, bad version, partial failure, extra keys), limits (`mediaSources` 256 KB, `html` 1 MB), scheme rejection, store merge/reset/cap (including `via` merging of `dom` + `markup`), tab-scoped listing

## 6. Swift: UI rows and states

- [ ] 6.1 Row presentation: title, poster, kind badge (MP4/HLS/DASH), size, duration; disabled rows with reasons for `blob`, `dash`, and `protected` sources
- [ ] 6.2 Deny-list (`youtube.com`, `youtu.be`, `youtube-nocookie.com`, `googlevideo.com` → "YouTube"; `music.apple.com` → "Apple Music"; subdomains included) matched against the page host, the reporting frame host, and the source host before sources are published to the UI; the per-tab store keeps only the denied display names and clears them with the sources on navigation; unit tests for host matching including subdomains and an embedded player
- [ ] 6.3 Localised strings (`en`, `ru`) for all new labels, menu entries, and error messages
- [ ] 6.4 Make the deny-list visible (design Decision 14): for a tab with only denied sources, enable the Downloads button (`BrowserToolbarView` on iPhone, `TabletSearchBarViewController` on iPad) without showing the link-tags bar automatically, and show the "Cotton doesn't download videos from <service>." alert on tap; for a tab that also has allowed sources, add one non-interactive information row per denied service at the top of `FilesGridViewController`

## 7. Progressive download with page context

- [ ] 7.1 Add `requestHeaders` (default empty) and optional `fileExtension` (default `nil`) to `Downloadable`; keep Instagram naming and `fileAtDestination()` behaviour unchanged (regression test)
- [ ] 7.2 Add `DownloadContextProviding` (main actor) in the Base/app boundary; implement in the app using the owning web view: cookies for the exact URL from `WKHTTPCookieStore` (non-persistent store for private tabs), `Referer` = page URL, cached `navigator.userAgent`
- [ ] 7.3 Apply headers in `download(file:)` (`AF.download(url, headers:)`), restrict redirects to `http(s)`, write to a temporary path and move to the final path only on success (no partial files)
- [ ] 7.4 Rework `fetchRemoteResourceInfo`: `HEAD`, fall back to `GET` with `Range: bytes=0-0` and `Content-Range`; unknown size is not an error
- [ ] 7.5 File extension resolution (`Content-Disposition` → URL extension → MIME map → `mp4`) as an extension on the response/URL types; tests
- [ ] 7.6 Tests with a local test server or stubbed `URLProtocol` for Alamofire sessions: cookie-required, Referer-required, HEAD rejected, 403/404 failure leaves no file, redirect to custom scheme refused
- [ ] 7.7 Update `FileDownloadViewModel` to take the context provider and to surface HTTP status in `DownloadState.error`

## 8. Strategy-based dispatch (prepares HLS)

- [ ] 8.1 Define `VideoDownloadStrategy` and `ProgressiveDownloadStrategy` (wraps task 7); define `DownloadVideoSourceUseCase` that selects a strategy by `kind`, returns "not supported" for `dash`/`blob`, and depends only on abstractions (acyclic use-case graph)
- [ ] 8.2 Switch `FileDownloadViewModel` to the use case; Swift Testing tests for strategy selection and unsupported kinds

## 9. HLS download

- [ ] 9.1 **Spike** (time-boxed, at most 2 days; full plan in `design.md` Open Question 1): compare strategy A (`AVAssetDownloadURLSession` + `AVAssetExportSession` passthrough) with the risky part of B (mux.js TS → MP4 in a `JSContext`) on `ffmpeg`-generated fixtures (TS, fMP4, AES-128, separate audio; cookie-, `Referer`-, and UA-gated paths on a header-logging local server) and one Apple public example stream, on a real iPhone, against criteria 1–6 (request context, playable single file, progress, chosen variant, audio, cost); also record whether HLS downloads work in the current Simulator; replace the "Spike result" line in design Decision 8 with the result table and mark Open Question 1 decided
- [ ] 9.2 Implement `HLSDownloadStrategy` per the spike outcome
- [ ] 9.3 If B: native playlist parser (master/media, `EXT-X-MAP`, `EXT-X-BYTERANGE`, `EXT-X-KEY AES-128`, `EXT-X-ENDLIST`) with fixtures and tests; bounded-concurrency segment download with the page context; AES-128 decryption; fMP4 assembly; TS → MP4 through `mux.js` in a `JSContext` (vendor with Apache-2.0 notice and a pinned version)
- [ ] 9.4 Refusals with specific messages: live playlist, `SAMPLE-AES`, `skd://` key, `protected` flag; tests proving no segment request is made
- [ ] 9.5 Variants per design Decision 13: list options from `AVURLAsset.variants` (A) or the master-playlist parser (B) and download exactly the chosen option; handle separate audio renditions per the spike (native in A; mux with `AVMutableComposition` or mark unsupported in B)
- [ ] 9.6 Progress and cancellation wired to the row; cleanup of temporary files on failure/cancel

## 10. Video quality selection and download settings (design Decision 13)

- [ ] 10.1 `VideoQualityOption` model and an extension of `[VideoQualityOption]`: drop I-frame-only, unsupported-codec, and (unless nothing else exists) audio-only variants; merge equal height + frame rate keeping the higher `BANDWIDTH`; order highest first; `.highest` / `.lowest` selection; size estimate `(AVERAGE-BANDWIDTH ?? BANDWIDTH) × duration / 8`; Swift Testing tests
- [ ] 10.2 Add `qualityOptions(for:context:)` to `VideoDownloadStrategy` with a default implementation returning `[]`; implement it in `HLSDownloadStrategy` and make its download take the chosen option; test that the progressive strategy returns no options
- [ ] 10.3 Settings storage: `VideoQualityPreference` (`highest`, `lowest`; `Int` raw value) in `CoreBrowser/Models` with `EnumDefaultValueSupportable` (`.highest`), `CustomStringConvertible`, `Identifiable`; `ApplicationEnumFeature.videoQualityPreference` (key `ios.downloads.video_quality`) and its getter in `FeatureManager+SpecificEnums` (including the `enumValue(_:)` switch); `AskVideoQuality` basic feature (key `ios.downloads.ask_quality`, default `true`)
- [ ] 10.4 Menu: "Downloads" section in `BrowserMenuView`, shown only with the video-download flag, with the "Choose quality for each download" toggle, a `CottonMenuItem.videoQuality` row opening `BaseMenuView<VideoQualityPreference>`, and the footer text; extend `MenuViewModel` (published values, `load()`, setters)
- [ ] 10.5 Row: memoised master-playlist probe in the row view model when the row is first shown, quality range label ("HLS · 360p–1080p"); `UIMenu` on the Download button backed by `UIDeferredMenuElement.uncached`, default option checked, `showsMenuAsPrimaryAction` from the ask setting read at tap time; remove `FileDownloadViewDelegate.didPressDownload(callback:)` and the vestigial branch in `DownloadButtonCellView`
- [ ] 10.6 File naming per quality (`_<height>p`, or `_<kbps>k` without a resolution) and `fileAtDestination()` matching any quality of an HLS source; tests
- [ ] 10.7 View-model tests for every scenario of the `video-download` "Video quality selection" and "Download settings in the app menu" requirements (ask on/off × one/several options, touch-and-hold, probe failure and retry)

## 11. Web view User-Agent setting (design Decision 15)

- [ ] 11.1 `WebUserAgent` enum in `CoreBrowser/Models` resolving each option to `applicationNameForUserAgent`, `customUserAgent`, and `preferredContentMode`; Safari version formatted from `ProcessInfo.operatingSystemVersion` (patch omitted when 0); iPhone/iPad suffixes; preset strings in one file with a "last reviewed" date; Swift Testing tests for every option and the version formatting
- [ ] 11.2 Persist as `ApplicationEnumFeature` (key `ios.browser.user_agent`, default "Safari (this device)") with a getter in `FeatureManager+SpecificEnums`; add a `featureChangesPublisher` overload for `ApplicationEnumFeature`
- [ ] 11.3 Apply: `Site.Settings.webViewConfig` takes the resolved option (application name and `defaultWebpagePreferences.preferredContentMode`); `WebViewController.createWebView(with:)` sets `customUserAgent`; on change, recreate and reload the visible web view through the same path as the global JavaScript toggle
- [ ] 11.4 Menu: "User-Agent" row in the global section of `BrowserMenuView` (not gated by the video-download flag) opening `BaseMenuView<WebUserAgent>` with the compatibility note
- [ ] 11.5 Make `DownloadContextProviding` (task 7.2) return `customUserAgent` when set, otherwise the cached `navigator.userAgent` of that web view instance; WKWebView tests that `navigator.userAgent` matches each option and that the download context returns the same value
- [ ] 11.6 Document in the `docs` note of task 12.3 how to refresh the preset versions and that it is done when a release is prepared (the repo has no release checklist yet)

## 12. Cleanup, documentation, verification

- [ ] 12.1 Manual verification matrix (≈ 10 pages across: direct MP4, HLS native, hls.js with `ManagedMediaSource` on iOS ≥ 17.1, iframe embed, SPA, cookie-protected, hotlink-protected, EME, blob-only, Instagram) on a real iPhone and an iPad with the default User-Agent; add a multi-variant HLS page for the quality picker (toggle on and off), a YouTube page and a page with a YouTube embed for the deny-list message, and record for every HLS page whether its CDN requires a `Referer` (input to design Open Question 1); paste the results table in the PR
- [ ] 12.2 Record which blob/MSE-only sites matter in the matrix to decide the follow-up change (design Decision 9 and Open Question 4), counting hls.js pages separately because they expose a manifest; also record, for every listed source, its `via` set as diagnostics (which channels found it; the `markup` channel is kept regardless, design Decision 5b)
- [ ] 12.3 Update `Scripts/README.md` and add a short `docs` note on the message contract (v1) and how to rebuild the bundle; add third-party notices (esbuild dev-only; `mux.js` if bundled)
- [ ] 12.4 Run SwiftLint (`catowseriOS/.swiftlint.yml`), the full Swift test suites for `Base`, `Domain`, and the app, and `npm test`
- [ ] 12.5 Run `graphify update .` so the knowledge graph reflects the new files and removed types
