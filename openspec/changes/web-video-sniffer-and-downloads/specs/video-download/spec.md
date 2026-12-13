## ADDED Requirements

### Requirement: Download only on explicit user action
The system SHALL start a download of a detected source only as the direct result of the user tapping its Download control. Detection, aggregation, and page scripts MUST NOT trigger a download, and no download SHALL start automatically when a source is detected.

#### Scenario: Detection alone does not download
- **WHEN** a page reports a downloadable source and the user does nothing
- **THEN** the Downloads feature requests no media for the source; the only allowed requests are metadata probes: the size probe of a progressive source and one master-playlist request for an HLS source (the free-space check is local and makes no request)

#### Scenario: Tap starts download
- **WHEN** the user taps Download on a progressive source
- **THEN** a download starts and the row shows progress

### Requirement: Page request context forwarding
Downloads of `http(s)` sources SHALL send the cookies that the originating web view's cookie store holds for the target URL (using the non-persistent store for private tabs), a `Referer` equal to the page URL, and a `User-Agent` equal to the web view's effective user agent (after the User-Agent setting is applied). The context SHALL be obtained through a `DownloadContextProviding` abstraction so that `CottonNetworking` has no WebKit dependency. Requests SHALL use `GET`; redirects to non-`http(s)` schemes SHALL be refused. For HLS downloads through the system downloader, the cookies and the `User-Agent` SHALL be passed as `AVURLAsset` options; the `Referer` cannot be forwarded there because no public API exists for it, and that limitation SHALL be reported to the user as described in "HLS download".

#### Scenario: Cookie-protected file
- **WHEN** the server returns 403 without a session cookie and 200 with it, and the web view holds the session cookie
- **THEN** the download succeeds

#### Scenario: Hotlink protection
- **WHEN** the CDN requires `Referer: https://site.example/` for a progressive source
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
Sources of kind `hls` SHALL be downloadable when they are unencrypted or use `AES-128` and are VOD (`#EXT-X-ENDLIST` present). For a master playlist the system SHALL download the variant chosen as described in "Video quality selection". HLS SHALL be downloaded with the system downloader (`AVAssetDownloadURLSession`) and its downloaded package SHALL then be exported to one file; a manual downloader is out of scope for this requirement. The result SHALL be a single playable media file in Documents with a proper extension. Progress SHALL be reported for the download and then for the file-preparation step, and the intermediate package SHALL be deleted when the export succeeds, fails, or is cancelled. Cancelling SHALL stop the download and leave no file at the final path. Live playlists, `SAMPLE-AES`, FairPlay (`skd://`) key URIs, and sources flagged `protected` SHALL be refused with a specific message and without downloading any media.

#### Scenario: VOD media playlist
- **WHEN** the user downloads an unencrypted VOD HLS stream
- **THEN** a single file is produced that plays in `AVPlayer` and in the Files app, and progress reaches 100%

#### Scenario: Master playlist
- **WHEN** the source is a master playlist with 360p, 720p, and 1080p variants, "Choose quality for each download" is off, and the default quality is Highest
- **THEN** the 1080p variant is downloaded

#### Scenario: AES-128 encryption
- **WHEN** the media playlist declares `#EXT-X-KEY:METHOD=AES-128` with a reachable key URI
- **THEN** segments are decrypted and the resulting file plays

#### Scenario: Live playlist
- **WHEN** the playlist has no `#EXT-X-ENDLIST`
- **THEN** the download is refused with a "live streams are not supported" message and no segments are fetched

#### Scenario: DRM
- **WHEN** the playlist uses `METHOD=SAMPLE-AES` or an `skd://` key URI
- **THEN** the download is refused with a "protected content" message

#### Scenario: HLS from a CDN that requires a Referer
- **WHEN** the CDN answers the playlist or segment requests of the system downloader with 403 because the `Referer` header is missing
- **THEN** the row shows the failed state with the error and a hint that the site may accept requests only from its own pages, and no file and no intermediate package remain

#### Scenario: Cancel during export
- **WHEN** the user cancels while the downloaded package is being exported
- **THEN** the export stops, the intermediate package is deleted, and no file remains at the final path

### Requirement: Video quality selection
The system SHALL offer a quality choice only for HLS master playlists with at least two selectable variants. Selectable variants SHALL exclude I-frame-only playlists, variants that the active HLS strategy cannot produce, and audio-only variants unless the master has no video variant; variants with the same height and frame rate SHALL be merged, keeping the higher `BANDWIDTH`. Options SHALL be ordered by height, then `BANDWIDTH`, highest first. Each option SHALL show its height (or its bit rate when `RESOLUTION` is absent), its frame rate when above 30, and an estimated size of `(AVERAGE-BANDWIDTH or BANDWIDTH) × duration / 8` bytes marked as approximate when the duration is known. The option matching the default quality SHALL be marked. When "Choose quality for each download" is on, tapping Download SHALL open the picker, and only choosing an option SHALL start a download. When it is off, tapping Download SHALL download the default-quality option without a picker, and touching and holding Download SHALL open the picker. Sources with fewer than two options SHALL download on tap without a picker, whatever the setting. Files of different qualities of the same source SHALL NOT overwrite each other.

#### Scenario: Picker on
- **WHEN** "Choose quality for each download" is on, the default quality is Highest, the master playlist has 360p, 720p, and 1080p variants, and the user taps Download
- **THEN** a menu lists 1080p, 720p, and 360p in that order with 1080p marked, no media is requested until the user chooses, and choosing 720p downloads the 720p variant

#### Scenario: Picker off with the Lowest default
- **WHEN** "Choose quality for each download" is off, the default quality is Lowest, and the user taps Download on that source
- **THEN** the 360p variant is downloaded and no picker is shown

#### Scenario: Touch and hold overrides the default
- **WHEN** "Choose quality for each download" is off and the user touches and holds Download on a source with several options
- **THEN** the picker opens

#### Scenario: Single option
- **WHEN** the source is progressive or an HLS media playlist
- **THEN** tapping Download starts the download without a picker, whatever the setting

#### Scenario: Audio-only variant
- **WHEN** a master playlist has two video variants and one audio-only variant
- **THEN** the picker lists only the two video variants

#### Scenario: Size estimate
- **WHEN** a variant declares `AVERAGE-BANDWIDTH=2000000` and the page reported a duration of 600 seconds
- **THEN** the option shows an approximate size of 150,000,000 bytes

#### Scenario: Playlist probe fails
- **WHEN** the master-playlist request made when the row is shown fails
- **THEN** the row stays enabled, the request is retried on tap, and a second failure shows the failed state with the error

#### Scenario: Two qualities of one source
- **WHEN** the user downloads the 720p and then the 1080p variant of the same source
- **THEN** both files exist under different names and the row opens the most recent one

### Requirement: Download settings in the app menu
The global app menu SHALL contain a "Downloads" section, shown only when the video-download feature flag is on, with a toggle "Choose quality for each download" (default on) and a "Default video quality" choice between Highest (default) and Lowest. Both values SHALL persist across launches through `FeatureManager` and SHALL be read when Download is tapped, so that a change applies to an open Downloads list.

#### Scenario: First launch
- **WHEN** the user opens the app menu for the first time after the update with the feature flag on
- **THEN** the Downloads section shows the toggle on and the default quality Highest

#### Scenario: Persisted choice
- **WHEN** the user sets the default quality to Lowest and relaunches the app
- **THEN** the menu shows Lowest and downloads without a picker use the lowest variant

#### Scenario: Flag off
- **WHEN** the video-download feature flag is off
- **THEN** the Downloads section is not shown in the app menu

### Requirement: Free disk space check
Before starting any download from the Downloads list (progressive sources, HLS sources, and existing Instagram nodes), the system SHALL compare the space available for important usage on the volume that holds the app's Documents directory with the space the download needs plus a fixed reserve. The space needed SHALL be the probed size for a progressive source; the estimated size multiplied by the HLS peak factor for an HLS source, because the downloader's temporary package and the exported file exist at the same time; and nothing beyond the reserve when the size is unknown. The check SHALL run on every tap, after the quality is chosen and before any media request or HLS task, and its result SHALL NOT be cached. When the space is insufficient the system SHALL NOT start the download and SHALL tell the user how much the video needs, how much is available, and how much must be freed, in a message that names the device's Storage screen in Settings. The row SHALL stay retryable, so that the video can be downloaded once the user has freed the space. Disk space figures SHALL NOT leave the device.

#### Scenario: Enough space
- **WHEN** a progressive source of 700 MB is tapped and 2 GB are available
- **THEN** the download starts without any message

#### Scenario: Not enough space for a progressive source
- **WHEN** a progressive source of 700 MB is tapped, 280 MB are available, and the reserve is 100 MB
- **THEN** no media request is made, an alert says the video needs about 700 MB, that 280 MB are available, and that at least 520 MB must be freed in Settings › General › iPhone Storage (iPad Storage on iPad), and the Download button remains enabled

#### Scenario: Retry after freeing space
- **WHEN** the user frees space after the alert and taps Download again
- **THEN** the available space is read again and the download starts if it now fits

#### Scenario: Exactly enough
- **WHEN** the available space equals the needed space plus the reserve
- **THEN** the download starts

#### Scenario: HLS counts the peak
- **WHEN** an HLS option is estimated at 1 GB, the peak factor is 2, and 1.5 GB are available
- **THEN** the download is not started and the alert states a need of about 2 GB

#### Scenario: Unknown size
- **WHEN** the size of a source is unknown and more than the reserve is available
- **THEN** the download starts, and an out-of-space failure later is reported with the same "not enough storage" message

#### Scenario: Quality that does not fit
- **WHEN** the quality picker is shown, the 1080p option does not fit and the 360p option does
- **THEN** the 1080p entry says "Not enough space" in its subtitle but stays selectable, choosing it shows the alert, and choosing 360p downloads

#### Scenario: Lower quality hint
- **WHEN** "Choose quality for each download" is off, the default option does not fit, and a lower option would fit
- **THEN** the alert also says that touching and holding Download lets the user choose a lower quality

#### Scenario: Space runs out during the download
- **WHEN** the device runs out of space while a download or an export is in progress and the system reports an out-of-space error
- **THEN** the row shows the "not enough storage" message, no partial file remains at the final path, and any intermediate HLS package is deleted

#### Scenario: HLS package gone or too large to export
- **WHEN** an HLS download has finished but the downloaded package no longer exists, or the free space is below the package's size on disk plus the reserve
- **THEN** no export is attempted, the row shows the "not enough storage" message, and no file or package remains

#### Scenario: Space cannot be read
- **WHEN** the system returns no capacity value
- **THEN** the download starts and the out-of-space handling above remains in force

### Requirement: Strategy-based dispatch
Download dispatch SHALL select an implementation by source kind through a `VideoDownloadStrategy` abstraction (progressive and HLS strategies), orchestrated by a use case that depends only on abstractions. Adding a new kind MUST NOT require changes to existing strategies, and the use-case dependency graph MUST stay acyclic. The HLS strategy SHALL NOT expose platform download types (such as AVFoundation tasks or assets) outside itself, so that an alternative HLS engine can be registered later without changes to the quality picker, the row, or the use case.

#### Scenario: Strategy selection
- **WHEN** the use case receives an `hls` source and a `progressive` source
- **THEN** the HLS strategy handles the first and the progressive strategy handles the second

#### Scenario: Unsupported kind
- **WHEN** the use case receives a `dash` source
- **THEN** it returns a "not supported" failure without starting any request

### Requirement: Deny-list and feature flag
The video-download feature SHALL be controllable by a `FeatureFlagsKit` flag; when off, the sniffer is not injected and no Downloads affordance is shown. A detected source SHALL be denied when the page host, the host of the reporting frame, or the host of the source URL equals or is a subdomain of a deny-listed host. The deny-list SHALL contain at least `youtube.com`, `youtu.be`, `youtube-nocookie.com`, and `googlevideo.com` (display name "YouTube") and `music.apple.com` (display name "Apple Music"). Denied sources SHALL NOT be listed or offered for download. The tab SHALL instead remember the display names of denied services, cleared together with its sources on main-frame navigation, and the UI SHALL tell the user that downloads are unavailable for that service. When a tab has only denied sources, the Downloads button SHALL be enabled without showing the link-tags bar automatically, and tapping it SHALL show a message naming the service. When a tab also has allowed sources, the list SHALL show them plus one non-interactive information row per denied service. No message SHALL be shown when nothing was detected.

#### Scenario: Flag off
- **WHEN** the feature flag is off
- **THEN** no sniffer script is injected and the Downloads affordance is never shown

#### Scenario: Denied host
- **WHEN** a page on `www.youtube.com` plays a video
- **THEN** no downloadable source is listed for that tab, the link-tags bar does not appear by itself, the Downloads button is enabled, and tapping it shows "Cotton doesn't download videos from YouTube."

#### Scenario: Embedded denied player next to an allowed video
- **WHEN** a page on `news.example` has its own `<video src="https://news.example/a.mp4">` and an embedded `youtube-nocookie.com` player whose media comes from `*.googlevideo.com`
- **THEN** the list shows the `a.mp4` row and one information row saying that YouTube videos are not downloaded

#### Scenario: Navigation clears the denied state
- **WHEN** a tab that showed the YouTube message navigates to a site without video
- **THEN** the Downloads button returns to its disabled state and no message is shown
