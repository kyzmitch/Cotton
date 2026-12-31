# Tasks

New unit tests use Swift Testing. New app target files must be added to `catowser.xcodeproj` by hand, because the project does not use synchronized folders.

## 1. Bookmarks domain library

- [ ] 1.1 Add the `CottonBookmarks` library and `CottonBookmarksTests` target to `Domain/Package.swift`, link the library to the app target, and add the test target to `TestPlan.xctestplan`; verify the workspace builds and the test plan lists the target
- [ ] 1.2 Add the value types, `BookmarksError` and the `BookmarksRepository` protocol (design D2, D3); verify the library compiles under Swift 6 mode without warnings
- [ ] 1.3 Add `BookmarksDataService` with its commands, service data and `DataServiceFactory` method; verify tests with a fake repository cover each command returning the fresh list, and a repository error returned as a failure

## 2. Storage

- [ ] 2.1 Add `CottonDbModel 2.xcdatamodel` with `TopSite`, `Bookmark` and `BookmarkFolder`, and make it the current version (design D5); verify the app builds and version 1 is unchanged in git
- [ ] 2.2 Implement `BookmarksRepositoryImpl` for top sites: read, add, replace, remove, each in one `perform` block (design D4); verify against an in-memory store that the 9-site limit, unique address, kept position on replace, and closed gap on remove all hold, including two concurrent adds with 8 sites saved
- [ ] 2.3 Implement folders and bookmarks in the repository: create, rename, delete, edit, move; verify against an in-memory store that folder names are unique, deleting a folder removes only its own bookmarks, and a failed save leaves no pending changes
- [ ] 2.4 Check the upgrade: install the build from the base branch on an iOS 17 simulator, open several tabs, then install this build over it; verify the same tabs and selected tab are restored

## 3. Use cases

- [ ] 3.1 Add the top sites and bookmarks read and edit use cases and register them in `ServiceRegistry` and `UseCaseRegistry`; verify unit tests with a fake data service pass and the app starts
- [ ] 3.2 Add `ReadCurrentPageUseCase` from the existing tab use cases; verify tests cover a site tab, a top sites tab, and a site with a resolved IP address returning the domain name
- [ ] 3.3 Add `CottonUseCasesTests` to `TestPlan.xctestplan`; verify `make ios-unit-tests` runs it

## 4. Top sites grid

- [ ] 4.1 Add `TopSitesGridLayout` (design D7); verify unit tests cover the three rows of the design table and that 9 cards fit the container
- [ ] 4.2 Change `TopSitesViewModel` to `[TopSite]` with `.load` and `.remove`, creating the `Site` on tap with the current JavaScript setting (design D8), and delete `DefaultTabProvider.topSites` with its use in `ViewModelFactory` (design D6); verify the updated `TopSitesVM` tests pass and cover "not loaded yet" and "loaded, no sites" as different states
- [ ] 4.3 Update `TopSitesViewController`: computed sizes, no scrolling, reload on appear and on state change, long-press removal, hint when there are no sites (design D6); verify on iPhone in both orientations with 0, 1 and 9 sites
- [ ] 4.4 Update `TopSitesViewV2` and `TitledImageView` the same way; verify in `.swiftUI` mode on iPhone and iPad
- [ ] 4.5 Remove `.favorites`, decode raw value 3 as `.topSites`, and make top sites the default in all builds (design D11); verify tests cover both decoding functions and a Release build opens a new tab with the grid

## 5. Bookmarks screen

- [ ] 5.1 Add `pageTitle` to `WebViewNavigatable`, its implementations and mocks; verify a test covers the domain fallback for a missing or blank title
- [ ] 5.2 Add `BookmarksViewModel` with state, actions, context and transitions; verify Swift Testing coverage for loading, each edit, a full grid leading to replacement, and an error keeping the saved data on screen
- [ ] 5.3 Build `BookmarksView`: current page section, folders, bookmarks, folder contents, swipe to delete, folder create and rename, delete confirmation; verify with previews for empty, filled and no-current-page states
- [ ] 5.4 Build the add/edit form with the folder picker and "New Folder", and the 9-card replacement picker; verify saving is disabled for a blank title and a taken folder name shows a message
- [ ] 5.5 Add English and Russian strings, including the empty top sites hint; verify neither language shows a raw key

## 6. Entry points and opening

- [ ] 6.1 Add the bookmarks method to `GlobalMenuDelegate`, and a coordinator that presents the screen as a sheet on iPhone and a popover on iPad; verify the coordinator is released after the screen closes
- [ ] 6.2 Add the book button to the UIKit bars, `BrowserToolbarView` and `TabletSearchBarViewController`; verify on the smallest supported iPhone, with the downloads button visible, that nothing is clipped
- [ ] 6.3 Add the book button to the SwiftUI bars, `ToolbarViewV2` and `TabletSearchBarViewV2`, and present the screen from `PhoneView` and `TabletView`; verify the sheet and the popover appear
- [ ] 6.4 Add the `SiteOpening` strategies (design D9); verify in all three UI modes that a bookmark loads from a top sites tab and from a different web site

## 7. Integration checks

- [ ] 7.1 Run `make ios-lint` and `make ios-unit-tests`; verify both pass
- [ ] 7.2 Walk through every scenario in `specs/` on iPhone and iPad in `.uiKit` mode, and the add, replace, remove and open scenarios in the two SwiftUI modes; verify each result matches its scenario
- [ ] 7.3 Run `graphify update .`; verify the graph contains the new types
