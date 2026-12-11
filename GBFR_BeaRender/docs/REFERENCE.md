# GBFR BeaRender: full reference

This is the long version. For a quick visual introduction see the [README](../README.md).

Offline FX rendering for REAPER. Select the items, build a plugin chain, press **RENDER**: every item gets a new take (or a new item, or a new track) with the chain printed into it. Handles, tails, normalize, repeat, channel modes and Variations are built in.

Version 1.1.14 · by GBFR

<p align="center"><img src="../images/screenshot.png" alt="GBFR BeaRender" width="360"></p>

## Requirements

- REAPER 6.x or newer
- **ReaImGui** 0.10 or newer (from ReaPack)
- Optional: **js_ReaScriptAPI** (ReaPack), so the script can calibrate its text alignment on its own. Without it everything works; the fine text centring may be off by a pixel.

## Install

**With ReaPack (recommended, it also updates the script):**

1. Install **ReaImGui** from ReaPack: *Extensions > ReaPack > Browse packages > ReaImGui*. Restart REAPER.
2. *Extensions > ReaPack > Import repositories...* and paste:
   `https://github.com/GabrieleFraternali/GBFR-ReaScripts/raw/main/index.xml`
3. *Extensions > ReaPack > Browse packages*, search **GBFR_BeaRender**, right-click it > *Install*, then *Apply*.
4. Open the Action list, find **GBFR_BeaRender** and run it. The six helper scripts (Preview, Render, Next Clip, Previous Clip, Listen Next Variation, Listen Previous Variation) are installed too, for global shortcuts.

To update later: *Extensions > ReaPack > Synchronize packages*.

**By hand:**

1. Install **ReaImGui** as above.
2. Download this repository (green **Code** button > *Download ZIP*) and unzip it.
3. Copy these into the **same folder** (any folder, for example REAPER's `Scripts`): `GBFR_BeaRender.lua`, the folder `BeaRender` (do not rename or split it), and the six helper scripts.
4. In REAPER: *Actions > Show action list > New action > Load ReaScript...* and pick `GBFR_BeaRender.lua`. Do the same for the helper scripts if you want global shortcuts.

The first launch creates a track called **BEARENDER** at the top of the project. The plugins of the chain live there. When the window closes they go offline (zero CPU).

## How it works

1. Select the items you want to process.
2. **Current FX**: click the **+** row and add plugins, or load a saved chain from **FX Chains**.
3. Set the options: four sliders (Handles, Tail, Repeat, Chaos), the Variations counter, five dropdown tiles (Process, Mode, Name, Normalize, Result) and the Channels strip.
4. **Preview** to listen, **RENDER** to print.

Your original take stays untouched. Ctrl+Z (Cmd+Z on macOS) undoes a whole render in one step.

Pressing **Cancel** in REAPER's render window (then OK on REAPER's message) stops every remaining clip, pass and variation, and the project goes back as it was before. The same happens if a render fails.

## Options

**Render**
- *Process*: Clip by clip (each item on its own) or Folder (see below).
- *Folder* (Process): with a folder item selected (for example an NVK folder item) the whole folder is mixed down first (REAPER's own stereo post-fader stem render) and the plugins work on that mix. The result is one item on a new track after the folder (with Variations, one per version, in a row); the folder and its children stay as they were, and Result offers New track or New track + mute (the folder is muted). Normally, with a folder item selected, BeaRender renders its children and ignores the folder item itself.
- *Mode*: Normal, or Reverse + tail (reverse, process, reverse again: the tail plays before the sound; needs a manual Tail).
- *Variations*: Off, or 1 to 99 independent renders, each from the original and each with its own Chaos on every pass. Needs Chaos above 0. Results: one take each (Current item), one item each in a row (New item right, At edit cursor), one track each (New track). One Ctrl+Z removes them all. With Folder: the folder is mixed down once and its versions sit in a row on the new track (Gap and markers apply). Folder item selected with Process > Clip: with New item right and At edit cursor the child clips move as one block and keep their distances; with New track you get a copy of the whole folder (tracks, settings and folder item) for each version. Click - / +, Shift+click moves by 5, right-click turns it off.
- *Name*: Name [Chain] / Name_01 / Name [Chain] 01.
- *Result*: New item right / Current item (new take) / New track (below the source track) / New track + mute original / At edit cursor (same track, from the edit cursor).
- *Placement* (New item right, At edit cursor): new items are separated by *Gap* (0 to 2 s, default 0.5). With *Snap to markers* on (default) each one goes on the next free project marker; regions are ignored, and with no marker left they follow each other. With several tracks, At edit cursor keeps results of the same number aligned. Items already on the track are not avoided.

**Channels** (strip under the tiles)
- *Stereo*: the render keeps its channels.
- *DownMix*: left and right are summed into one mono channel.
- *Mono L* / *Mono R*: only that channel is kept, as one mono channel. The plugins see that channel as dual mono.
- Right-click the strip to go back to Stereo.

**Time**
- *Handles*: extra audio rendered before and after each item, so you can still extend it after rendering.
- *Tail*: extends the end of the item for reverb and delay tails. **Auto** renders until the sound fades below -60 dB.

**Output**
- *Repeat*: render of the render, N passes (x1 to x20); only the source and the last take are kept.
- *Keep the level* (Settings, on by default): with Repeat, if Normalize is on every pass is normalized to the Normalize target; with Normalize Off every pass is brought back to the level of the first pass. Switch it off to let levels and feedback build up, and lower your monitoring first.
- *Normalize*: peak 0 / -1 / -3 dB or loudness -16 / -23 LUFS. The measure is made by REAPER; if your REAPER cannot do it, the LUFS targets need the SWS extension. Normalize is the last step of every render, after the channel mode.
- *Chaos*: with Repeat above 1, pass 1 uses your settings and every later pass moves the parameters a bit around them; with Variations every pass is moved. With Repeat x1 and no Variations the slider is grey (no effect on Render, it still sets the dice amount). The plugins go back to your settings at the end. The zigzag symbol on each plugin row switches Chaos on or off for that plugin. **Right-click the zigzag symbol** (or the dice) to choose which parameters of that plugin move: a panel lists them with a search box. The choice belongs to each plugin instance and is saved with chains, slots and history.

**Item volume.** In Clip by clip / Normal mode, the item volume is the input level of the chain, as in Preview. After the render the item goes back to 0 dB.

**Layouts.** *Standard* is the full window. *Compact* is made for small spaces: smaller header, the controls in fewer rows, shorter names on the tiles. Switch with the square button in the header or in Settings > Layout. The window remembers its size in each layout. The plugins sit in 2 to 4 columns, depending on the width.

**Dock.** Right-click the header and choose Dock or Undock, or drag the header onto a REAPER dock.

**Small window.** Everything under the title scrolls when the window (or the docker) is too small, in every tab and in Settings.

## Shortcuts

Shortcuts work while the BeaRender window has focus. On macOS read **Cmd** for Ctrl and **Opt** for Alt.

| Key | Action |
|---|---|
| Ctrl+Space | Start / stop Preview |
| Space | Stop Preview, or REAPER play / stop |
| Enter | Render |
| Left / Right arrow | Previous / next clip while previewing |
| Ctrl+Z | Undo (also undoes a render) |
| Ctrl+Shift+Z or Ctrl+Y | Redo |
| Esc | Close the window |

**Global shortcuts (any window).** Assign your own keys to the six helper scripts in REAPER's action list: `GBFR_BeaRender - Preview`, `GBFR_BeaRender - Render`, `GBFR_BeaRender - Next Clip`, `GBFR_BeaRender - Previous Clip`, `GBFR_BeaRender - Listen Next Variation`, `GBFR_BeaRender - Listen Previous Variation`. The window tooltips show your Preview and Render keys. The two Listen scripts play the next or previous version of your last render with Variations, going round from the last to the first and skipping the ones you deleted.

### Current FX list

| Action | Result |
|---|---|
| Click a plugin | Open it |
| Shift+click | Bypass / turn on |
| Alt+click | Remove |
| Drag | Reorder |
| Ctrl+drag | Copy |
| Drag out of the list | Remove |
| Click the square on the left | Bypass this plugin |
| Dry/wet knob: drag | Change wet (Shift = fine) |
| Dry/wet knob: double-click or right-click | Back to 100 % |
| Chaos symbol: click | Chaos on / off for this plugin |
| Chaos symbol or dice: right-click | Choose which parameters the Chaos (and the dice) move |
| Dice | Randomize the plugin's parameters (by the Chaos amount; mix, output, overall gain (the gain of an EQ band is moved), level, trim, input, ceiling, bypass and the plugin window settings such as background, theme, color scheme, UI scale or zoom are never touched) |
| **FX** switch | Turn the whole chain off for A/B in Preview |

### FX Chains and History

| Action | Result |
|---|---|
| Click a chain | Load (replaces the current one) |
| Ctrl+click | Append |
| Shift+click on a template (T) | Plugins only, no settings |
| Drag a chain onto Current FX | Insert at that position |
| Enter in the search box | Load the first match |
| Slots 1-5 (right side, next to History) | Click an empty slot: save the current chain there. Click a full one: load it. A slot you loaded or saved follows every change you make. Ctrl+click or right-click: save the current chain over it. Alt+click: empty it |
| History button | Opens two lists: *Variations* (shown first) and *Chains* |
| Variations: ▶ | Select that version of the last render in the timeline and play only it, once. Click again to stop |
| Variations: click | Load its plugins and render controls (with Repeat, as the last pass left them) |
| Variations: right-click | Save as chain, or save in slot 1-5 |
| Chains | Each chain you rendered with, once; rendering again with the same chain moves it to the top |
| Chains: click | Reload that chain and its settings |
| Chains: Ctrl+click | Reload and render again |
| Chains: right-click | Save as chain, save in slot 1-5, or remove from the history |
| Chains: Clear history | Delete the whole history (button at the bottom of the list) |

The Variations list is temporary: the next render with Variations replaces it and closing BeaRender empties it. A row whose items are no longer in the project has its ▶ greyed out.

### Sliders and fields

| Action | Result |
|---|---|
| Drag | Change the value (Shift = fine) |
| Ctrl+click | Type a value |
| Right-click | Reset to default |

## Preview

Plays the selected items through the chain, looped and soloed, while you tweak the plugins. With Repeat above 1 you hear the chain repeated, live (the *Keep the level* setting is applied only by Render). With several clips selected they play one after the other, skipping the silence between them (Settings > Preview to loop one clip at a time). With Process = Folder and a folder item selected, the folder plays as it is (children and the plugins on their tracks) through a temporary send, which is removed when the Preview stops.

Preview is off while Chaos would change the render and in Reverse + tail mode: every render would sound different or needs the audio already rendered.

Preview and Render are greyed out when nothing is selected. Render is also greyed out with Variations on and Chaos at zero or switched off on every plugin. The tooltip says why.

## Chains and templates

**Save chain** writes `FXChains/GBFR BeaRender/<name>.RfxChain`. Saved with settings it becomes a **template** (T) that also restores handles, tail, mode and the other options. The FX Chains tab lists every .RfxChain in REAPER's FXChains folder.

## Settings (gear in the header)

In this order: theme (Midnight / Dark / Light), colour, zoom, font; then *Use the new take* (Current item: the render becomes the active take; on by default), *Snap to markers*, *Gap*, *Keep the level* (with Repeat; on by default), *Keep the original take clean* (no plugins left on the source take), *Keep the whole file* (the item keeps your cut, but the whole audio file goes through the chain and stays inside the new take; Clip by clip, Normal mode only; off by default), *Several clips: one after the other*, *Show tooltips*, and **Reset all settings** (every option back to its factory value; chains, slots, history and your Chaos choices are kept).

## Reset button (header)

Click twice to put the render controls (Handles, Tail, Repeat, Chaos, Variations, the menus and Channels) back to their starting values (Result: New item right). Plugins, chains, history and settings are not touched.

## Troubleshooting

- *"A file is missing or damaged"*: the `BeaRender` folder must sit next to `GBFR_BeaRender.lua`.
- *"ReaImGui is missing"*: install it from ReaPack and restart REAPER.
- A render fails or a plugin is offline: the status line under the controls says why; plugins always go back to your settings.

Bug reports and ideas: [open an issue](https://github.com/GabrieleFraternali/GBFR-ReaScripts/issues) and say the version (shown in the header), your OS, the plugin and the exact steps.

## Credits

The rounded font is [Fredoka](https://fonts.google.com/specimen/Fredoka), under the SIL Open Font License (see `BeaRender/fonts/OFL.txt`).

## Toolbar icons

The `toolbar_icons` folder contains bear icons for a REAPER toolbar (normal, hover and active states, in 100%, 150% and 200% sizes):

- `GBFR_BeaRender` for the main window
- `GBFR_BeaRender_Render`, `GBFR_BeaRender_Preview`, `GBFR_BeaRender_Previous_Clip`, `GBFR_BeaRender_Next_Clip` for the helper scripts

1. If you installed with ReaPack, the icons are already in place (Data/toolbar_icons). By hand: copy the `toolbar_icons` folder contents into the `Data/toolbar_icons` folder of your REAPER resource path (the 150 and 200 subfolders go with it).
2. Add a button to a toolbar (right-click the toolbar > Customize toolbar > Add), choose the script action, then use "Icon/image" to pick the icon.

## License

All rights reserved. See the [LICENSE](../../LICENSE) of the repository. You are welcome to install and use the script for your own work; copying, modifying or redistributing it (or any part of it) needs my written permission.
