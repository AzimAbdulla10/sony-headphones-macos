# Sony Headphones for macOS 

A small menu bar app for Sony headphones (currently the WH-CH720N): battery level, noise control
(Noise Cancelling / Ambient Sound / Off) and EQ presets, over Bluetooth Classic (RFCOMM).

## Install

Needs macOS 13 or later and Apple's command line tools (`xcode-select --install`).
Pair the headphones in System Settings → Bluetooth first, then:

```bash
git clone https://github.com/AzimAbdulla10/sony-headphones-macos.git
cd sony-headphones-macos
./scripts/build-app.sh install
```

This builds `SonyHeadphones.app`, copies it to Applications and opens it. The headphones icon appears
in the menu bar. The first time, macOS asks to allow Bluetooth: choose Allow. To start it with your
Mac, turn on ⋮ → **Open at Login**.

To update later, run `git pull` and `./scripts/build-app.sh install` again.

For development, `swift run` runs it straight from the source folder.

## Features

- Connects by itself: at startup, whenever the headphones connect to the Mac, after a dropout and
  after sleep. Choosing Disconnect stops this until you choose Connect.
- A popup at the bottom of the screen when the headphones connect, with their battery
  (⋮ → **Show popup when connected** turns it off)
- Battery level in the menu bar and panel
- Noise control: Noise Cancelling, Ambient Sound (level, focus on voice), Off, with a distinct beep per mode
- Equalizer screen with a graph of the curve and Clear Bass, plus preset list
- Multipoint: the Playing on row opens your paired devices; switch which one plays, connect or
  disconnect (right-click)

## Product photo

The panel shows `Resources/headphones-cutout.png`, Sony's WH-CH720N product photo with a transparent
background. The popup and the app icon use `Resources/headphones.png`, the same headphones on Sony's gray.
The photos are Sony's; this project is not affiliated with Sony.

## Debugging

- ⋮ → **Show protocol log** shows the raw bytes sent and received (also printed to the terminal).
- `swift run SonyHeadphones --snapshot out.png [eq|ambient|popup]` renders the panel (or a detail screen,
  or the popup) with sample data to a PNG. Add `link=failed`, `link=bluetoothOff` etc. for the
  not-connected states.
- `swift run SonyHeadphones --demo-popup` shows the connect popup on screen for a few seconds.
