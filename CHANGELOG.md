# Changelog

Versions follow [Semantic Versioning](https://semver.org).

## 0.1.7

- The sidebar's right-click menu has your profiles: switch, make or manage them there. A right-click on the sidebar's bottom row opens it too.
- Every icon of the sidebar can be changed in Settings ▸ Sidebar ▸ Sidebar Buttons: Search, the profile icon and Downloads can each be another button or nothing, and the sidebar button, Back, Forward and Refresh can be hidden. "Customize Sidebar…" in the right-click menu goes there. The toolbar's buttons stay as they are.
- Fix: every opening of Downloads left its closed list in memory.
- Fix: tooltips name a button's shortcut as it is set in Settings ▸ Shortcuts, not the one it came with.
- The Add menu, Search, folders and the command bar open faster, most of all with a long history.

## 0.1.6

- Settings is a macOS window of its own, like Dia's: it stays open beside the browser window, comes back where you left it, and has macOS's switches and sliders in your Mac's accent color.

## 0.1.5

- The profile switcher is one simple icon, like Downloads across from it. Its tooltip names the open profile.

## 0.1.4

- Spaces are gone; profiles stay. Each profile now has its own favorites, pinned tabs, folders and open tabs, next to its own logins and history.
- The plus at the bottom of the sidebar is now the profile switcher: it shows the open profile, and a press lists the others, New Profile… and Manage Profiles. ⌃1 to ⌃9, ⌥⌘← ⌥⌘→ and a two-finger swipe switch too.
- Deleting a profile deletes its tabs, history and archive with it, and Settings goes back to the list of profiles. While an Incognito, Blank or Little Window still uses it, Hash says so. Default stays.
- An import puts another browser's spaces in folders, in the profile they were on. Importing twice no longer doubles split views.
- An empty Incognito window says one line: Hash forgets it when you close it. The search box is there only if New tab opens is set to Home Page.
- Incognito windows are black instead of purple, with sunglasses in the sidebar that match the other icons.
- Searching Settings for "delete profile" or "rename profile" finds Profiles.

## 0.1.3

- Developer Mode's toolbar is new: it looks like every other page's, with a dashed line under it, the whole address, and one Developer button whose list has Console, Network, Inspect Element and both captures. Copy Link shows in the address under the pointer, and Add stands at the end as on every page.
- The Developer list turns Developer Mode off for the site you are on.
- A split pane on a site in Developer Mode has the Developer button too.
- The open tab of a site in Developer Mode has the same thin dashed line round it, instead of a thick yellow one.

## 0.1.2

- Settings ▸ Tabs has a switch for Developer Mode. Off, no site shows it, localhost included.
- Capture (⇧⌘2) is new: three stickers at the page's foot take an area, the visible page or the full page, from top to end. What you take jumps out of the page, and Copy, Save, Send, Edit and Retake are on one bar with their keys.
- A capture is saved straight to your downloads folder, or asks where to go if Settings has downloads ask. It is listed with your downloads.
- Escape in Capture goes back one step before it ends.
- A full page is taken whole however long it is or far it is zoomed: a very long one never came, and a zoomed one was cut off.

## 0.1.1

- The Add menu is new: drawings for New Tab, Split View, Note and Capture that move when you point at them, tabs to open beside the page, what you make most often, and History, Downloads, Import and Settings at its foot. The arrows reach all of it.
- The Add button's + turns under the pointer, and becomes a × while its menu is open.
- A shortcut pressed while the Add menu is open closes the menu first.

## 0.1.0

- The first launch is new: a short film, what Hash is, your browser brought along, and the window in your color. Every step has a way back.
- Import from Another Browser… is new and fills the window: pick the browser, choose what comes over, and watch its window turn into Hash.
- The command bar is solid, and less of the page shows through dialogs and toasts.
- Dialogs have a new look in grey, black and white. Red is only for deleting.
- Buttons are flat, show their shortcut at the end, and turn round under the pointer. Settings' buttons too.
- Dialogs open and close with a short motion, in the middle of the page.
- Toasts are smaller, and slide down from the top of the page instead of standing at its right.
- A toast glides into the next one, the zoom's digits roll, and it leaves sooner: after 2 seconds, or 3.5 with something to press.
- "New space" has its colors, icons and profile in one small dialog.
- An update shows its download in the dialog that offered it.
- "Quit Hash?" says how many tabs will be there when you're back.
- Dialogs and toasts say what they mean in fewer words.
- With Reduce Motion on, dialogs and toasts only fade.
- Switching away from a tab with a page's dialog open no longer leaves the whole window dimmed.
- Watching in full screen, a swipe to another desktop no longer opens Picture in Picture.
- Full screen works right after Picture in Picture closes. It could go back to the window at once.
- Hash no longer asks Google at each launch which Google accounts are signed in, and no longer connects to the search engine before you search.
- Opening a site for the first time asks it once, not twice. The second request, for its icon, could get the page refused.
- A tab moved to another space no longer stays open in the space it left, and a split with a tab from another split no longer leaves a split of one page there.
- In a narrow window, "Search Wikipedia" no longer covers what you type.
- Copying the link of an empty tab leaves the clipboard as it was. A Little Window's links are copied without trackers too.
- Long dialogs keep their place as you scroll, and Hash uses less memory over a long day.
- Split view moves: a pane dragged by its bar follows the pointer, the others make way under it, and panes slide open, shut and into place with a small bounce. A tab dropped on the page opens from its card, and a minimized pane goes to its corner.
- A tab dragged quickly across the page no longer opens room at every edge it passes.
- Motion turns round on its way: tabs, folders, spaces, tiles, toolbars and cards sent back go on from where they are, with no jump or restart.
- Spaces, home tiles and toolbar buttons keep the speed you let go of them with, and give a little past the last place.
- The window behind a dialog darkens and lightens softly. It changed from one frame to the next.
- Dragging a space past the open one no longer slides the whole sidebar.
- Settings that come or go with another slide open and shut. They were there or gone at once.
- A folder opens and closes like a drawer. Its tabs lay over the rows below as it opened, and were gone at once when it closed.
- With Reduce Motion on, everything else in Hash fades or changes at once too.
- Reader leaves out closed menus and "[edit]" links. On Wikipedia it began with the list of languages.
- `localhost` in any case, and addresses such as `[::1]:3000`, open instead of being searched.
- With the last window closed, ⌘W no longer goes on archiving its tabs out of sight.
- A password file saved by Excel or a Windows app imports. Its first column wasn't recognised.
- Bookmarks from Safari and mail titles that hold code, such as `&lt;`, read as they were written.
- Black site icons, such as GitHub's, show on dark in the command bar, the search list and the home page.
- The search list shows each page's own icon, and notes and the tour have theirs instead of a globe.
- Tooltips have the menus' grey in dark mode, and go away when a dialog opens.
- Turning off protected music and video while Hash gets Google's module no longer brings the module back.
- Settings says that some services, such as Spotify, can still refuse to play. Spotify may not work even with the switch on.
- A page no longer gets an impossible size for a moment as Hash starts.
- Protected music and video, such as Spotify, can play once you turn it on in Settings → Privacy. It is off by default.
- The module it needs, Widevine, comes from Google and isn't part of Hash. Some services can still refuse.
- A tour of Hash opens the first time you start it, and is in the Help menu after that.

## 0.0.9

- Your downloads open for a moment when one finishes, and a closed sidebar comes out with them. Settings → Downloads turns it off.
- The icon that flew across the page as a download started is gone.
- The list and the sidebar leave quickly and smoothly, one right after the other.
- Titles in Settings line up with the pictures beside them.
- The search list no longer has a Downloads link. ⇧⌘J and the sidebar's button open your downloads.

## 0.0.8

- Settings is reorganized, with fewer and shorter pages. Appearance, Spaces and Downloads have pages of their own, and it opens faster.
- A download flies into the Downloads button in the sidebar as it starts, and its list opens there.
- Right-click menus and drop-downs have Hash's own look, and keep to what you use most, with the rest under More.
- Icon buttons in the toolbar and Site Settings have rounded square boxes, and Site Settings is narrower.
- The open tab's name no longer turns bold.
- Live folders are gone. Folders in the sidebar are normal tab folders.
- The Liquid Glass settings, the small sidebar looks and the extra folder settings are gone. Your folders and tabs stay as they are.

## 0.0.7

- Buttons have a new look everywhere: white on dark and black on light, with slightly rounder corners. Red is only for deleting.
- Toasts drop in at the top right of the page, under the toolbar and the find bar.
- Swipe or drag a toast up, or to the right, to send it away.
- Switches, sliders and selected choices in Settings match the new buttons.

## 0.0.6

- Hash has a new logo: a ravioli that is also a browser window, with a basil leaf.
- The new logo is on the app, the home page, new tabs, the menu bar, captures and notifications.
- Chromium's own pages, such as About Hash, show it too.

## 0.0.5

- Icons you place in the toolbar stay there when the sidebar opens.
- The toolbar's address has a taller box under the pointer, with Copy Link, Pin Tab and Site Settings.
- Suggestions open only under the address box, in Hash's own look.
- Site Settings is redesigned to match the rest of Hash, with a switch for each setting.
- The sidebar button no longer hops when the sidebar opens or closes.
- A toolbar that hides itself comes out for ⌘L and stays while you type.
- Site Settings closes when you change tab or site.

## 0.0.4

- The traffic lights and the sidebar button stand still while the sidebar opens and closes, and everything in the sidebar moves with it.
- Customize New Tab is a panel with previews of the backgrounds, and has new switches: the logo, a clock, New Note and shortcut tips.
- Little Windows look like the rest of Hash, with the same menus for spaces and extensions.
- The sidebar looks and works the same in every space.
- Removing an extension asks in Hash's own dialog.
- The icon pickers for spaces, folders and tabs open whole, also near the screen's edge.

## 0.0.3

- The traffic lights no longer flash or jump when the sidebar opens, closes or slides out, and the sidebar button keeps its color.
- Search is at the top of the sidebar and Downloads at the bottom. Both always show, whatever the toolbar's settings.
- The search and downloads lists open from the button you press, and never over the toolbar.
- The command bar is slightly see-through, like the dialogs.
- The home page asks to be your default browser with just its buttons, and shows its tip where they don't fit.

## 0.0.2

- One new look for dialogs, buttons, menus, toasts and Settings, slightly see-through. Settings opens inside the browser window.
- A welcome on the first launch, and a new import window. Links from other apps wait until the welcome is done.
- A damaged tabs file is replaced by its backup right away, so a crash after it no longer loses your tabs.
- Fixed a crash in the empty command bar, which also no longer offers blank tabs.
- The home page's note no longer shows under search results, and a note's tab no longer shows its file's id as its address.

## 0.0.1

The first release.

- Vertical tabs with favorites, pinned tabs, folders and tab groups, in spaces with their own color and profile.
- Split view, Peek, Little Windows, and a command bar for everything.
- Ad, tracker and cookie banner blocking. No AI, no account, no telemetry.
- Chrome extensions, and import from Arc, Dia, Chrome, Safari, Firefox and others.
- Reader, notes, capture tools, Picture in Picture and live folders, built in.
- Updates from GitHub, checked before they are installed.
