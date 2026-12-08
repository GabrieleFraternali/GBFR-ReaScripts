-- @description GBFR BeaRender - Listen Previous Variation (global shortcut)
-- @author GBFR
-- @version 1.0.0
-- @about
--   Play the previous variation of the last render, from any window. It does not render anything.
--   Assign a shortcut to this script in the Actions list, Main section.
--   Works while the GBFR BeaRender window is open, after a render with Variations.
local r = reaper
local SECTION = "GBFR_BeaRender"
if r.GetExtState(SECTION, "running") ~= "1" then
  r.ShowMessageBox("Open GBFR_BeaRender.lua first.", "GBFR BeaRender", 0)
  return
end
r.SetExtState(SECTION, "cmd", "vari_prev", false)
r.defer(function() end) -- no undo point
