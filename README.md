# Sony Headphones for macOS 

A small menu bar app for Sony headphones (currently the WH-CH720N): battery level, noise control
(Noise Cancelling / Ambient Sound / Off) and EQ presets, over Bluetooth Classic (RFCOMM).

## Run

Pair the headphones in System Settings, then:

```bash
swift run
```

## Features

- Battery level in the menu bar and panel
- Noise control: Noise Cancelling, Ambient Sound (level, focus on voice), Off, with a distinct beep per mode
- Equalizer screen with a graph of the curve and Clear Bass, plus preset list
- Multipoint: see paired devices, switch which one plays, connect or disconnect (right-click)

## Product photo

The header shows `Local/headphones.png` if it exists (or `~/Library/Application Support/SonyHeadphones/headphones.png`),
otherwise a built-in drawing. `Local/` is git-ignored so product photos you add stay on your machine.

## Debugging

- Gear menu → **Show protocol log** shows the raw bytes sent and received (also printed to the terminal).
- `swift run SonyHeadphones --snapshot out.png [eq]` renders the panel (or equalizer screen) with sample data to a PNG.
