# Spec Delta

## Purpose

Lets users save any number of web pages, organize them in folders, and open them again from one screen on iPhone and iPad.

## ADDED Requirements

### Requirement: Open the Bookmarks screen
The system SHALL provide a book button in the iPhone toolbar and in the iPad address bar that opens the Bookmarks screen. The button SHALL be available for every kind of tab content.

#### Scenario: iPhone
- **WHEN** the user taps the book button on an iPhone
- **THEN** the Bookmarks screen opens as a sheet

#### Scenario: iPad
- **WHEN** the user taps the book button on an iPad
- **THEN** the Bookmarks screen opens as a popover attached to the button

#### Scenario: Tab without a web site
- **WHEN** the current tab shows top sites or a blank page and the user opens the Bookmarks screen
- **THEN** saved bookmarks are listed and the actions for saving the current page are not offered

### Requirement: Save the current page as a bookmark
The system SHALL let the user save the page shown in the current tab. The title SHALL be prefilled with the page title, or the site's domain when there is no title, and SHALL be editable before saving.

#### Scenario: Save with the suggested title
- **WHEN** the user views a page titled "Swift.org", chooses to add a bookmark and saves
- **THEN** a bookmark named "Swift.org" with that page's address is saved outside any folder

#### Scenario: Page opened by following links
- **WHEN** the user opens a site, follows a link to another page, waits for it to load and adds a bookmark
- **THEN** the bookmark has the address of the page being viewed

#### Scenario: DNS over HTTPS is enabled
- **WHEN** DNS over HTTPS is on and the user bookmarks a page
- **THEN** the saved address contains the domain name, not an IP address

#### Scenario: Blank title
- **WHEN** the user clears the title
- **THEN** the bookmark cannot be saved until a title is entered

### Requirement: Choose where a bookmark is saved
When adding a bookmark, the system SHALL let the user keep it outside any folder, choose an existing folder, or create a new folder without leaving the form.

#### Scenario: Existing folder
- **WHEN** the user picks the "News" folder and saves
- **THEN** the bookmark appears in "News"

#### Scenario: New folder
- **WHEN** the user creates the folder "Recipes" from the form and saves
- **THEN** "Recipes" exists and contains the bookmark

### Requirement: Add the current page to top sites
The system SHALL let the user add the current page to top sites from the Bookmarks screen, without also creating a bookmark.

#### Scenario: Free slot
- **WHEN** fewer than 9 top sites are saved and the user chooses to add the current page to top sites
- **THEN** the page is added to top sites and no bookmark is created

#### Scenario: No free slot
- **WHEN** 9 top sites are saved and the user chooses to add the current page to top sites
- **THEN** the system shows the 9 cards and asks which one to replace

### Requirement: Number of bookmarks is not limited
The system MUST NOT limit the number of bookmarks or folders. The list SHALL scroll and SHALL be kept across app launches.

#### Scenario: Many bookmarks
- **WHEN** the user has saved 500 bookmarks and adds another one
- **THEN** it is saved and all 501 are available after restarting the app

### Requirement: Organize bookmarks in folders
The system SHALL let the user create and rename folders. Folders are one level deep. Folder names MUST NOT be blank and MUST be unique, ignoring letter case and surrounding spaces.

#### Scenario: Create a folder
- **WHEN** the user creates a folder named "Work"
- **THEN** an empty "Work" folder appears in the list

#### Scenario: Name is taken
- **WHEN** a "Work" folder exists and the user enters " work " as a new folder name
- **THEN** no folder is created and the user is told that the name is already used

### Requirement: Delete a folder
The system SHALL delete a folder together with the bookmarks in it, and SHALL ask for confirmation when the folder is not empty.

#### Scenario: Folder with bookmarks
- **WHEN** the user deletes a folder with 3 bookmarks and confirms
- **THEN** the folder and its 3 bookmarks are removed and other bookmarks are kept

#### Scenario: User cancels
- **WHEN** the user deletes a folder with bookmarks and cancels the confirmation
- **THEN** nothing is removed

### Requirement: Edit and delete a bookmark
The system SHALL let the user change a bookmark's title, move it to another folder or out of a folder, and delete it.

#### Scenario: Move to a folder
- **WHEN** the user edits a bookmark and selects the "Work" folder
- **THEN** the bookmark appears in "Work" and no longer in its previous place

#### Scenario: Delete a bookmark
- **WHEN** the user swipes a bookmark and deletes it
- **THEN** it is removed, and a top site with the same address is kept

### Requirement: Open a bookmark
The system SHALL load a bookmark in the current tab and close the Bookmarks screen when the user taps it, whatever the tab was showing before.

#### Scenario: From top sites
- **WHEN** the current tab shows top sites and the user taps a bookmark
- **THEN** the screen closes and the tab loads the bookmarked page

#### Scenario: From another web site
- **WHEN** the current tab shows a different web site and the user taps a bookmark
- **THEN** the screen closes and the tab loads the bookmarked page instead of that site

### Requirement: Existing data is kept after the update
The system SHALL keep tabs and the selected tab saved by earlier app versions when bookmarks storage is added.

#### Scenario: Update from an earlier version
- **WHEN** a user with several open tabs installs the version with bookmarks
- **THEN** the app starts normally with the same tabs and the same selected tab

### Requirement: Failed changes are reported
When a bookmark, folder or top site change cannot be saved, the system SHALL tell the user and SHALL keep showing the data that is actually saved.

#### Scenario: Storage error
- **WHEN** saving a bookmark fails
- **THEN** an error message is shown and the bookmark does not appear in the list
