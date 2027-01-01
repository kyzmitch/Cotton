# tabs-close-all-and-replace Specification

## Purpose
Close-all default-tab recovery and selected-tab content replacement policy live in `CloseAllTabsUseCase` and `ReplaceSelectedTabUseCase`. `TabsDataService` persists and publishes those writes without inserting replacement tabs on close-all or owning replace no-op and preview-clear decisions.

## Requirements

### Requirement: CloseAllTabsUseCase recovers one selected default tab
`CloseAllTabsUseCase` SHALL remove every current tab through a data-service clear, then add one tab whose content is `TabsStatesInterface.contentState`, and SHALL make that tab the selected tab. The use case MUST apply that selection even when `TabSelectionStrategy.makeTabActiveAfterAdding` is false. A successful execute MUST leave exactly one tab. If creating or selecting the replacement tab fails, execute MUST throw and MUST NOT report success.

#### Scenario: Close all when several tabs exist
- **WHEN** a client runs `CloseAllTabsUseCase` and more than one tab exists
- **THEN** every previous tab is gone, the tabs list contains one tab with the default content state, and the selected tab id is that tab’s id

#### Scenario: Close all when the add strategy would not activate a new tab
- **WHEN** a client runs `CloseAllTabsUseCase` and `makeTabActiveAfterAdding` is false
- **THEN** the replacement tab is still the selected tab

#### Scenario: Replacement tab cannot be added
- **WHEN** the clear succeeds and adding the default tab fails
- **THEN** `CloseAllTabsUseCase` throws and does not report success

### Requirement: Tabs data service close-all does not insert a tab
`TabsDataService` handling of `.closeAll` SHALL only remove the current tabs and publish an empty list and a tabs count of zero. It MUST NOT read default tab content, insert a replacement tab, or change the selected tab id during that command. Removal failure MUST finish the close-all result as a failure.

#### Scenario: Close-all command publishes an empty list
- **WHEN** the data service handles `.closeAll` and removal succeeds
- **THEN** the published tabs list is empty, the tabs count is zero, and no tab was inserted by the service

### Requirement: ReplaceSelectedTabUseCase owns replace policy
`ReplaceSelectedTabUseCase` SHALL keep `execute` input as `Tab.ContentType`. It SHALL resolve the selected tab from current tabs state. When that tab is missing, it MUST fail with `TabsListError.selectedNotFound`. When the selected tab’s content already equals the input, it MUST return success without writing storage or notifying replace observers. When the content differs, it MUST persist a tab with that content and `previewData` nil, and replace observers MUST be notified as they are today.

#### Scenario: Replace with different content
- **WHEN** a client replaces the selected tab with a different content type
- **THEN** that tab’s content is the new value, its preview data is nil, and replace observers are notified

#### Scenario: Replace with the same content
- **WHEN** a client replaces the selected tab with the content it already has
- **THEN** the use case returns success and does not write the tab or notify replace observers

#### Scenario: Replace when no selected tab can be resolved
- **WHEN** a client replaces content and the selected tab id is not in the tabs list
- **THEN** the use case fails with `TabsListError.selectedNotFound`

### Requirement: Tabs data service update persists a built tab
The data service SHALL persist and publish a tab value supplied by `ReplaceSelectedTabUseCase` (an update of that tab id). It MUST NOT decide content equality or clear preview data itself. When the tab id is no longer in the list, the update result MUST fail with `TabsListError.selectedNotFound`.

#### Scenario: Update command stores the given tab
- **WHEN** the data service handles an update of an existing tab
- **THEN** storage and the in-memory tabs list contain that tab value and replace observers are notified

#### Scenario: Update command for a missing tab
- **WHEN** the data service handles an update whose tab id is not in the list
- **THEN** the update result fails with `TabsListError.selectedNotFound` and the tabs list is unchanged

### Requirement: Close-all and replace stay separate use cases
The system SHALL keep `CloseAllTabsUseCase` and `ReplaceSelectedTabUseCase` as separate use cases. Call sites MUST depend on those types. This change MUST NOT introduce a combined `WriteTabsUseCase`.

#### Scenario: Call sites keep the existing use case types
- **WHEN** a view model closes all tabs or replaces the selected tab’s content
- **THEN** it depends on `CloseAllTabsUseCase` or `ReplaceSelectedTabUseCase` respectively