# Sony Headphones for macOS

Control your Sony WH-CH720N headphones from the Mac menu bar: battery, noise control, equalizer
presets and multipoint, without picking up your phone.

<p align="center">
  <img src="docs/screenshot.png" width="900" alt="The panel: the main screen with battery and noise control, the Equalizer screen and the Devices screen">
</p>

> **Unofficial.** This app is not made, endorsed or supported by Sony. It talks to the headphones
> over Bluetooth the same way Sony's phone app does.

## Features

- **Battery at a glance.** A thin bar under the menu bar icon shows the charge, and turns orange at
  20% or less. Hover over the icon to see the percentage.
- **Noise control.** Switch between Noise Canceling, Ambient Sound and Off. The menu bar icon shows
  which one is on: a dot for Noise Canceling, a dashed ring for Ambient Sound, nothing for Off.
- **Ambient Sound level.** Set how much outside sound comes through (1 to 20), and turn Focus on
  Voice on or off.
- **Equalizer.** Pick from Sony's presets (Bright, Excited, Mellow, Relaxed, Vocal, Treble Boost,
  Bass Boost, Speech, and your two Custom presets) and see the curve and Clear Bass level.
- **Multipoint.** See which devices the headphones are connected to, choose which one plays, and
  connect another paired device. Right-click a connected device to disconnect it.
- **Connects by itself.** Whenever the headphones connect to your Mac, including after sleep or a
  dropout, the app connects to them too. A small notification at the bottom of the screen shows
  the battery when they do.

<p align="center">
  <img src="docs/popup.png" width="348" alt="The notification shown when the headphones connect: WH-CH720N, Connected, 80%">
</p>

## Requirements

- A Mac with Apple silicon or an Intel processor, running **macOS 13 Ventura** or later
- **Sony WH-CH720N** headphones, paired with the Mac in System Settings → Bluetooth

Other Sony models aren't supported yet. The app only looks for the WH-CH720N.

## Install

1. Download the **SonyHeadphones .dmg** file from the
   [latest release](https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest).
2. Open it and drag **SonyHeadphones** onto the **Applications** folder.
3. Open **SonyHeadphones** from Applications. The first time, macOS says it can't verify the app
   and won't open it. Click **Done**, then allow it once:
   1. Open System Settings → **Privacy & Security**.
   2. Scroll down to Security, where it says SonyHeadphones was blocked, and click
      **Open Anyway**.
   3. Confirm with your password or Touch ID, and click **Open Anyway** again if asked.

   macOS does this for apps that aren't signed by a developer registered with Apple. The app's
   full source code is in this repository.
4. When macOS asks whether the app may use Bluetooth, choose **Allow**. The app needs this to
   reach your headphones.

A headphones icon appears in the menu bar. The app has no Dock icon or window. To start it
whenever you log in, turn on **⋮ → Open at Login**.

### Update

Quit the app (**⋮ → Quit**), download the new `.dmg` from the
[latest release](https://github.com/AzimAbdulla10/sony-headphones-macos/releases/latest) and drag
the app onto Applications again, replacing the old one. macOS may ask you to allow it in Privacy &
Security again. Your Bluetooth permission and settings carry over.

### Uninstall

If you turned on **Open at Login**, turn it off first. Then choose **⋮ → Quit** and move
**SonyHeadphones.app** from Applications to the Trash. To also remove its settings:

```bash
defaults delete io.github.azimabdulla10.sony-headphones
```

## Using the app

Click the headphones icon in the menu bar to open the panel.

- **Change noise control** with the three buttons under the battery level.
- **Open a detail screen** with the rows at the bottom: Ambient level (in Ambient Sound mode),
  Equalizer and Playing on. Use **<** at the top left to go back.
- **The ⋮ menu** at the top right has:
  - **Refresh**: read battery, noise control and equalizer from the headphones again
  - **Show protocol log**: for troubleshooting (see below)
  - **Show popup when connected**: turn the connection notification on or off
  - **Open at Login**: start the app when you log in to your Mac
  - **Connect to headphones** / **Disconnect from headphones**
  - **Quit**

If the headphones are paired but not connected, the panel shows a **Connect** button, which also
connects them to the Mac over Bluetooth. After you choose **Disconnect from headphones**, the app
stops connecting by itself until you choose Connect again.

## Troubleshooting

**The panel says "Not paired with this Mac."** Pair the headphones in System Settings → Bluetooth
(the panel's **Settings** button opens it), then open the panel again.

**The app never connects, or says "Bluetooth is off" while Bluetooth is on.** The app probably
doesn't have Bluetooth permission. Open System Settings → Privacy & Security → Bluetooth and turn
on **SonyHeadphones**, then quit and reopen the app.

**The panel says "Couldn't connect."** Click **Try Again**. If it keeps failing, turn the
headphones off and on, then try again.

**A setting doesn't change.** Choose **⋮ → Show protocol log** to see the messages the app sends
and receives. Please include it when you report a problem; it can contain the names of your
devices, so check it first.

## Privacy

The app makes no network connections: it only talks to your headphones over Bluetooth, and
nothing leaves your Mac. Its log goes to the macOS system log with device names and addresses
hidden.

## Building from source

You need Apple's Command Line Tools with Swift 5.9 or later (`xcode-select --install`).

```bash
git clone https://github.com/AzimAbdulla10/sony-headphones-macos.git
cd sony-headphones-macos
./scripts/build-app.sh install  # build for this Mac, install in Applications and open it
```

A copy you build yourself opens without the Privacy & Security step. Other commands:

```bash
swift build                     # build
swift test                      # run the tests
./scripts/build-app.sh          # build build/SonyHeadphones.app without installing it
./scripts/make-dmg.sh           # build for Apple silicon and Intel, and pack build/SonyHeadphones-<version>.dmg
```

Renders of the panel with sample data, useful when changing the design:

```bash
swift run SonyHeadphones --snapshot out.png              # main screen
swift run SonyHeadphones --snapshot out.png eq           # or ambient, devices, popup
swift run SonyHeadphones --snapshot out.png link=failed  # not-connected states: failed, bluetoothOff, notPaired…
swift run SonyHeadphones --demo-popup                    # show the connection notification on screen
```

## Legal

Sony and WH-CH720N are trademarks of Sony Group Corporation. This project is not affiliated with
or endorsed by Sony. The headphone product photos in `Resources/` are Sony's.
