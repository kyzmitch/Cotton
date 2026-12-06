## Context

Add and single-tab close already keep selection policy in use cases. Two write paths are still thin proxies over domain logic in `TabsDataService`:

| Use case | Role today | Role after this change |
|----------|------------|------------------------|
| `CloseAllTabsUseCase` | Forwards `.closeAll` | Bulk-remove, then recover one default tab and select it |
| `ReplaceSelectedTabUseCase` | Forwards `.replaceContent` | Resolve selected tab, no-op when content is unchanged, clear preview, then persist |

`performCloseAll` reads `TabsStatesInterface.contentState`, removes every tab, publishes an empty list, inserts `Tab(contentType:)` with `select: true`, and still reports success if that insert fails. On the system-observation path it calls `notifyAboutClearedTabs` and never publishes the replacement tab to `TabsSubject`.

`performReplaceTabContent` loads the selected id, fails with `.selectedNotFound` when it is missing, returns success without writing when `contentType` is unchanged, clears `previewData`, updates the repository, and notifies replace observers.

Constraints: keep the use-case dependency graph acyclic; keep `CloseAllTabsUseCase.execute(Void)` and `ReplaceSelectedTabUseCase.execute(ContentType)` stable; preserve at least one tab after a successful close-all; Swift Testing for new tests.

## Goals / Non-Goals

**Goals:**

- Move “which tab exists and is selected after close-all” into `CloseAllTabsUseCase`.
- Move “whether replace is a no-op, and the tab value to store” into `ReplaceSelectedTabUseCase`.
- Leave `TabsDataService` as repository I/O, `ServiceData` updates, and observer/subject publishing.
- Make both policies unit-testable with fakes, without constructing the actor.

**Non-Goals:**

- A combined `WriteTabsUseCase`.
- Moving `performUpdateSelectedTabPreview` (content-type guard, default-id guard) out of the data service.
- Moving the empty-store bootstrap inside `fetchTabs` (that path inserts a default tab when the repository returns no tabs on load).
- Changing `NearbySelectionStrategy` or add/close selection rules in `tabs-use-case-selection`.
- ViewModelKit migrations or renaming `writeTabsUseCase` locals that are typed as `ReplaceSelectedTabUseCase`.

## Decisions

### 1. Close-all recovery is use-case composition

**Choice:** `CloseAllTabsUseCaseImpl` sends a remove-only `.closeAll`, then builds `Tab(contentType:)` from `TabsStatesInterface.contentState` and adds it through `AddTabUseCase`. It then calls `SelectTabUseCase` so the replacement tab is the selected id.

**Alternatives considered:**

- Keep creating the default tab inside `performCloseAll` — leaves the domain rule in the data service.
- Close every tab through `CloseTabUseCase` — repeats reselection and last-tab recovery once per tab.
- One service command that both clears and inserts a tab the use case passes in — atomic, but duplicates the add/select publish path that `AddTabUseCase` already drives.

### 2. The replacement tab is always selected

**Choice:** After close-all, the new tab’s id is the selected tab id even when `TabSelectionStrategy.makeTabActiveAfterAdding` is false. `AddTabUseCase` still applies its own flag. `SelectTabUseCase` runs afterward and is a no-op when add already selected that id (`performSelectTab` returns without a second notification when the id is unchanged).

**Alternatives considered:**

- Rely only on `AddTabUseCase` — a strategy that does not activate new tabs would leave `selectedTabId` pointing at a removed tab.
- Pass `select: true` by calling the data-service add command from close-all — skips `AddTabUseCase` and forks the add publish path.

### 3. `.closeAll` only removes

**Choice:** `performCloseAll` removes the current tabs, sets `allTabs` to `[]` and `tabsCount` to `0`, publishes the cleared list, and finishes `allTabsClosed` with success only when removal succeeds. It does not read `contentState`, insert a tab, or set `selectedTabId`. A repository failure finishes `allTabsClosed` with that error and does not report a count of 1.

**Alternatives considered:**

- Service still inserts the tab when the use case passes `select: true` — policy flag leaks back into the actor.

### 4. Replace policy stays in `ReplaceSelectedTabUseCase`

**Choice:** The use case reads all tabs and the selected id through existing get commands (same style as `CloseTabUseCase`). Missing selected tab throws `TabsListError.selectedNotFound`. Equal `contentType` returns without a write. Otherwise it copies the tab, sets the new content, sets `previewData` to `nil`, and sends an update command.

The public execute input stays `Tab.ContentType`.

**Alternatives considered:**

- Leave the equality check and preview clear in `performReplaceTabContent` — the use case stays a forwarder.
- Add `SelectTabUseCase` to replace — replace does not change which tab is selected.

### 5. Service replace persists a built tab

**Choice:** Replace `.replaceContent(Tab.ContentType)` with `.updateTab(Tab)`. The handler finds the tab by id, calls `tabsRepository.update`, writes the cache slot, and notifies (`notifyAboutReplacedTab` or `tabDidReplace`) the way replace does today. It does not compare content or clear `previewData`. If the id is gone, it finishes with `.selectedNotFound`.

**Alternatives considered:**

- Keep the command payload as `ContentType` and pass a “skip policy” flag — the service would still interpret content.

### 6. Acyclic dependencies

| Edge | Verdict | Why |
|------|---------|-----|
| `CloseAllTabsUseCase` → `AddTabUseCase` | Yes | Replacement tab goes through add’s persist and select-on-add behavior |
| `CloseAllTabsUseCase` → `SelectTabUseCase` | Yes | Guarantees the only remaining tab is selected |
| `CloseAllTabsUseCase` → `CloseTabUseCase` | No | Per-tab close reselects and can recover a default tab early |
| `AddTabUseCase` → `CloseAllTabsUseCase` | No | Would cycle with close-all → add |
| `SelectTabUseCase` → close-all or add | No | Select stays a leaf on `TabsDataService` |
| `ReplaceSelectedTabUseCase` → add, close, or select | No | Replace only reads and updates through the data service |

Wire `AddTabUseCase`, `SelectTabUseCase`, and `TabsStatesInterface` (`DefaultTabProvider.shared`, same as close) into `CloseAllTabsUseCaseImpl` in `UseCaseRegistry`. `ReplaceSelectedTabUseCaseImpl` keeps a single `TabsDataServiceProtocol` dependency.

### 7. Empty-store load stays in the service

**Choice:** `fetchTabs` still inserts a default tab when the repository returns an empty list. That is startup cache fill, not a user close-all. Close-all recovery is not reused there in this change.

**Alternatives considered:**

- Call `CloseAllTabsUseCase` from `fetchTabs` — the service would depend on a use case, inverting the layering.

## Risks / Trade-offs

- **[Risk] Observers see an empty list between clear and add** → Mitigation: close-all already publishes a clear before the replacement exists. The use case does not return until add and select finish. Add’s existing notification publishes the new tab, which the current `performCloseAll` system-observation path never does.
- **[Risk] Remove succeeds and add fails, leaving zero tabs** → Mitigation: `CloseAllTabsUseCase` throws the add error and does not report success. There is no automatic rollback of the remove (the current catch path also keeps the removal and still reports success).
- **[Risk] `SelectTabUseCase` after an add that already selected the tab double-notifies** → Mitigation: `performSelectTab` returns when the id is unchanged and does not yield a new selection.
- **[Risk] Another mutation runs between clear and add** → Mitigation: same extra round-trip accepted for close-then-select. Both commands take the shared mutation lock in order.
- **[Trade-off] `.replaceContent` command case is replaced by `.updateTab`** → Only `ReplaceSelectedTabUseCase` sends it. View-model input type stays `ContentType`.

## Migration Plan

1. Slim `performCloseAll` to remove-and-publish-empty. Add use-case orchestration and registry wiring.
2. Move replace guards into `ReplaceSelectedTabUseCase` and switch the command to `.updateTab(Tab)`.
3. Add Swift Testing for close-all (replacement exists and is selected, including when add strategy would not select) and replace (unchanged content, changed content clears preview, missing selection).
4. Update fakes and data-service tests that assumed close-all inserted the default tab or that replace no-op lived in the actor.
5. Rollback: revert the use-case and service changes together.

## Open Questions

- (none)
