# Spec Delta

## Purpose

Lets Cotton download VOD HLS with a built-in engine that sends the page request context, writes a standalone file, and can be chosen when the Apple downloader cannot finish.

## ADDED Requirements

### Requirement: Built-in HLS engine produces a standalone file
When the HLS download method is Built-in, a downloadable VOD HLS source SHALL be fetched with the page cookies, `Referer` equal to the page URL, and the web view User-Agent on playlist, key, and segment requests. The result SHALL be one playable file in Documents that appears in the Files app. AES-128 streams SHALL be decrypted. Live playlists, `SAMPLE-AES`, `skd://` keys, and `protected` sources SHALL be refused before any media request, with the same messages as the Apple engine.

#### Scenario: Referer-gated CDN
- **WHEN** the built-in engine downloads an HLS source whose CDN returns 403 without the page `Referer`
- **THEN** the requests carry that `Referer` and the download succeeds

#### Scenario: AES-128 VOD
- **WHEN** the media playlist declares `#EXT-X-KEY:METHOD=AES-128` with a reachable key
- **THEN** segments are decrypted and the assembled file plays

#### Scenario: Live playlist
- **WHEN** the playlist has no `#EXT-X-ENDLIST`
- **THEN** the download is refused and no segments are fetched

#### Scenario: Files app
- **WHEN** a built-in HLS download completes
- **THEN** a playable file exists in Documents and the row offers Open and Share

### Requirement: Quality options and peak disk use
The built-in engine SHALL list the same selectable HLS variants as the Apple engine, dropping variants it cannot assemble. `peakDiskUse` SHALL be the chosen variant's estimated size multiplied by the built-in HLS peak factor, covering temporary segments plus the assembled file. The factor SHALL start at **2.0** and SHALL be replaced with the ratio measured in implementation task 3.2. Cancel or failure SHALL delete temporary files and leave no partial Documents file.

#### Scenario: Chosen variant
- **WHEN** the user picks 720p on a master playlist
- **THEN** only that variant is downloaded and assembled

#### Scenario: Cancel
- **WHEN** the user cancels a built-in download
- **THEN** temporary segments are deleted and no file remains at the final path

#### Scenario: Built-in free-space check uses the peak factor
- **WHEN** the built-in peak factor is 2.0, the chosen option is estimated at 1 GB, the reserve is 100 MB, and 1.5 GB is available
- **THEN** the download is refused before any media request and the user is told how much space to free

### Requirement: HLS download method setting
The Downloads menu section SHALL contain "HLS download method" with "Apple (system downloader)" (default) and "Built-in (experimental)". The value SHALL persist and SHALL be read when Download is tapped. The footer SHALL say that Built-in is Cotton's own HLS downloader: it sends the page `Referer` and saves a file in Documents / the Files app, and that Apple's system downloader plays HLS only inside Cotton.

#### Scenario: Default engine
- **WHEN** the user has never changed the setting and taps Download on an HLS row
- **THEN** the Apple engine runs

#### Scenario: Built-in selected
- **WHEN** the setting is Built-in and the user taps Download on an HLS row
- **THEN** the built-in engine runs and the Apple package is not created

### Requirement: Built-in retry policy setting
The Downloads menu section SHALL contain a row for what happens when an Apple HLS download fails. The footer SHALL explain that the built-in downloader is Cotton's own HLS engine: it sends the page `Referer` and saves a file in Documents / the Files app. The row SHALL offer "Start the built-in downloader automatically" (default) and "Ask before starting the built-in downloader". The value SHALL persist as `ios.downloads.hls_builtin_retry` and SHALL be read when an Apple HLS download fails.

#### Scenario: Default retry policy
- **WHEN** the user opens the Downloads menu for the first time after this change
- **THEN** the retry row shows "Start the built-in downloader automatically" and the footer names the built-in downloader as Cotton's own HLS engine

#### Scenario: Ask policy persists
- **WHEN** the user chooses "Ask before starting the built-in downloader" and relaunches the app
- **THEN** the menu still shows the ask value

### Requirement: Automatic built-in retry
When the retry policy is automatic and an Apple HLS download fails, the system SHALL start a built-in download of the same source and quality without asking. The retry SHALL run the free-space check again with the built-in `peakDiskUse` before any built-in media request.

#### Scenario: Default automatic retry
- **WHEN** the user has never changed the retry policy, the HLS download method is Apple, and an Apple HLS download fails
- **THEN** a built-in download of the same source and quality starts without a prompt

### Requirement: Asked built-in retry
When the retry policy is ask and an Apple HLS download fails, the failed row SHALL offer "Try built-in downloader". The system SHALL start the built-in download of the same source and quality only when the user chooses that action.

#### Scenario: Ask first
- **WHEN** the retry policy is "Ask before starting the built-in downloader" and an Apple HLS download fails
- **THEN** the row offers "Try built-in downloader" and no built-in download starts until the user chooses it

#### Scenario: Ask first and user declines
- **WHEN** the retry policy is ask, an Apple HLS download fails, and the user does not choose "Try built-in downloader"
- **THEN** no built-in download starts

### Requirement: Cases that skip built-in retry
Built-in retry SHALL NOT run when the user cancels the Apple download, when the source was refused as live, `SAMPLE-AES`, `skd://`, or `protected`, or when the HLS download method is already Built-in. A failed built-in download SHALL NOT start another attempt.

#### Scenario: Cancel skips retry
- **WHEN** the user cancels an Apple HLS download
- **THEN** no built-in download starts

#### Scenario: Shared refusal skips retry
- **WHEN** an Apple HLS download is refused because the playlist is live
- **THEN** no built-in download starts

#### Scenario: Built-in failure does not loop
- **WHEN** an automatic built-in retry fails
- **THEN** no further download attempt starts
