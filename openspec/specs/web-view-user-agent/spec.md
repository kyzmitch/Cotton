# web-view-user-agent Specification

## Purpose
App-menu User-Agent setting with a Safari-matching default through applicationNameForUserAgent, other-browser presets through customUserAgent and content mode, how a change is applied, and its use by downloads.

## Requirements

### Requirement: User-Agent setting in the app menu
The global section of the app menu SHALL contain a "User-Agent" setting with the options "Safari (this device)", "WebKit default", "Safari, desktop sites", "Chrome on Android", "Chrome on Windows", "Edge on Windows", and "Firefox on Windows". The default SHALL be "Safari (this device)". The choice SHALL persist across launches through `FeatureManager`, SHALL apply to every tab including private tabs, and SHALL NOT depend on the video-download feature flag. The options screen SHALL warn that other browsers' identities can break some sites.

#### Scenario: Default after update
- **WHEN** a user who never changed the setting opens the app menu
- **THEN** the User-Agent row shows "Safari (this device)"

#### Scenario: Persisted choice
- **WHEN** the user selects "Chrome on Windows" and relaunches the app
- **THEN** the User-Agent row shows "Chrome on Windows" and pages receive that user agent

#### Scenario: Independent of the downloads flag
- **WHEN** the video-download feature flag is off
- **THEN** the User-Agent row is still shown and still applied

### Requirement: Safari-matching User-Agent
For "Safari (this device)" the system SHALL set only `WKWebViewConfiguration.applicationNameForUserAgent`: `Version/<v> Mobile/15E148 Safari/604.1` on iPhone and `Version/<v> Safari/605.1.15` on iPad, where `<v>` is the OS version formatted as `major.minor`, followed by `.patch` when the patch is not 0. It SHALL NOT set `customUserAgent`, SHALL NOT change the content mode, and SHALL NOT hard-code the platform part, which stays the one WebKit generates. For "WebKit default" the system SHALL set none of `applicationNameForUserAgent`, `customUserAgent`, or the content mode.

#### Scenario: iPhone
- **WHEN** the setting is "Safari (this device)" on an iPhone running iOS 27.0.1
- **THEN** `navigator.userAgent` ends with `Version/27.0.1 Mobile/15E148 Safari/604.1` and its platform part equals the one an unconfigured `WKWebView` reports

#### Scenario: iPad with desktop content
- **WHEN** the setting is "Safari (this device)" on an iPad running iOS 27.0 that loads a page in desktop content mode
- **THEN** `navigator.userAgent` contains `Macintosh` and ends with `Version/27.0 Safari/605.1.15`

#### Scenario: WebKit default
- **WHEN** the setting is "WebKit default"
- **THEN** `navigator.userAgent` equals the user agent of a `WKWebView` created without any user-agent configuration

### Requirement: Other-browser presets
For "Safari, desktop sites" the system SHALL set `preferredContentMode` to `.desktop` and `applicationNameForUserAgent` to `Version/<v> Safari/605.1.15`. For "Chrome on Android" it SHALL set `WKWebView.customUserAgent` to the preset string and `preferredContentMode` to `.mobile`; for the Windows presets it SHALL set `customUserAgent` to the preset string and `preferredContentMode` to `.desktop`. Preset strings SHALL use the reduced user-agent formats of those browsers and SHALL be defined in one place together with the date they were last reviewed.

#### Scenario: Chrome on Windows
- **WHEN** the setting is "Chrome on Windows" and a page loads
- **THEN** `navigator.userAgent` and the `User-Agent` request header equal the preset string, and the page is laid out in desktop content mode

#### Scenario: Safari, desktop sites on iPhone
- **WHEN** the setting is "Safari, desktop sites" on an iPhone
- **THEN** `navigator.userAgent` contains `Macintosh` and ends with `Version/<v> Safari/605.1.15`

### Requirement: Applying a change
When the setting changes, the visible tab's web view SHALL be recreated with the new configuration and its current URL reloaded. Other tabs SHALL use the new value the next time their page loads. The `User-Agent` sent by native downloads of a source SHALL equal the effective user agent of the web view that owns the source.

#### Scenario: Change while a page is open
- **WHEN** a page is open and the user switches from "Safari (this device)" to "Chrome on Android"
- **THEN** the page reloads and the server receives the Chrome on Android user agent

#### Scenario: Download after a change
- **WHEN** the user changes the setting, the page reloads and reports a progressive source, and the user downloads it
- **THEN** the download request carries the same `User-Agent` as the page's requests
