<p align="center"><img src="docs/icon.png" width="128" alt="Quickshot icon"></p>
<h1 align="center">Quickshot for Mac</h1>

A small, open source screenshot app for the macOS menu bar. Press **⌘⇧2**, select an area, and the shot springs open in a window, already copied to your clipboard.

- **Copied automatically.** Paste with ⌘V right away.
- **Opens right away.** In a large, Preview-like window, or as a corner thumbnail that grows into one when clicked.
- **Draw on it.** The pen is ready as soon as the window opens; press **P** to turn it off. The clipboard and the saved file are updated with your drawing.
- **Saved where you want.** Pick the folder and PNG or JPG, or turn saving off.
- **Small and native.** Swift and AppKit, no dependencies, no network access.

## Install

1. Download the latest zip from [Releases](https://github.com/heyitsyigit/quickshot-mac/releases/latest) and unzip it. It runs on Apple Silicon and Intel Macs with macOS 14 or later.
2. Move **Quickshot.app** to your Applications folder and open it.
3. macOS blocks it the first time, because the app is not notarized by Apple. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

Prefer not to bypass that warning? [Build it yourself](#build-from-source).

The first capture asks for the **Screen Recording** permission. Allow it, then quit and reopen Quickshot.

## Shortcuts

| Keys | Action |
|---|---|
| ⌘⇧2 | Take a screenshot (Space selects a window, Esc cancels) |
| ⌘C | Copy again |
| P | Pen on / off |
| ⌘Z / ⌘⇧Z | Undo / redo a pen stroke |
| ⌘+ / ⌘− / ⌘0 | Zoom in / zoom out / fit |
| Esc or ⌘W | Close the window and return to the previous app |
| ⌘, | Settings |

## Settings

<img src="docs/settings.png" width="480" alt="Quickshot settings window">

## Build from source

You need Apple's Command Line Tools (`xcode-select --install`); Xcode is not required.

```sh
git clone https://github.com/heyitsyigit/quickshot-mac.git
cd quickshot-mac
./build.sh
cp -R build/Quickshot.app /Applications/
open /Applications/Quickshot.app
```

> Without an Apple Development certificate, the build is signed ad hoc and macOS may ask for the permission again after each rebuild.

## Development

`./build.sh` compiles everything in `Sources/` with `swiftc` and creates `build/Quickshot.app`. `./release.sh` packages a universal build as a zip. The icon is drawn by `tools/make-icon.swift`.

Selection uses macOS's built-in `screencapture` tool. Opening animation values are at the top of `Sources/PreviewWindow.swift`.

## License

[MIT](LICENSE)
