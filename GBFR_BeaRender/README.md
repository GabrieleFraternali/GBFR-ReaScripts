# GBFR BeaRender 🐻

**A free REAPER script that prints your plugins onto your audio, once or many times in a row.**

Select a clip, add your plugins, press **Render**. If you've used AudioSuite in Pro Tools, you already know the idea. BeaRender adds three things of its own:

- **Repeat** runs the render again on its own result, up to 20 times.
- **Chaos** moves your plugin settings at random between one pass and the next.
- **Variations** gives you several different versions of the same sound in one click.

<p align="center"><img src="images/screenshot.png" alt="The BeaRender window" width="360"></p>

Version 1.1.12 · by GBFR

---

## What it does

| | |
|---|---|
| You start with | one or more items on your timeline |
| You add | your own plugins, in the BeaRender window |
| You press | **Render** |
| You get | the same sound with the effects printed in, as a new take, a new item or a new track |

Your original audio is not overwritten, and Ctrl+Z undoes the whole render in one step. **Cancel** in REAPER's render window stops the whole job and leaves your project as it was.

---

## Your first render

1. **Select** an item in REAPER.
2. Open **GBFR_BeaRender** from the Actions list.
3. Click the **+** row and pick your plugins.
4. Press **Preview** (Ctrl+Space). The item loops while you turn the knobs.
5. Press **Render** (Enter).

To choose where the render goes, use the **Result** menu:

| Result | What happens |
|---|---|
| New item right | The original stays as it is, the render appears next to it |
| Current item | The render is a new take inside the same item |
| New track | The render goes on a new track below |
| New track + mute | Same, and the original is muted |
| At edit cursor | The original stays as it is, the render starts at the edit cursor on the same track |

With **New item right** and **At edit cursor**, new items keep a small gap between them. If your project has **markers**, each new item goes on the next free one. Both can be changed in Settings (*Snap to markers*, *Gap*). BeaRender spaces the items it creates; it does not move out of the way of items already on the track.

*Tip: to move the edit cursor without losing your selection, click on the timeline ruler.*

---

## Repeat: render the render

<p align="center"><img src="images/repeat_sliders.png" alt="Repeat set to x3" width="460"></p>

Set **Repeat** to x3 and BeaRender does this in one click:

```
original  →  pass 1  →  pass 2  →  pass 3  ← this is what you get
```

Each pass goes through your plugins again, starting from the pass before. For example, a reverb gets more washed out with every pass, and a pitch shifter keeps climbing.

You keep the original and the last pass. The passes in between are deleted.

**About volume.** *Keep the level* is on by default (in Settings), so the passes don't get louder and louder. If you turn it off to let levels and feedback build up, lower your monitoring first.

---

## Chaos: random changes on each pass

Chaos works together with **Repeat** or **Variations**. With Repeat x1 and no Variations the slider turns grey, because it has nothing to change.

With Repeat:

1. **Pass 1** uses your settings exactly.
2. **Every pass after that** moves the parameters at random, around your settings.
3. **At the end** your plugins go back to how you left them.

The **Chaos** slider decides how far the parameters can move. Low values give small changes. High values can make the result sound completely different.

Chaos picks new random values every time you press Render.

*Preview is off while Chaos is really going to move something, because every render comes out different. With the slider grey, Preview works as usual.*

**Grey buttons.** Preview and Render are grey when nothing is selected. Render is also grey when Variations is on and Chaos is at zero, or switched off on every plugin. Hover the button to read why.

### The dice: randomize by hand

Each plugin in the list has a **dice** 🎲. Click it and that plugin's settings change right away, so you can listen with Preview (with Chaos at 0), keep what you like and tweak the rest.

- With Chaos at 0, the dice can move each parameter anywhere.
- With Chaos above 0, it stays within that amount of your current settings.
- Ctrl+Z brings the previous settings back.

### Choose what is allowed to change

Maybe you want the reverb size to move but not the pre-delay. **Right-click the dice** or the **zigzag symbol** next to a plugin to open its parameter list.

<p align="center"><img src="images/chaos_params.png" alt="Choosing which parameters can move" width="320"></p>

- Tick the parameters that can move, untick the ones that must stay.
- Use **Search parameters** to find one quickly.
- **All** and **None** act on what the search shows.
- **Default** goes back to the starting choice.

The dice and Chaos share this list. By default, things like mix, output level, bypass and the look of the plugin window are left alone.

A **left click** on the zigzag symbol switches Chaos off for that plugin altogether.

---

## Variations: several versions in one click

Press **+** on the **Variations** counter and raise **Chaos**. If Chaos is still at zero, the slider asks you to raise it.

<p align="center"><img src="images/variations.png" alt="Variations set to 5, Chaos asking to be raised" width="460"></p>

```
original  →  variation 1
original  →  variation 2
original  →  variation 3
```

Every variation starts from the original and gets its own random settings. The **Result** menu decides where they go:

| Result | Where the variations go |
|---|---|
| Current item | One take for each variation, inside the same item |
| New item right / At edit cursor | One item for each variation, in a row |
| New track / New track + mute | One new track for each variation |

Repeat and Variations are different things. **Repeat** says how many times the FX run on the same sound; **Variations** says how many versions you get. Variations 3 with Repeat x2 gives you three versions, each rendered twice in a row.

Variations need Chaos above 0. With Process > Folder the folder is mixed down once and its versions sit in a row on the new track. With Process > Clip on a selected folder item, the child clips of each version keep the same distance from each other, and Result > New track makes a copy of the whole folder for each version.

### Find the variation you like

<p align="center"><img src="images/history_variations.png" alt="History, Variations list" width="401"></p>

Open **History**: it starts on **Variations**, with one row for each version of your last render.

- **▶** selects that version in the timeline, plays only it and stops at the end. Click again to stop earlier. With *Current item*, it also makes that take the active one.
- **Click the name** to load the plugins with the settings of that version, and its render controls. With Repeat above 1 you get the settings of the last pass.
- **Right-click** to keep it: *Save as chain* or *Save in slot*.

The list is temporary: the next render with Variations replaces it, and closing BeaRender empties it. Save what you like.

**From the keyboard:** give a shortcut to `GBFR_BeaRender - Listen Next Variation` and `GBFR_BeaRender - Listen Previous Variation` in REAPER's action list, and you can go through the versions without opening History. They only play: nothing is rendered.

---

## The window, part by part

### Header

<p align="center"><img src="images/part_header.png" alt="Header" width="480"></p>

It shows how many items are selected, so you know what the next render will process. On the right: **Reset** puts the render controls back to their starting values (click twice; your plugins are not touched, and Result goes to *New item right*), the square button switches between the **Standard** and the **Compact** layout, the gear opens **Settings**, **X** closes it. Right-click the header for a small menu: **Dock** (or Undock) the window inside REAPER, switch **Layout**, open **Settings**, **Close**. You can also drag the header onto a dock.

<p align="center"><img src="images/header_menu.png" alt="Right-click on the header" width="480"></p>

### Tabs, slots and History

<p align="center"><img src="images/part_tabs.png" alt="Tabs, slots and History" width="480"></p>

- **Current FX** is the chain that Render will print. **FX Chains** lists your saved chains.
- **Slots 1 to 5** keep your favourite chains one click away. Click an empty slot to save the current chain there, click a full one to load it.
- **History** has two lists: the **Variations** of your last render and the **Chains** you already rendered with (see [Find the variation you like](#find-the-variation-you-like)).

### A plugin row

<p align="center"><img src="images/part_plugin.png" alt="A plugin row" width="480"></p>

From left to right:

| Control | What it does |
|---|---|
| Number | Position in the chain |
| Green dot | Turns this plugin on or off |
| Ring | Dry/wet of this plugin. Drag it, double-click to go back to 100% |
| Dice | Randomizes this plugin now. Right-click to choose the parameters |
| Zigzag | Includes this plugin in Chaos, or leaves it alone. Right-click to choose the parameters |
| Name | Click to open the plugin, drag to reorder, Alt+click to remove |

The dashed **+** card adds a plugin. With several plugins they sit in columns (2 to 4, depending on the width of the window); drag a card to reorder it, Ctrl+drag to copy it.

### Chain buttons

<p align="center"><img src="images/part_buttons.png" alt="Chain buttons" width="480"></p>

- **FX ⏻** switches the whole chain off, to compare with the dry sound in Preview.
- **Save chain** stores the chain so you can load it again.
- **FX window** opens REAPER's own FX chain window.

### The four sliders

<p align="center"><img src="images/part_sliders.png" alt="Handles, Tail, Repeat and Chaos" width="480"></p>

| Slider | What it does |
|---|---|
| Handles | Renders some extra audio before and after the item, so you can still stretch its edges later |
| Tail | Leaves room for reverb and delay tails. **Auto** keeps going until the sound fades below -60 dB |
| Repeat | How many times the render runs on its own result (x1 to x20) |
| Chaos | How far the parameters can move. Grey when it has no effect (Repeat x1 and no Variations) |

Drag to change a value, Ctrl+click to type it, right-click to reset it.

### The menus and the Variations counter

<p align="center"><img src="images/part_tiles.png" alt="Process, Mode, Variations, Name, Normalize and Result" width="480"></p>

| Control | Choices |
|---|---|
| Process | Clip by clip (with a folder item, only its child clips), or a whole folder mixed down |
| Mode | Normal, or Reverse + tail, where the tail comes *before* the sound (needs a manual Tail) |
| Variations | Off, or how many different versions to render (Shift+click moves by 5, right-click turns it off) |
| Name | How the new take is named |
| Normalize | Off, peak (0, -1, -3 dB) or loudness (-16, -23 LUFS) |
| Result | New item right, Current item, New track, New track + mute, At edit cursor |

### Channels

<p align="center"><img src="images/part_channels.png" alt="Stereo, DownMix, Mono L, Mono R" width="480"></p>

**Stereo** keeps the channels as they are. **DownMix** sums left and right into mono. **Mono L** and **Mono R** keep only that side.

### Preview and Render

<p align="center"><img src="images/part_render.png" alt="Preview and Render" width="480"></p>

**Preview** (Ctrl+Space) loops the selected items through your chain. **Render** (Enter) prints it. The small tags on the buttons show the Repeat value and how many items will be processed. If you assign your own shortcuts to the helper scripts, the window shows those instead.

---

## Install

1. In REAPER, install **ReaImGui** from *Extensions > ReaPack > Browse packages*, then restart REAPER.
2. Go to *Extensions > ReaPack > Import repositories...* and paste:
   ```
   https://github.com/GabrieleFraternali/GBFR-ReaScripts/raw/main/index.xml
   ```
3. Go to *Extensions > ReaPack > Browse packages*, find **GBFR_BeaRender**, right-click it, choose *Install*, then *Apply*.

Run it from the Actions list. To update later: *Extensions > ReaPack > Synchronize packages*.

---

## More things it can do

### Folder items

<p align="center"><img src="images/folder.png" alt="Process set to Folder" width="480"></p>

With **Process** on *Clip by clip*, selecting a folder item renders only its child clips: the folder item itself is left alone. The clips keep the same distance from each other with *New item right* and *At edit cursor*, and *New track* makes a copy of the whole folder.

To work on the folder as one sound, set **Process** to *Folder* and select a folder item (for example an NVK folder item). The whole folder is mixed down first, then your plugins work on that mix. You get one item on a new track, or one per version, in a row, if Variations is on.

### Save your favourite chains

<p align="center"><img src="images/tab_chains.png" alt="FX Chains tab" width="420"></p>

Saved chains appear in **FX Chains**. The five round **slots** keep your favourites one click away, and **History > Chains** remembers the chains you rendered with.

<p align="center"><img src="images/history_chains.png" alt="History, Chains list" width="401"></p>

### Toolbar icons

<table align="center">
<tr>
<td align="center"><img src="images/icon_main.png" alt="Main window icon" width="48"></td>
<td align="center"><img src="images/icon_preview.png" alt="Preview icon" width="48"></td>
<td align="center"><img src="images/icon_render.png" alt="Render icon" width="48"></td>
<td align="center"><img src="images/icon_previous.png" alt="Previous clip icon" width="48"></td>
<td align="center"><img src="images/icon_next.png" alt="Next clip icon" width="48"></td>
</tr>
<tr>
<td align="center">Main window</td>
<td align="center">Preview</td>
<td align="center">Render</td>
<td align="center">Previous clip</td>
<td align="center">Next clip</td>
</tr>
</table>

Bear icons for the main window and for the Preview, Render and clip actions. Right-click a toolbar, choose *Customize toolbar*, add the script and pick its icon.

### Compact layout

<p align="center"><img src="images/compact.png" alt="The Compact layout" width="480"></p>

For small spaces. Press the square button in the header (or choose *Settings > Layout*) to switch between **Standard** and **Compact**. BeaRender always starts in Standard; the choice is remembered. Everything works the same, with less room:

- The header is slimmer, and the number of selected items sits next to the FX button.
- The menus have shorter names (Proc, Norm, Res, Var) and the four channel choices are a column on the right when the window is narrow. In two columns the order is Process | Name, Mode | Normalize, Variations | Result.
- The plugins are small cards, two or three in a row. The window can be shrunk down to a single row of plugins; drag its bottom edge to see more.
- The window remembers its size in each layout, so switching back and forth keeps both as you left them.

### Settings

<p align="center"><img src="images/settings.png" alt="Settings: look" width="250"> <img src="images/settings_2.png" alt="Settings: render options" width="250"> <img src="images/settings_3.png" alt="Settings: preview, help and reset" width="250"></p>

The look first (theme, colour, zoom, layout and font), then the render options (use the new take, snap to markers, gap, keep the level and more), Preview and tooltips.

---

## Help

- [Full reference](docs/REFERENCE.md) with every option and shortcut.
- Found a bug or have an idea? [Open an issue](https://github.com/GabrieleFraternali/GBFR-ReaScripts/issues) with the version number, your OS, the plugin and the steps.

## License

All rights reserved. See the [LICENSE](../LICENSE) of the repository. You are welcome to install and use the script for your own work. Copying, modifying or redistributing it needs my written permission.
