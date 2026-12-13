## Why

Downloading a video from a page opened in Cotton does not work today: no video URL reaches the Downloads UI, so there is nothing to download. The cause is not "DOM parsing is a bad idea" but a chain of concrete defects in the existing JS plugin (`__cotton__.js`) and its Swift handler (`BaseJSHandler`) that make both detection paths dead on arrival:

- The `MutationObserver` path compares `node.tagName == 'video'`, but HTML tag names are upper-case (`VIDEO`), so it never matches. It also ignores `<video>` nested inside an added container, `<source>` children, and `src` changes (`attributes: false`).
- That path posts a raw JS array under `domVideos`, but Swift only accepts a JSON `String` (`Data.dataFrom`), and even after decoding, `handleDOMVideoTags` only logs and never calls the delegate.
- The fallback path posts the whole `document.documentElement.outerHTML` once, 3 s after `load`, and parses it with SwiftSoup. SwiftSoup itself parses `<video>` markup fine; the **usage** is what fails (verified against the pinned SwiftSoup 2.4.3): `attr("src")` returns `""` for an absent attribute instead of throwing, so the `<source>` fallback is unreachable and the common `<video><source src=…>` markup yields nothing; the document is parsed without a base URI (JS sends only `location.hostname`), so relative and protocol-relative URLs stay relative (`host == nil`); and `blob:` URLs are accepted as downloadable. As a static snapshot it also cannot see `currentSrc`, shadow DOM, iframes, later-added players, or HLS/DASH requests.
- The XHR hook runs `JSON.parse(responseText)` on every XHR (it throws for non-JSON and binary responses) and calls an Instagram-only handler that is `undefined` on every other host. There is no `fetch` hook.
- The script is injected `atDocumentEnd` and `forMainFrameOnly: true`, so it misses early manifest requests and players embedded in iframes.
- Even when a URL is found, the download is a bare `AF.download(url)`: no cookies, `Referer` or `User-Agent` (hotlink-protected CDNs answer 403), a file name with no extension, and no HLS/DASH support.

Real WKWebView-based download apps work by observing what the page actually does (media elements, `fetch`/XHR, resource timing, and optionally Media Source Extensions) and by downloading with the page's own request context. This change adopts that approach on top of the existing plugin infrastructure.

## What Changes

- Make a layered **video sniffer** user script the primary detection in the base plugin (observational only, never alters page behaviour). Its channels are: DOM scan plus `MutationObserver`, `HTMLMediaElement` `src` / `currentSrc` hooks, `fetch` and `XMLHttpRequest` hooks with content-type and manifest (`#EXTM3U`, `<MPD`) classification, and a `PerformanceObserver` resource-timing safety net.
- Inject the sniffer `atDocumentStart` in **all frames** (honouring each plugin's own `isMainFrameOnly` instead of the hard-coded values in `WKUserContentController+Visitor`).
- Define a versioned JS-to-native message contract (`media-sources` envelope, always a JSON string, de-duplicated and rate-limited in JS) and fix the Swift handler so detected sources actually reach `BasePluginContentDelegate`.
- Replace `HTMLVideoTag` with a `DetectedVideoSource` model that carries `kind` (`progressive`, `hls`, `dash`, `blob`), MIME type, poster, title, page/frame URL, and the discovery channel (`via`).
- **Keep SwiftSoup as a secondary "static markup" channel, with corrected usage**: the sniffer posts one pruned snapshot (with `baseURI`) from the top frame, and native code parses it with `SwiftSoup.parse(html, baseURI)`, decides attribute presence with `hasAttr`, resolves URLs with `absUrl`, falls back to `<source>` children, and drops empty/non-`http(s)` results. It stays below the in-page channels in priority. Keeping SwiftSoup for this channel is a confirmed owner decision. The unreliable `domVideos` message is removed.
- Download with the page's request context: forward cookies (`WKHTTPCookieStore`), `Referer` and `User-Agent`; derive a proper file extension; handle servers that reject `HEAD`.
- Add native HLS download (master/media playlist parsing, variant choice, bounded-concurrency segment download, AES-128 decryption, fMP4/TS assembly into a playable file). Reuse open-source JS (`mux.js`, Apache-2.0) in `JavaScriptCore` only if the TS-to-MP4 spike shows it is needed.
- Build the JS from ES modules in `Scripts/src` with `esbuild` into the committed `Scripts/js/__cotton__.js` (still bundled by the existing `.copy("Scripts/js")` resource rule, so Xcode builds stay Node-free). Add `node --test` unit tests for pure JS logic and Swift Testing tests that run the real script inside a `WKWebView` against fixtures served by a test `WKURLSchemeHandler`.
- Let the user choose the quality of an HLS download from a picker shown right after tapping Download, with a "Downloads" section in the app menu for the default quality (Highest or Lowest) and a toggle that either shows the picker every time or uses the default silently.
- Treat messages from the page as untrusted input (size caps, scheme allow-list, user-initiated downloads only). Skip DRM-protected streams and ship a deny-list for sites that must not be downloadable, telling the user when it applies instead of showing nothing.
- Add a "User-Agent" setting to the app menu with popular browser presets. The default, "Safari (this device)", sets only `applicationNameForUserAgent`, so sites see Cotton as Safari instead of an in-app web view and serve the same players they serve to Safari.
- Out of scope for this change (design notes how to extend later): capturing Media Source Extensions / `blob:` streams, site-specific extractors (Instagram stays as is), DASH download, background resume across app relaunch.

## Capabilities

### New Capabilities
- `video-source-detection`: In-page JS sniffer — channels, injection time/scope, classification of progressive/HLS/DASH sources, de-duplication, resource and safety limits, never altering page behaviour.
- `video-source-bridge`: JS-to-native `mediaSources` message contract (v1), the secondary static-markup (SwiftSoup) channel with its corrected parsing rules, Swift decoding/validation, per-tab aggregation, delivery to the delegate chain and the Downloads UI, reset on navigation.
- `video-download`: Native download of detected sources — request-context forwarding, file naming/extension, progressive download, HLS download and assembly, quality selection and its app-menu settings, failure reporting, DRM refusal, and the user-visible deny-list.
- `web-view-user-agent`: App-menu User-Agent setting (Safari-matching default through `applicationNameForUserAgent`, other-browser presets through `customUserAgent` and content mode), how a change is applied, and its use by downloads.

### Modified Capabilities
<!-- None. No existing spec in openspec/specs covers plugins or downloads. -->

## Impact

- **JS**: `catowseriOS/Base/Sources/CottonPlugins/Scripts/` (new `src/`, `test/`, build config; regenerated `js/__cotton__.js`; `ig.js` untouched).
- **Swift, CottonPlugins** (Base package): `BaseJSHandler`, `BasePlugin`, `JavaScriptPlugin` (injection time/frames), `WKUserContentController+Visitor`, `JSPluginsBuilder`, new `DetectedVideoSource`; `HTMLVideoTag` / `HTMLVideoTagsContainer` replaced by a SwiftSoup `Element` extension that produces it; `HTMLContentMessage` fixed (base URI) and kept; SwiftSoup stays a dependency of the target.
- **Swift, CottonNetworking** (Base package): `Downloadable` (headers, extension), `download(file:)`, new HLS parser/downloader.
- **Swift, app target**: `PluginsProxy`, `AppCoordinator`, `LinkTagsCoordinator`, `TagsSiteDataSource`, `FilesGridViewController` (`Downloadable` conformance, deny-list information rows), `DownloadButtonCellView` (quality menu), `FileDownloadViewModel` (cookie/UA provider, HLS progress, quality options), `MainBrowserViewModel`, `BrowserToolbarView` / `TabletSearchBarViewController` (deny-list message), `BrowserMenuView` / `MenuViewModel` / `MenuItems` (Downloads section, User-Agent row), `WebViewController` (`customUserAgent`, recreate on change).
- **Swift, Domain**: `CoreBrowser` (`VideoQualityPreference`, `WebUserAgent`, `Site.Settings.webViewConfig`), `FeatureFlags` (new keys and getters), `FeatureFlagsKit` (`featureChangesPublisher` for enum features).
- **Tests**: `Base/Tests/CottonPluginsTests` (WKWebView fixture tests), new JS `node --test` suite, `CottonNetworking` tests for HLS parsing/assembly.
- **Dependencies**: adds dev-only `esbuild` (MIT); optional bundled `mux.js` (Apache-2.0, notice required); SwiftSoup (2.4.3, already pinned) is kept for the markup channel. GPL-3.0 projects (e.g. cat-catch) are used as behavioural references only and no code is copied, because Cotton's licence is not GPL-compatible and the app ships on the App Store.
- **Policy**: App Store Review Guideline 5.2.3 (downloading media from third-party sources) applies; see design for mitigations.
