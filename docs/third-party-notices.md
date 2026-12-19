# Third-party notices

Cotton's own licence is in `LICENSE`.

## Shipped with the iOS app

These libraries are already linked by the Xcode / SPM graph (not introduced as new runtime
dependencies by the video sniffer change):

- SwiftSoup 2.4.3
- Alamofire 5.9.1
- ReactiveSwift 7.0.0
- SWXMLHash 7.0.1

## Dev-only (not shipped)

### esbuild

- Package: `esbuild` (see `catowseriOS/Base/Sources/CottonPlugins/Scripts/package.json`)
- Licence: MIT
- Role: bundles `Scripts/src/` into the committed `Scripts/js/__cotton__.js`
- Not copied into the app. Release builds stay Node-free.

## Not bundled by the video sniffer change

### mux.js

- Project: [videojs/mux.js](https://github.com/videojs/mux.js)
- Licence: Apache-2.0
- Role: planned for the deferred HLS strategy B (manual engine) follow-up
  `hls-manual-download-engine`. This change does **not** vendor, bundle, or ship `mux.js`.
