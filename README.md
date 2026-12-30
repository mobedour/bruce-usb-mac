<img src="Shark.png" width="120" alt="Magenta shark icon">

# Bruce USB for Mac

Mirror the M5Stack Cardputer display and navigate [Bruce firmware](https://github.com/brucedevices/firmware) over a USB data cable. This independent SwiftUI app also includes a serial console and a theater view with floating controls.

![Cardputer menu rendered from USB drawing commands](Cardputer.png)

## Install

[Download the universal DMG for macOS 14+](https://github.com/mobedour/bruce-usb-mac/releases/latest/download/Bruce-USB-1.0.0-universal.dmg). Open it, drag Bruce USB to Applications and eject the disk image. See the [release notes](https://github.com/mobedour/bruce-usb-mac/releases/latest) for first-launch instructions. The app is ad-hoc signed and unnotarized.

## Build and open

Use macOS 14 or later with recent Xcode Command Line Tools. Run these commands from the project directory.

```sh
bash build.sh
open "Bruce USB.app"
```

The script builds a locally signed app for Apple silicon and Intel. Run `bash package.sh` to create the DMG and SHA-256 checksum.

## Connect

1. Open Bruce on the Cardputer and close any other serial monitor using the port.
2. Connect via USB, choose the Cardputer port and click **Connect**.
3. Press an arrow key from the main menu to trigger a redraw.

| Key | Action |
| --- | --- |
| Left / Right | Previous / next |
| Up / Down | Move through lists |
| Return / Esc | Select / back |
| Command-T or double-click | Toggle theater view |
| Control-Command-F | Toggle macOS full screen |

Move the pointer to reveal controls. The Console tab stops mirroring and sends commands at 115200 baud. Switch back to Display to restart mirroring.

## Compatibility

Requires Bruce firmware with support for the USB display stream and navigation commands. The app reconstructs drawing operations, so custom fonts, image files and some animations may differ or be missing. A partial first frame is normal until the device redraws.

The classic bitmap font comes from [TFT_eSPI in Bruce](https://github.com/brucedevices/firmware/blob/main/lib/TFT_eSPI/Fonts/glcdfont.c). See [Adafruit's font license](FontLicense.txt).
