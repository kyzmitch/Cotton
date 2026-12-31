# Proposal

## Why

The top sites grid is a hardcoded list in `DefaultTabProvider`, so users cannot choose what appears there, and Cotton has no way to save a page for later. In Release builds new tabs default to "Favorites", which currently renders a blank page. Users need a small editable grid for the sites they open most, and an unlimited place for everything else.

## What Changes

- Top sites become user data: up to 9 cards in a grid that never scrolls. Users add the page they are viewing, remove a card, or, when all 9 are used, choose a card to replace.
- The hardcoded sites are removed. The grid starts empty, for new and existing users, with a short hint on how to add a site.
- New bookmarks: an unlimited list of saved pages, optionally grouped in folders. Folders are one level deep.
- New Bookmarks screen, opened by a book button in the iPhone toolbar and the iPad address bar. It is a sheet on iPhone and a popover on iPad. It lists bookmarks, manages folders, and saves the current page to bookmarks, to an existing or new folder, or to top sites.
- "Favorites" and "Top sites" become one thing. The duplicate "Favorites" new-tab option is removed, saved "Favorites" values are read as top sites, and top sites become the default new-tab content in every build.

Out of scope: nested folders, manual reordering, search, import/export, sync, opening in a new tab, and the Android app.

## Capabilities

### New Capabilities
- `top-sites`: The user-editable, fixed-size grid of favorite sites shown as tab content, including its capacity, replacement, removal, empty state and layout.
- `bookmarks`: Saving web pages without a limit, organizing them in folders, and browsing, editing and opening them on iPhone and iPad.

### Modified Capabilities
- (none: existing specs do not cover top sites content or tab default content)

## Impact

- **Domain package**: new `CottonBookmarks` library (models, repository interface, data service); new use cases in `CottonUseCases`; `TopSitesViewModel` changes and a new `BookmarksViewModel` in `CottonViewModels`; `.favorites` removed from `CoreBrowser.Tab.ContentType`.
- **App target**: second Core Data model version with three entities; repository implementation; Bookmarks screen; book button in the UIKit and SwiftUI bars; both top sites grids (UIKit and SwiftUI); registries, factories and `AppCoordinator`.
- **Presentation package**: `GlobalMenuDelegate` gains a bookmarks entry point; the iPad bars gain a button.
- **Data**: existing stores need a lightweight migration. Tabs and settings are kept.
- **Localization**: new English and Russian strings.
- **CI**: new test targets must be added to `TestPlan.xctestplan`, which does not currently run `CottonUseCasesTests` or `CottonTabsTests`.
