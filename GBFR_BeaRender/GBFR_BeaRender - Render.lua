-- @description GBFR BeaRender - Render (global shortcut)
-- @author GBFR
-- @version 1.0.1
-- @changelog
--   1.0.1 Renamed to "GBFR_BeaRender - ..." in the action list
-- @about
--   Assign a shortcut to this script (e.g. a key of your choice) in the Actions list, Main section.
--   Works while the GBFR BeaRender window is open.
local r = reaper
local SECTION = "GBFR_BeaRender"
if r.GetExtState(SECTION, "running") ~= "1" then
  r.ShowMessageBox("Open GBFR_BeaRender.lua first.", "GBFR BeaRender", 0)
  return
end
r.SetExtState(SECTION, "cmd", "render", false)
r.defer(function() end) -- no undo point
