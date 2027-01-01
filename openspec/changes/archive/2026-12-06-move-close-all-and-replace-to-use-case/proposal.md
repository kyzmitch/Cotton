## Why

Single-tab add and close already decide selection in `AddTabUseCase` and `CloseTabUseCase`. Two write paths still keep domain decisions inside `TabsDataService`: `performCloseAll` removes every tab and then creates and selects a default-content replacement, and `performReplaceTabContent` decides whether the selected tab exists, whether the new content is a no-op, and that a content change clears the preview. Those decisions belong in the existing use cases so the data service stays a persistence and publish primitive. This is the follow-up approved when tab selection moved out of the data service ([issue #92](https://github.com/kyzmitch/Cotton/issues/92)).

## What Changes

- `CloseAllTabsUseCase` owns close-all recovery: after a bulk remove, it creates one default-content tab and ensures that tab is selected.
- `TabsDataService.closeAll` only removes every tab and publishes an empty list. It stops constructing the replacement tab and stops calling repository `add(..., select: true)`.
- `ReplaceSelectedTabUseCase` owns replace policy: resolve the selected tab, no-op when content is unchanged, and build the updated tab with `previewData` cleared.
- `TabsDataService` replace becomes a persist-and-notify update of a tab the use case already built. It stops comparing content and clearing previews.
- Keep `CloseAllTabsUseCase` and `ReplaceSelectedTabUseCase` as separate use cases. Call sites keep those types.
- Swift Testing covers close-all recovery and replace no-op / content change at the use-case layer.

## Capabilities

### New Capabilities

- `tabs-close-all-and-replace`: Close-all default-tab recovery and selected-tab content replacement policy live in `CloseAllTabsUseCase` and `ReplaceSelectedTabUseCase`. `TabsDataService` persists and publishes those writes.

### Modified Capabilities

- (none — `tabs-use-case-selection` still owns add/close selection and the split write API; this change does not alter those requirements)

## Impact

- **CottonTabs**: `performCloseAll` becomes remove-and-publish-empty. Replace command persists a caller-built tab and notifies observers. `fetchTabs` empty-store bootstrap stays in the service.
- **CottonUseCases**: `CloseAllTabsUseCaseImpl` composes `AddTabUseCase` and `SelectTabUseCase` and reads `TabsStatesInterface.contentState`. `ReplaceSelectedTabUseCaseImpl` reads tabs state, applies the no-op and preview-clear rules, then sends the update.
- **App DI**: `UseCaseRegistry.registerTabsUseCases` wires the new close-all dependencies. Replace stays a data-service client.
- **View models**: `CloseAllTabsUseCase` and `ReplaceSelectedTabUseCase` method signatures stay the same (`Void` and `Tab.ContentType`).
- **Tests**: New Swift Testing suites for both use cases. Adjust data-service tests that expect close-all to insert the default tab or replace to skip equal content.
- **Out of scope**: Combined `WriteTabsUseCase`; preview-update policy (`performUpdateSelectedTabPreview`); moving the empty-store bootstrap in `fetchTabs`; changing `NearbySelectionStrategy`; ViewModelKit migrations.
