-- @description GBFR BeaRender - Previous Clip (global shortcut)
-- @author GBFR
-- @version 1.0.0
-- @about
--   Previous clip during the Preview, from any window. Assign a shortcut to this script
--   (for example a key of your choice) in the Actions list, Main section.
--   Works while the GBFR BeaRender window is open and a Preview with several clips is playing.
local r = reaper
local SECTION = "GBFR_BeaRender"
if r.GetExtState(SECTION, "running") ~= "1" then
  r.ShowMessageBox("Open GBFR_BeaRender.lua first.", "GBFR BeaRender", 0)
  return
end
r.SetExtState(SECTION, "cmd", "prev", false)
r.defer(function() end) -- no undo point
