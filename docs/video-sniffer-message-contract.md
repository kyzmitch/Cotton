# Video sniffer message contract (v1)

The injected bundle `Scripts/js/__cotton__.js` reports media to native code through
`cottonHandler`. Rebuild it after editing `Scripts/src/`:

```sh
cd catowseriOS/Base/Sources/CottonPlugins/Scripts
npm ci
npm run build
npm test
```

Commit the regenerated `js/__cotton__.js`. `make verify-cotton-plugin-js` fails when the
committed file does not match a fresh build. Xcode copies only `Scripts/js/`, so app builds
do not need Node.

Handler keys and payload limits are listed in `Scripts/README.md`. Native code:

- Requires a JSON string body.
- Drops a `mediaSources` message larger than 256 KB or an `html` message larger than 1 MB.
- Accepts at most 50 sources per message and 200 sources per web view.
- Rejects URLs longer than 2048 characters and schemes other than `http`, `https`, and `blob`.
- Parses the markup snapshot with `SwiftSoup.parse(htmlString, baseURI)`.

User-Agent preset strings are documented in `docs/web-user-agent-presets.md`. Refresh those
major versions when a release is prepared.
