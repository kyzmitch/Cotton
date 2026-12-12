## Context

Cotton injects JS "plugins" into every `WKWebView` via `JSPluginsProgramImpl` → `WKUserContentController+Visitor` (visitor pattern over `JavaScriptPlugin`). Two plugins exist: `BasePlugin` (`__cotton__.js`, all sites) and `InstagramContentPlugin` (`ig.js`, instagram.com). Detected videos flow `BaseJSHandler` → `BasePluginContentDelegate` → `PluginsProxy` → `AppCoordinator` → `LinkTagsCoordinator` → `TagsSiteDataSource` → `FilesGridViewController`, where each `Downloadable` is fetched by `CottonNetworking.download(file:)` (Alamofire).

**Verified defects in the current code** (details in the proposal) — the infrastructure itself is sound; the detection logic and the download request are not:

| # | Location | Defect |
|---|----------|--------|
| 1 | `__cotton__.js` MutationObserver | `node.tagName == 'video'` never true (`VIDEO`); only direct added nodes; `attributes: false`; `getAttribute` returns `null`, guarded with `=== 'undefined'` |
| 2 | `BaseJSHandler.handleDOMVideoTags` | JS sends an array, Swift requires a `String`; on success only logs, never calls the delegate |
| 3 | `__cotton__.js` `outerHTML` path | whole serialised page (megabytes, scripts included) posted once at `load` + 3 s; only `hostname` is sent, no page URL / `baseURI`; being static it cannot see `currentSrc`, shadow DOM, iframes, players added later, `srcObject`, or HLS/DASH requests. (`video.src = …` **is** visible if assigned before the snapshot, because the property reflects the attribute.) |
| 3b | `HTMLVideoTag.init` / `HTMLContentMessage` (SwiftSoup **usage**) | `attr("src")` returns `""` for an absent attribute (no throw), so `try? attr("src")` is never `nil`: the `<source>` fallback is unreachable and `<video><source src=…>` yields nothing; `SwiftSoup.parse(html)` has no base URI, so relative / protocol-relative `src` stays relative (`host == nil`, downloads impossible); `blob:` is accepted as downloadable. Verified with SwiftSoup 2.4.3 (see Decision 5b) |
| 4 | `__cotton__.js` XHR hook | unguarded `JSON.parse(responseText)` on every XHR; calls IG-only handler that is `undefined` elsewhere; no `fetch` hook |
| 5 | `WKUserContentController+Visitor` | base plugin hard-coded to `.atDocumentEnd` + main frame only (ignores `plugin.isMainFrameOnly`) |
| 6 | `download(file:)` | no cookies/`Referer`/`User-Agent`; no extension in file name; `HEAD`-only size probe; progressive only |
| 7 | all plugin JS | top-level `function`s leak into the page's global scope (`cottonLog`, `filterVideoEdges`, …) |

Other facts that shape the design:

- The `BaseJSHandler` / `InstagramHandler` instances are created once in `JSPluginsBuilder` and shared by every web view, so tab identity must come from `WKScriptMessage.webView` / `frameInfo`, not from the handler.
- `WKWebView` does not expose subresource requests to native code (`decidePolicyFor` only sees navigations; `WKURLSchemeHandler` cannot take over `http(s)`). Browser extensions use `webRequest`; WKWebView apps must therefore observe requests **from inside the page**.
- iPhone WKWebView has no `MediaSource`; since iOS 17.1 it has `ManagedMediaSource` (hls.js ≥ 1.5 uses it and sets `disableRemotePlayback` so that it can open). Pre-17.1 iPhones play HLS natively, so `video.currentSrc` is the `.m3u8` URL. The app deployment target is iOS 16/17, so both worlds exist.
- No custom `User-Agent` is set on the web view; the UA the page sees is the UA native downloads must send.
- Cotton's `LICENSE` is BSD-style (source and binary redistribution with conditions); the app ships on the App Store. GPL-3.0 code cannot be incorporated.

### Open-source survey

All licences below were verified on 2026-12-07 with the GitHub API (`gh api repos/<owner>/<repo>`) and, where GitHub reports `NOASSERTION`, by reading the `LICENSE` text. Re-check the licence of the exact tag when a dependency is actually adopted.

| Project | Licence | What it is | Use for Cotton |
|---|---|---|---|
| [xifangczy/cat-catch](https://github.com/xifangczy/cat-catch) | **GPL-3.0** | Most complete sniffer extension (main-world hooks for `fetch`, XHR, `JSON.parse`, `Worker`, `MediaSource`/`SourceBuffer`) | **Behavioural reference only. Do not copy code** (licence) |
| [aeroxy/blob-downloader](https://github.com/aeroxy/blob-downloader) | MIT | MAIN-world hook of `URL.createObjectURL`, `MediaSource.addSourceBuffer`, `SourceBuffer.appendBuffer`; documents the pitfalls (copy segments, append order ≠ timeline, init segment, memory caps) | Reference for the deferred MSE phase; code may be adapted with attribution |
| [puemos/hls-downloader](https://github.com/puemos/hls-downloader) | MIT | TS extension: detects m3u8 via `webRequest`, downloads/assembles segments | Reference for HLS download logic (its detection layer does not apply to WKWebView) |
| [videojs/mux.js](https://github.com/videojs/mux.js) | Apache-2.0 | Pure-JS MPEG-TS → fragmented MP4 transmuxer, no DOM | Candidate for TS → MP4 in `JavaScriptCore` (`JSContext`) if HLS strategy B is chosen |
| [videojs/m3u8-parser](https://github.com/videojs/m3u8-parser) | Apache-2.0 (GitHub: `NOASSERTION`; `LICENSE` text is Apache-2.0) | HLS playlist parser | Not needed if parsing is done natively in Swift; usable in JS if variant labels are wanted at detection time |
| video-dev/hls.js | Apache-2.0 (GitHub: `NOASSERTION`; `LICENSE` text is Apache-2.0) | HLS player (uses `ManagedMediaSource` on iOS ≥ 17.1) | Not bundled; explains why blob URLs appear on iOS 17.1+ |
| [ezwebtools/flowpick](https://github.com/ezwebtools/flowpick), [jfxia/VideoFetch](https://github.com/jfxia/VideoFetch) | MIT (both) | Newer sniffer extensions describing the same four channels (network, fetch/XHR hooks, JSON bodies, resource timing) | Confirms the channel set. **No code reuse:** flowpick's MSE hook is commented as modelled on cat-catch's `catch.js` (GPL-3.0), so its MIT label may not cleanly cover that code |
| [mamaclapper/StremioX](https://github.com/mamaclapper/StremioX) | GPL-3.0 | iOS WKWebView app whose injected script hooks `HTMLMediaElement.src`, `setAttribute` and a `MutationObserver`, then posts the URL to native | Confirms the WKWebView approach; **behavioural reference only** (it also suppresses the page's own `src`, which Cotton must not do) |
| [rowrawer/stream-detector](https://github.com/rowrawer/stream-detector) | MPL-2.0 (archived 2023) | Firefox `webRequest`-based detector | Not applicable to WKWebView; no reuse |
| [ffmpegwasm/ffmpeg.wasm](https://github.com/ffmpegwasm/ffmpeg.wasm) | wrapper MIT; **`@ffmpeg/core` GPL-2.0-or-later** (`packages/core/package.json`) | FFmpeg in WebAssembly | Rejected: the shipped core is GPL (incompatible with Cotton's licence and the App Store), plus size, slow single-thread core, and cross-origin isolation needed for multi-thread |
| [yt-dlp/yt-dlp](https://github.com/yt-dlp/yt-dlp) | Unlicense | Python, per-site extractors | Not injectable; useful only as documentation when writing a future site plugin (public domain, so ideas and logic can be ported freely) |

Conclusion: there is no drop-in, permissively licensed "download videos" JS bundle for WKWebView (which is why GitHub search comes up empty). The workable path is a **small first-party sniffer** written from well-documented techniques, plus Apache/MIT building blocks only where they remove real work (HLS/TS handling).

## Goals / Non-Goals

**Goals:**
- Reliably surface the real media URL for the common cases on iPhone/iPad WKWebView: `<video src>`, `<source>`, JS-assigned `src`, progressive files fetched by the player, HLS/DASH manifests, players inside iframes, SPA navigations.
- Keep the existing plugin architecture (visitor, `JSPluginsBuilder`, `WKScriptMessageHandler`) and the Instagram plugin working.
- Download progressive files with the page's request context, correct name/extension; download VOD HLS into a single playable file.
- Make every part testable: pure JS logic with `node --test`; injected script behaviour with real WebKit in Swift Testing.

**Non-Goals:**
- DRM-protected content (FairPlay/Widevine/PlayReady, `SAMPLE-AES`), live HLS, circumventing access controls.
- Capturing MSE / `blob:` streams (deferred, see Decision 9), DASH download, site-specific extractors, YouTube.
- Background download resume across app relaunch, a quality picker UI (highest variant by default in v1).
- Rewriting `ig.js` or the Instagram data flow.

## Decisions

### 1. First-party sniffer, not a vendored extension
Write ~400 lines of ES modules (`Scripts/src`) bundled by `esbuild` to an IIFE. **Alternatives:** vendoring cat-catch (GPL-3.0, rejected); ffmpeg.wasm (rejected above); keep hand-written global script (rejected: untestable, pollutes page globals, defect #7).

### 2. Observational hooks in the page world, installed first
The script runs in the default (`.page`) content world because patching `fetch`/XHR/prototype setters only affects the page if done in its world. It is injected `.atDocumentStart` with `forMainFrameOnly: false`. Hooks must: be idempotent (guard on non-writable `window.__cotton__`), preserve `name`/`length`/`this` via `Proxy`, always call the original first, wrap all of their own logic in `try/catch`, never mutate requests/responses/media elements (contrast: the StremioX sample suppresses `src`; Cotton must not), and capture `webkit.messageHandlers.cottonHandler.postMessage` into a closure before page scripts run.
**Alternative:** isolated `WKContentWorld` + `window.postMessage` relay — hides the handler from the page but cannot patch page APIs; adds a second script for little gain given Decision 8.

### 3. Detection channels and one pure classifier

| Channel | What it sees | Notes |
|---|---|---|
| A. DOM scan | `video`, `audio`, `source` present at start and added later (`MutationObserver` on `childList`, `subtree`, and `attributes: ['src']`), open shadow roots, capture-phase `loadstart`/`loadedmetadata`/`play` on `document` (media events do not bubble) | Reads `el.currentSrc \|\| el.src`; resolves `source` children; `poster`; `videoWidth/Height`, `duration` |
| B. Media element hooks | `HTMLMediaElement.prototype.src` setter, `setAttribute('src'…)` on media/source, `new Audio(url)` | Catches JS-assigned sources before network |
| C. Network hooks | `fetch` and `XMLHttpRequest.open/send` | URL recorded at call time; `Content-Type` at response time; `response.clone()` read **only** when URL/content-type looks like a manifest and `Content-Length` ≤ 2 MB, to sniff `#EXTM3U` / `<MPD` |
| D. Resource Timing | `PerformanceObserver({type:'resource', buffered:true})` for `initiatorType` `video`/`audio`/`other`/`fetch`/`xmlhttprequest` | Safety net for loads that bypass hooks and for requests issued before the hooks; URL-only |

All channels feed `classify({url, contentType, bodyPrefix}) → {kind, mime} | null`, a pure function: `hls` (`.m3u8`, `application/vnd.apple.mpegurl`, `application/x-mpegurl`, body `#EXTM3U`), `dash` (`.mpd`, `application/dash+xml`, body `<MPD`), `progressive` (`video/*`, `audio/*`, known extensions `mp4 m4v mov webm mkv mp3 m4a aac ogg`), otherwise `null`. HLS **segments** (`.ts`, `.m4s`, `.aac` that follow a manifest) and tracking pixels are excluded by extension/`Range` heuristics and by requiring `Content-Length` above a minimum for URL-only progressive hits.
**Alternative considered:** `JSON.parse`/response-body deep search like cat-catch for API-delivered URLs. Deferred: broad, privacy-sensitive, and slows every page; revisit per-site as plugins.

### 4. Message contract v1 (JS → native)
Handler `cottonHandler`, key `mediaSources`, value is a **JSON string** (same convention as `html` and Instagram messages; avoids `NSArray`/`NSDictionary` bridging, which is exactly what broke `domVideos`):

```json
{
  "v": 1,
  "page": { "url": "https://…", "title": "…" },
  "frame": { "url": "https://…", "isTop": true },
  "sources": [
    { "url": "https://…/a.mp4", "kind": "progressive", "mime": "video/mp4",
      "poster": "https://…", "via": "dom", "width": 1280, "height": 720, "duration": 93.4 }
  ]
}
```

JS de-duplicates by absolute URL, batches with a 250 ms debounce, and caps 50 sources per message and 200 distinct URLs per document. Swift decodes into `DetectedVideoSource`, accepts only `http`/`https`, ignores unknown `v` (logs a warning) and unknown keys (forward compatible), and treats `blob:`/`data:` as not-downloadable (reserved `kind: "blob"` for the deferred phase). `log` stays as a side channel. The `domVideos` key is removed; the `html` key stays as the secondary markup channel with its own contract (Decision 5b).

### 5. Native model, aggregation, strategy
- `DetectedVideoSource` replaces `HTMLVideoTag` (`url`, `kind`, `mimeType`, `posterURL`, `title`, `pageURL`, `via`). `TagsSiteDataSource.htmlVideos` becomes `.videoSources`. `HTMLVideoTag` and `HTMLVideoTagsContainer` are replaced by an `Element` extension that produces `DetectedVideoSource` (Decision 5b); `HTMLContentMessage` is kept (fixed to carry a base URI) and SwiftSoup stays.
- Because handlers are shared, `BaseJSHandler` resolves the owning tab from `message.webView` and passes it with the batch; aggregation (merge by URL, union of `via`) is per web view and reset on main-frame navigation (`didCommit`) — the UI lists only the selected tab's sources.
- Download dispatch follows the repo's Strategy rule (`switch` on `kind` with non-trivial arms): a `VideoDownloadStrategy` protocol with `ProgressiveDownloadStrategy` and `HLSDownloadStrategy`, selected by a `DownloadVideoSourceUseCase` (use cases may compose; the graph stays acyclic).

### 5b. Static markup channel: SwiftSoup, with corrected usage
**SwiftSoup can extract `<video>` URLs.** It was probed on the pinned version (2.4.3) with the current extraction logic versus corrected logic over nine realistic markups (shown as eight rows; the two "nothing to extract" cases are merged):

| Markup (page `https://site.example/watch/1`) | Current code | Corrected |
|---|---|---|
| `<video src="https://cdn.example/a.mp4">` | works | works |
| `<video><source src="https://cdn.example/b.mp4"></video>` | **nothing** (`URL(string: "")` is `nil`) | `https://cdn.example/b.mp4` |
| `<video src="/media/c.mp4">` | `/media/c.mp4`, `host == nil` | `https://site.example/media/c.mp4` |
| `<video src="d.mp4">` | `d.mp4`, `host == nil` | `https://site.example/watch/d.mp4` |
| `<video><source src="//cdn.example/e.mp4"></video>` | **nothing** | `https://cdn.example/e.mp4` |
| `<video src="blob:…">` | accepted as a normal URL | `blob:` kept only as a non-downloadable marker |
| `<video data-src="…">` / `<video>` | nothing | nothing (lazy sources are the in-page channels' job) |
| `<VIDEO SRC="…">` | works | works (SwiftSoup is case-insensitive, so the upper-case problem in defect #1 was JS-only) |

Root causes, all in how the library is called, not in the library: (a) `Node.attr(_:)` returns an empty string when the attribute is missing, so presence must be tested with `hasAttr`; (b) URLs are resolved only if the document was parsed with a base URI (`SwiftSoup.parse(html, baseURI)`) and read with `absUrl("src")`, but the code parsed with no base and JS never sent the page URL; (c) nothing filtered `blob:`/`data:`.

**Corrected usage** (specified in `video-source-bridge`): JS sends a *pruned* snapshot (no `script`/`style`/`noscript`/`template`/`svg`; top frame only; skipped when the page has no media element or the result exceeds 1 MB) together with `pageURL` and `document.baseURI` (which already accounts for `<base href>`); native parses with `SwiftSoup.parse(htmlString, baseURI)`; per `video`/`audio` element it emits at most one source (own `src`, else the best `source[src]` child, preferring iOS-playable types), made absolute with `absUrl`. The extraction is an `extension Element` returning `DetectedVideoSource?` (repo OOP rule), and the rows above become its unit tests.

**Role and decision.** It is a *secondary* channel because it re-parses with a second HTML parser what the browser has already parsed and, being static, cannot see `currentSrc` (the source the browser really picked), shadow DOM, iframes, players added later, or network-delivered streams; the in-page DOM channel (Decision 3A) does the same job on the live DOM. **Decision (owner, 2026-12-07): keep SwiftSoup and this channel.** It helps on server-rendered pages when the in-page hooks are off or fail, and the code and dependency already exist. During the manual matrix (task 10.1) each listed source still records its `via`, but only as diagnostics (to tune heuristics and spot regressions); it is not a deletion trigger.

### 6. Download request context
`CottonNetworking` stays free of WebKit. A `DownloadContextProviding` protocol (main actor) is implemented in the app layer using the owning web view: cookies for the target URL from `WKHTTPCookieStore` (for private tabs this is the non-persistent store), `Referer` = page URL, `User-Agent` = the web view's UA (read once via `navigator.userAgent` and cached). `Downloadable` gains `requestHeaders` (default empty, so Instagram behaviour is unchanged). Progressive uses `AF.download(url, headers:)`; size probe becomes `HEAD`, falling back to `GET` with `Range: bytes=0-0` and `Content-Range`. Only `GET`, only `http(s)`, redirects limited to `http(s)`.

### 7. File naming
Keep the stable `<host>_<md5(description)>` stem (re-downloading the same source finds the file). Add an optional `fileExtension` to `Downloadable` (default `nil` ⇒ today's behaviour, so existing Instagram files are still found): order of precedence `Content-Disposition` filename → URL path extension → MIME map → kind default (`mp4`). Without an extension the Files app and share sheet cannot treat the file as video — the same fix is cheap and visible.

### 8. HLS download: spike decides between two strategies
- **A (preferred): Apple-native** — `AVAssetDownloadURLSession` (background capable, handles TS/fMP4, audio renditions, AES-128) with cookies/headers via `AVURLAsset` options, then `AVAssetExportSession` passthrough to `.mp4`/`.mov` for sharing. Minimal code, public API.
- **B (fallback): manual** — native Swift playlist parser (master → highest `BANDWIDTH` variant; media → segments, `EXT-X-MAP`, `EXT-X-BYTERANGE`, `EXT-X-KEY METHOD=AES-128`), bounded-concurrency `URLSession` segment download with the Decision 6 headers, AES-128 via CryptoKit/CommonCrypto, assembly: fMP4 = init + segments concatenated; TS = transmux with **mux.js in a `JSContext`** (no WebView needed), keeping the Apache-2.0 notice.
**Spike exit criteria (task 9.1):** with an unprotected VOD HLS fixture and one real public stream, A must (1) pass cookies/`Referer`, (2) export a file that plays in `AVPlayer` and the Files app, (3) report progress. If any fails, implement B. Either way: reject live (`!EXT-X-ENDLIST`), `SAMPLE-AES`, and key URIs using `skd://` with a clear error. Separate audio renditions are handled by A natively; in B they are downloaded and muxed with `AVMutableComposition` (passthrough) or the stream is reported as unsupported in v1.

### 9. Deferred: MSE / `blob:` capture
Many sites (X/Twitter, Facebook) hand `blob:` URLs to the player; those cannot be fetched natively (origin-scoped, revocable, and for MSE there is no blob at all). The proven technique is to wrap `URL.createObjectURL`, `MediaSource`/`ManagedMediaSource.addSourceBuffer` and `SourceBuffer.appendBuffer`, copy each segment, and send chunks to native as base64 over `postMessage` (WKScriptMessage carries no binary). Known limits (documented by blob-downloader): append order ≠ timeline order after seeks, missing init segment if armed late, separate audio/video tracks, memory growth. It is **opt-in per page** ("Capture this video") and goes into a follow-up change; the `kind` enum, message `v`, and strategy protocol leave room for it. The detection layer already reports "page uses MSE/blob" so the UI can say "not downloadable yet" instead of silence.

### 10. Instagram coexistence
`window.__cotton__.ig` (`enabled`, `setEnabled`, `httpResponsHandler`, `isHandledHost`) is part of the contract with `ig.js` and `InstagramContentPlugin.scriptString`; it is preserved in the new bundle. The generic sniffer does **not** run its channels on `instagram.com` (matching today's `isHandledHost()` semantics) so the user does not see duplicate entries. The XHR relay to `ig.httpResponsHandler` stays, but is fixed: only for JSON content types, parsed once inside `try/catch`, only when the handler exists.

### 11. Build and test tooling
- `Scripts/src/*.js` (ES modules) → `esbuild --bundle --format=iife` → committed `Scripts/js/__cotton__.js` (name unchanged, so `BasePlugin.jsFileName` and `.copy("Scripts/js")` need no change). A CI step runs the build and fails on a dirty diff. `eslint` config is modernised only as far as needed to lint ES modules.
- Pure logic (`classify`, URL absolutising, de-dup/batching) is tested with Node's built-in `node --test` (no dependencies).
- Injected behaviour is tested with real WebKit: Swift Testing in `CottonPluginsTests` loads fixture HTML into a `WKWebView` served by a test `WKURLSchemeHandler` (`cotton-test://`, serving `.mp4`/`.m3u8`/`.mpd` with the right `Content-Type`), injects the built script through `JSPluginFactory`, and captures messages with a test `WKScriptMessageHandler`. Fixtures cover: nested `<video>`, `<source>`, JS-assigned `src`, `fetch`/XHR manifest, iframe player, SPA `pushState` navigation, binary-XHR (must not throw), and a page that already patched `fetch`.
- Manual matrix (sign-off, not CI): a table of ~10 public sites/pages per kind, recorded in the change's PR.

### 12. Security, privacy, policy
- **Untrusted input:** the page can call `webkit.messageHandlers.cottonHandler.postMessage` itself. Swift enforces payload size (≤ 256 KB for `mediaSources`, ≤ 1 MB for `html`), per-batch (≤ 50) and per-tab (≤ 200) limits, scheme allow-list, URL length cap, and escapes titles for UI. A forged entry can only add a row; nothing downloads without a user tap. Cookies are attached only for the exact target URL (as a browser would for a cross-site media load); responses are never visible to the page.
- **Performance:** no body reads except small manifests; no per-mutation synchronous work beyond `querySelectorAll` on added subtrees; batched messages. A kill switch (`window.__cotton__` flag set from native) disables all channels.
- **Policy:** App Store Review Guideline 5.2.3 restricts apps that save/download media from third-party sources without authorization. Mitigations: download only on explicit user action; skip DRM/EME pages (hook `navigator.requestMediaKeySystemAccess` and mark sources protected); ship a deny-list (at least `youtube.com`, `youtu.be`, `music.apple.com`); gate the feature behind the existing `FeatureFlagsKit` so it can be disabled without an app update. The user remains responsible for rights to what they save.

## Risks / Trade-offs

- [Sites that use only MSE/`blob:` remain undownloadable in v1] → Detect and label them; plan the opt-in capture change (Decision 9); verify demand with the manual matrix.
- [Hooks break or are detected by a site's player] → Proxy-preserved signatures, try/catch everywhere, observational only, kill switch, fixture test with a page that wraps `fetch` before/after us, and a global feature flag.
- [Hooks installed `atDocumentStart` in all frames cost performance on every page] → Cheap guards first (no work until a candidate appears), debounce, caps; measure page-load impact on a heavy page before/after and record it in the PR.
- [HLS strategy A cannot export to MP4 or pass headers] → Spike with explicit exit criteria; strategy B is fully specified, including mux.js in `JSContext`.
- [Cloudflare/anti-bot or short-lived signed URLs make the saved URL fail later] → Download starts from the tap using fresh cookies; surface the HTTP status in the error; no retry loops in v1.
- [Wrong or noisy detections (ads, previews, tracking videos)] → Min-size/kind heuristics, show poster/title/size/duration to help the user choose, dedup by URL, sort by size/duration.
- [Removing `domVideos` and changing the `html` payload (adds `v`, `pageURL`, `baseURI`) changes message semantics] → `domVideos` is dead today; the script ships inside the app, so script and handler always change together, and the handler logs and ignores unknown keys or versions.
- [Markup channel duplicates in-page work and ships HTML over the bridge] → Pruned snapshot, top frame only, one per document, skipped without media elements or above 1 MB; the channel is intentionally kept (Decision 5b).
- [Existing extension-less Instagram downloads] → Unchanged (`fileExtension` defaults to `nil`).
- [App Store review risk (5.2.3)] → See Decision 12; keep the flag so the feature can be pulled quickly.

## Migration Plan

1. Land the JS toolchain and the new bundle together with the Swift handler/model change (they ship as one app version; a mismatched old script cannot be loaded because the script is bundled with the app).
2. Keep `jsFileName == "__cotton__"` and the `cottonHandler` handler name; remove only the `domVideos` key and change the `html` payload as specified.
3. Ship behind a feature flag defaulting to on in debug and off in release until the manual matrix passes; then flip remotely.
4. Rollback: flip the flag off (script not injected, UI hidden). The old code path is not retained.

## Open Questions

1. HLS strategy A vs B — answered by spike 9.1 (result and evidence to be recorded here).
2. v1 quality choice: highest variant by default, or a minimal picker (list from the master playlist) right away?
3. Exact deny-list and whether it is user-visible (explanatory message) or silent.
4. How much to invest in MSE capture next: decided from the manual matrix (X/Twitter and Facebook rely on it).
5. Whether to align the web view's `User-Agent` with Safari (`applicationNameForUserAgent`) in a separate change; some sites serve different players to WKWebView's default UA, which affects detection results.
