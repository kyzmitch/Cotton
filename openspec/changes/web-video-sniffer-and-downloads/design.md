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
- No custom `User-Agent` is set on the web view today, so pages receive WebKit's in-app string (`… (KHTML, like Gecko) Mobile/15E148`, with no `Version/` or `Safari/` token), which sites can tell apart from Safari. Decision 15 adds a setting for it; whatever the setting resolves to, the UA the page sees is the UA native downloads must send.
- Cotton's `LICENSE` is BSD-style (source and binary redistribution with conditions); the app ships on the App Store. GPL-3.0 code cannot be incorporated.

### Open-source survey

All licences below were verified on 2026-12-07 with the GitHub API (`gh api repos/<owner>/<repo>`) and, where GitHub reports `NOASSERTION`, by reading the `LICENSE` text. Re-check the licence of the exact tag when a dependency is actually adopted.

| Project | Licence | What it is | Use for Cotton |
|---|---|---|---|
| [xifangczy/cat-catch](https://github.com/xifangczy/cat-catch) | **GPL-3.0** | Most complete sniffer extension (main-world hooks for `fetch`, XHR, `JSON.parse`, `Worker`, `MediaSource`/`SourceBuffer`) | **Behavioural reference only. Do not copy code** (licence) |
| [aeroxy/blob-downloader](https://github.com/aeroxy/blob-downloader) | MIT | MAIN-world hook of `URL.createObjectURL`, `MediaSource.addSourceBuffer`, `SourceBuffer.appendBuffer`; documents the pitfalls (copy segments, append order ≠ timeline, init segment, memory caps) | Reference for the deferred MSE phase; code may be adapted with attribution |
| [puemos/hls-downloader](https://github.com/puemos/hls-downloader) | MIT | TS extension: detects m3u8 via `webRequest`, downloads/assembles segments | Reference for HLS download logic (its detection layer does not apply to WKWebView) |
| [videojs/mux.js](https://github.com/videojs/mux.js) | Apache-2.0 | Pure-JS MPEG-TS → fragmented MP4 transmuxer, no DOM | Candidate for TS → MP4 in `JavaScriptCore` (`JSContext`) in the deferred HLS strategy B (Decision 16); not used by this change |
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
- Let the user pick the HLS quality for each download or rely on a saved default (Decision 13), explain why a site is not downloadable (Decision 14), and choose which browser identity (User-Agent) sites see (Decision 15).
- Never start a download that cannot fit: check the free space before every download and, when it is not enough, tell the user how much to free (Decision 17).

**Non-Goals:**
- DRM-protected content (FairPlay/Widevine/PlayReady, `SAMPLE-AES`), live HLS, circumventing access controls.
- Capturing MSE / `blob:` streams (deferred, see Decision 9), DASH download, site-specific extractors, YouTube.
- Background download resume across app relaunch.
- Quality choice for progressive sources: one progressive URL is one quality, and alternative files of the same video (for example `<source>` siblings at different resolutions) stay separate rows. Quality selection covers HLS variants only (Decision 13).
- A free-text custom User-Agent and per-site User-Agent overrides (Decision 15 offers presets only).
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
- Download dispatch follows the repo's Strategy rule (`switch` on `kind` with non-trivial arms): a `VideoDownloadStrategy` protocol with `ProgressiveDownloadStrategy` and `AppleHLSDownloadStrategy` (Decision 8; a manual HLS strategy can be registered next to it later, Decision 16), selected by a `DownloadVideoSourceUseCase` (use cases may compose; the graph stays acyclic).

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

**Role and decision.** It is a *secondary* channel because it re-parses with a second HTML parser what the browser has already parsed and, being static, cannot see `currentSrc` (the source the browser really picked), shadow DOM, iframes, players added later, or network-delivered streams; the in-page DOM channel (Decision 3A) does the same job on the live DOM. **Decision (owner, 2026-12-07): keep SwiftSoup and this channel.** It helps on server-rendered pages when the in-page hooks are off or fail, and the code and dependency already exist. During the manual matrix (task 12.1) each listed source still records its `via`, but only as diagnostics (to tune heuristics and spot regressions); it is not a deletion trigger.

### 6. Download request context
`CottonNetworking` stays free of WebKit. A `DownloadContextProviding` protocol (main actor) is implemented in the app layer using the owning web view: cookies for the target URL from `WKHTTPCookieStore` (for private tabs this is the non-persistent store), `Referer` = page URL, `User-Agent` = the owning web view's effective UA (Decision 15): `customUserAgent` when the selected preset sets one, otherwise `navigator.userAgent` evaluated once per web view instance and cached. Changing the setting recreates the web view, so a cached value cannot outlive it. `Downloadable` gains `requestHeaders` (default empty, so Instagram behaviour is unchanged). Progressive uses `AF.download(url, headers:)`; size probe becomes `HEAD`, falling back to `GET` with `Range: bytes=0-0` and `Content-Range`. Only `GET`, only `http(s)`, redirects limited to `http(s)`.

### 7. File naming
Keep the stable `<host>_<md5(description)>` stem (re-downloading the same source finds the file). Add an optional `fileExtension` to `Downloadable` (default `nil` ⇒ today's behaviour, so existing Instagram files are still found): order of precedence `Content-Disposition` filename → URL path extension → MIME map → kind default (`mp4`). Without an extension the Files app and share sheet cannot treat the file as video — the same fix is cheap and visible.

### 8. HLS download: offline in-app playback via Apple downloader (no export)
**Decision (owner, 2026-12-13, updated after spike):** this change implements **strategy A** (`AVAssetDownloadURLSession`) for **offline playback inside Cotton only**. The downloaded Apple HLS package (`.movpkg`) is kept on disk, played with an in-app player, and listed in Downloads with **Play** / **Delete**. It does **not** appear in the Files app and is **not** exported to `.mp4`/`.mov` — the spike proved that no public export path works (see spike result below). **Strategy B** (Decision 16) stays on the roadmap for a standalone file, `Referer`-protected CDNs, and sharing.

- **A (this change): Apple-native, in-app only** — `AVAssetDownloadURLSession` with cookies (`AVURLAssetHTTPCookiesKey`) and `User-Agent` (`AVURLAssetHTTPUserAgentKey`, iOS 16+), the variant chosen per Decision 13 in `AVAssetDownloadConfiguration` + `AVAssetVariantQualifier`. On success the `.movpkg` path is persisted (stored relative to the app home directory so it survives relaunch), the row shows a finished state with **Play** and **Delete**, and playback uses `AVPlayer` on the downloaded asset **with no network**. There is no public option for `Referer`.
- **B (deferred): manual** — own downloader with Decision 6 headers (including `Referer`), segment assembly, and a real file in Documents / Files app. See Decision 16.

**User choice (owner, 2026-12-13):** HLS in-app downloads are **enabled by default** but gated by a visible app-menu toggle ("Allow downloads that play only in Cotton"; Decision 13). When off, HLS rows are disabled with a reason pointing to the setting. Product principle: when a capability works only partly, ship it behind a user-visible choice and let the user decide.

**Validation spike (task 9.1):** complete on iPhone15,2 / iOS 27.2.1 — [`spike-hls-strategy-a.md`](spike-hls-strategy-a.md) runs 1–9. Export failed; offline `.movpkg` playback **passed** (Airplane Mode, run 9). Reject live (`!EXT-X-ENDLIST`), `SAMPLE-AES`, and `skd://` keys with a clear error before any media request.

**Shape of A in code.** `AppleHLSDownloadStrategy` implements `VideoDownloadStrategy` (Decision 5) and is the only place that imports AVFoundation download types. It owns one `AVAssetDownloadURLSession` on a background configuration with a delegate; per download it creates an `AVURLAsset` with cookie and `User-Agent` options, lists variants for the picker, starts `AVAssetDownloadTask` with the chosen variant, forwards progress to the row, then persists the package location and hands off to the in-app player on Play. Stale tasks from a previous launch are cancelled and their packages deleted at session creation (no resume across relaunch). Neither the picker, the row, nor the use case sees AVFoundation types.

**Spike result:**

| # | Criterion | Result |
|---|---|---|
| 1 | Request context | **Pass (cookie+UA)** — smoke-ts, vod-fmp4, vod-separate-audio; **`Referer` not tested** (expected limitation) |
| 2 | Playable output | **FAIL export; PASS offline in-app** — rungs 1–5 fail; Airplane Mode play **passed** (`isPlayableOffline`, `readyToPlay`, accessLog bytes=0) |
| 3 | Progress | **Pass** |
| 4 | Chosen quality | **Pass** — Highest download/playback 1920×1080; Lowest download 640×360 (**Lowest playback not logged**) |
| 5 | Separate audio | **Pass** — vod-separate-audio 1280×720 + audio track |
| 6 | Cost | **~1.0×** — peak ≈ `.movpkg` size only (e.g. 11 243 520 B Highest) |

Simulator HLS downloads: **not verified**. Gaps (AES-128, iOS 16 min device, Referer gate): [`spike-hls-strategy-a.md`](spike-hls-strategy-a.md) Gaps table.

**Task 9.2 recommendation (pending owner — do not implement until chosen):**

| Option | Summary | Trade-offs |
|---|---|---|
| **A — `@available(iOS 16, *)` in `CottonNetworking`** | Add `AppleHLSDownloadStrategy.swift` in Base with the whole type gated; register from `DownloadVideoSourceUseCase` under `if #available(iOS 16, *)` | **Pros:** matches design ("only place that imports AVFoundation download types"); keeps Base package floor **iOS 13** / **macOS 10.15** for search and Mac targets; smallest Package.swift churn. **Cons:** availability guards at the use-case boundary; HLS symbols live in a module whose declared floor is below iOS 16 (acceptable when every call site is guarded; app target is already **16+**). |
| **B — Raise Base package to iOS 16** | Change `Base/Package.swift` `platforms` to `.iOS(.v16)` | **Pros:** no `@available` on HLS types; simpler Swift. **Cons:** forces **Domain** package (currently iOS 15) to **16+** as well; documents abandonment of iOS 13–15 support for the whole Base stack though only the app matters today; macOS floor unchanged but semantic mismatch with "Base is shared low-level kit". |
| **C — HLS strategy in Domain** | Implement `AppleHLSDownloadStrategy` in Domain (`CoreBrowser` / use-case layer), not CottonNetworking | **Pros:** AVFoundation stays out of Base entirely. **Cons:** contradicts Decision 8 shape ("only place" in networking strategy layer); Domain already depends on WebKit/context types — mixes concerns unless split into a tiny iOS-16-only target inside Domain. |

**Worker recommendation: Option A** — add `@available(iOS 16, *)` `AppleHLSDownloadStrategy` under `CottonNetworking`, keep Base at iOS 13, guard registration in the app/use case. Cotton app deployment target is **16.0** (Cotton scheme) / **17.0** (alternate targets); runtime is always ≥16. Revisit Option B only if availability guards become unwieldy across many call sites.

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
- **Policy:** App Store Review Guideline 5.2.3 restricts apps that save/download media from third-party sources without authorization. Mitigations: download only on explicit user action; skip DRM/EME pages (hook `navigator.requestMediaKeySystemAccess` and mark sources protected); ship a deny-list and tell the user when it applies (Decision 14); gate the feature behind the existing `FeatureFlagsKit` so it can be disabled without an app update. The user remains responsible for rights to what they save.

### 13. Video quality selection (HLS variants)
**Decision (owner, 2026-12-13):** offer a quality picker right after the user taps Download, plus two app-menu settings: a default quality (Highest or Lowest) and a toggle that decides whether the picker is shown every time or the default is used silently. This replaces the earlier v1 plan of always downloading the highest variant.

**What has a choice.** Only HLS master playlists, one option per `#EXT-X-STREAM-INF` variant. Media playlists, progressive files, and masters with a single selectable variant have one option and never show a picker. I-frame playlists (`#EXT-X-I-FRAME-STREAM-INF`) are never options. Audio-only variants (`CODECS` without a video codec) are options only when the master has no video variant. Variants that the active HLS strategy cannot produce are dropped (strategy A: variants that `AVAssetVariant` reports as not decodable on the device; the deferred strategy B with mux.js: video codecs other than H.264 in TS segments). Variants with the same height and frame rate are merged, keeping the higher `BANDWIDTH` (typically the AVC/HEVC pairs of one rendition).

**Model and strategy.** `VideoQualityOption` carries `id`, `peakBitRate` (`BANDWIDTH`), `averageBitRate` (`AVERAGE-BANDWIDTH`), `resolution`, `frameRate`, `codecs`, and `estimatedBytes`. `VideoDownloadStrategy` gains `qualityOptions(for:context:) async throws -> [VideoQualityOption]` with a default implementation returning `[]`, so the progressive strategy and future strategies need no change (Decision 5). The HLS strategy fills it from `AVURLAsset.load(.variants)` (A) or from the native master-playlist parser (B), and its download takes the chosen option and downloads exactly that variant. Ordering and selection are pure functions on the list, written as an extension of `[VideoQualityOption]` (repo OOP rule): options are sorted by height, then bit rate, highest first; `.highest` takes the first option and `.lowest` the last.

**Fetching the options.** The master playlist is requested once per row, with the page context (Decision 6), when the row is first shown. This is the HLS equivalent of the `HEAD` size probe that `FileDownloadViewModel.init` already does, and no media is requested until the user taps. The request is memoised in the row view model, so the picker and the tap path reuse it. The row then shows the range ("HLS · 360p–1080p"). The estimated size is `(AVERAGE-BANDWIDTH ?? BANDWIDTH) × duration / 8`, using the duration reported by the page (`duration` in the v1 message) or the asset duration; it is shown with "≈" and omitted when the duration is unknown. If the playlist request fails, the row stays enabled and the request is retried on tap; a second failure puts the row in the failed state with the error.

**Current list UI and where the picker goes.** The Downloads list is `FilesGridViewController`, a UIKit table that `FilesGridCoordinator` shows inline above the link-tags bar on iPhone and pushes into a popover navigation stack (500 × 600 pt) on iPad. Each row is a `DownloadButtonCellView`: poster, title, file-name label, size label (`"<n> mb"`), one Download button whose title follows `DownloadButtonState` (Download → Downloading → Downloaded/Open), and a progress bar. The cell already has a vestigial branch for "more than one download link for the same resource": when it has no view model it calls `FileDownloadViewDelegate.didPressDownload(callback:)`, which `FilesGridViewController` answers with `nil`. That branch and the delegate method are removed and replaced by a `UIMenu` on the Download button:
- each action is titled with the height and, when above 30, the frame rate ("1080p · 60 fps"), with the subtitle "≈ 640 MB · 5.2 Mbps"; without `RESOLUTION`, the bit rate is the title;
- the option that matches the default quality carries a check mark;
- the menu content is a `UIDeferredMenuElement.uncached` that awaits the memoised options request, so the system shows its own spinner while the request is still running;
- choosing an action starts the download of that option; dismissing the menu does nothing.

A menu is preferred over an action sheet because the cell cannot present view controllers, the iPad list already lives in a popover (a second popover from inside it is awkward), the menu anchors to the tapped button, and UIKit gives the long-press behaviour below for free.

**Settings.** Both live in a new "Downloads" section of the global app menu (`BrowserMenuView`), shown only when the video-download feature flag is on, and are persisted through `FeatureManager` / `LocalFeatureSource` like the existing menu settings:

| Setting | Storage | Default |
|---|---|---|
| Allow downloads that play only in Cotton (toggle) | `ApplicationFeature<AllowHLSInAppPlayback>`, `Bool`, key `ios.downloads.hls_in_app_playback` | **on** |
| Choose quality for each download (toggle) | `ApplicationFeature<AskVideoQuality>`, `Bool`, key `ios.downloads.ask_quality` | on |
| Default video quality (list: Highest, Lowest) | `ApplicationEnumFeature` over `VideoQualityPreference` (`Int` raw value, in `CoreBrowser/Models` like `WebAutoCompletionSource`), key `ios.downloads.video_quality`; options screen via `BaseMenuView` | Highest |

The HLS toggle footer explains that HLS videos download for **offline playback inside Cotton** and cannot be saved to the Files app yet (strategy B will add file export later). The quality footer reads: "When off, the default quality is used. Touch and hold Download to choose another quality." When the HLS toggle is off, HLS rows in the Downloads list are **disabled** with a reason that names the setting. When on, HLS rows are enabled and marked (for example "Plays in Cotton only"). Both quality values are read at tap time, so a change applies to an open list immediately.

**Behaviour matrix.**

| Source has | Toggle on | Toggle off |
|---|---|---|
| 2 or more options | Tap opens the picker (`showsMenuAsPrimaryAction = true`) | Tap downloads the default option at once; touch and hold opens the picker (`showsMenuAsPrimaryAction = false`) |
| 1 option | Tap downloads | Tap downloads |

**Files.** For HLS sources the file stem gets a quality suffix (`_<height>p`, or `_<kbps>k` without a resolution) so that two qualities of one source do not overwrite each other. `fileAtDestination()` for an HLS source matches any file with the source's stem; the row shows the finished state and opens the most recent file, and the picker (tap or touch-and-hold) still offers the other qualities.

**Alternatives considered:** always download the highest variant (the earlier v1 plan; replaced by the owner's decision); an action sheet or a separate quality screen (needs a presenter and nests popovers on iPad); quality choice for progressive alternatives (deferred, see Non-Goals).

### 14. Deny-list is visible to the user
**Decision (owner, 2026-12-13): user-visible.** If nothing appears on a YouTube page, the user cannot tell a deliberate block from a broken detector; a short explanation removes the doubt.

- **Matching.** A source is denied when the page host, the host of the frame that reported it, or the host of the source URL equals or is a subdomain of a deny-listed host. Each entry has a display name: `youtube.com`, `youtu.be`, `youtube-nocookie.com`, `googlevideo.com` → "YouTube"; `music.apple.com` → "Apple Music". The YouTube embed hosts (`youtube-nocookie.com` for the iframe, `*.googlevideo.com` for the media) are needed because a page-host-only check lets YouTube embeds on other sites through.
- **Storage.** Denied sources are dropped before they reach the per-tab store (task 5.5); the store keeps only the set of denied display names for the tab, cleared together with the sources on main-frame navigation.
- **Tab with only denied sources.** The Downloads button is enabled (`downloadLinksButton` in `BrowserToolbarView` on iPhone and in `TabletSearchBarViewController` on iPad), but the link-tags bar is **not** shown automatically, because it would pop up on every YouTube page. Tapping the button shows an alert: "Downloads unavailable" / "Cotton doesn't download videos from YouTube." with an OK button.
- **Tab with allowed and denied sources** (for example an article that embeds a YouTube player next to its own MP4): the list shows the allowed rows plus one non-interactive information row per denied service at the top, with the same sentence.
- **Nothing detected:** no message, as today.
- The message names the service but gives no legal reason. Strings are localised (`en`, `ru`). The list is a compiled-in constant with unit-tested host matching and changes with app releases.

### 15. Web view User-Agent setting
**Decision (owner, 2026-12-13):** add a global "User-Agent" setting to the app menu. It offers popular browser identities plus "Safari (this device)", which only sets `applicationNameForUserAgent` and is the default. It belongs to this change because the UA decides which player a site serves (native HLS or an MSE player, mobile or desktop page) and therefore what the sniffer can find. It touches only web view creation and the menu, so its tasks (group 11) can ship separately.

**How WebKit builds the UA** (checked on 2026-12-13 against the WebKit source of `WKWebViewConfiguration` and the November 2026 DeviceAtlas UA list):
- The UA is a WebKit-generated platform part followed by `applicationNameForUserAgent`, whose default on iOS is `Mobile/15E148`: `Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148`.
- Safari on iPhone sends the same platform part followed by `Version/<Safari version> Mobile/15E148 Safari/604.1`. Since iOS 26 the `iPhone OS` token is frozen at `18_7` for Safari and WKWebView alike, and the Safari version equals the iOS version (`Version/27.0.1` on iOS 27.0.1).
- Safari on iPad requests desktop sites by default and sends the Mac string `Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15`. WKWebView on iPad produces the same Macintosh platform part in desktop content mode and appends the same `applicationNameForUserAgent`.
- `applicationNameForUserAgent` is a `WKWebViewConfiguration` property, read when the web view is created. `customUserAgent` is a `WKWebView` property that replaces the whole string. `WKWebpagePreferences.preferredContentMode` selects the mobile or desktop page and platform part.

**Options** (`WebUserAgent`, `Int` raw value, in `CoreBrowser/Models`, persisted as an `ApplicationEnumFeature` with key `ios.browser.user_agent`). The example strings use the versions current in November 2026:

| Option | Applied as | Example UA |
|---|---|---|
| **Safari (this device)**, default | `applicationNameForUserAgent` = `Version/<v> Mobile/15E148 Safari/604.1` on iPhone, `Version/<v> Safari/605.1.15` on iPad; content mode unchanged | `Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0.1 Mobile/15E148 Safari/604.1` |
| WebKit default (in-app browser) | nothing set (today's behaviour) | `… (KHTML, like Gecko) Mobile/15E148` |
| Safari, desktop sites | `preferredContentMode = .desktop` and `applicationNameForUserAgent` = `Version/<v> Safari/605.1.15` (what Safari's "Request Desktop Website" sends) | `Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0.1 Safari/605.1.15` |
| Chrome on Android | `customUserAgent`, `preferredContentMode = .mobile` | `Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Mobile Safari/537.36` |
| Chrome on Windows | `customUserAgent`, `.desktop` | `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36` |
| Edge on Windows | `customUserAgent`, `.desktop` | the Chrome on Windows string followed by ` Edg/156.0.0.0` |
| Firefox on Windows | `customUserAgent`, `.desktop` | `Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:159.0) Gecko/20100101 Firefox/159.0` |

**Rules.**
- `<v>` is formatted from `ProcessInfo.operatingSystemVersion` the way Safari does (`27.0`, `27.0.1`; the patch is omitted when it is 0). The platform part is never hard-coded for the Safari options, so it stays whatever WebKit sends, including the frozen OS token. Known gap: an iPad window narrow enough to get the mobile layout (for example in Split View) sends the iPad platform part with the desktop suffix; accepted.
- The four other-browser strings use the reduced UA formats, in which only the major version changes. They live in one file with a "last reviewed" date and are refreshed when a release is prepared (procedure documented in `docs`), because stale versions look like bots to anti-bot services.
- **Applying.** `Site.Settings.webViewConfig` takes the resolved option and sets `applicationNameForUserAgent` and `defaultWebpagePreferences.preferredContentMode`; `WebViewController.createWebView(with:)` sets `customUserAgent`. When the setting changes, the visible web view is recreated and reloaded through the same path as the global JavaScript toggle (a `FeatureManager` change publisher, then a web view action, then `recreateWebView(true)`). That needs a `featureChangesPublisher` overload for `ApplicationEnumFeature`; today it exists only for `ApplicationFeature`, although `LocalFeatureSource` already emits enum changes. Other tabs get the new value the next time their page loads.
- The setting applies to private tabs too. It does not affect Cotton's own requests (search suggestions, DNS over HTTPS) and does not depend on the video-download feature flag.
- Downloads: Decision 6 reads the effective UA from the owning web view, and HLS strategy A passes it as `AVURLAssetHTTPUserAgentKey`.
- **Menu.** A "User-Agent" row in the global section of `BrowserMenuView` shows the selected option and opens a `BaseMenuView` list. The list screen carries one note: "Other browsers' identities can break some sites: Cotton still uses WebKit."

**Alternatives considered:** a free-text UA (easy to break every site, support cost); per-site overrides (deferred); `customUserAgent` for every option, including Safari (it would hard-code the platform part and the frozen OS token that WebKit maintains for us); keeping the WebKit default (sites identify Cotton as an in-app browser and some serve different players to it).

### 16. Deferred: HLS strategy B (manual engine) as an opt-in fallback
**Decision (owner, 2026-12-13):** strategy A is the only HLS engine in this change. B is planned as a fallback that the user can turn on in the app menu, and is implemented later in its own change (suggested name `hls-manual-download-engine`) because it is the largest single component of the feature. This decision is the plan; nothing in this section is built by this change except the seam in the last bullet list.

**Why B exists.** A uses public Apple API, which has limits that only a self-made downloader removes:
- **No standalone file export (spike result):** every tested export path fails on real device (`AVAssetExportSession` passthrough, composition, re-encode, and `AVAssetReader`/`AVAssetWriter` remux all fail; the downloaded asset reports `isExportable: false` and zero readable tracks). A can keep a `.movpkg` for in-app playback (Decision 8) but cannot produce a shareable file in Documents or the Files app — **B is required for that**.
- No public way to send `Referer`, so HLS from CDNs with hotlink protection fails until B fetches with full page context.
- The system fetches every playlist, key, and segment itself, so Cotton cannot add headers per request, retry, or work around a site-specific quirk.

**What B consists of** (all native Swift except the transmuxer):

| Component | Responsibility |
|---|---|
| Playlist parser | Master → variants (feeds `VideoQualityOption`, Decision 13); media → segments, `EXT-X-MAP`, `EXT-X-BYTERANGE`, `EXT-X-KEY METHOD=AES-128`, `EXT-X-ENDLIST` |
| Segment downloader | Bounded-concurrency `URLSession` requests with the Decision 6 context (cookies, `Referer`, `User-Agent`) on playlists, keys, and segments; progress as completed over total segments; cancellation; temporary files |
| Decryption | AES-128 with CryptoKit or CommonCrypto (IV from the playlist or the media sequence number) |
| Assembly | fMP4: init segment + segments concatenated. TS: transmux to MP4 with `mux.js` (Apache-2.0) in a `JSContext` (no WebView), vendored at a pinned version with its notice; H.264 / AAC only, so other variants are dropped from the picker |
| Audio renditions | Download the audio playlist and mux with `AVMutableComposition` (passthrough), or report the stream as unsupported in the first version of B |
| Refusals | The same as A: live, `SAMPLE-AES`, `skd://`, `protected` |

**How the user enables it.** B is not a replacement; it is a second engine behind a setting. The "Downloads" section of the app menu (Decision 13) gets a row "HLS download method" that opens a `BaseMenuView<HLSDownloadEngine>` list with "Apple (system downloader)" (default) and "Built-in (experimental)". `HLSDownloadEngine` is an `Int`-raw enum in `CoreBrowser/Models`, like `VideoQualityPreference`, persisted as an `ApplicationEnumFeature` with key `ios.downloads.hls_engine`, and read when Download is tapped. The footer reads: "Try Built-in if a site's video fails to download with the Apple method." The row is not added in this change, because with a single engine it would be a choice with one option.

**How it plugs in.** `DownloadVideoSourceUseCase` resolves the HLS strategy from the setting at tap time; both HLS strategies implement `VideoDownloadStrategy`, including `qualityOptions(for:context:)`, so the picker, the row, the file naming, and the settings screen do not change.

**Open for the follow-up change** (to be decided then, not now): whether a failed Apple-engine row offers an explicit "Try built-in method" action or the app retries with B automatically for specific failures (for example HTTP 403 on a playlist or segment). The explicit action is the leaning, because an automatic retry hides the cause and sends a second burst of requests to the server.

**When to build it.** The owner schedules it. The evidence is the spike's criterion 1 (how A behaves with cookies, `User-Agent`, and `Referer`) and the "needs `Referer`" column that the manual matrix records for every HLS page (task 12.1).

**Seam kept by this change** (task 9.8):
- No AVFoundation download type is visible outside `AppleHLSDownloadStrategy`.
- The HLS strategy is registered in one place, so adding a second one is a registration plus the setting.
- No `mux.js`, parser, or segment code is written or bundled here.

### 17. Free disk space is checked before every download
**Decision (owner, 2026-12-13):** before each download starts, the app checks that the device has room for the file. When it does not, nothing is started and the user is told that the video can be downloaded only after they free up space. Videos are large (one HLS download can be several GB), and a download that fails at 95% or an export that dies at the end wastes time and battery, so the failure is moved to before the first byte.

**What is measured.** The available capacity of the volume that holds the Documents directory, read with `URL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])`. This is the figure Apple provides for user-initiated saves: it includes space the system can reclaim by purging caches, so it does not refuse a download that iOS would accommodate (`.volumeAvailableCapacityKey` and `FileManager`'s `systemFreeSize` ignore purgeable space). If the important-usage value is unavailable, fall back to `.volumeAvailableCapacityKey`; if both fail, the check is skipped (logged locally) and the backstops below apply.

**What is required.**

| Source | Required free space |
|---|---|
| Progressive | The probed size (Decision 6) plus the reserve. The system writes a temporary file on the same volume and then moves it, so one copy is needed at peak |
| HLS, strategy A | `estimatedBytes` of the chosen option (Decision 13) × the peak factor plus the reserve. With **no export step**, only the `.movpkg` exists at peak, so spike criterion 6 gives a peak factor of **~1.0×** (kept in one constant; measured sizes: smoke 307 200 B, vod-fmp4 11 255 808 B) |
| Size unknown (no `Content-Length`, no duration) | The reserve only; the backstops cover the rest |

The reserve is one constant (`DiskSpacePolicy.reserveBytes`, initial value 100 MB) so that the device is never filled to the last byte; it is tuned with the manual matrix. The check uses whatever size is known at the tap and does not wait for a size probe that is still running.

**Where it runs.** `EnsureFreeSpaceUseCase` compares the requirement with `DiskSpaceProviding`, a small data-service protocol whose implementation reads the capacity key through an extension on `URL` and which tests replace with a mock. It is called once per tap, after the quality is chosen and before any media request or HLS task starts, by `DownloadVideoSourceUseCase` (progressive and HLS) and by `FileDownloadViewModel` for Instagram nodes (their probed size). Each strategy states its own requirement through `peakDiskUse(for:option:) -> Int64?` (default `nil`), so the multiplier lives with the strategy that causes it. The use-case graph stays acyclic: `DownloadVideoSourceUseCase` → `EnsureFreeSpaceUseCase` → `DiskSpaceProviding`. The value is read on every tap and never cached, so a user who frees space can tap Download again at once.

**What the user sees.**
- The tap shows an alert, presented by `FilesGridViewController` because cells cannot present. Title "Not enough storage"; message "This video needs about 700 MB, but only 280 MB is available. Free up at least 520 MB in Settings › General › iPhone Storage, then tap Download again." It says "iPad Storage" on iPad. The numbers come from `ByteCountFormatter` (file style); the amount to free is `required + reserve − available`. One OK button.
- When "Choose quality for each download" is off and a lower option would fit, the message adds "Touch and hold Download to choose a lower quality."
- The row returns to a retryable state with a short line ("Needs 700 MB · 280 MB free") and the Download button stays enabled; nothing is remembered, so every tap checks again.
- In the quality picker (Decision 13), an option that would not fit says "Not enough space" in its subtitle but stays selectable; choosing it shows the alert above.
- No shortcut to the system Storage screen: iOS has no public URL for it (`UIApplication.openSettingsURLString` opens only Cotton's own settings page, and `App-prefs:` links are private API), so the message names the path in words.

**Backstops** (estimates are approximate and free space changes while a download runs):
- Out-of-space errors from any layer, namely `NSFileWriteOutOfSpaceError` (Cocoa code 640), POSIX `ENOSPC`, and `AVError.diskFull` (−11807, often wrapping `OSStatus` −12670), map to the same "not enough storage" message (without exact numbers) and to the usual cleanup: no partial file, package deleted.
- Strategy A, before marking a download finished (task 9.4): verify that the package still exists (the system may delete downloaded assets when disk space is extremely low) and that free space is at least the package's on-disk size plus the reserve. If not, fail with the same message and remove the package reference.

**Privacy.** The capacity keys belong to Apple's required reason API category `NSPrivacyAccessedAPICategoryDiskSpace`. The app's privacy manifest must declare reason `E174.1` (check for sufficient disk space before writing files; the app must behave differently in a way users can observe, which the alert and the blocked download do; the value must not leave the device). No `PrivacyInfo.xcprivacy` exists in the repository today (checked 2026-12-13), so task 8.8 creates or extends one. Capacity and size values are never sent off-device, including to analytics or uploaded logs.

**Alternatives considered:** rely on the write error only (the user waits through a long download, then loses it; for HLS the export fails at the very end); `systemFreeSize` (same privacy category, but ignores purgeable space and refuses too eagerly); keep the HLS package after a failed export and finish the export once the user frees space (rejected for now: it conflicts with deleting leftover packages at session creation and with the no-resume-across-relaunch non-goal); a "manage storage" screen or automatic deletion of Cotton's own downloads (out of scope).

## Risks / Trade-offs

- [Sites that use only MSE/`blob:` remain undownloadable in v1] → Detect and label them; plan the opt-in capture change (Decision 9); verify demand with the manual matrix.
- [Hooks break or are detected by a site's player] → Proxy-preserved signatures, try/catch everywhere, observational only, kill switch, fixture test with a page that wraps `fetch` before/after us, and a global feature flag.
- [Hooks installed `atDocumentStart` in all frames cost performance on every page] → Cheap guards first (no work until a candidate appears), debounce, caps; measure page-load impact on a heavy page before/after and record it in the PR.
- [HLS strategy A cannot export to a standalone file] → Owner decision: ship in-app offline playback only (Decision 8), gated by a default-on menu toggle (Decision 13); strategy B (Decision 16) owns file export and `Referer`-protected CDNs.
- [HLS CDNs that require a `Referer` fail because Apple's API has no public option for it] → Documented limitation with a specific row message (task 9.7); counted in the manual matrix; strategy B is the planned fallback.
- [Peak disk use for HLS] → No export copy exists; peak ≈ package size only (~1.0× factor per spike criterion 6, Decision 17). Delete the package when the user deletes the download or when a download is cancelled.
- [The free-space figure is approximate (purgeable space, estimated sizes, other apps writing meanwhile), so the check can be wrong in both directions] → Use the important-usage capacity, keep a reserve, prefer `AVERAGE-BANDWIDTH` for estimates, and map out-of-space errors from every layer to the same message as a backstop (Decision 17).
- [Disk-space APIs need a privacy-manifest entry, and the repository has no manifest today] → Declare `E174.1` (task 8.8); a missing declaration is an App Store Connect warning, not a runtime failure.
- [Cloudflare/anti-bot or short-lived signed URLs make the saved URL fail later] → Download starts from the tap using fresh cookies; surface the HTTP status in the error; no retry loops in v1.
- [Wrong or noisy detections (ads, previews, tracking videos)] → Min-size/kind heuristics, show poster/title/size/duration to help the user choose, dedup by URL, sort by size/duration.
- [Removing `domVideos` and changing the `html` payload (adds `v`, `pageURL`, `baseURI`) changes message semantics] → `domVideos` is dead today; the script ships inside the app, so script and handler always change together, and the handler logs and ignores unknown keys or versions.
- [Markup channel duplicates in-page work and ships HTML over the bridge] → Pruned snapshot, top frame only, one per document, skipped without media elements or above 1 MB; the channel is intentionally kept (Decision 5b).
- [Existing extension-less Instagram downloads] → Unchanged (`fileExtension` defaults to `nil`).
- [App Store review risk (5.2.3)] → See Decision 12; keep the flag so the feature can be pulled quickly.
- [The quality picker adds a tap to every HLS download] → One-option sources never show it, and the "Choose quality for each download" toggle turns it into a touch-and-hold option (Decision 13).
- [Size estimates are wrong (peak vs. average bit rate, unknown duration)] → Prefer `AVERAGE-BANDWIDTH`, always prefix "≈", omit the size when the duration is unknown.
- [Other-browser UA presets make sites serve players that WebKit cannot run (MSE-only players, WebM/VP9, User-Agent Client Hints checks, since WebKit has no `navigator.userAgentData`), so fewer sources are found or playback breaks] → Default is "Safari (this device)", the options screen warns, and the manual matrix runs with the default.
- [Instagram may serve different markup or JSON to a desktop UA and break `ig.js`] → The matrix includes Instagram with the default UA; presets are opt-in.
- [Switching the default UA from the WebKit default to Safari-matching changes what every user's pages receive] → Intended (sites stop treating Cotton as an in-app browser); "WebKit default" stays selectable; mention it in the release notes.
- [Preset version numbers go stale and look like bots] → One file with a "last reviewed" date, refreshed when a release is prepared (Decision 15).

## Migration Plan

1. Land the JS toolchain and the new bundle together with the Swift handler/model change (they ship as one app version; a mismatched old script cannot be loaded because the script is bundled with the app).
2. Keep `jsFileName == "__cotton__"` and the `cottonHandler` handler name; remove only the `domVideos` key and change the `html` payload as specified.
3. Ship behind a feature flag defaulting to on in debug and off in release until the manual matrix passes; then flip remotely.
4. Rollback: flip the flag off (script not injected, UI hidden). The old code path is not retained.
5. The User-Agent setting is independent of the flag. After the update, existing users get "Safari (this device)" instead of the WebKit default; choosing "WebKit default" restores the old string.

## Resolved decisions (former open questions)

Decided by the owner on 2026-12-13; the rationale is in the decision named in each item.

- **HLS engine: strategy A in-app playback now, B deferred for file export.** Build **A** as offline in-app playback via `.movpkg` (no export; spike proved export fails). Plan **B** for a standalone file and `Referer` CDNs. See Decisions 8 and 16; spike result in [`spike-hls-strategy-a.md`](spike-hls-strategy-a.md). Task 9.1 stays open until in-app offline playback is verified on device.
- **Quality choice: a picker plus two settings.** A quality picker right after tapping Download, plus a default quality (Highest or Lowest) and a "Choose quality for each download" toggle in a new "Downloads" section of the app menu. See Decision 13; requirements in the `video-download` spec ("Video quality selection" and "Download settings in the app menu").
- **Deny-list: user-visible.** Hosts: `youtube.com`, `youtu.be`, `youtube-nocookie.com`, `googlevideo.com` (shown as "YouTube") and `music.apple.com` ("Apple Music"), matched against the page, frame, and source hosts. See Decision 14.
- **User-Agent: in this change, as an app-menu setting with popular browser presets.** The default, "Safari (this device)", only sets `applicationNameForUserAgent`. See Decision 15; requirements in the `web-view-user-agent` spec.

## Open Questions

Each item states what is undecided, why it matters, and how and when it gets decided. Questions the owner has already answered are listed under "Resolved decisions" above.

### 1. How much to invest in MSE capture next — open, decided from the manual matrix
**What.** Whether the follow-up change for Decision 9 ("Capture this video": hooking `MediaSource`/`SourceBuffer` and copying segments to native) starts right after this change or is parked.

**Why.** On pages that play through MSE with their own segment loading (X/Twitter, Facebook, and DASH players such as dash.js or Shaka), v1 can only show a disabled row.

**How.** In the manual matrix (tasks 12.1 and 12.2), record for each page whether its main video was downloadable, `blob:`-only, or protected, and whether the site matters to Cotton's users. Pages that play through hls.js also show a `blob:` source on the element, but hls.js fetches its `.m3u8` with XHR or `fetch`, which channel C reports, so they are downloadable as HLS. Record them separately so they do not inflate the MSE count.

**Proposed rule.** Start the follow-up if `blob:`-only pages make up at least a third of the non-protected pages in the matrix, or if one of them is a site the owner considers essential; otherwise park it.
