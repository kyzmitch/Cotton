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

CI and `make verify-cotton-plugin-js` run `npm run build` and fail if `js/__cotton__.js` drifts
from the committed output.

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

## HTML fixtures

Manual and automated WKWebView tests use pages under `html/` (nested video, `<source>` child,
`<base href>`, network hooks, SPA, EME, blob, etc.). Media stubs live in `html/media/`.