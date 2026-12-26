# video-source-bridge Specification

## Purpose
JS-to-native mediaSources message contract (v1), the secondary static-markup (SwiftSoup) channel with corrected parsing rules, Swift decoding and validation, per-tab aggregation, delivery to the delegate chain and the Downloads UI, and reset on navigation.

## Requirements

### Requirement: Versioned mediaSources message contract
The sniffer SHALL report discoveries to the `cottonHandler` script message handler as a dictionary whose key `mediaSources` holds a JSON **string**. The decoded object SHALL contain `v` (integer, currently `1`), `page` (`url`, `title`), `frame` (`url`, `isTop`), and `sources`, an array of objects with `url`, `kind` (`progressive`, `hls`, `dash`, `blob`), and optional `mime`, `poster`, `via`, `width`, `height`, `duration`, `protected`. Native code SHALL ignore unknown keys and SHALL ignore (and log a warning for) messages whose `v` it does not support.

#### Scenario: Valid v1 message
- **WHEN** the handler receives `{"mediaSources": "<json with v=1 and two sources>"}`
- **THEN** it decodes two `DetectedVideoSource` values and delivers them to the delegate

#### Scenario: Unsupported version
- **WHEN** the handler receives a message with `v` equal to `2`
- **THEN** nothing is delivered to the delegate and a warning is logged

#### Scenario: Unknown keys are tolerated
- **WHEN** a v1 message contains an extra field `"experimental": true` on a source
- **THEN** the source is decoded normally

### Requirement: Static markup channel parsed with SwiftSoup
The system SHALL keep a secondary static-markup discovery channel. The sniffer posts one pruned HTML snapshot under the `html` key as a JSON string with `v` (`1`), `pageURL`, `baseURI`, `title`, and `htmlString`. Native code SHALL parse `htmlString` with SwiftSoup **using `baseURI` as the parser base URI** (`SwiftSoup.parse(htmlString, baseURI)`) and SHALL produce at most one `DetectedVideoSource` per `video` or `audio` element, with `via` equal to `markup`, chosen in this order: (1) the element's own `src` when `hasAttr("src")` is true and the value is non-blank after trimming; otherwise (2) the first `source[src]` child in document order whose `type` is absent or one of `video/mp4`, `video/quicktime`, `video/x-m4v`, `application/vnd.apple.mpegurl`, `application/x-mpegurl`, `audio/mpeg`, `audio/mp4`, `audio/aac`; otherwise (3) the first `source[src]` child of any type. The URL SHALL be made absolute with SwiftSoup `absUrl` (never by calling `URL(string:)` on the raw attribute) and the `poster` attribute SHALL be resolved the same way. Code MUST NOT infer attribute presence from `attr(_:)` succeeding or throwing, because SwiftSoup returns an empty string for an absent attribute. A candidate that resolves to an empty string, or whose scheme is not `http`, `https`, or `blob`, SHALL be dropped; a `blob:` candidate SHALL be kept only as a non-downloadable `blob` marker. Results SHALL be merged by URL with in-page results. The `domVideos` key SHALL no longer be produced, and the handler SHALL log and ignore it if received.

#### Scenario: Source child element
- **WHEN** the snapshot contains `<video controls><source src="https://cdn.example/b.mp4" type="video/mp4"></video>`
- **THEN** one source `https://cdn.example/b.mp4` is produced (today nothing is produced)

#### Scenario: Root-relative src
- **WHEN** `baseURI` is `https://site.example/watch/1` and the snapshot contains `<video src="/media/c.mp4"></video>`
- **THEN** the source URL is `https://site.example/media/c.mp4`

#### Scenario: Path-relative src
- **WHEN** `baseURI` is `https://site.example/watch/1` and the snapshot contains `<video src="d.mp4"></video>`
- **THEN** the source URL is `https://site.example/watch/d.mp4`

#### Scenario: Protocol-relative source
- **WHEN** the snapshot contains `<video><source src="//cdn.example/e.mp4"></video>` and `baseURI` uses `https`
- **THEN** the source URL is `https://cdn.example/e.mp4`

#### Scenario: Base element
- **WHEN** the page declares `<base href="https://static.example/v/">`, JS therefore sends `baseURI` equal to `https://static.example/v/`, and the snapshot contains `<video src="d.mp4"></video>`
- **THEN** the source URL is `https://static.example/v/d.mp4`

#### Scenario: Alternative formats of one video
- **WHEN** a `<video>` lists `<source src="a.webm" type="video/webm">` before `<source src="a.mp4" type="video/mp4">`
- **THEN** exactly one source is produced and it is the MP4 URL

#### Scenario: Blob source
- **WHEN** the snapshot contains `<video src="blob:https://site.example/1b2c"></video>`
- **THEN** a source of kind `blob` is produced and it is not offered for download

#### Scenario: Nothing to extract
- **WHEN** a `<video>` has no `src`, no `source` child, or only `data-src`
- **THEN** the channel produces no source for that element and logs nothing at warning level

#### Scenario: Upper-case markup
- **WHEN** the snapshot contains `<VIDEO SRC="https://cdn.example/up.mp4"></VIDEO>`
- **THEN** one source `https://cdn.example/up.mp4` is produced

#### Scenario: Duplicate across channels
- **WHEN** the in-page DOM channel and the markup channel report the same absolute URL
- **THEN** the aggregated list contains one entry whose `via` includes both `dom` and `markup`

#### Scenario: Retired key received
- **WHEN** a message with key `domVideos` is posted to `cottonHandler`
- **THEN** it is logged as an unexpected key and no delegate method is called

### Requirement: Detected sources reach the delegate
For every valid `mediaSources` message, `BaseJSHandler` SHALL call `BasePluginContentDelegate` with the decoded sources, the owning web view obtained from `WKScriptMessage.webView`, and the frame information. A decode failure for one source SHALL NOT discard the other sources of the same message.

#### Scenario: Partial failure
- **WHEN** a message contains three sources and the second has an invalid URL
- **THEN** the delegate receives the first and third sources and an error is logged for the second

#### Scenario: Delegate is notified from the DOM path
- **WHEN** a page adds `<video src="https://example.com/v.mp4">` after load
- **THEN** within 1 second `didReceiveVideoSources` is called with a source whose URL is `https://example.com/v.mp4` (this fails today because the DOM path never calls the delegate)

### Requirement: Untrusted input validation
Because page scripts can call the message handler directly, native code SHALL validate every message: total payload at most 256 KB for `mediaSources` and at most 1 MB for `html`; at most 50 sources per message; at most 200 retained sources per web view; URL length at most 2048 characters; scheme `http` or `https` for downloadable kinds (`blob` entries are retained only as non-downloadable markers). Titles and other strings SHALL be treated as plain text. A message exceeding limits SHALL be dropped entirely and logged.

#### Scenario: Oversized payload
- **WHEN** a `mediaSources` message larger than 256 KB, or an `html` message larger than 1 MB, arrives
- **THEN** it is dropped and no delegate method is called

#### Scenario: Disallowed scheme
- **WHEN** a source has URL `file:///etc/hosts` or `javascript:alert(1)`
- **THEN** that source is rejected and never appears in the Downloads UI

#### Scenario: Retention cap
- **WHEN** a web view has already retained 200 sources and another valid source arrives
- **THEN** the new source is dropped and a warning is logged

### Requirement: Per-tab aggregation and reset
Native code SHALL aggregate detected sources per web view, merging entries with the same URL (union of `via`, latest poster/title). It SHALL clear a web view's sources when that web view commits a main-frame navigation to a different document (including history navigation) and SHALL NOT clear them for same-document changes (`pushState`, fragment). The Downloads UI SHALL list only the sources of the currently selected tab and SHALL show the Downloads affordance only when that tab has at least one source.

#### Scenario: Navigation clears list
- **WHEN** a tab with two detected sources navigates to another site
- **THEN** its source list is empty until the new page reports sources

#### Scenario: Tab switch
- **WHEN** tab A has detected sources and the user selects tab B which has none
- **THEN** the Downloads affordance is hidden, and it reappears with A's sources when A is selected again

#### Scenario: Same-document navigation
- **WHEN** a single-page app changes the URL with `pushState`
- **THEN** previously detected sources of that tab are kept

### Requirement: Source presentation
The Downloads UI SHALL show for each source a title (page title with index), poster when present, kind badge (MP4/HLS/DASH), size when determinable, and duration when known. Sources of kind `blob`, `dash`, or flagged `protected` SHALL be shown as not downloadable with a short reason, and SHALL NOT start a download when tapped.

#### Scenario: HLS source row
- **WHEN** an HLS source is detected
- **THEN** its row shows an HLS badge and an enabled Download button

#### Scenario: Blob or protected source
- **WHEN** a `blob` or `protected` source is detected
- **THEN** its row is visible, disabled, and states why it cannot be downloaded
