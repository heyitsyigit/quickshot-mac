<p align="center"><img src="docs/icon.png" width="128" alt="Quickshot icon"></p>
<h1 align="center">Quickshot for Mac</h1>

A small, open source screenshot app for the macOS menu bar. Press **⌘⇧2**, select an area, and the shot springs open in a window, already copied to your clipboard.

- **Copied automatically.** Paste with ⌘V right away.
- **Opens right away.** In a large, Preview-like window, or as a corner thumbnail that grows into one when clicked.
- **Saved where you want.** Pick the folder and PNG or JPG, or turn saving off.
- **Small and native.** Swift and AppKit, no dependencies, no network access.

## Install

There is no prebuilt download yet, so you build it yourself. You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`); Xcode is not required.

```sh
git clone https://github.com/heyitsyigit/quickshot-mac.git
cd quickshot-mac
./build.sh
cp -R build/Quickshot.app /Applications/
open /Applications/Quickshot.app
```

The first capture asks for the **Screen Recording** permission. Allow it, then quit and reopen Quickshot.

> Without an Apple Development certificate, the build is signed ad hoc and macOS may ask for the permission again after each rebuild.

## Shortcuts

| Keys | Action |
|---|---|
| ⌘⇧2 | Take a screenshot (Space selects a window, Esc cancels) |
| ⌘C | Copy again |
| ⌘+ / ⌘− / ⌘0 | Zoom in / zoom out / fit |
| Esc or ⌘W | Close the window and return to the previous app |
| ⌘, | Settings |

## Settings

<img src="docs/settings.png" width="480" alt="Quickshot settings window">

## Development

`./build.sh` compiles everything in `Sources/` with `swiftc` and creates `build/Quickshot.app`. The icon is drawn by `tools/make-icon.swift`.

Selection uses macOS's built-in `screencapture` tool. Opening animation values are at the top of `Sources/PreviewWindow.swift`.

## License

[MIT](LICENSE)
