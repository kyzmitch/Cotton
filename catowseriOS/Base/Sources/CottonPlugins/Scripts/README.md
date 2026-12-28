# Cotton WKWebView injected scripts

JavaScript plugins injected into Cotton's `WKWebView` instances. The base sniffer ships as
`js/__cotton__.js`; Instagram-specific logic stays in `js/ig.js` (not bundled here).

## Prerequisites

- [Node.js](https://nodejs.org/) (current LTS)
- npm

## Setup

```sh
cd catowseriOS/Base/Sources/CottonPlugins/Scripts
npm ci
```

## Build

Source lives in ES modules under `src/`. The committed bundle is regenerated with esbuild:

```sh
npm run build
```

This writes `js/__cotton__.js` (IIFE, browser target). Xcode copies only `Scripts/js/` into the
`CottonPlugins` resource bundle, so release builds stay Node-free.

After changing anything under `src/`, rebuild and commit `js/__cotton__.js`. CI and
`make verify-cotton-plugin-js` run `npm run build` and fail if the committed bundle drifts.

## Tests

```sh
npm test
```

Runs Node's built-in test runner on `test/` (pure JS logic). Injected script behaviour is covered
by Swift Testing in `Base/Tests/CottonPluginsTests`, which loads HTML fixtures from `html/` via a
test `cotton-test://` URL scheme handler.

## Lint

```sh
npm run lint
```

ESLint is configured for ES modules in `src/` and browser globals (`webkit`, `window`, …).

## Message contract (v1)

The sniffer posts to `webkit.messageHandlers.cottonHandler`. Every payload value is a JSON
**string** (the same convention as Instagram messages). Native decoding lives in `BaseJSHandler`.

| Key | When | Limit |
|---|---|---|
| `mediaSources` | Debounced 250 ms after a new URL; at most 50 sources per message | 256 KB |
| `html` | Top frame only, once, 1 s after `load`, skipped without media elements | 1 MB |
| `log` | Side channel | — |

`domVideos` is retired: the handler logs and ignores it.

### `mediaSources`

```json
{
  "v": 1,
  "page": { "url": "https://site.example/watch/1", "title": "…" },
  "frame": { "url": "https://site.example/watch/1", "isTop": true },
  "sources": [
    {
      "url": "https://cdn.example/a.mp4",
      "kind": "progressive",
      "mime": "video/mp4",
      "poster": "https://cdn.example/a.jpg",
      "via": "dom+resource",
      "width": 1280,
      "height": 720,
      "duration": 93.4,
      "protected": false
    }
  ]
}
```

- `kind` is `progressive`, `hls`, `dash`, or `blob`.
- `via` is a `+`-joined set of channels: `dom`, `media`, `network`, `resource`. Native markup
  extraction adds `markup`.
- JS de-duplicates by absolute URL, caps 200 URLs per document, and strips fragments.
- Native accepts `http`/`https` for downloadable kinds; `blob:` is kept only as a
  non-downloadable marker. URL length cap is 2048 characters. Unknown `v` is ignored.

### `html`

```json
{
  "v": 1,
  "pageURL": "https://site.example/watch/1",
  "baseURI": "https://static.example/v/",
  "title": "…",
  "htmlString": "<html>…pruned clone…</html>"
}
```

`htmlString` is a clone of the document element with `script`, `style`, `noscript`, `template`,
and `svg` removed. Native parses it with SwiftSoup using `baseURI`. See
`docs/video-sniffer-message-contract.md`.

## Runtime switch

`window.__cotton__.sniffer.setEnabled(false)` stops reporting. Instagram hosts skip sniffer
channels and keep `window.__cotton__.ig`.

## HTML fixtures

Manual and automated WKWebView tests use pages under `html/` (nested video, `<source>` child,
`<base href>`, network hooks, SPA, EME, blob, etc.). Media stubs live in `html/media/`.

## Third-party notices

esbuild (MIT) is a **dev-only** bundler and is not shipped in the app. `mux.js` is **not**
bundled by this change. Full notices: `docs/third-party-notices.md`.
