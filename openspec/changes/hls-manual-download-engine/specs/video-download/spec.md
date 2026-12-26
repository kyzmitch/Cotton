## MODIFIED Requirements

### Requirement: Page request context forwarding
Downloads of `http(s)` sources SHALL send the cookies that the originating web view's cookie store holds for the target URL (using the non-persistent store for private tabs), a `Referer` equal to the page URL, and a `User-Agent` equal to the web view's effective user agent (after the User-Agent setting is applied). The context SHALL be obtained through a `DownloadContextProviding` abstraction so that `CottonNetworking` has no WebKit dependency. Requests SHALL use `GET`; redirects to non-`http(s)` schemes SHALL be refused. For HLS downloads through the Apple system downloader, the cookies and the `User-Agent` SHALL be passed as `AVURLAsset` options; the `Referer` cannot be forwarded there because no public API exists for it, and that limitation SHALL be reported to the user as described in "HLS download". For HLS downloads through the built-in engine, playlist, key, and segment requests SHALL send the same cookies, `Referer`, and `User-Agent` as progressive downloads.

#### Scenario: Cookie-protected file
- **WHEN** the server returns 403 without a session cookie and 200 with it, and the web view holds the session cookie
- **THEN** the download succeeds

#### Scenario: Hotlink protection
- **WHEN** the CDN requires `Referer: https://site.example/` for a progressive source
- **THEN** the request carries that `Referer` and the download succeeds

#### Scenario: Built-in HLS hotlink protection
- **WHEN** the HLS download method is Built-in and the CDN requires `Referer: https://site.example/` for playlist or segment requests
- **THEN** those requests carry that `Referer` and the download succeeds

#### Scenario: Private tab
- **WHEN** the source was detected in a private tab
- **THEN** cookies come from that tab's non-persistent store and nothing is read from the default store

#### Scenario: Redirect to custom scheme
- **WHEN** the server redirects to a non-`http(s)` URL
- **THEN** the download fails with an error and no external app is opened

### Requirement: File naming and extension
The local file name SHALL keep the stable stem `<host>_<md5(fileDescription)>` so that the same source maps to the same file. For `DetectedVideoSource`, the file SHALL carry an extension chosen in this order: filename from `Content-Disposition`, path extension of the URL, extension mapped from the MIME type, then `mp4`. A built-in HLS download SHALL use the `mp4` extension. Sources that do not declare a file extension (such as Instagram nodes) SHALL keep their current file names. Files of different qualities of the same source SHALL NOT overwrite each other.

#### Scenario: Extension from URL
- **WHEN** the source URL is `https://cdn.example/path/clip.webm?token=1`
- **THEN** the stored file name ends with `.webm`

#### Scenario: Extension from MIME
- **WHEN** the URL has no extension and the response `Content-Type` is `video/quicktime`
- **THEN** the stored file name ends with `.mov`

#### Scenario: Built-in HLS file
- **WHEN** a built-in HLS download of `https://cdn.example/stream/index.m3u8` completes
- **THEN** the stored file name ends with `.mp4`

#### Scenario: Existing Instagram file
- **WHEN** an Instagram node that was downloaded before this change is shown again
- **THEN** it is recognised as already downloaded at its previous path

#### Scenario: Re-download finds file
- **WHEN** the same detected source is shown again after a download completed
- **THEN** the row shows the finished state with the local file

### Requirement: HLS in-app playback setting
The global app menu SHALL contain a toggle in the "Downloads" section (shown only when the video-download feature flag is on) labelled "Allow downloads that play only in Cotton" with a footer explaining that Apple-engine HLS downloads play offline inside Cotton and that the built-in engine can save a Files-app file. The setting SHALL persist across launches through `FeatureManager` (`ApplicationBoolFeature`, key `ios.downloads.hls_in_app_playback`) and SHALL default to **on**. When the setting is **on**, HLS sources that pass the refusal rules below SHALL be offered for download. When it is **off**, HLS rows SHALL be disabled with a reason that tells the user to turn the setting on in the app menu. Progressive and other non-HLS sources SHALL be unaffected. When the setting is on and the HLS download method is Apple, the row SHALL show that the video plays only in Cotton (for example "Plays in Cotton only"). When the setting is on and the HLS download method is Built-in, the row SHALL NOT claim that the video plays only in Cotton.

#### Scenario: Default on
- **WHEN** the user opens the app menu for the first time after the update with the video-download flag on
- **THEN** "Allow downloads that play only in Cotton" is on and HLS rows can download

#### Scenario: Setting off disables HLS rows
- **WHEN** the user turns the setting off
- **THEN** HLS rows in the Downloads list are disabled with a reason referencing the setting, and progressive rows stay enabled

#### Scenario: Setting on marks Apple HLS rows
- **WHEN** the setting is on, the HLS download method is Apple, and an HLS source is listed
- **THEN** the row shows that the video plays only in Cotton (for example "Plays in Cotton only")

#### Scenario: Setting on does not mark Built-in HLS rows as in-app only
- **WHEN** the setting is on, the HLS download method is Built-in, and an HLS source is listed
- **THEN** the row does not show "Plays in Cotton only"

### Requirement: HLS download for offline in-app playback
Sources of kind `hls` SHALL be downloadable when the "Allow downloads that play only in Cotton" setting is on, the source is unencrypted or uses `AES-128`, and the playlist is VOD (`#EXT-X-ENDLIST` present). For a master playlist the system SHALL download the variant chosen as described in "Video quality selection". The HLS download method read at tap time SHALL select the engine: Apple (default) or Built-in. Apple HLS SHALL be downloaded with the system downloader (`AVAssetDownloadURLSession`); the resulting Apple offline package (`.movpkg`) SHALL be kept on disk for in-app playback and SHALL NOT be exported to a standalone file in Documents or the Files app. Built-in HLS SHALL write one playable file in Documents that appears in the Files app. Progress SHALL be reported for the download phase only. On Apple success the row SHALL show **Play** and **Delete** instead of Open/Share for a file. On built-in success the row SHALL show Open and Share. Cancelling SHALL stop the download and delete any partial package or partial Documents file. Live playlists, `SAMPLE-AES`, FairPlay (`skd://`) key URIs, and sources flagged `protected` SHALL be refused with a specific message and without downloading any media.

#### Scenario: VOD media playlist completes with Apple
- **WHEN** the HLS download method is Apple and the user downloads an unencrypted VOD HLS stream with the setting on
- **THEN** the download reaches 100%, a `.movpkg` is stored, the row shows Play and Delete, and no file appears in the Files app

#### Scenario: VOD media playlist completes with Built-in
- **WHEN** the HLS download method is Built-in and the user downloads an unencrypted VOD HLS stream with the setting on
- **THEN** the download reaches 100%, a playable file exists in Documents, the row shows Open and Share, and no `.movpkg` is created

#### Scenario: Master playlist
- **WHEN** the source is a master playlist with 360p, 720p, and 1080p variants, "Choose quality for each download" is off, the default quality is Highest, and the HLS download method is Apple
- **THEN** the 1080p variant is downloaded into a `.movpkg`

#### Scenario: AES-128 encryption
- **WHEN** the media playlist declares `#EXT-X-KEY:METHOD=AES-128` with a reachable key URI
- **THEN** segments are decrypted and the selected engine stores a playable result

#### Scenario: Live playlist
- **WHEN** the playlist has no `#EXT-X-ENDLIST`
- **THEN** the download is refused with a "live streams are not supported" message and no segments are fetched

#### Scenario: DRM
- **WHEN** the playlist uses `METHOD=SAMPLE-AES` or an `skd://` key URI
- **THEN** the download is refused with a "protected content" message

#### Scenario: HLS from a CDN that requires a Referer
- **WHEN** the HLS download method is Apple and the CDN answers the playlist or segment requests of the system downloader with 403 because the `Referer` header is missing
- **THEN** the row shows the failed state with the error and a hint that the site may accept requests only from its own pages, and no package remains

#### Scenario: Cancel during download
- **WHEN** the user cancels while an HLS download is in progress
- **THEN** the download stops, any partial package or partial Documents file is removed, and the row returns to a retryable state

### Requirement: Offline HLS playback and library
Completed Apple HLS downloads SHALL be playable inside Cotton without a network connection. The system SHALL store the package location as a path **relative to the app's home directory** so the download survives app relaunch. The Downloads UI SHALL list completed Apple HLS items with **Play** (opens an in-app player using `AVPlayer` on the downloaded asset) and **Delete** (removes the package and frees disk space). Playback of an Apple package SHALL NOT require exporting the package to a shareable file. Completed built-in HLS downloads SHALL be ordinary Documents files: the row SHALL offer Open and Share, and the file SHALL appear in the Files app.

#### Scenario: Play offline
- **WHEN** the device has no network and the user taps Play on a completed Apple HLS download
- **THEN** the in-app player starts and the video plays from the stored package

#### Scenario: Survives relaunch
- **WHEN** the user force-quits and relaunches Cotton
- **THEN** the completed Apple HLS download is still listed and Play still works

#### Scenario: Delete frees space
- **WHEN** the user deletes a completed Apple HLS download
- **THEN** the `.movpkg` is removed from disk and the row disappears or returns to the initial state

#### Scenario: Built-in file in the library
- **WHEN** a built-in HLS download has completed
- **THEN** the row offers Open and Share and the file is visible in the Files app

### Requirement: Download settings in the app menu
The global app menu SHALL contain a "Downloads" section, shown only when the video-download feature flag is on, with a toggle "Allow downloads that play only in Cotton" (default on; see "HLS in-app playback setting"), a toggle "Choose quality for each download" (default on), a "Default video quality" choice between Highest (default) and Lowest, an "HLS download method" choice between Apple (default) and Built-in, and a retry choice for what happens when an Apple HLS download fails. All values SHALL persist across launches through `FeatureManager` and SHALL be read when Download is tapped or when the Downloads list is shown, so that a change applies to an open list.

#### Scenario: First launch
- **WHEN** the user opens the app menu for the first time after the update with the feature flag on
- **THEN** the Downloads section shows the HLS in-app toggle on, the quality toggle on, the default quality Highest, the HLS download method Apple, and automatic built-in retry after an Apple failure

#### Scenario: Persisted choice
- **WHEN** the user sets the default quality to Lowest and relaunches the app
- **THEN** the menu shows Lowest and downloads without a picker use the lowest variant

#### Scenario: Flag off
- **WHEN** the video-download feature flag is off
- **THEN** the Downloads section is not shown in the app menu

### Requirement: Free disk space check
Before starting any download from the Downloads list (progressive sources, HLS sources, and existing Instagram nodes), the system SHALL compare the space available for important usage on the volume that holds the app's Documents directory with the space the download needs plus a fixed reserve. The space needed SHALL be the probed size for a progressive source; the estimated size multiplied by the active HLS engine's peak factor for an HLS source (approximately **1.0×** the chosen variant size for Apple, because only the offline `.movpkg` exists at peak and there is no export copy; **2.01×** for Built-in, covering temporary segments plus the assembled file); and nothing beyond the reserve when the size is unknown. The check SHALL run on every tap, after the quality is chosen and before any media request or HLS task, and its result SHALL NOT be cached. When the space is insufficient the system SHALL NOT start the download and SHALL tell the user how much the video needs, how much is available, and how much must be freed, in a message that names the device's Storage screen in Settings. The row SHALL stay retryable, so that the video can be downloaded once the user has freed the space. The system SHALL NOT re-check free space after a successful HLS download when persisting the result; a finished download SHALL NOT be deleted for lack of space that appears only after the download completed. Disk space figures SHALL NOT leave the device.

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

#### Scenario: HLS counts the package size
- **WHEN** the HLS download method is Apple, an HLS option is estimated at 1 GB, the peak factor is 1.0, the reserve is 100 MB, and 900 MB are available
- **THEN** the download is not started and the alert states a need of about 1 GB plus the reserve

#### Scenario: Built-in HLS counts segments plus the assembled file
- **WHEN** the HLS download method is Built-in, an HLS option is estimated at 1 GB, the peak factor is 2.01, the reserve is 100 MB, and 1.5 GB are available
- **THEN** the download is not started and the alert states a need of about 2.01 GB plus the reserve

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
- **WHEN** the device runs out of space while a download is in progress and the system reports an out-of-space error
- **THEN** the row shows the "not enough storage" message, no partial progressive file remains at the final path, and any partial HLS package or built-in file is deleted

#### Scenario: HLS package gone after download
- **WHEN** an Apple HLS download has finished but the system deleted the offline package because disk space is extremely low
- **THEN** Play fails with a clear error, the row shows a failed or missing state, and the stale reference is removed

#### Scenario: Space cannot be read
- **WHEN** the system returns no capacity value
- **THEN** the download starts and the out-of-space handling above remains in force

### Requirement: Strategy-based dispatch
Download dispatch SHALL select an implementation by source kind through a `VideoDownloadStrategy` abstraction (progressive and HLS strategies), orchestrated by a use case that depends only on abstractions. Adding a new kind MUST NOT require changes to existing strategies, and the use-case dependency graph MUST stay acyclic. HLS dispatch SHALL select the Apple strategy or the built-in strategy from the HLS download method read at tap time. Neither HLS strategy SHALL expose platform download types (such as AVFoundation tasks or assets) outside itself, so that the quality picker, the row, and the use case stay engine-agnostic.

#### Scenario: Strategy selection
- **WHEN** the use case receives an `hls` source and a `progressive` source
- **THEN** an HLS strategy handles the first and the progressive strategy handles the second

#### Scenario: HLS engine selection
- **WHEN** the HLS download method is Built-in and the use case receives an `hls` source
- **THEN** the built-in HLS strategy handles the source and the Apple package is not created

#### Scenario: Unsupported kind
- **WHEN** the use case receives a `dash` source
- **THEN** it returns a "not supported" failure without starting any request
