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
The built-in engine SHALL list the same selectable HLS variants as the Apple engine, dropping variants it cannot assemble. `peakDiskUse` SHALL count temporary segments plus the assembled file. Cancel or failure SHALL delete temporary files and leave no partial Documents file.

#### Scenario: Chosen variant
- **WHEN** the user picks 720p on a master playlist
- **THEN** only that variant is downloaded and assembled

#### Scenario: Cancel
- **WHEN** the user cancels a built-in download
- **THEN** temporary segments are deleted and no file remains at the final path

### Requirement: HLS download method setting
The Downloads menu section SHALL contain "HLS download method" with "Apple (system downloader)" (default) and "Built-in (experimental)". The value SHALL persist and SHALL be read when Download is tapped. The footer SHALL say to try Built-in if a site fails with the Apple method.

#### Scenario: Default engine
- **WHEN** the user has never changed the setting and taps Download on an HLS row
- **THEN** the Apple engine runs

#### Scenario: Built-in selected
- **WHEN** the setting is Built-in and the user taps Download on an HLS row
- **THEN** the built-in engine runs and the Apple package is not created

### Requirement: Failed Apple row offers the built-in engine
When an HLS download with the Apple engine fails, the row SHALL offer "Try built-in method". Choosing it SHALL start a built-in download of the same source and quality. The app SHALL NOT retry automatically.

#### Scenario: Explicit retry
- **WHEN** an Apple HLS download fails and the user chooses "Try built-in method"
- **THEN** a built-in download of that source starts

#### Scenario: No automatic retry
- **WHEN** an Apple HLS download fails and the user does nothing
- **THEN** no built-in download starts
