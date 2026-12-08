# GBFR BeaRender

**Offline FX rendering for REAPER.** Select items, build a plugin chain, press **Render**: every item gets a new take with the chain printed into it. Your original stays untouched.

![BeaRender](images/screenshot.png)

Version 1.0.17 · by GBFR

---

## Install

1. In REAPER install **ReaImGui** from *Extensions > ReaPack > Browse packages*, then restart REAPER.
2. *Extensions > ReaPack > Import repositories...* and paste:
   `https://github.com/GabrieleFraternali/GBFR-ReaScripts/raw/main/index.xml`
3. *Extensions > ReaPack > Browse packages*, find **GBFR_BeaRender**, right-click > *Install*, then *Apply*.

Run the script from the Actions list (`GBFR_BeaRender`). To update later: *Extensions > ReaPack > Synchronize packages*.

---

## Your first render

1. **Select** one or more items.
2. **Add plugins** to *Current FX* (or load a saved chain).
3. Press **Preview** to listen while you tweak.
4. Press **Render**. The result is a new take; Ctrl+Z undoes it in one step.

---

## The window

![The window, numbered](images/window_numbered.png)

1. **Selection:** how many items will be processed.
2. **Plugin list:** click to open a plugin, drag to reorder, Alt+click to remove. The dice randomizes its parameters.
3. **FX / Save chain / FX window:** turn the whole chain off for A/B, save it, or open REAPER's FX window.
4. **Sliders:** *Handles* (extra audio before and after, for later edits), *Tail* (reverb and delay tails), *Repeat* (render of the render), *Chaos* (parameters move a little on each repeat).
5. **Process / Mode / Playlist:** each item on its own or a whole folder; normal or reverse + tail; new take or keep the source.
6. **Name / Normalize / Result:** the new take's name, peak or loudness target, and where the result goes (new take, new item, new track).
7. **Channels:** stereo, downmix, or only the left or right channel.
8. **Preview and Render.** Ctrl+Space previews, Enter renders.

---

## Repeat and Chaos

![Repeat](images/repeat.png)

*Repeat* runs the chain again on its own result, up to 20 times. With **Chaos**, every pass after the first moves the plugin parameters a little, so each repeat sounds different. Right-click the zigzag symbol on a plugin to choose which of its parameters can move.

---

## Folder items

![Folder](images/folder.png)

With **Process = Folder** and a folder item selected (for example an NVK folder item), the whole folder is mixed down first and the chain works on that mix. The result is one item on a new track after the folder. *Result* can leave the folder as it is, or mute it.

---

## Chains and quick slots

![FX Chains](images/tab_chains.png)

Save a chain and it appears in **FX Chains**, together with every `.RfxChain` in REAPER's FXChains folder. The five round **slots** next to *History* keep your favourite chains one click away. **History** remembers the chains you rendered with.

---

## Toolbar icons

![Toolbar icons](images/toolbar.png)

Bear icons for the main window and the four helper actions (Preview, Render, Previous clip, Next clip). With ReaPack they are installed for you; add a button to a toolbar (*right-click the toolbar > Customize toolbar > Add*), pick the script and choose the icon.

---

## Settings

![Settings](images/settings.png)

Theme (Midnight, Dark, Light), accent colour, zoom, font, and a few options such as keeping the original take clean or levelling every repeat.

---

## More

- [Full reference](docs/REFERENCE.md): all options, shortcuts, chains, troubleshooting.
- Bugs and ideas: [open an issue](https://github.com/GabrieleFraternali/GBFR-ReaScripts/issues) and say the version (shown in the header), your OS, the plugin and the steps.

## License

All rights reserved. See the [LICENSE](../LICENSE) of the repository. You are welcome to install and use the script for your own work; copying, modifying or redistributing it (or any part of it) needs my written permission.
