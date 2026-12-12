## ADDED Requirements

### Requirement: Download only on explicit user action
The system SHALL start a download of a detected source only as the direct result of the user tapping its Download control. Detection, aggregation, and page scripts MUST NOT trigger a download, and no download SHALL start automatically when a source is detected.

#### Scenario: Detection alone does not download
- **WHEN** a page reports a downloadable source and the user does nothing
- **THEN** no network request for the source is made by the Downloads feature (size probing is the only allowed request)

#### Scenario: Tap starts download
- **WHEN** the user taps Download on a progressive source
- **THEN** a download starts and the row shows progress

### Requirement: Page request context forwarding
Downloads of `http(s)` sources SHALL send the cookies that the originating web view's cookie store holds for the target URL (using the non-persistent store for private tabs), a `Referer` equal to the page URL, and a `User-Agent` equal to the web view's user agent. The context SHALL be obtained through a `DownloadContextProviding` abstraction so that `CottonNetworking` has no WebKit dependency. Requests SHALL use `GET`; redirects to non-`http(s)` schemes SHALL be refused.

#### Scenario: Cookie-protected file
- **WHEN** the server returns 403 without a session cookie and 200 with it, and the web view holds the session cookie
- **THEN** the download succeeds

#### Scenario: Hotlink protection
- **WHEN** the CDN requires `Referer: https://site.example/`
- **THEN** the request carries that `Referer` and the download succeeds

#### Scenario: Private tab
- **WHEN** the source was detected in a private tab
- **THEN** cookies come from that tab's non-persistent store and nothing is read from the default store

#### Scenario: Redirect to custom scheme
- **WHEN** the server redirects to a non-`http(s)` URL
- **THEN** the download fails with an error and no external app is opened

### Requirement: Resource size probing
The system SHALL determine the size of a progressive source with `HEAD`; when `HEAD` fails or lacks `Content-Length`, it SHALL fall back to `GET` with `Range: bytes=0-0` and read the total from `Content-Range`. When the size remains unknown, the UI SHALL show the row without a size instead of an error.

#### Scenario: HEAD rejected
- **WHEN** the server answers `HEAD` with 405 and `GET` with `Range: bytes=0-0` with `Content-Range: bytes 0-0/1048576`
- **THEN** the row shows a size of 1 MB

#### Scenario: Size unknown
- **WHEN** neither request yields a size
- **THEN** the row is shown without a size and remains downloadable

### Requirement: File naming and extension
The local file name SHALL keep the stable stem `<host>_<md5(fileDescription)>` so that the same source maps to the same file. For `DetectedVideoSource`, the file SHALL carry an extension chosen in this order: filename from `Content-Disposition`, path extension of the URL, extension mapped from the MIME type, then `mp4`. Sources that do not declare a file extension (such as Instagram nodes) SHALL keep their current file names.

#### Scenario: Extension from URL
- **WHEN** the source URL is `https://cdn.example/path/clip.webm?token=1`
- **THEN** the stored file name ends with `.webm`

#### Scenario: Extension from MIME
- **WHEN** the URL has no extension and the response `Content-Type` is `video/quicktime`
- **THEN** the stored file name ends with `.mov`

#### Scenario: Existing Instagram file
- **WHEN** an Instagram node that was downloaded before this change is shown again
- **THEN** it is recognised as already downloaded at its previous path

#### Scenario: Re-download finds file
- **WHEN** the same detected source is shown again after a download completed
- **THEN** the row shows the finished state with the local file

### Requirement: Progressive download
Sources of kind `progressive` SHALL be downloaded to the app's Documents directory with progress reporting and excluded from iCloud backup, using the request context above. Failures SHALL surface the HTTP status or network error to the row and SHALL leave no partial file at the final path.

#### Scenario: Successful download
- **WHEN** a 5 MB MP4 download completes
- **THEN** the file exists at its final path with the correct extension, the row shows Open/Share, and the file is excluded from backup

#### Scenario: HTTP error
- **WHEN** the server answers 403 or 404
- **THEN** the row shows a failed state mentioning the status and no file remains at the final path

### Requirement: HLS download
Sources of kind `hls` SHALL be downloadable when they are unencrypted or use `AES-128` and are VOD (`#EXT-X-ENDLIST` present). For a master playlist the system SHALL pick the variant with the highest `BANDWIDTH`. The result SHALL be a single playable media file in Documents with a proper extension, and progress SHALL be reported as completed segments over total segments (or the platform's progress, if the platform downloader is used). Live playlists, `SAMPLE-AES`, FairPlay (`skd://`) key URIs, and sources flagged `protected` SHALL be refused with a specific message and without downloading any media.

#### Scenario: VOD media playlist
- **WHEN** the user downloads an unencrypted VOD HLS stream
- **THEN** a single file is produced that plays in `AVPlayer` and in the Files app, and progress reaches 100%

#### Scenario: Master playlist
- **WHEN** the source is a master playlist with 360p, 720p, and 1080p variants
- **THEN** the 1080p variant (highest bandwidth) is downloaded

#### Scenario: AES-128 encryption
- **WHEN** the media playlist declares `#EXT-X-KEY:METHOD=AES-128` with a reachable key URI
- **THEN** segments are decrypted and the resulting file plays

#### Scenario: Live playlist
- **WHEN** the playlist has no `#EXT-X-ENDLIST`
- **THEN** the download is refused with a "live streams are not supported" message and no segments are fetched

#### Scenario: DRM
- **WHEN** the playlist uses `METHOD=SAMPLE-AES` or an `skd://` key URI
- **THEN** the download is refused with a "protected content" message

### Requirement: Strategy-based dispatch
Download dispatch SHALL select an implementation by source kind through a `VideoDownloadStrategy` abstraction (progressive and HLS strategies), orchestrated by a use case that depends only on abstractions. Adding a new kind MUST NOT require changes to existing strategies, and the use-case dependency graph MUST stay acyclic.

#### Scenario: Strategy selection
- **WHEN** the use case receives an `hls` source and a `progressive` source
- **THEN** the HLS strategy handles the first and the progressive strategy handles the second

#### Scenario: Unsupported kind
- **WHEN** the use case receives a `dash` source
- **THEN** it returns a "not supported" failure without starting any request

### Requirement: Deny-list and feature flag
The video-download feature SHALL be controllable by a `FeatureFlagsKit` flag; when off, the sniffer is not injected and no Downloads affordance is shown. Sources detected on hosts in a deny-list (at least `youtube.com`, `youtu.be`, `music.apple.com`, and their subdomains) SHALL NOT be offered for download.

#### Scenario: Flag off
- **WHEN** the feature flag is off
- **THEN** no sniffer script is injected and the Downloads affordance is never shown

#### Scenario: Denied host
- **WHEN** a page on `www.youtube.com` plays a video
- **THEN** no downloadable source is listed for that tab
