# Spec Delta

## Purpose

Gives users a small, fixed-size grid of the web sites they open most, chosen by them and shown as the content of a tab.

## ADDED Requirements

### Requirement: Top sites are chosen by the user
The system SHALL show the user's saved top sites in the grid and SHALL keep them across app launches. The grid content MUST NOT come from a fixed list in the app.

#### Scenario: Saved site appears in the grid
- **WHEN** the user adds a page to top sites and later opens a tab showing top sites
- **THEN** the grid contains a card with that page's title and icon

#### Scenario: Top sites survive relaunch
- **WHEN** the user changes top sites and restarts the app
- **THEN** the grid shows the same sites in the same order

### Requirement: Grid starts empty
The system MUST NOT add any site to top sites on its own. While no top sites are saved, the system SHALL show a short hint on how to add one instead of the grid.

#### Scenario: New install
- **WHEN** a user opens the top sites tab for the first time after installing the app
- **THEN** no cards are shown and the hint explains how to add a site

#### Scenario: Update from a version with built-in sites
- **WHEN** a user updates from a version that showed built-in top sites
- **THEN** the built-in cards are gone and the hint is shown

#### Scenario: First site added
- **WHEN** no top sites are saved, the user adds the current page and returns to the top sites tab
- **THEN** the hint is gone and the page is shown as the first card

#### Scenario: User removed every site
- **WHEN** the user removes the last top site
- **THEN** the hint is shown, and it is still shown after restarting the app

### Requirement: Grid holds at most nine sites
The system SHALL store no more than 9 top sites. Adding a site while fewer than 9 are saved SHALL append it after the existing cards.

#### Scenario: Free slot available
- **WHEN** 5 top sites are saved and the user adds the current page
- **THEN** the page becomes the sixth card and the other cards keep their order

#### Scenario: Limit is never exceeded
- **WHEN** 9 top sites are saved and two requests to add a site arrive close together
- **THEN** 9 top sites remain saved

### Requirement: Replace a card when the grid is full
When 9 top sites are saved, the system SHALL let the user choose which card the current page replaces. The new site SHALL take the position of the chosen card.

#### Scenario: User picks a card to replace
- **WHEN** the grid is full, the user adds the current page and picks the fourth card
- **THEN** the current page becomes the fourth card and the other 8 cards are unchanged

#### Scenario: User cancels the replacement
- **WHEN** the grid is full and the user leaves the card picker without choosing
- **THEN** top sites are unchanged

### Requirement: A page appears in top sites only once
The system MUST NOT save two top sites with the same address.

#### Scenario: Page is already a top site
- **WHEN** the user views a page that is already in top sites and opens the Bookmarks screen
- **THEN** the screen shows that the page is already in top sites and does not offer to add it

### Requirement: Remove a card
The system SHALL let the user remove a card with a long press on it. The remaining cards SHALL close the gap and keep their order.

#### Scenario: Remove a card
- **WHEN** the user long-presses the second card and chooses to remove it
- **THEN** the card disappears and the third card becomes the second

#### Scenario: Bookmarks are not affected
- **WHEN** the user removes a top site whose page is also bookmarked
- **THEN** the bookmark is still saved

### Requirement: Grid fits without scrolling
The system SHALL show all top sites at once without scrolling on iPhone and iPad, in portrait and landscape. Card size SHALL adapt to the available space.

#### Scenario: iPhone portrait
- **WHEN** 9 top sites are shown on an iPhone in portrait
- **THEN** all 9 cards are fully visible in 3 rows of 3 and the grid does not scroll

#### Scenario: iPhone landscape
- **WHEN** the same iPhone is rotated to landscape
- **THEN** all 9 cards are fully visible and the grid does not scroll

#### Scenario: iPad
- **WHEN** 9 top sites are shown on an iPad
- **THEN** all 9 cards are visible as a centered 3 by 3 grid

### Requirement: Open a top site
The system SHALL load a top site in the current tab when the user taps its card.

#### Scenario: Tap a card
- **WHEN** the user taps a card
- **THEN** the current tab loads that site

### Requirement: Favorites and top sites are the same new-tab content
The system SHALL offer a single new-tab option for top sites and SHALL use it by default. A previously saved "Favorites" setting or tab SHALL be treated as top sites.

#### Scenario: Default new tab
- **WHEN** a user who never changed the new-tab setting opens a new tab
- **THEN** the tab shows the top sites grid

#### Scenario: Saved Favorites value
- **WHEN** a user had "Favorites" selected, or a tab saved with it, before updating
- **THEN** new tabs and that saved tab show the top sites grid instead of a blank page
