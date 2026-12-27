# Bluetooth Configurator for KOReader on Android

**Use a Bluetooth gamepad for your whole reading session.** Pick a book from your library, jump to a chapter, adjust the frontlight and change the page layout without touching the screen. With a compatible version of [Story Guide](#plugin-windows-and-story-guide) installed, you can even look up a character and return to your book with the same controller.

Controls switch automatically as you move through KOReader. Assign ↑ to increase brightness while reading, then hold it to brighten the screen. Open a menu and ↑ moves the highlight instead. Close the menu and your reading shortcuts are back.

[**Download the latest release**](https://github.com/Jovialamigo/bluetoothconfigurator.koplugin/releases/latest) · [Button layouts](#choosing-select-and-back) · [Menu controls](#menu-and-table-of-contents) · [Troubleshooting](#if-your-controller-is-not-working)

## What you can do with a gamepad

| Where | What you can do |
| --- | --- |
| [Library](#file-browser) | Browse folders, move between covers in History and Collections, and open a book. |
| [Reading](#menu-and-table-of-contents) | Turn pages, adjust brightness, expand the table of contents and jump to a chapter. |
| [Menus and formatting](#reader-menus-and-formatting) | Switch tabs with L1/R1, open submenus, change formatting and go back one level or close the menu. |
| [Book map and statistics](#book-and-statistics-screens) | Pick a page from its thumbnail, check reading statistics or choose a day on the calendar. |
| [Dialogs](#standard-dialogs) | Change numeric settings, choose files and folders, and confirm or cancel prompts. |
| [Other plugins](#plugin-windows-and-story-guide) | Use standard KOReader dialogs and navigate custom screens in compatible plugins such as Story Guide. |
| [Bluetooth Configurator](#using-a-gamepad-in-bluetooth-configurator) | Remap buttons, choose a PlayStation/Xbox or Nintendo layout and check for updates. |

Customize the six profiles for reading, files, menus, the table of contents, dialogs and plugins. You can also assign shortcuts to a **Bluetooth page turner or hardware keyboard**.

For **text entry**, use the touchscreen or a keyboard. The gamepad moves between selectable controls, so some gestures, long presses and custom plugin screens still require touch.

## Installation

1. Download the versioned **bluetoothconfigurator.koplugin-vX.Y.Z.zip** file under **Assets** on the [latest release](https://github.com/Jovialamigo/bluetoothconfigurator.koplugin/releases/latest).
2. Exit KOReader. If upgrading, back up your plugin folder and `koreader/settings/bluetoothconfigurator.lua`. Leave the settings file in place to keep your bindings.
3. Extract the ZIP into `koreader/plugins/`, replacing the previous plugin folder. Check that `koreader/plugins/bluetoothconfigurator.koplugin/main.lua` exists and that only one copy is installed.
4. Pair your controller in Android, restart KOReader and open **Tools → Bluetooth Configurator**.

Already using this fork? Open **Bluetooth Configurator → ⚙ → Check for Updates**.

## Gamepad quick start

| Control | Default behavior |
| --- | --- |
| X while reading | Open the upper menu. Press X again to open the bottom formatting panel. |
| L1 / R1 | Switch tabs in either panel. In lists, turn pages. |
| ← / → | Change pages within the upper menu or move between controls in the bottom panel. |
| ↑ / ↓ | Move between items. |
| Select / Back | Activate a highlighted item or go back one level. |
| Y | Close the menu. |

On the **8BitDo Micro** in D mode, the PlayStation/Xbox layout uses **B** (bottom) for Select and **A** (right) for Back. Nintendo reverses the pair. Change this under **⚙ → Button layout**. Existing profiles keep their saved controls. See [Menu and table of contents](#menu-and-table-of-contents) to enable the new shoulder shortcuts on an older profile.

Tested on a **BOOX Go 7** with an **8BitDo Micro** and KOReader v2026.07.1. Use [input diagnostics](#controller-input-diagnostics) to check which signals another device sends.

<details>
<summary>Changes in this fork</summary>

### Changes in the fork

- Version 2.4.6 makes L1 and R1 switch tabs in the upper menu, just like in the bottom formatting panel. In lists and cover grids they still change pages.
- Version 2.4.5 separates chapter focus from chapter jumps, restores Back in Collections and supports file and folder pickers. Use the **Dialogs** bindings to select controls in book details, statistics, the calendar, book status, skimming, the book map and the page browser.
- Version 2.4.4 adds a shared **Button layout** setting for Select and Back. Switch between Nintendo and PlayStation/Xbox without changing your reading shortcuts.
- Version 2.4.3 adds controller navigation in the bottom formatting panel and cover grids in History and Collections. Back and Close work in book details, the book map, the page browser and additional windows with a native return action.
- Version 2.4.2 adds navigation in the file browser. Explicit Files bindings take priority over the shared Menu controls.
- Version 2.4.1 adds gamepad controls to the configurator, including binding edits, action selection and the input report. It uses the existing **Dialogs** profile.
- Version 2.4.0 adds a **Dialogs** tab. Standard KOReader dialogs in other plugins work without changes to those plugins.
- Version 2.3.1 adds the **Plugins** tab for windows that support gamepad navigation, including the gamepad build of Story Guide. This profile is independent of the KOReader menu.
- Version 2.3.0 adds independent **Menu** and **Contents** tabs. Each has editable controller defaults. Existing reader and file manager bindings carry over.
- Existing D-pad mappings survive first load. Hold a button assigned solely to increasing or decreasing brightness to repeat its configured step after 450 ms and every 180 ms thereafter. Release it to stop. Page turns and other actions fire once per press. A controller's hardware turbo mode may still send separate presses.
- Assigning an occupied button offers **Swap** or **Move**. Cancel preserves the previous mapping. Separate keyboards can keep different actions for the same key.
- Left-stick and D-pad directions share bindings. Right-stick directions are distinct from L2/R2. A trigger reported as both an axis and a key fires once while the two signals overlap. Each controller tracks its own held button. Opening and closing diagnostics clears the input state.
- Confirming a numeric value replaces the previous action. Cancelling leaves the binding unchanged. Common shortcuts added to a sequence are included in its execution order. Older incomplete orders are repaired when loaded.
- The plugin keeps the stock Android event pump, touchscreen and system keys. Reader and file manager actions use KOReader's event adapter and widget tree. Navigation uses the foreground menu's own focus and selection methods. The plugin leaves UIManager.sendEvent intact.
- The filters require named Lua upvalues in the Android backend. If the interface changes, the settings screen reports that input is unavailable and the stock handlers remain active. This dependency is internal to KOReader.
- On a BOOX Go 7 with 32 brightness steps, controller brightness changes use the Onyx light API without opening the system slider. This keeps D-pad presses and releases in KOReader. If the optional API is unavailable, the normal Android setter runs.
- Reader controls were tested with KOReader v2026.07.1 on a BOOX Go 7 with an 8BitDo Micro. Menu and dialog controls were tested with the same KOReader version in an Android 15 emulator using a virtual controller. The device list below is from upstream.

</details>

<details>
<summary>Original plugin demo and screenshots</summary>

<img src="demo.gif" height="400" />
<img height="400" alt="File manager bindings" src="https://github.com/user-attachments/assets/acf1948d-787d-4c68-bdb3-8037c6e6397e" />

<img height="400" alt="Reader bindings" src="https://github.com/user-attachments/assets/48182716-fa1f-4e11-8129-5cad2847a415" />

<img height="400" alt="Choose action" src="https://github.com/user-attachments/assets/d7e19e4c-82b7-4840-be4e-59f25cc7ac68" />

<img height="400" alt="Common actions" src="https://github.com/user-attachments/assets/06fb398d-e151-4c60-b1d8-01fd66b4064b" />

<img height="400" alt="Actions search" src="https://github.com/user-attachments/assets/50268a43-eb1d-46e4-89c3-84e005f33518" />

<img height="400" alt="Press a button" src="https://github.com/user-attachments/assets/0be03810-e824-472a-98f3-f5f57e20c677" />

</details>

## Usage

Open **Tools → Bluetooth Configurator**. The first tab is **Reader** when reading a book or **Files** when browsing. The **Menu**, **Contents**, **Plugins** and **Dialogs** tabs are available from either screen. The checkmark identifies the profile you are editing.

1. Choose **Add Binding** with the gamepad or touchscreen.
2. Select **tap to set...** to start listening for input.
3. Press the button you want to assign on your controller, page turner or keyboard. The plugin records the button and [device type](#multiple-devices-and-keyboards).
4. Choose the action you want the button to trigger.

Bindings are saved automatically. Use the 🗑 icon to remove a binding.

## Choosing Select and Back

Open **Tools → Bluetooth Configurator → ⚙ → Button layout**. From the bindings screen, the default X shortcut opens the same settings panel. Select a layout with the current controls. The new controls take effect immediately, including in the configurator.

| Layout | Select | Back | 8BitDo Micro in D mode |
| --- | --- | --- | --- |
| PlayStation/Xbox | Bottom button (× or A) | Right button (○ or B) | B selects, A goes back |
| Nintendo | Right button | Bottom button | A selects, B goes back |
| Original A/B | Android A (96) | Android B (97) | A selects, B goes back |

New installations start with PlayStation/Xbox. Existing settings without a layout keep Original A/B. The preference is stored in `navigation_layout` in the plugin settings file. The examples below use A for Select and B for Back in Original A/B mode.

The layout applies to the default Select/Back pair in **Menu**, **Contents**, **Plugins** and **Dialogs**, including inherited file navigation. The tabs show the physical buttons when a positional layout is active. Customizing or removing either button in a tab makes that pair use the tab's explicit Android codes. Resetting that tab restores the layout. **Reader**, explicit **Files** bindings, keyboard shortcuts, the separate **Confirm** action and raw input diagnostics keep their original codes.

The plugin recognizes the 8BitDo Micro tested on BOOX (vendor `2dc8`, product `9020`) with Android B at the bottom. It assumes Android A at the bottom on other models. For a controller with a different mapping, choose **Original A/B** or assign the two keys directly in the relevant tabs.

## Using a gamepad in Bluetooth Configurator

Open **Tools → Bluetooth Configurator** or assign the **Bluetooth Configurator** action in Reader or Files. The settings window, information panel and action picker follow your **Dialogs** bindings. With the defaults, press ↓, → four times and A to open **Dialogs** from a freshly opened settings window.

| Button | Bindings screen | Reader or Files action picker |
| --- | --- | --- |
| ↑ / ↓ | Move between rows and scroll the list | Highlight an entry |
| ← / → | Move within the tab bar or the current row | Change pages |
| L1 / R1 | Switch tabs, wrapping at either end | Change pages |
| A | Select the highlighted control | Open a category or choose an action |
| X | Open the ⚙ information panel | Toggle an individual action in a sequence |
| B | Close settings or return from the information panel | Return one level |
| Y | Close settings or the information panel | Return to the binding from any category |

To add a binding, press ↑ then ← from a newly opened window to highlight **+ Add Binding**. Press A to add a row and A again to start capture. The next press is the new key, including B. Wait ten seconds to cancel capture. Move right to edit its action. The highlight returns to the edited cell after selection. The **Search actions…** entry opens the same search field as the magnifier. Enter text with touch or a keyboard.

Selecting the trash icon with the gamepad asks for confirmation. Choose **Remove** with → and A, then press X on the same controller within five seconds. Press B to cancel. Touching the trash icon still removes a binding immediately.

Changes to **Dialogs** take effect as soon as the settings window is rebuilt. If you remove a control that you need, use touch to edit the binding or reset the tab.

## File browser

The main file browser uses **Menu** navigation for buttons without a **Files** assignment. An empty Files tab now inherits navigation automatically. Assign an action or **Nothing** in Files to override an individual key. The **File navigation · Menu bindings** shortcut opens the shared profile.

Use ↑ and ↓ to highlight books or folders. The first ↓ skips the parent shortcut when possible. A opens the highlighted item. With no highlight, A only focuses an item. B goes up one folder, respecting the home folder lock. Y opens the main menu. L1 and R1 change pages. In list view ← and → also page through the directory. In a cover grid, ← and → move between covers. These controls apply to the foreground file browser only.

## Reader menus and formatting

With the defaults, press X while reading to open the upper menu. Press X again in that menu to switch to the bottom formatting panel. Saved profiles keep all their existing bindings, including **Nothing**. To enable these shortcuts in saved profiles, assign **Show Menu** to X in **Reader** and **Show bottom menu in book** to X in **Menu**. The second shortcut works only in the reader's main menu. You can also bind **Show Bottom Menu** directly in **Reader**.

The formatting panel follows **Dialogs**. Use ↑ / ↓ for rows, ← / → for controls in a row, and L1 / R1 for tabs. A highlights a control first if needed. Press A on a highlighted control to apply it using KOReader's own selection handler. Rebuilding the panel can reset focus. B or Y closes the panel. Changes take effect as they do with touch.

## Menu and table of contents

The plugin switches profiles when a standard KOReader menu or the book's table of contents comes to the front. Closing it restores the previous controls. For example, assign **Y** to **Table of Contents** under **Reader** to open the list with Y and close it with Y again.

| Controller button | Menu | Contents |
| --- | --- | --- |
| ↑ / ↓ | Previous / next item | Previous / next entry |
| ← / → | Previous / next page within the current tab or list | Previous / next list page |
| L1 / R1 | Previous / next tab in the upper menu, previous / next page in lists | Previous / next list page |
| A | Select | Go to chapter |
| B | Back one level, close at the root | Close |
| Y | Close all menu levels | Close |
| X | Switch from the reader's upper menu to formatting | Expand or collapse a section |
| L2 / R2 | Previous / next tab in the main menu | Unassigned |

In the reader and file manager, L1 and R1 wrap between the first and last tabs. L2 and R2 remain available as tab shortcuts. If you saved a **Menu** profile before 2.4.6, it keeps its assignments. To use the new behavior without resetting the profile, set L1 to **Previous tab or page** and R1 to **Next tab or page** in **Menu**.

Use ↑ or ↓ to highlight a row. In the table of contents navigation starts at the current chapter when it is on screen. With no highlight, A focuses the current chapter if visible, otherwise the first available row. A second press opens it. X also requires a highlighted chapter before it can expand or collapse a section. Each press moves once. The brightness hold feature stays in the reading and file manager profiles.

History and Collections use **Menu**. In the cover grid, ← and → move between covers, ↑ and ↓ move between rows, and L1 and R1 change pages. A opens the highlighted entry. In a collection, B follows the return arrow to the list of collections and restores focus. Y dismisses the collection. In History both B and Y dismiss the view.

Tap an action under **Menu** or **Contents** to pick a navigation command. Choose **Nothing** to consume a button without acting. **Reset** restores just that tab after confirmation. A keyboard-mode controller needs its own captured keys in each tab.

## Standard dialogs

**Dialogs** applies to the foreground window, including windows opened by other plugins. A window with its own `onGamepadNavigation` handler keeps using **Plugins**. Closing a dialog restores the controls of the window underneath.

| Default | Action |
| --- | --- |
| ↑ / ↓ | Move between enabled buttons, keeping the nearest column |
| ← / → | Move between buttons or adjust a number |
| L1 / R1 | Scroll a text viewer or long button list, take a larger numeric step, or adjust the second of two numbers |
| A | Highlight the first choice if none is focused, otherwise select the highlighted choice |
| B / Y | Dismiss the current dialog if allowed, or hide the on-screen keyboard first |
| X | Confirm a pending choice on the same controller |

In standard confirmation boxes (`ConfirmBox` and `MultiConfirmBox`), A initially highlights Cancel. Use → to move to another choice, press A, then press X within five seconds. The prompt shows your configured Confirm button. To cancel the prompt, press B or wait. If Confirm is unassigned, use touch. Ordinary buttons outside these two classes can run their actions directly.

Supported windows include `ButtonDialog`, `TextViewer`, `SpinWidget`, `DoubleSpinWidget` and persistent `InfoMessage` notices. In `InputDialog`, use the buttons below the text field. Typing still requires touch or a keyboard.

### File and folder pickers

A modal file or folder picker uses **Dialogs**, including when opened from Files. ↑ / ↓ highlight entries. ← / → and L1 / R1 change pages. A enters a folder. On a file or the current-folder row, A opens the standard Choose dialog if that type of selection is allowed. X requests the same dialog for a highlighted folder or file. B goes back through folders entered with the controller and dismisses the picker at the starting level. Y dismisses the picker directly. Pickers keep KOReader's file filters and confirmation step.

### Book and statistics screens

| Screen | Dialogs controls |
| --- | --- |
| Book information and reading statistics | ↑ / ↓ highlight rows with tap actions or truncated text. A activates a highlighted row. ← / → or L1 / R1 change pages. B follows a return arrow where available. |
| Calendar | Use the D-pad to select a date and A to open its timeline. L1 / R1 switch months. Future dates are skipped. |
| Daily timeline | ↑ / ↓ highlight a book. A opens its statistics. X toggles its chart. L1 / R1 change pages or days. |
| Book status and skimming | Move between enabled controls with the D-pad. A activates the focused control. Read-only status screens stay read-only. |
| Book map and page browser | ↑ / ↓ scroll rows and ← / → page until A highlights a page. Then use the D-pad to move the frame and A to open the page using KOReader's tap behavior. L1 / R1 clear the frame and page through the view. B returns one level. Y closes the linked views. |

The reading progress summary is a display-only screen. Use Back or Close to leave it. Text entry and long-press actions such as resetting statistics still require other input.

For other overlays, the plugin can use the foreground window's own Back or close handler. It never forces a window off the stack. Windows without a suitable handler, custom controls and gestures may still require touch. There is no virtual cursor.

## Plugin windows and Story Guide

Install both the controller plugin and a compatible build of Story Guide. To open the guide while reading, add a Reader binding to the Story Guide action, for example R2 on the 8BitDo Micro. The plugin leaves existing Reader bindings unchanged.

Under **Plugins**, ↑ / ↓ move the focus, ← / → switch tabs, L1 / R1 turn pages, A selects, B goes back one level and Y closes the guide. The first press of A without a focused item highlights a choice. On a character card, use ↑ / ↓ to choose a relationship or an action. In a text viewer, the shoulders scroll and ↑ / ↓ select buttons. Standard dialogs opened above the guide use **Dialogs** unless they provide their own handler.

### Adding support to a custom window

Implement `onGamepadNavigation(action)` on the window passed to `UIManager:show`. There is no dependency on Bluetooth Configurator and no global registration. For example, a paged list can handle these actions.

```lua
function MyList:onGamepadNavigation(action)
    if action == "previous_page" then self:onPrev()
    elseif action == "next_page" then self:onNext()
    elseif action == "back" or action == "close" then self:onClose() end
end
```

All nine commands are `previous`, `next`, `previous_tab`, `next_tab`, `previous_page`, `next_page`, `select`, `back` and `close`. Ignore unsupported commands. A bound press is consumed even when the handler returns nil. Navigation is delivered on the next UI tick only if the same window is still on top, ignoring toasts. The handler should use its existing actions and update visible focus.

## Reader and file manager actions

Bluetooth Configurator uses KOReader's built-in dispatcher action list, so any action available elsewhere in KOReader (or added by another plugin, e.g. a registered Profile) is available here too, automatically, without needing a plugin update.

The action picker (tap an existing binding's action to open it) is organized as:

- **Clear Selected Action(s)** — empties the binding without closing the picker
- **Nothing** — explicitly binds no action
- **Common Actions** — a curated shortlist of the actions people bind most often for the current context
- **General / Device / Screen and lights / File browser / Reader** — KOReader's own dispatcher categories, covering everything else

Tapping an action **replaces** whatever was previously bound to that key. Long-pressing an action **toggles** it in the current set: unselected actions are added, and selected actions are removed. A checkmark shows which action (and which category it's in) is currently bound.

Tap the search icon to filter actions live as you type. Selecting an action from the results works the same as selecting it from a category, and tapping outside the search dialog closes it.

When editing File Manager bindings, reader-only categories like Reader, Paging, Rolling, and Document are hidden from the picker. Reader bindings still show the full reader-focused action set.

## Reader and File Manager Bindings

Bluetooth Configurator keeps separate binding sets for the reader and the file manager, matching KOReader's gesture behavior. Open the plugin from the reader to edit reader bindings, or from the file manager to edit file manager bindings.

If you updated from a version before v2.2.0, your existing bindings were migrated into the **Reader** set automatically, and the new **File Manager** bindings started empty.

Bindings are saved in KOReader's settings folder as `settings/bluetoothconfigurator.lua`. On Android, the full path is usually:

```text
/sdcard/koreader/settings/bluetoothconfigurator.lua
```

To back up or move your Bluetooth Configurator setup, copy that file to your backup location or onto another KOReader device. It contains the Reader and File Manager settings and any saved Menu, Contents, Plugins and Dialogs overrides (`bindings_menu`, `bindings_toc`, `bindings_plugins` and `bindings_dialogs`). A missing navigation profile uses the built-in defaults. An explicitly empty list stays empty.

When updating from older versions, Bluetooth Configurator automatically migrates any bindings previously stored in KOReader's global `settings.reader.lua` file into `settings/bluetoothconfigurator.lua`. After that migration, the dedicated `bluetoothconfigurator.lua` file is the one to back up.

## Multiple Devices and Keyboards

When you set up a button, Bluetooth Configurator also notes what kind of device you pressed it on:

- **Page turners and gamepads** share button mappings. The plugin recognizes Android gamepad and joystick sources and external non-alphabetic remotes. On Android versions before 10, D-pad sources are also accepted because the external-device flag is unavailable.
- **Built-in keys** such as volume buttons on BOOX Go 7 are device-specific when captured. Previously saved controller bindings will no longer intercept these built-in keyboard keys. To use one intentionally, assign it again on that device.
- **Devices that act as a full keyboard** (a real keyboard, or a controller in keyboard mode such as the 8BitDo Micro's K mode): the button only works from that one device. The same key from any other keyboard keeps doing what it normally does, so typing a note on a keyboard is never taken over by a controller binding. Bindings like this show the device's name in the list.

### Upgrading from v2.2.5 or earlier

Bindings set up before v2.2.6 don't record a device, so they keep working from any device, exactly as before. Nothing changes until you set a button up again.

If a controller in keyboard mode is stopping some letters from being typed on a real keyboard, set up each of that controller's buttons again: tap the button in the binding list and press it on the controller. The controller's name then appears next to the button, and the keyboard types those letters normally.

## Updates

Open **Tools → Bluetooth Configurator → ⚙ → Check for Updates**. Both the panel and updater use the installed `_meta.lua`. Only stable releases from the fork are offered. The upstream project cannot overwrite this fork through the updater.

**Check for updates on wake** enables checks on opening a book and resuming KOReader. They run only with Wi-Fi on, at most once per hour in a session. The network request runs in a child process. Installation always requires confirmation. Exit and reopen KOReader if Android cannot restart it automatically.

The installer requires a matching release filename and GitHub asset SHA-256 digest. It verifies the download, checks the archive layout, files, Lua syntax and version, and stages the new directory. The digest checks integrity against the release metadata and is not an independent publisher signature.

Starting with updates installed **by v2.2.11**, the installer snapshots the existing Lua files before replacing them. During installation a temporary `main.lua` restores the snapshot on next startup if the process is interrupted. The new `main.lua` is installed last. This covers a process interruption during file replacement. A completed update that fails to run still needs manual recovery. Updating from an earlier version uses that version’s installer.

Keep the previous version under `koreader/settings/bluetoothconfigurator_cache/backup-<old-version>` until the new version is working. A retry can add a timestamp to the backup name. To restore manually, close KOReader, move the failed plugin directory out of `plugins` and copy the backup there as `bluetoothconfigurator.koplugin`. Bindings live outside that directory.

## Development

This Android fork builds on [TitanDrive’s Bluetooth Configurator v2.2.7](https://github.com/titandrive/bluetoothconfigurator.koplugin/tree/e424771a3294d9a0be303f4e104bf2fc87db2c73). The `main` branch contains the [plugin source](bluetoothconfigurator.koplugin/), [tests](tests/) and [release build script](scripts/build-release.sh).

From this repository root on Linux or macOS, run `luajit tests/check.lua`. Tests include menu interactions, simulated Android input and interrupted installations in temporary directories. Set `KOREADER_BASE` to a directory containing `ffi/sha2.lua` for the extra checksum test. Build a ZIP with `./scripts/build-release.sh`. Keep the generated versioned filename when attaching it to a release tagged `vX.Y.Z`.

For an offline update test in an isolated emulator, run `python3 tests/update_fixture.py <release.zip> <empty-dir>`. Install the generated test plugin in the emulator and copy `fixture.zip` to `/sdcard/fixture.zip`. Use **Check for Updates**, confirm installation, restart, and compare the resulting plugin files with the release ZIP. The fixture replaces only the test installation's version and HTTP transport. Never distribute it. To test rejection, change the fixture ZIP after generating the test plugin.

## Controller Input Diagnostics

When a controller button is not detected:

1. Open **Bluetooth Configurator**.
2. Press X or tap the ⚙ settings icon.
3. Press ↑, ← and A or tap the small bug icon beside **Back**.
4. Press every controller button that needs to be identified. The full-screen report keeps listening after each event, so several presses and buttons can be recorded in one session.
5. To review the report with a gamepad, hold the physical B button (Android keycode 97) for at least 1.5 seconds and release it. This stops recording. Short presses remain ordinary samples. Once stopped, use the Dialogs controls to scroll, copy or exit. Reopen diagnostics to record again. The touch controls work while listening.

The **Controller / Device** section appears once at the top after the first event. It includes Android's device name and ID, descriptor, vendor and product IDs, supported input sources, keyboard type, and virtual-device status. The **Button / Axis Events** section below it records press and release actions, Android keycodes, raw scan codes, input sources, repeat counts, and all active standard controller axes.

Use **Clear** to discard the current device information and event samples. This leaves the recording state unchanged. Use **Back** to stop listening and return to the plugin settings page, or **Close** (including the title-bar close button) to stop listening and exit the report.

If the report stays empty, check pairing, controller mode, and whether KOReader reports an incompatible input backend.

## If Your Controller Is Not Working

1. Confirm the controller is paired in Android's Bluetooth settings and works in another Android app. If it supports several modes, reconnect it in keyboard, media-control, or gamepad mode and try each mode.
2. Restart KOReader after connecting the controller, then try creating a binding again.
3. Open **Bluetooth Configurator → ⚙ → bug/debug button**.
4. Press every affected button several times, including both short presses and holds. If the controller has directional controls, triggers, or a joystick, exercise those too.
5. Tap **Copy**. The copied report includes the controller identity and all captured key and axis events.
6. If you request support, review the report before sharing. Also include:
   - Controller brand and model
   - Android reader/phone model and Android version
   - KOReader version and Bluetooth Configurator version
   - The controller connection mode, if it has more than one
   - What each physical button should do
   - Whether the diagnostic screen captured nothing, captured an event that cannot be bound, or captured a binding that does not run

Keycodes, scan codes and axis values are useful for diagnosing compatibility. You can redact the device descriptor before posting publicly.

## Devices tested by upstream
The original project reports testing the following devices. Controller mappings can vary by Android device and connection mode.

### E-Readers / Android Devices
- Boox Go 7 (Color / Black & White)
- Boox Nova 2
- BigMe Hibreak Pro
- Minimal Phone
- Samsung S26 Ultra

### Controllers / Page Turners / Keyboards
- 8BitDo Micro (gamepad and keyboard modes)
- 8BitDo FC30
- 8BitDo SN30 Pro
- [Amazon Smart Selfie Ring](https://a.co/d/0aWYZfTW)
- [ADZERD Page Turner Ring](https://a.co/d/09Ze3ATI)

## License and credits

The original project is by TitanDrive and is distributed under the [MIT License](LICENSE). Upstream disclosed assistance from Claude Code. The fork changes were developed with OpenAI Codex.
