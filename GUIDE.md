# Bluetooth Configurator user guide

[Project overview](README.md) · [Download the latest release](https://github.com/Jovialamigo/bluetoothconfigurator.koplugin/releases/latest)

## Contents

- **Setup** · [Installation](#installation) · [Select and Back](#choosing-select-and-back) · [Devices and keyboards](#multiple-devices-and-keyboards)
- **Customization** · [Button assignments](#button-assignments) · [Configurator controls](#using-a-gamepad-in-bluetooth-configurator) · [Action picker](#reader-and-file-manager-actions)
- **Navigation** · [Files and collections](#file-browser) · [Menus, formatting and chapters](#menu-and-table-of-contents) · [Story Guide](#plugin-windows-and-story-guide)
- **Dialogs** · [Controls and confirmation](#standard-dialogs) · [File pickers](#file-and-folder-pickers) · [Book map and statistics](#book-and-statistics-screens)
- **Maintenance** · [Backup and updates](#updates) · [Troubleshooting](#if-your-controller-is-not-working) · [Input report](#controller-input-diagnostics)
- **Reference** · [Devices and screenshots](#devices-and-screenshots) · [Development](#development) · [Custom plugin windows](#adding-support-to-a-custom-window) · [Credits](#license-and-credits)

## Installation

1. Download `bluetoothconfigurator.koplugin-vX.Y.Z.zip` from **Assets** on the release page. Exit KOReader. If replacing an earlier installation, [back up your settings](#updates) first.
2. Extract the ZIP into `koreader/plugins/`. Check that you have one copy of the plugin with `main.lua` directly inside `bluetoothconfigurator.koplugin/`.
3. Pair your controller in Android. Restart KOReader and open **Tools → Bluetooth Configurator**.

## Choosing Select and Back

In this guide, **Select** activates a highlighted item and **Back** returns one level or closes the window. The physical buttons depend on your layout. Open **⚙ → Button layout** in Bluetooth Configurator and choose with your current controls. The new layout takes effect immediately.

| Layout | Select | Back | 8BitDo Micro in D mode |
| --- | --- | --- | --- |
| PlayStation/Xbox | Bottom | Right | B selects, A goes back |
| Nintendo | Right | Bottom | A selects, B goes back |
| Original A/B | Android A (96) | Android B (97) | A selects, B goes back |

New installations use PlayStation/Xbox. Existing profiles without a layout keep Original A/B. The plugin recognizes the Micro (`2dc8:9020`) and assumes Android A is the bottom button on other models. If yours differs, try Original A/B or map both buttons manually.

The layout applies to the default pair in **Menu**, **Contents**, **Plugins** and **Dialogs**. Changing or removing either assignment switches **both** buttons in that tab to Android codes. On the Micro this can change which physical button goes back. Reset the tab to restore the default pair. Reader shortcuts, explicit Files assignments, keyboard keys and the separate **Confirm** command keep their codes.

## Button assignments

Open the configurator from a book to edit **Reader** or from the file browser to edit **Files**. The other four tabs are available in both places. A checkmark identifies the active tab. KOReader switches controls automatically when you open or close a window.

1. Choose **+ Add Binding**. With the default controls, press ↑ then ← from a newly opened settings window to highlight it.
2. Choose **Tap to set...** and press the desired button. Even Back gets recorded. Wait ten seconds without pressing anything to cancel.
3. If the button is already in use, **Swap** exchanges two assigned buttons. **Move** transfers a button to an empty row. **Cancel** leaves both rows unchanged.
4. Move right and choose an action. Changes save automatically. Choose **Nothing** to ignore that button. **Reset** on a navigation tab restores just that tab.

For example, assign ↑ and ↓ in **Reader** to raise and lower brightness. Hold either to repeat and release it to stop. Repeat works only when brightness is the sole action. In menus, the same buttons still move the highlight.

### Using a gamepad in Bluetooth Configurator

The settings screen and action picker use **Dialogs**. If you remove a control you need, use touch to edit or reset that tab.

| Button | Settings | Reader or Files action picker |
| --- | --- | --- |
| ↑ / ↓ | Move between rows | Highlight an entry |
| ← / → | Move within a row | Change pages |
| L1 / R1 | Switch tabs | Change pages |
| Select | Activate a control | Open a category or replace the assigned action |
| X | Open ⚙ | Add or remove a shortcut in a sequence |
| Back | Return from ⚙ or exit settings | Go up one level |
| Y | Close the panel | Return to the binding |

To delete a binding, select the trash icon and [confirm removal](#standard-dialogs). **Tapping the trash icon on the touchscreen removes it immediately.**

### Reader and file manager actions

**Common Actions** lists shortcuts. The other categories come from KOReader and installed plugins. Files hides book-only actions. Use **Search actions…** or the magnifier to filter by name.

Tap a new action to replace the assignment. In **Common Actions**, long-press a shortcut to add or remove it from a sequence. Checkmarks show selected actions. **Clear Selected Action(s)** empties the selection and keeps the picker open.

### Multiple devices and keyboards

- Gamepads and page turners share controller mappings. The left stick shares the D-pad directions.
- Built-in keys, full keyboards and controllers in keyboard mode (Micro mode K) use the device name and vendor/product IDs. Identical models may share these values. Capture keyboard shortcuts separately in each tab.
- If an older shortcut interferes with typing, reassign it on the controller and check that its name appears beside the key.

## File browser

**Files** overrides **Menu** button by button. Leave Files empty to inherit navigation, or choose **File navigation · Menu bindings** to edit the shared controls. History and Collections use Menu directly.

Use ↑ / ↓ to move between rows. The first ↓ skips the parent folder when possible. Use ← / → to move between covers or page through a list. L1 / R1 always change pages here. **Select** opens the highlighted item. If nothing is highlighted, the first press highlights an item.

| Screen | Back | Y |
| --- | --- | --- |
| File browser | Go up one folder within the home folder limit | Open the main menu |
| History | Close | Close |
| Inside a collection | Return to the list of collections | Close |

## Menu and table of contents

Press **X** in a book to open the upper menu. Press **X** again to switch to the bottom formatting panel. To open and close the chapter list with **Y**, assign **Table of Contents** to Y in Reader.

| Button | Upper menu (Menu) | Formatting (Dialogs) | Chapters (Contents) |
| --- | --- | --- | --- |
| ↑ / ↓ | Move between items | Move between rows | Move between entries |
| ← / → | Page within a tab | Move within a row | Change pages |
| L1 / R1 | Switch tabs | Switch tabs | Change pages |
| Select | Open item | Apply setting | Jump to chapter |
| Back | Go up one level | Close | Close |
| Y | Close all levels | Close | Close |
| X | Open formatting in a book | — | Expand or collapse |
| L2 / R2 | Switch tabs | — | — |

With no highlight, Select first focuses an item. In Contents, Select or X first highlights the current chapter if visible, otherwise the first available entry. Press the same button again to act.

Saved profiles keep their shortcuts. To enable the defaults above, assign **Show Menu** to X in Reader and **Show bottom menu in book** to X in Menu. For direct access, bind **Show Bottom Menu** in Reader. In Menu, assign **Previous tab or page** to L1 and **Next tab or page** to R1. These switch tabs in the reader and file manager and turn pages in ordinary lists.

## Standard dialogs

**Dialogs** controls standard KOReader windows, including those opened by other plugins. Closing a window restores the controls underneath. Use touch or a keyboard to type. Custom controls, gestures and long presses may require touch. There is no virtual cursor.

| Button | Default action |
| --- | --- |
| ↑ / ↓ | Move between enabled buttons |
| ← / → | Move sideways or adjust a number |
| L1 / R1 | Scroll text or a long list, take a larger numeric step or adjust the second of two numbers |
| Select | Highlight a choice, then activate the highlighted choice |
| Back / Y | Hide the keyboard first or dismiss the dialog if allowed |
| X | Confirm a pending choice |

In a **confirmation box**, the first press of Select highlights Cancel. Move to the desired choice and press Select, then press **Confirm** (X by default) on the **same controller within five seconds**. Press Back or wait to cancel the prompt. If Confirm is unassigned, use touch. Ordinary buttons can act immediately.

### File and folder pickers

A picker uses **Dialogs** even when opened from Files. Use ↑ / ↓ to highlight entries and ← / → or L1 / R1 to change pages.

- **Select** enters a folder. On a file or the current-folder row it opens the Choose dialog if allowed.
- **X** requests the Choose dialog for the highlighted file or folder without entering it. KOReader still applies its file and folder restrictions.
- **Back** retraces folders entered with the controller and dismisses the picker at the starting level. **Y** dismisses it directly.

### Book and statistics screens

These screens use **Dialogs**. Move the highlight with the D-pad and press Select to activate it.

| Screen | Additional controls |
| --- | --- |
| Book information and reading statistics | ↑ / ↓ skip static rows. ← / → or L1 / R1 change pages. Back follows the return arrow when available. |
| Calendar | Select opens the highlighted day. L1 / R1 switch months. Future dates are skipped. |
| Daily timeline | Select opens a book’s statistics. X toggles its chart. L1 / R1 change pages or days. |
| Book status and skimming | Only enabled controls respond. The progress summary is read-only. |
| Book map and page browser | ↑ / ↓ scroll rows and ← / → change pages. Press Select to highlight a page, move the frame and press Select to open it. L1 / R1 clear the frame and change pages. Back returns one level. Y closes both views. |

## Plugin windows and Story Guide

Install a compatible build of Story Guide and assign its action to a **Reader** button such as R2. In the guide, **Plugins** controls navigation. Standard dialogs on top still use **Dialogs**.

Use ↑ / ↓ to highlight a character and Select to open the card. Use the same controls for relationships and actions. With no highlight, Select first focuses an item. Switch tabs with ← / → and turn pages with L1 / R1. Back returns one level and Y closes the guide.

## Updates

**Back up your bindings** by copying `/sdcard/koreader/settings/bluetoothconfigurator.lua` on a typical Android installation. It stores your layout and saved assignments for all six profiles. Leave it in place during updates. Older global bindings migrate to this file automatically. Missing navigation profiles use defaults. An explicitly empty profile stays empty.

Open **Bluetooth Configurator → ⚙ → Check for Updates** for stable [releases of this fork](https://github.com/Jovialamigo/bluetoothconfigurator.koplugin/releases). **Check for updates on wake** checks when opening a book or resuming KOReader with Wi-Fi on, at most once per hour per session. Installation requires your approval. Restart KOReader manually if needed.

The installer verifies the ZIP against the GitHub SHA-256 digest and checks the files, Lua syntax and version. Since v2.2.11 it backs up the old Lua files and can restore them on startup if installation was interrupted.

**If a completed update fails to load**, exit KOReader. Move the failed plugin folder outside `plugins/`. Copy the previous version from `koreader/settings/bluetoothconfigurator_cache/backup-<old-version>` to `koreader/plugins/bluetoothconfigurator.koplugin/`. A retry may add a timestamp to the backup name.

## If Your Controller Is Not Working

Check pairing in Android, try the controller in another app and restart KOReader with the controller connected. On the 8BitDo Micro, use D mode for gamepad controls or K mode for keyboard shortcuts.

| Symptom | What to check |
| --- | --- |
| No events in the report | Check the connection mode and look for a controller input warning in the configurator. |
| Events appear but the action does not run | Check the active profile and any **Nothing** assignments. For brightness, choose a positive step. A button cannot supply a gesture distance. |
| Select and Back are reversed | Check [Button layout](#choosing-select-and-back) and any custom assignments on that tab. |
| Files behaves differently from Menu | Check for explicit Files assignments before changing Menu. |

### Controller input diagnostics

1. Open Bluetooth Configurator, press **X** for ⚙ and choose the bug icon beside Back. From the newly opened panel, press ↑, ←, then Select.
2. Try short presses, holds, directions, sticks and triggers. The report shows device details and up to 50 recent key and motion events. Consecutive identical samples are combined.
3. To stop recording with the controller, hold **Android B (keycode 97)** for at least **1.5 seconds** and release. On the Micro in D mode this is the bottom B, regardless of layout. Short presses are recorded normally.
4. Use Dialogs controls to scroll or choose **Copy**, **Clear**, **Back** or **Close**. Touch works during recording. Clear removes the samples without changing the recording state. Reopen diagnostics to record again.

Before sharing a report, review the device details and redact the descriptor if desired. Include the controller and reader models, connection mode, Android, KOReader and plugin versions, the expected action and what actually happened.

## Devices and screenshots

Tested with an **8BitDo Micro** on **BOOX Go 7** running KOReader v2026.07.1. Button mappings can vary by device and connection mode.

<details>
<summary>Devices tested by the original project</summary>

**Android devices**

- Boox Go 7 (Color / Black & White)
- Boox Nova 2
- BigMe Hibreak Pro
- Minimal Phone
- Samsung S26 Ultra

**Controllers, page turners and keyboards**

- 8BitDo Micro (gamepad and keyboard modes)
- 8BitDo FC30
- 8BitDo SN30 Pro
- [Amazon Smart Selfie Ring](https://a.co/d/0aWYZfTW)
- [ADZERD Page Turner Ring](https://a.co/d/09Ze3ATI)

</details>

<details>
<summary>Original plugin demo and screenshots</summary>

<img alt="Original Bluetooth Configurator demo" src="demo.gif" height="400" />
<img height="400" alt="File manager bindings" src="https://github.com/user-attachments/assets/acf1948d-787d-4c68-bdb3-8037c6e6397e" />

<img height="400" alt="Reader bindings" src="https://github.com/user-attachments/assets/48182716-fa1f-4e11-8129-5cad2847a415" />

<img height="400" alt="Choose action" src="https://github.com/user-attachments/assets/d7e19e4c-82b7-4840-be4e-59f25cc7ac68" />

<img height="400" alt="Common actions" src="https://github.com/user-attachments/assets/06fb398d-e151-4c60-b1d8-01fd66b4064b" />

<img height="400" alt="Actions search" src="https://github.com/user-attachments/assets/50268a43-eb1d-46e4-89c3-84e005f33518" />

<img height="400" alt="Press a button" src="https://github.com/user-attachments/assets/0be03810-e824-472a-98f3-f5f57e20c677" />

</details>

## Development

This Android fork builds on [TitanDrive’s Bluetooth Configurator v2.2.7](https://github.com/titandrive/bluetoothconfigurator.koplugin/tree/e424771a3294d9a0be303f4e104bf2fc87db2c73). The `main` branch contains the [plugin source](bluetoothconfigurator.koplugin/), [tests](tests/) and [release build script](scripts/build-release.sh).

From this repository root on Linux or macOS, run `luajit tests/check.lua`. Tests include menu interactions, simulated Android input and interrupted installations in temporary directories. Set `KOREADER_BASE` to a directory containing `ffi/sha2.lua` for the extra checksum test. Build a ZIP with `./scripts/build-release.sh`. Keep the generated versioned filename when attaching it to a release tagged `vX.Y.Z`.

For an offline update test in an isolated emulator, run `python3 tests/update_fixture.py <release.zip> <empty-dir>`. Install the generated test plugin in the emulator and copy `fixture.zip` to `/sdcard/fixture.zip`. Use **Check for Updates**, confirm installation, restart, and compare the resulting plugin files with the release ZIP. The fixture replaces only the test installation's version and HTTP transport. Never distribute it. To test rejection, change the fixture ZIP after generating the test plugin.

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

## License and credits

The original project is by TitanDrive and is distributed under the [MIT License](LICENSE). Upstream disclosed assistance from Claude Code. The fork changes were developed with OpenAI Codex.
