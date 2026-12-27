# Bluetooth Configurator for KOReader on Android

**Control KOReader with a Bluetooth gamepad, from choosing a book to changing the page layout.** Turn pages, adjust the frontlight, jump between chapters and navigate menus, dialogs and compatible plugins. Buttons adapt to the current screen.

Also supports page turners and keyboards. Tested with the **8BitDo Micro** on **BOOX Go 7**.

[**Download the latest release**](https://github.com/Jovialamigo/bluetoothconfigurator.koplugin/releases/latest) · [User guide](GUIDE.md) · [Troubleshooting](GUIDE.md#if-your-controller-is-not-working)

## Get started

1. Download `bluetoothconfigurator.koplugin-vX.Y.Z.zip` from **Assets**. Exit KOReader and extract the ZIP into `koreader/plugins/`.
2. Pair your controller in Android. Restart KOReader and open **Tools → Bluetooth Configurator**.
3. In a book, choose **Reader → Add Binding** to assign page turns, brightness or other shortcuts.

Already using this fork? Choose **⚙ → Check for Updates**.

## Default menu controls

| Button | Action |
| --- | --- |
| X while reading | Open the top menu. Press again for formatting. |
| D-pad | Move between items and controls |
| L1 / R1 | Switch tabs or turn pages in lists |
| Bottom / right button | Select / go back |
| Y | Close the menu |

The default [button layout](GUIDE.md#choosing-select-and-back) is **PlayStation/Xbox**. Choose **Nintendo** to swap Select and Back.

Text entry needs a keyboard or touchscreen. Some gestures and custom plugin screens still require touch.

[MIT license](LICENSE) · Based on [TitanDrive’s original plugin](https://github.com/titandrive/bluetoothconfigurator.koplugin)
