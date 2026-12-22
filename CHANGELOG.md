# Changelog

## 1.5 (not released yet)

New:

- Keyboard shortcuts for the noise modes that work in any app: Control-Option-Command with 1, 2
  or 3 for a mode, or N for the next one. Turn them on under ⋮ → Keyboard shortcuts.
- A warning when the battery reaches 20%, and again at 10%.
- The panel says when a newer version is out, and offers once to open the app at login.
- VoiceOver says which noise mode, preset and playing device are selected, and can adjust the
  equalizer.
- Devices has a Disconnect button for the device that isn't playing. It took a right-click before.

Changed:

- No more cut-off text: headphone and device names, the reason the headphones aren't connected,
  "Auto power off", the earbuds' batteries and the notification all fit, whatever the model.
- Switches, the ambient level slider and the options in Settings have the app's own colors, so
  it's easy to see what is on.
- The ⋮ button is upright and easier to hit. Its menu is in groups and shows the app's version.
- The equalizer's labels sit exactly under their points.
- The panel opens on its main screen again after being closed.
- The menu bar icon keeps its width when the noise mode changes, so nothing beside it shifts.
- The panel works without a mouse: with macOS's Keyboard navigation on, Tab, Space and the arrow
  keys reach every row, button and switch.
- The protocol log has a Copy button, and leaves out the names you gave your devices and their
  addresses.

Fixed:

- Changing the noise mode a few times in a row: the headphones' late report of an earlier change
  could undo the newest one for a moment, and "next mode" could pick the same mode twice.
- The "Not connected" notification showed the last battery level as if it were current.
- Changing the ambient level and switching to another mode right after brought the old level back.
- After closing the panel with Escape or the icon, typing went nowhere until you clicked the window
  you were in.
- Commands are numbered the way the headphones expect. Models stricter than the WH-CH720N may
  have ignored changes before.
- A command the headphones don't confirm is sent again. If a change still doesn't get through,
  the panel goes back to showing what is really set.
- Unknown models and speakers are no longer taken for another model: LinkBuds Speaker showed as
  LinkBuds S.
- A product picture that couldn't be downloaded is tried again.
- Switching Bluetooth on or off shows at once.
- Building the app yourself works with Apple's older tools too (tested from Swift 6.0).

## 1.4 (18 December 2026)

- Set the equalizer by hand: drag each band, and Clear Bass, up or down on the curve. The curve
  is saved under your headphones' Manual preset when a fixed preset was on, or under the Custom
  preset you're editing, as Sony's app does. Offered on models whose equalizer can be customised.

## 1.3.1 (18 December 2026)

- Older models (WH-1000XM4, WF-1000XM3 and earlier): auto power off and pause when taken off
  are now saved with the same command a working WH-1000XM4 app uses. Before, changing them
  could do nothing on these models.
- Auto power off: "Off" and "When taken off" are sent the way Gadgetbridge sends them, on all
  models.

## 1.3 (17 December 2026)

- Settings screen, opened from the main panel, with the headphones' own settings where the
  model has them: auto power off, pause when taken off, DSEE, and sound quality or stable
  connection. Works with older and newer models.
- README: the build-from-source commands paste correctly into Terminal, and there's a fix for
  the Command Line Tools "PlatformPath" error.

## 1.2 (17 December 2026)

- The app is now called Sony Headphone Control. Settings and the Bluetooth permission carry over.

## 1.1 (17 December 2026)

- Works with the Sony headphones and earbuds that Sony | Sound Connect supports, not only the
  WH-CH720N. The app asks the headphones which features they have and shows only those:
  one battery or left, right and case; the noise modes the model has; its own equalizer presets
  and bands; multipoint.
- Each model's official picture, downloaded from Sony's image server the first time it connects.
- New app icon. Sony's product photos are no longer part of the app.
- The equalizer curve and Clear Bass are read in the order the headphones report them.

## 1.0 (16 December 2026)

- First release, for the WH-CH720N: battery in the menu bar, noise cancelling, ambient sound
  level and Focus on Voice, equalizer presets, multipoint, automatic connecting and a
  notification when the headphones connect.
