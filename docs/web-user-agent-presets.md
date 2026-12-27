# Web User-Agent preset strings

Cotton's **User-Agent** menu setting (Decision 15) uses fixed reduced-format strings for Chrome, Edge, and Firefox presets. They live on `WebUserAgent` with a `presetsLastReviewed` date.

## When to refresh

Update the major version numbers in `WebUserAgent` when preparing a release, using current vendor UA strings as reference. Bump `presetsLastReviewed` the same day.

## What not to change

Safari-matching options (`Safari (this device)`, `Safari, desktop sites`) must **not** hard-code the WebKit platform part; only `applicationNameForUserAgent` is set from the running OS version.