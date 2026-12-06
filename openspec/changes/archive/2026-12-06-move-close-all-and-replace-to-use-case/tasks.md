## 1. Close-all recovery in the use case

- [x] 1.1 Change `performCloseAll` so `.closeAll` only removes current tabs, publishes an empty list and count `0`, and finishes `allTabsClosed` with failure when removal fails. Do not read `contentState`, insert a tab, or update `selectedTabId` in that command
- [x] 1.2 Inject `AddTabUseCase`, `SelectTabUseCase`, and `TabsStatesInterface` into `CloseAllTabsUseCaseImpl`. After a successful clear, add `Tab(contentType: contentState)` through `AddTabUseCase`, then `SelectTabUseCase`, and throw if either step fails
- [x] 1.3 Wire those dependencies in `UseCaseRegistry.registerTabsUseCases` (`DefaultTabProvider.shared` for positioning). Keep `AddTabUseCase` from depending on `CloseAllTabsUseCase`

## 2. Replace policy in the use case

- [x] 2.1 In `ReplaceSelectedTabUseCaseImpl`, read tabs and the selected id, throw `TabsListError.selectedNotFound` when the selected tab is missing, and return success without a command when content is unchanged
- [x] 2.2 When content differs, build the updated tab with the new content and `previewData` nil, and send it to the data service. Keep `execute` input as `Tab.ContentType`
- [x] 2.3 Replace `TabsServiceCommand.replaceContent(ContentType)` with `updateTab(Tab)`. The handler persists that tab, updates the cache slot, and notifies replace observers. It does not compare content or clear preview. A missing id finishes with `.selectedNotFound`

## 3. Tests

- [x] 3.1 Add Swift Testing for `CloseAllTabsUseCase`: several tabs become one default-content tab that is selected; the replacement stays selected when `makeTabActiveAfterAdding` is false; add failure throws and is not reported as success
- [x] 3.2 Add Swift Testing for `ReplaceSelectedTabUseCase`: different content persists with nil preview and notifies; same content does not write; missing selected tab throws `.selectedNotFound`
- [x] 3.3 Update `FakeTabsDataService` and `TabsDataService` tests that expected close-all to insert the default tab or expected replace no-op and preview clearing inside the actor
