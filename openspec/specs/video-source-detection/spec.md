# video-source-detection Specification

## Purpose
In-page JS sniffer that discovers progressive, HLS, DASH, and blob media sources from DOM, network, and resource-timing channels, with injection time and frame scope, classification, de-duplication, resource and safety limits, and no alteration of page behaviour.

## Requirements

### Requirement: Sniffer injection time and scope
The video sniffer user script SHALL be injected at `atDocumentStart` into every frame of every page (`forMainFrameOnly: false`). The injection time and frame scope applied by `WKUserContentController+Visitor` SHALL come from the plugin definition (`isMainFrameOnly` and an injection-time property) and MUST NOT be hard-coded per plugin type. The script SHALL be idempotent: executing it more than once in the same document MUST NOT install hooks twice.

#### Scenario: Early manifest request is observed
- **WHEN** a page requests an HLS manifest with `fetch` from an inline script that runs before `DOMContentLoaded`
- **THEN** the sniffer has already hooked `fetch` and reports the manifest

#### Scenario: Player inside an iframe
- **WHEN** a page embeds a player in an iframe and the player assigns a `src` to its `<video>`
- **THEN** the sniffer running in that frame reports the source with `frame.isTop` equal to `false` and the frame URL

#### Scenario: Script executed twice
- **WHEN** the same document evaluates the sniffer bundle twice
- **THEN** `fetch` and `XMLHttpRequest` are wrapped exactly once and each source is reported once

### Requirement: Page behaviour is never altered
Every hook installed by the sniffer SHALL call the original implementation, SHALL preserve `this`, arguments, return value, function `name` and `length`, and MUST NOT modify requests, responses, media elements, or their attributes. Exceptions raised by sniffer logic MUST be caught and MUST NOT propagate to page code.

#### Scenario: Binary XHR response
- **WHEN** the page issues an `XMLHttpRequest` with `responseType = 'arraybuffer'`
- **THEN** the sniffer does not read `responseText`, raises no exception, and the page receives the response unchanged

#### Scenario: Non-JSON response on a non-Instagram host
- **WHEN** an XHR completes with a `text/html` body
- **THEN** the sniffer does not attempt JSON parsing and no error is logged

#### Scenario: Page keeps playing
- **WHEN** a media element is detected
- **THEN** its `src`, `currentSrc`, playback state, and event sequence are identical to a run without the sniffer

### Requirement: DOM media discovery
The sniffer SHALL discover `video`, `audio`, and `source` elements that exist at script start, are added later at any nesting depth, or have their `src` attribute or property changed, including inside open shadow roots. It SHALL report the element's `currentSrc` when non-empty, otherwise `src`, otherwise the first `source` child `src`, resolved to an absolute URL against the document base URL. It SHALL include the element's `poster`, `videoWidth`/`videoHeight`, and `duration` when known.

#### Scenario: Video nested in a dynamically added container
- **WHEN** a script appends `<div><video src="/media/a.mp4"></video></div>` to the document body
- **THEN** the sniffer reports `https://<host>/media/a.mp4` with kind `progressive`

#### Scenario: Source child element
- **WHEN** a `<video>` contains `<source src="clip.webm" type="video/webm">`
- **THEN** the sniffer reports the absolute URL of `clip.webm`

#### Scenario: JavaScript assigns src later
- **WHEN** a page creates a `<video>`, appends it, then sets `video.src = url` after 2 seconds
- **THEN** the sniffer reports `url` after the assignment

#### Scenario: Upper-case tag names
- **WHEN** the document is parsed as HTML so that `element.tagName` is `VIDEO`
- **THEN** the element is recognised as a video element

### Requirement: Network discovery of media and manifests
The sniffer SHALL observe `fetch` and `XMLHttpRequest` requests and SHALL classify each URL and, when available, response `Content-Type`. It SHALL read a response body prefix only when the URL or content type indicates a possible manifest and the declared length does not exceed 2 MB, in order to recognise `#EXTM3U` (HLS) and `<MPD` (DASH). It SHALL additionally use a `PerformanceObserver` for `resource` entries (with `buffered: true`) as a safety net for loads not seen by the hooks.

#### Scenario: HLS manifest through fetch
- **WHEN** a page calls `fetch('https://cdn.example/stream/master.m3u8')`
- **THEN** the sniffer reports that URL with kind `hls`

#### Scenario: Manifest with generic URL
- **WHEN** a page fetches `https://api.example/play?id=1` and the response body starts with `#EXTM3U`
- **THEN** the sniffer reports the URL with kind `hls`

#### Scenario: Large body is not read
- **WHEN** a fetched response declares `Content-Length` larger than 2 MB and a non-manifest content type
- **THEN** the sniffer does not clone or read the body

#### Scenario: Native media load without hooks
- **WHEN** a `<video src="https://cdn.example/a.mp4">` is loaded natively and neither `fetch` nor XHR is involved
- **THEN** the resource-timing channel or the DOM channel reports `https://cdn.example/a.mp4`

### Requirement: Source classification
The sniffer SHALL classify a candidate with a pure function over `{url, contentType, bodyPrefix}` into kind `hls`, `dash`, `progressive`, or no match. It SHALL NOT report HLS/DASH media segments (such as `.ts`, `.m4s`, init segments) as downloadable sources, SHALL NOT report URLs whose scheme is not `http`, `https`, or `blob`, and SHALL mark `blob:` URLs with kind `blob` so the host application can label them not downloadable.

#### Scenario: Classification by extension and type
- **WHEN** candidates `a.mp4` (`video/mp4`), `b.m3u8`, `c.mpd`, `d.ts`, and `e.jpg` are classified
- **THEN** the results are `progressive`, `hls`, `dash`, no match, and no match respectively

#### Scenario: Content type overrides URL
- **WHEN** a URL without extension is served as `application/vnd.apple.mpegurl`
- **THEN** it is classified as `hls`

#### Scenario: Blob URL
- **WHEN** a `<video>` has `src="blob:https://example.com/uuid"`
- **THEN** the sniffer reports it with kind `blob` and without attempting to read the blob

### Requirement: De-duplication, batching, and limits
The sniffer SHALL de-duplicate sources by absolute URL within a document, merging the set of discovery channels (`via`) instead of reporting repeats. It SHALL batch reports with a debounce of at most 250 ms, SHALL send at most 50 sources per message, and SHALL track at most 200 distinct URLs per document.

#### Scenario: Same URL from two channels
- **WHEN** the same URL is seen by the DOM channel and by the resource-timing channel
- **THEN** exactly one source is reported and a later update carries both `via` values

#### Scenario: Burst of candidates
- **WHEN** 120 distinct media URLs are discovered within one second
- **THEN** no message contains more than 50 sources and no more than 200 distinct URLs are reported for the document

#### Scenario: Single-page navigation
- **WHEN** the page changes URL with `history.pushState` and a new `<video>` appears
- **THEN** the new source is reported with the new page URL

### Requirement: Pruned markup snapshot for native parsing
In the top-level frame only, the sniffer SHALL post at most one `html` message per document, 1000 ms after the `load` event, as a JSON string containing `v` (`1`), `pageURL` (`location.href`), `baseURI` (`document.baseURI`, which reflects `<base href>`), `title` (`document.title`), and `htmlString`. `htmlString` SHALL be the serialisation of a **clone** of the document element from which `script`, `style`, `noscript`, `template`, and `svg` elements have been removed; the live DOM MUST NOT be modified. The snapshot SHALL be skipped when the document contains no `video`, `audio`, or `source` element, when the serialised string exceeds 1,000,000 characters, when the runtime switch is off, and on `instagram.com`.

#### Scenario: Snapshot carries page context
- **WHEN** a page at `https://site.example/watch/1` with `<base href="https://static.example/v/">` contains a `<video>` and finishes loading
- **THEN** one `html` message is posted whose `pageURL` is `https://site.example/watch/1` and whose `baseURI` is `https://static.example/v/`

#### Scenario: Scripts and styles are pruned
- **WHEN** the snapshot is built for a page with inline `<script>`, `<style>`, and `<svg>` content
- **THEN** `htmlString` contains none of those elements and the live document still has them

#### Scenario: Page without media
- **WHEN** a page has no `video`, `audio`, or `source` element at snapshot time
- **THEN** no `html` message is posted and no DOM clone is made

#### Scenario: Oversized page
- **WHEN** the pruned serialisation is longer than 1,000,000 characters
- **THEN** no `html` message is posted

#### Scenario: Frames
- **WHEN** a media element is inside an iframe
- **THEN** the iframe posts no `html` message and its media is reported only through the in-page channels

### Requirement: Excluded and protected content
The sniffer SHALL NOT run its discovery channels on `instagram.com`, where the Instagram plugin owns detection, while preserving the `window.__cotton__.ig` interface (`enabled`, `setEnabled`, `httpResponsHandler`, `isHandledHost`) used by `ig.js` and `InstagramContentPlugin`. When the page calls `navigator.requestMediaKeySystemAccess`, the sniffer SHALL flag all sources of that document as `protected: true`. A native-controlled runtime switch, `window.__cotton__.sniffer.setEnabled(false)`, SHALL stop all reporting; when the video-download feature flag is off, the sniffer script SHALL NOT be injected at all.

#### Scenario: Instagram host
- **WHEN** the current host is `www.instagram.com`
- **THEN** the sniffer posts no `mediaSources` and no `html` message, and `window.__cotton__.ig.setEnabled(true)` still works

#### Scenario: EME page
- **WHEN** a page requests a Widevine or FairPlay key system and then plays a video
- **THEN** the reported sources carry `protected: true`

#### Scenario: Runtime switch off
- **WHEN** native code evaluates `window.__cotton__.sniffer.setEnabled(false)` and the page then loads a new `<video src>`
- **THEN** no further `mediaSources` message is posted

#### Scenario: Feature flag off
- **WHEN** the video-download feature flag is off and a page is loaded
- **THEN** the sniffer script is not part of the web view's user scripts and `fetch` / `XMLHttpRequest` are not wrapped

### Requirement: Global namespace hygiene
The sniffer bundle SHALL execute inside a function scope and SHALL expose only the single non-enumerable `window.__cotton__` property to the page. It MUST NOT declare other global variables or functions.

#### Scenario: Global scope inspection
- **WHEN** the page lists new own properties of `window` after the sniffer ran
- **THEN** the only addition is `__cotton__`, and it is non-enumerable and non-writable
