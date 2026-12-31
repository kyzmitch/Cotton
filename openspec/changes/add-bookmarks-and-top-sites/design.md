# Design

## Context

See `proposal.md` for motivation and `specs/` for behavior. Facts from the current code that shape the approach:

- **Three UI modes.** `UIFrameworkType` is `.uiKit` (default), `.swiftUIWrapper` or `.swiftUI`. Each has iPhone and iPad layouts, and there are two top sites grids: `TopSitesViewController` and `TopSitesViewV2`. Both can scroll today.
- **Top sites are seeded once.** `TopSitesViewModelImpl` gets a `[Site]` at app start and never changes it. The view model and the UIKit controller are created once and cached.
- **Replacing a site with a site does not load it.** `AppCoordinator.tabDidReplace` does nothing when the previous content was `.site`, so `ReplaceSelectedTabUseCase` alone changes the tab record but not the page. The UIKit search bar uses the `.openTab` route instead. In SwiftUI, `WebViewLegacyView.updateUIViewController` reloads only when `webViewNeedsUpdate` is set, which happens on tab selection, not on replacement.
- **The current address lives in the tab.** `WebViewModelImpl` writes the loaded address to the selected tab when a page finishes loading. `Site.urlInfo.platformURL` always has the domain name. `WKWebView.url` can have an IP address when DNS over HTTPS is on.
- **`CDSite` cannot be reused.** Its `tab` relationship is required, and `userSpecifiedTitle` is dropped when it is read back.
- **One Core Data model, no versions.** `Database` enables automatic lightweight migration. A failed store load is a `fatalError`.
- **`.favorites` is a placeholder.** It is the Release default for new tabs and renders a blank view.

## Goals / Non-Goals

**Goals:**
- One Bookmarks screen shared by all UI modes and both devices.
- Rules that must always hold (9 slots, unique addresses, unique folder names) are enforced in one place, in storage.
- Follow existing layers: repository, data service, use cases, `BaseViewModel`.

**Non-Goals:**
- Replacing the UIKit top sites grid with SwiftUI.
- Observing bookmark changes across screens, or supporting several windows.
- Fixing how `URLInfo` treats addresses. It drops the `#fragment`, so bookmarks do too.

## Decisions

### D1: One book button and one screen

The book button opens `BookmarksView` (SwiftUI). UIKit hosts it in a `UIHostingController`, as `SiteMenuViewController` does for settings.

```
+--------------------------------+
| Done      Bookmarks   + Folder |
+--------------------------------+
| CURRENT PAGE  (site tabs only) |
|  Add Bookmark...               |
|  Add to Top Sites              |   or "Already in Top Sites"
+--------------------------------+
| FOLDERS                        |
|  News                       12 |
|  Work                        3 |
+--------------------------------+
| BOOKMARKS  (not in a folder)   |
|  Swift.org                     |
|  Hacker News                   |
+--------------------------------+
```

- **Add Bookmark** pushes a form with a title and a folder picker that includes "New Folder". Editing uses the same form.
- **Add to Top Sites** adds at once if there is a free slot, otherwise pushes the 9-card picker.
- **iPhone:** a sheet. Toolbar order: back, forward, reload, bookmarks, tabs, menu, downloads.
- **iPad:** a popover on the button, 400 x 600 like the settings menu. The button sits after reload.

*Alternative:* put the add actions in the existing menu, closer to Safari's share sheet. Rejected: that menu is the Settings screen, and it would split one feature across two places. *Alternative:* an iPad sidebar. Rejected as a much larger layout change.

### D2: Top sites are stored separately from bookmarks

| Entity | Attributes |
|---|---|
| `TopSite` | `id: UUID`, `url: URI`, `title: String`, `position: Int16` |
| `Bookmark` | `id: UUID`, `url: URI`, `title: String`, `createdAt: Date`, `folder` (optional, nullify) |
| `BookmarkFolder` | `id: UUID`, `title: String`, `createdAt: Date`, `bookmarks` (to-many, cascade) |

Bookmarks and folders are shown oldest first, so new items go to the end.

*Alternative:* a special "Favorites" folder with a limit, as in Safari. Rejected: every bookmark and folder operation would need exceptions for it (limit, order, uniqueness, cannot be deleted or renamed).

### D3: New `CottonBookmarks` library, existing layering

- `CottonBookmarks` (Domain package): value types `TopSite`, `Bookmark`, `BookmarkFolder`, `BookmarksLibrary`, `PageLink`; `BookmarksError`; the `BookmarksRepository` protocol; and `BookmarksDataService`, an actor using `GenericDataServiceActorProtocol`.
- `BookmarksRepositoryImpl` (app target) implements the protocol with its own background context.
- Use cases (`CottonUseCases`), grouped by what they change:
  - `ReadTopSitesUseCase`, `EditTopSitesUseCase` (add, replace, remove)
  - `ReadBookmarksUseCase`, `EditBookmarksUseCase` (bookmarks and folders)
  - `ReadCurrentPageUseCase`, composed from `ReadAllTabsUseCase` and `ReadSelectedTabIdUseCase`

Edits take an enum input. Tabs have both a resource and a repository, where the repository only forwards calls; bookmarks use one protocol.

*Alternative:* add this to `CottonTabs`. Rejected: bookmarks do not depend on tabs.

### D4: Rules are checked inside one storage transaction

Each repository edit runs in a single `context.perform` block: fetch, check, write, save, then return the fresh list. A failed save rolls the context back.

An actor alone is not enough. Actors are reentrant at `await`, so two adds could both see 8 sites and both write. The tabs cache change solved the same problem with a shared lock; here one block is simpler. For the same reason, reads always go to storage and `serviceData` is not used as a cache.

- Adding to a full grid throws `topSitesFull`; a repeated address throws `alreadyInTopSites`.
- Positions are rewritten as 0...n-1 after a removal.
- Folder names are trimmed and compared without case; a repeat throws `folderNameTaken`.

### D5: Add a second Core Data model version

Add `CottonDbModel 2.xcdatamodel` with the three entities and make it current. The change only adds entities, so the existing automatic migration applies.

This was checked on macOS with the real model file, compiled by `momc` and loaded with the same options as `Database`: a store created with version 1 opened with version 2, its tab was kept, `mergedModel(from:)` picked only the current version, and deleting a folder removed only its own bookmarks. Editing version 1 in place also opened the old store there. The versioned model is still preferred because it is the documented migration path. iOS 17 has not been tested, so `tasks.md` includes a device-side upgrade check.

### D6: Top sites start empty

`DefaultTabProvider.topSites` is deleted, including its Debug-only entries, and nothing replaces it. This needs no seeding code or "already seeded" flag, and matches the comment in the Release default ("only User can decide").

With no saved sites, both grids show one localized hint in place of the cards: open a web site, tap the book button, then "Add to Top Sites". The hint appears only after the first load has finished, so it does not flash before saved cards appear.

*Alternative:* insert the current sites once as a starter set. Rejected by product decision. The cost is that existing users lose the built-in cards on update, and the first tab has no cards until a site is added.

### D7: Grid size is computed, not scrolled

`TopSitesGridLayout` is a pure value type in `CottonViewModels` used by both grids. From the container size it compares 3 columns x 3 rows with 5 columns x 2 rows, picks the one with the larger icon, and caps the icon at today's 87 pt. Ties go to 3 x 3.

| Area (points) | 3 x 3 icon | 5 x 2 icon | Result |
|---|---|---|---|
| 375 x 560, iPhone portrait | 87 | 51 | 3 x 3 |
| 667 x 270, small iPhone landscape | 42 | 84 | 5 x 2 |
| iPad | 87 | 87 | 3 x 3, centered |

It always reserves 9 slots, so cards do not change size as sites are added. Scrolling is turned off in the collection view, and the SwiftUI `ScrollView` is removed.

### D8: Top sites reload when shown

`TopSitesViewModel` state holds `[TopSite]`, with new `.load` and `.remove(id)` actions. The grid sends `.load` each time it appears, and the UIKit controller reloads its collection view from `statePublisher`.

No change notifications are needed: a page is added to top sites only while a site tab is showing, so the grid is off screen at that moment and reloads when it returns. The `Site` is created on tap, with the current JavaScript setting instead of the one from app start.

### D9: Opening a bookmark depends on the UI mode

A small `SiteOpening` strategy has two implementations, because replacing the tab content alone does not load a page from a site tab (see Context):

- **UIKit:** `AppCoordinator.showNext(.openTab(.site(site)))`, the same route as the search bar.
- **SwiftUI (both modes):** if the tab already shows a site, send `.openSite(site)` to the shared `WebViewModel`; otherwise use `ReplaceSelectedTabUseCase`.

The tab record is updated when the page finishes loading, as it is now.

### D10: Current page comes from the tab, title from the web view

The address is the selected tab's `site.urlInfo.platformURL`. `WebViewNavigatable` gains `pageTitle`, read from `WKWebView.title`. If it is missing or blank, the domain is used. Until a page finishes loading, "current page" is the last page that did.

### D11: `.favorites` is removed

Raw value 3 decodes to `.topSites` in both `init?(rawValue:)` and `create(rawValue:site:)`, so saved settings and tabs keep working. The enum case, its strings and its settings row are removed, and `.topSites` becomes the default in every build.

## Risks / Trade-offs

- [Migration fails on a real device and the app cannot start] → Additive changes only, versioned model, and an upgrade check from the previous build on the iOS 17 simulator before merge.
- [Three UI modes on two devices are easy to break unevenly] → One shared Bookmarks screen and one layout type; the manual checklist covers all six combinations.
- [iPhone toolbar has up to 7 items when downloads are available] → Check the smallest supported iPhone. If items are clipped, move the book button before changing the others.
- [Users expect the add action in the share-style menu, as in Safari] → The current page section is first on the screen. It can also be linked from the menu later.
- [A page that never finishes loading cannot be bookmarked] → Accepted; the address is not reliable before that.
- [Older app versions cannot open the migrated store] → See rollback.

## Migration Plan

1. Ship the new model version; migration runs in `Database.loadStore()` at first launch.
2. The built-in top sites disappear with the update. They were never stored, so there is no data to move.
3. Rollback: revert the UI and service code but keep model version 2. A build without version 2 cannot open a migrated store.
