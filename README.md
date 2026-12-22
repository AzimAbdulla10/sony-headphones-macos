# Sony Headphone Control for macOS

<p align="center">
  <a href="https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest"><img src="https://img.shields.io/github/v/release/AzimAbdulla10/sony-headphones-macos?label=download&color=8c97ee" alt="Latest release"></a>
  <a href="https://github.com/AzimAbdulla10/sony-headphones-macos/releases"><img src="https://img.shields.io/github/downloads/AzimAbdulla10/sony-headphones-macos/total?color=8c97ee" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-555" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-555" alt="Apple silicon and Intel">
  <img src="https://img.shields.io/badge/models-49-555" alt="49 models">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-555" alt="MIT licence"></a>
</p>

<p align="center"><b><a href="https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest">Download the latest version</a></b> · free, for macOS 13 or later · <a href="CHANGELOG.md">What's new</a></p>

Sony's headphone app only runs on phones. This one runs on your Mac: battery, noise control,
equalizer and multipoint, right in the menu bar. It works with the headphones and earbuds Sony's
own app supports, and shows only the controls your model has.

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/AzimAbdulla10/sony-headphones-macos@5d0cafec82754598d2963c5e4eb0a06428effbb0/docs/launch.mp4"><img src="docs/launch.webp" width="900" alt="The launch film: Sony never made a Mac app for these. So I did. Click to watch it with sound."></a><br>
  <sub>▶ <a href="https://cdn.jsdelivr.net/gh/AzimAbdulla10/sony-headphones-macos@5d0cafec82754598d2963c5e4eb0a06428effbb0/docs/launch.mp4">Watch the 24-second launch film with sound</a></sub>
</p>

> **Unofficial.** This app is not made, endorsed or supported by Sony. It talks to the headphones
> over Bluetooth the same way Sony's phone app does.

## Features

<p align="center">
  <img src="docs/screenshot.png" width="900" alt="The panel: the main screen with battery, noise control and Settings, the Equalizer screen with a draggable curve, and the Devices screen">
</p>

- **Battery at a glance.** A thin bar under the menu bar icon shows the charge, and turns orange at
  20% or less. Hover over the icon to see the percentage. Earbuds show each bud and the case.
- **Noise control.** Switch between Noise Canceling, Ambient Sound and Off, or whichever of these
  your model has. The menu bar icon shows which one is on: a dot for Noise Canceling, a dashed
  ring for Ambient Sound, nothing for Off.
- **Ambient Sound level.** Set how much outside sound comes through, and turn Focus on Voice on or
  off, where your model has them.
- **Equalizer.** Pick from your model's presets, or drag the bands and Clear Bass to make your
  own curve.
- **Settings.** Auto power off, pause when taken off, DSEE and sound quality or stable
  connection, where your model has them.
- **Multipoint.** See which devices the headphones are connected to, choose which one plays, and
  connect or disconnect your other devices.
- **Keyboard shortcuts.** Change the noise mode from any app: ⌃⌥⌘1 Noise Canceling, ⌃⌥⌘2 Ambient
  Sound, ⌃⌥⌘3 Off, ⌃⌥⌘N the next one. Turn them on under **⋮ → Keyboard shortcuts**.
- **Low battery warning** at 20% and again at 10%.
- **Connects by itself.** Whenever the headphones connect to your Mac, including after sleep or a
  dropout, the app connects to them too. A small notification at the bottom of the screen shows
  the battery when they do.

<p align="center">
  <img src="docs/popup.png" width="348" alt="The notification shown when the headphones connect: WH-CH720N, Connected, 80%">
</p>

## Requirements

- A Mac with Apple silicon or an Intel processor, running **macOS 13 Ventura** or later
- Sony headphones or earbuds that Sony | Sound Connect supports (see below), paired with the Mac in
  System Settings → Bluetooth

## Supported models

The app asks your headphones which features they have and builds the panel from the answer, so it
isn't limited to a fixed list. It recognises these models by name and has their pictures:

- **Over-ear and on-ear:** WH-1000XM2, WH-1000XM3, WH-1000XM4, WH-1000XM4C, WH-1000XM5,
  WH-1000XM6, 1000X THE COLLEXION, WH-CH520, WH-CH530/CH535, WH-CH700N, WH-CH720N,
  WH-CH730N/CH735N, WH-H800, WH-H810, WH-H900N, WH-H910N, WH-XB700, WH-XB900N, WH-XB910N,
  MDR-XB950B1, MDR-XB950N1, ULT WEAR, INZONE H9 II
- **Earbuds:** WF-1000X, WF-1000XM3, WF-1000XM4, WF-1000XM5, WF-1000XM6, WF-C500, WF-C510,
  WF-C700N, WF-C710N, WF-H800, WF-SP700N, WF-SP800N, WF-SP900, LinkBuds, LinkBuds S, LinkBuds UC,
  LinkBuds Fit, LinkBuds Open, LinkBuds Clip, INZONE Buds
- **Neckband:** WI-1000X, WI-1000XM2, WI-C100, WI-C600N, WI-H700, WI-SP600N

It has been tested on the WH-CH720N. The other models follow Sony's protocol as documented by
open-source projects that support them (see Credits). If something on your model doesn't work,
please [open an issue](https://github.com/AzimAbdulla10/sony-headphones-macos/issues) with the
protocol log (⋮ → **Show protocol log**). Speakers aren't supported.

## Install

1. Download the **SonyHeadphoneControl .dmg** file from the
   [latest release](https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest).
2. Open it and drag **Sony Headphone Control** onto the **Applications** folder.
3. Open **Sony Headphone Control** from Applications. The first time, macOS says it can't verify the app
   and won't open it. Click **Done**, then allow it once:
   1. Open System Settings → **Privacy & Security**.
   2. Scroll down to Security, where it says Sony Headphone Control was blocked, and click
      **Open Anyway**.
   3. Confirm with your password or Touch ID, and click **Open Anyway** again if asked.

   macOS does this for apps that aren't signed by a developer registered with Apple. The app's
   full source code is in this repository.
4. When macOS asks whether the app may use Bluetooth, choose **Allow**. The app needs this to
   reach your headphones.

A headphones icon appears in the menu bar. The app has no Dock icon or window. To start it
whenever you log in, turn on **⋮ → Open at login**.

### Update

Quit the app (**⋮ → Quit**), download the new `.dmg` from the
[latest release](https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest) and drag
the app onto Applications again, replacing the old one. macOS may ask you to allow it in Privacy &
Security again. Your Bluetooth permission and settings carry over.

### Uninstall

If you turned on **Open at login**, turn it off first. Then choose **⋮ → Quit** and move
**Sony Headphone Control** from Applications to the Trash. To also remove its settings and saved
pictures:

```bash
defaults delete io.github.azimabdulla10.sony-headphones
```

```bash
rm -rf ~/Library/Caches/io.github.azimabdulla10.sony-headphones
```

## Using the app

Click the headphones icon in the menu bar to open the panel.

- **Change noise control** with the three buttons under the battery level.
- **Open a detail screen** with the rows at the bottom: Ambient level (in Ambient Sound mode),
  Equalizer, Playing on and Settings, for the ones your model has. Use **<** at the top left to go back.
- **The ⋮ menu** at the top right has:
  - **Refresh**: read battery, noise control and equalizer from the headphones again
  - **Connect to headphones** / **Disconnect from headphones**
  - **Show popup when connected**: turn the connection notification on or off
  - **Warn when battery is low**: turn the warnings at 20% and 10% on or off
  - **Open at login**: start the app when you log in to your Mac
  - **Check for updates daily**: whether to look for a newer version
  - **Keyboard shortcuts**: turn them on, and see which keys do what
  - **Show protocol log**: for troubleshooting (see below)
  - The app's version
  - **Quit**

If the headphones are paired but not connected, the panel shows a **Connect** button, which also
connects them to the Mac over Bluetooth. After you choose **Disconnect from headphones**, the app
stops connecting by itself until you choose Connect again.

## Troubleshooting

**The panel says "Not paired with this Mac."** Pair the headphones in System Settings → Bluetooth
(the panel's **Settings** button opens it), then open the panel again.

**The app never connects, or says "Bluetooth is off" while Bluetooth is on.** The app probably
doesn't have Bluetooth permission. Open System Settings → Privacy & Security → Bluetooth and turn
on **Sony Headphone Control**, then quit and reopen the app.

**The panel says "Couldn't connect."** Click **Try Again**. If it keeps failing, turn the
headphones off and on, then try again.

**Auto power off on the WH-1000XM4.** Another app's tests found that the WH-1000XM4 (firmware
2.7.1) ignores the timed options; **Off** and **When taken off** work.

**A setting doesn't change.** Choose **⋮ → Show protocol log** to see the messages the app sends
and receives. Please include it when you report a problem: click **Copy** above it. The names you
gave your devices, and their addresses, are left out.

## Privacy

The app talks to your headphones over Bluetooth. It makes two kinds of network request. The first
is for your model's picture: the first time a model and colour connects, it downloads that picture from Sony's image
server (the same one Sony's app uses) and keeps it in `~/Library/Caches`. The request reveals
your IP address and which picture is wanted; nothing else about you or your devices is sent.

The second asks GitHub once a day whether there is a newer version. GitHub sees your IP address
and that this app is asking. Turn it off with **⋮ → Check for updates daily**.

The app's log goes to the macOS system log with device names and addresses hidden.

## Building from source

Most people should download the app from the latest release instead (see Install). To build it
yourself you need Apple's Command Line Tools with Swift 6.0 or later. Install them with:

```bash
xcode-select --install
```

Then download the source, build the app for your Mac, install it in Applications and open it:

```bash
git clone https://github.com/AzimAbdulla10/sony-headphones-macos.git
```

```bash
cd sony-headphones-macos
```

```bash
./scripts/build-app.sh install
```

A copy you build yourself opens without the Privacy & Security step.

If the build stops with `xcrun: error: unable to lookup item 'PlatformPath'`, the Command Line
Tools are out of date or damaged. Install the latest version from Software Update, or remove and
reinstall them:

```bash
sudo rm -rf /Library/Developer/CommandLineTools
```

```bash
xcode-select --install
```

Other commands, run from the `sony-headphones-macos` folder:

- Build: `swift build`
- Run the tests: `swift test`
- Build `build/Sony Headphone Control.app` without installing it: `./scripts/build-app.sh`
- Build for Apple silicon and Intel and pack the installer `build/SonyHeadphoneControl-<version>.dmg`:
  `./scripts/make-dmg.sh`

Renders of the panel with sample data, useful when changing the design:

- Main screen: `swift run SonyHeadphones --snapshot out.png`
- Another screen: add `eq`, `ambient`, `devices`, `settings`, `log` or `popup`
- The longest names and texts, to see that everything fits: add `long`
- Another model: add for example `model=WF-C700N`; leave features out with `noise=none`,
  `noise=ambient`, `noise=nc`, `noeq` or `nomulti`
- A not-connected state: add `link=failed`, `link=bluetoothOff` or `link=notPaired`
- The connection notification on screen: `swift run SonyHeadphones --demo-popup`

## Legal

Sony and the product names above are trademarks of Sony Group Corporation. This project is not
affiliated with or endorsed by Sony. Product pictures are Sony's: the app downloads them from
Sony's image server when needed, and they are not part of this repository.

## Credits

- The protocol details come from the documentation and tests of
  [Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge) and
  [mos9527/SonyHeadphonesClient](https://github.com/mos9527/SonyHeadphonesClient). No code from them
  is used.
- The table of model pictures comes from [acouplet](https://github.com/baglayan/acouplet) (MIT);
  its licence notice is in `Sources/SonyHeadphones/ModelCatalog.swift`.
- The launch film was made with [brag](https://github.com/latent-spaces/brag) and
  [three.js](https://threejs.org), and set in
  [Anybody](https://github.com/Etcetera-Type-Co/Anybody) (SIL Open Font License). Its soundtrack
  uses GarageBand's Apple Loops, and some sound effects are from [Kenney](https://kenney.nl) (CC0).
  The headphones in it are the app's own drawing, not a Sony product.

## License

MIT; see [LICENSE](LICENSE). The table of model pictures in
`Sources/SonyHeadphones/ModelCatalog.swift` comes from acouplet under its own MIT licence.
