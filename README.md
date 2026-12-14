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
- Equalizer presets
- Multipoint: see paired devices, switch which one plays, connect or disconnect (right-click)

## Debugging

- Gear menu → **Show protocol log** shows the raw bytes sent and received (also printed to the terminal).
- `swift run SonyHeadphones --snapshot out.png [dark]` renders the panel with sample data to a PNG.
