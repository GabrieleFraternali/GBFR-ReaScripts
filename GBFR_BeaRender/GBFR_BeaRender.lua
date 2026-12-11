-- @description GBFR_BeaRender
-- @author GBFR
-- @version 1.1.14
-- @changelog
--   1.1.14 Chaos parameter picker: the row lights up under the mouse and only the LED reacts to the click, names of parameters that stay still are darker, the title counts only the parameters you can see. The greyed-out Render button no longer shows a light line on top. New guide pictures
--   1.1.13 Lists and menus now use the look of the script: History (Variations with a round play button), FX Chains (smaller cards, 2 or 3 columns when the window is wide), the Chaos parameter picker (round LEDs, no MIDI, Wet and Delta can be switched on), the right-click menus and the buttons, switches and fields in Settings. The scroll bars of the lists can be dragged with the mouse
--   1.1.12 Right-click menu on the header: Dock, Layout, Settings and Close. Reset window size in Settings. Compact layout: bigger plugin cards and a new order of the menus when the window is narrow
--   1.1.11 New Compact layout for small spaces (Settings > Layout, or the square button in the header). Plugins in columns, the window remembers its size in each layout, Dock and Undock with a right-click on the header, sharper window frame, clearer knobs in the Light theme
--   1.1.10 Two new scripts for global shortcuts: Listen Next Variation and Listen Previous Variation
--   1.1.9 Cancel during a folder mix now says Render cancelled instead of an error
--   1.1.8 Cancel in REAPER's render window now stops the whole job and leaves the project as it was
--   1.1.7 History now has two lists, Variations and Chains: play each version of the last render, click it to load its plugins, right-click to save it
--   1.1.6 Process menu: Clip by clip says that with a folder item only the child clips are rendered; shorter description for Folder
--   1.1.5 Reset (and right-click on Result) now goes to New item right, which is also the default on a new install
--   1.1.4 Result > New track with a folder item selected now makes a copy of the whole folder for each version; new tracks under the last child stay inside the folder; New item right is the first entry of the Result menu
--   1.1.3 New: Variations work with Process > Folder (one mix, the versions in a row); with a folder item selected, New item right and At edit cursor keep the distances between the child clips, and the one that starts first goes on the marker. Render and Preview are greyed out when they cannot start; Render shows Repeat also with nothing selected
--   1.1.2 Settings: the Back button is no longer cut by the bottom edge of the window
--   1.1.1 Settings: Appearance (theme and colour) comes first, "Accent" is now "Color"; the Render button no longer shows an item count when nothing is selected
--   1.1.0 New: Variations (several different renders from the original, each with its own Chaos; takes the place of the Playlist menu, now Settings > Use the new take); Result > At edit cursor; new items in a row keep a gap and snap to project markers; Reset button for the render controls; Render and Preview show Repeat and the item count; settings reordered. Fixed: one Ctrl+Z undoes a render with Chaos; Preview with Process > Folder works with only the folder item selected
--   1.0.18 Preview no longer stays in the undo history (Ctrl+Z skips it, plugin changes made while previewing can still be undone); preview copies are named BR_PREVIEW; plugins left offline by Ctrl+Z come back online when you use the window
--   1.0.17 Back to the look of 1.0.15 (title and spacing of 1.0.16 undone)
--   1.0.15 Preview with Process > Folder: the folder track plays as it is (its plugins too) through a temporary send
--   1.0.14 Preview works with Process > Folder
--   1.0.13 Process: Clip by clip and Folder only (Selection removed for now)
--   1.0.12 Process: Selection is back
--   1.0.11 Process: Selection removed
--   1.0.10 Process > Folder: Result is New track or New track + mute (mutes the folder)
--   1.0.9 Process > Folder: a single result item, Result fixed to New track, no time selection variant
--   1.0.8 Reverse works with Process > Folder (message clarified)
--   1.0.7 Process > Folder: mixes a folder item (or the selected tracks over the time selection) down and processes the mix; Result is back to four choices
--   1.0.6 Folder mix before processing
--   1.0.5 Folder items (NVK): selecting one renders its children
--   1.0.4 The dice and Chaos now move the gain of EQ bands (Gain-Band 2, Low Shelf Gain...); the overall gain stays untouched
--   1.0.3 The dice and Chaos also skip plugin display options (OpenGL, animation, active, show ...)
--   1.0.2 Scrollbar no longer covers the plugin rows; History arrow moved; the dice and Chaos leave plugin window settings (background, zoom, theme...) alone
--   1.0.1 Helper scripts renamed to "GBFR_BeaRender - Render" etc. in the action list; toolbar icons added
--   1.0.0 First release
-- @provides
--   [main] GBFR_BeaRender - Preview.lua
--   [main] GBFR_BeaRender - Render.lua
--   [main] GBFR_BeaRender - Next Clip.lua
--   [main] GBFR_BeaRender - Previous Clip.lua
--   [main] GBFR_BeaRender - Listen Next Variation.lua
--   [main] GBFR_BeaRender - Listen Previous Variation.lua
--   [nomain] BeaRender/*.lua
--   [nomain] BeaRender/img/*.png
--   [nomain] BeaRender/fonts/*
-- @about
--   Offline FX processing window for REAPER: prints a plugin chain into new takes.
--   Requires ReaImGui (install it from ReaPack).
--   - Plugins live on a visible "BEARENDER" track at the top of the project
--     (created only if missing). When the window closes they go OFFLINE (zero CPU).
--   - CURRENT FX: the chain RENDER prints. "+ Add" opens REAPER's FX browser.
--     Click = open, Shift+click = bypass, Alt+click = remove,
--     Drag = reorder, Ctrl+drag (Cmd on macOS) = copy. Ctrl+Z / Ctrl+Shift+Z undo/redo.
--   - FX CHAINS: every .RfxChain in REAPER's FXChains folder, with search.
--     Click = load, Ctrl+click = append, Shift+click = plugins only.
--     "Save chain" writes FXChains/GBFR BeaRender/<name>.RfxChain; saved with settings
--     it becomes a template (T) that also restores handles, tail, mode and options.
--   - PREVIEW (Ctrl+Space): selected items through the chain, looped and soloed.
--   - RENDER (Enter): one new take per item. Repeat renders N times keeping first and last take.
--     Variations makes N different renders from the original, each with its own Chaos.
--   - Clip by clip / Folder, Normal / Reverse + tail, Handles, Tail.
--   - Dock / Undock: right-click the header, or drag the header onto a dock. Standard or Compact layout (Settings). Widen the window to scale the interface.
--   - Custom logo: a square PNG named "GBFR_BeaRender_logo.png" next to this script.
--   Helper scripts for global shortcuts: Preview, Render, Next Clip, Previous Clip,
--   Listen Next Variation, Listen Previous Variation.
--   Files: this script + the folder "BeaRender" (modules) next to it.

---------------------------------------------------------------------------
-- Loader: the script is split in modules (folder "BeaRender" next to this file).
-- They run in order in one shared environment, so they see each other's names.
---------------------------------------------------------------------------
local _, scriptPath = reaper.get_action_context()
local DIR = (scriptPath or ""):match("^(.*[/\\])") or ""
local MODULES = { "core", "params", "render", "preview", "chain", "tips", "gui_base", "sprites", "gui_parts", "gui_window", "main_loop" }
local ENV = setmetatable({ SCRIPT_DIR = DIR }, { __index = _G })
for _, name in ipairs(MODULES) do
  local path = DIR .. "BeaRender" .. package.config:sub(1, 1) .. name .. ".lua"
  local chunk, err = loadfile(path, "t", ENV)
  if not chunk then
    reaper.MB("GBFR BeaRender: a file is missing or damaged:\n" .. path .. "\n\n" .. tostring(err) ..
              "\n\nCopy the whole \"BeaRender\" folder next to GBFR_BeaRender.lua.", "GBFR BeaRender", 0)
    return
  end
  if chunk() == false then return end        -- e.g. ReaImGui missing: message already shown
end
