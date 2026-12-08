-- GBFR BeaRender - module "chain" (plugin list operations, FX chain library, render history; loaded by GBFR_BeaRender.lua, shared environment)
---------------------------------------------------------------------------
-- Plugin windows
---------------------------------------------------------------------------
function showPlugin(i)
  local h = findHolder()
  if not h or r.TrackFX_GetCount(h) == 0 then status = "Add a plugin with '+'" return end
  r.TrackFX_Show(h, i, 3)
end

function openChain()
  local h = getHolder(true)
  r.TrackFX_Show(h, 0, 1)
end

---------------------------------------------------------------------------
-- Plugin list operations
---------------------------------------------------------------------------
-- "+": opens REAPER's FX browser (type to search, double-click to insert).
-- The BEARENDER track is selected while the browser is open, so the plugin lands there;
-- your track selection is restored as soon as a plugin is added or the browser closes.
CMD_FX_BROWSER = 40271 -- View: Show FX browser window
browser = nil

function restoreTrackSel()
  if not browser then return end
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    r.SetMediaTrackInfo_Value(tr, "I_SELECTED", browser.sel[tostring(tr)] and 1 or 0)
  end
  browser = nil
end

function addPlugin()
  local h = getHolder(true)
  local sel = {}
  for i = 0, r.CountSelectedTracks(0) - 1 do sel[tostring(r.GetSelectedTrack(0, i))] = true end
  browser = { sel = sel, count = r.TrackFX_GetCount(h), frames = 0 }
  r.SetOnlyTrackSelected(h)
  if r.GetToggleCommandState(CMD_FX_BROWSER) ~= 1 then r.Main_OnCommand(CMD_FX_BROWSER, 0) end
  status = "Pick a plugin in the FX browser (double-click)"
end

function watchBrowser()
  if not browser then return end
  browser.frames = browser.frames + 1
  local h = findHolder()
  local c = h and r.TrackFX_GetCount(h) or 0
  if c > browser.count then
    -- plugin added: close the browser, restore selection, open the new plugin
    if r.GetToggleCommandState(CMD_FX_BROWSER) == 1 then r.Main_OnCommand(CMD_FX_BROWSER, 0) end
    restoreTrackSel()
    cfg.sel = c - 1
    r.TrackFX_Show(h, cfg.sel, 3)
    status = "Added " .. fxName(cfg.sel)
  elseif browser.frames > 5 and r.GetToggleCommandState(CMD_FX_BROWSER) == 0 then
    restoreTrackSel()
    status = ""
  end
end

-- every list edit is its own undo point (Ctrl+Z / Ctrl+Shift+Z work in REAPER and in this window)
function toggleBypass(i)
  local h = findHolder()
  if not h then return end
  local on = not r.TrackFX_GetEnabled(h, i)
  r.Undo_BeginBlock()
  r.TrackFX_SetEnabled(h, i, on)
  r.Undo_EndBlock("GBFR BeaRender: " .. (on and "enable " or "bypass ") .. fxName(i), -1)
end

-- whole chain on/off (track FX enable of BEARENDER): A/B while previewing
function chainOn()
  local h = findHolder()
  return not h or r.GetMediaTrackInfo_Value(h, "I_FXEN") ~= 0
end

function toggleChain()
  local h = getHolder(true)
  local on = r.GetMediaTrackInfo_Value(h, "I_FXEN") == 0
  local n = r.TrackFX_GetCount(h)
  r.Undo_BeginBlock()
  if on then
    -- restore each plugin's own on/off state saved when the chain was switched off
    local _, saved = r.GetSetMediaTrackInfo_String(h, "P_EXT:GBFR_AS_fxstate", "", false)
    local map = {}
    for g, v in (saved or ""):gmatch("([^=;]+)=(%d)") do map[g] = (v == "1") end
    for i = 0, n - 1 do
      local g = r.TrackFX_GetFXGUID(h, i)
      local en = map[g]
      if en == nil then en = true end
      r.TrackFX_SetEnabled(h, i, en)
    end
    r.GetSetMediaTrackInfo_String(h, "P_EXT:GBFR_AS_fxstate", "", true)
  else
    -- remember each plugin's state, then bypass every plugin so REAPER shows them off too
    local t = {}
    for i = 0, n - 1 do
      t[#t + 1] = r.TrackFX_GetFXGUID(h, i) .. "=" .. (r.TrackFX_GetEnabled(h, i) and "1" or "0")
      r.TrackFX_SetEnabled(h, i, false)
    end
    r.GetSetMediaTrackInfo_String(h, "P_EXT:GBFR_AS_fxstate", table.concat(t, ";"), true)
  end
  r.SetMediaTrackInfo_Value(h, "I_FXEN", on and 1 or 0)
  r.Undo_EndBlock("GBFR BeaRender: FX chain " .. (on and "on" or "off"), -1)
  status = on and "FX chain on" or "FX chain off (all plugins bypassed)"
end

function removePlugin(i)
  local h = findHolder()
  if not h then return end
  local nm = fxName(i)
  r.Undo_BeginBlock()
  r.TrackFX_Delete(h, i)
  r.Undo_EndBlock("GBFR BeaRender: remove " .. nm, -1)
  if cfg.sel >= i and cfg.sel > 0 then cfg.sel = cfg.sel - 1 end
  status = "Removed " .. nm
end

-- gap: insertion point 0..n ; copy = keep the original
function dropPlugin(src, gap, copy)
  local h = findHolder()
  if not h then return end
  local nm = fxName(src)
  if copy then
    r.Undo_BeginBlock()
    r.TrackFX_CopyToTrack(h, src, h, gap, false)
    r.Undo_EndBlock("GBFR BeaRender: copy " .. nm, -1)
    cfg.sel = gap
    status = "Copied " .. nm
  else
    local dest = (gap > src) and (gap - 1) or gap
    if dest == src then return end
    r.Undo_BeginBlock()
    r.TrackFX_CopyToTrack(h, src, h, dest, true)
    r.Undo_EndBlock("GBFR BeaRender: move " .. nm, -1)
    cfg.sel = dest
  end
end

CMD_UNDO, CMD_REDO = 40029, 40030
function undoRedo(redo)
  local desc = redo and r.Undo_CanRedo2(0) or r.Undo_CanUndo2(0)
  if not desc then status = redo and "Nothing to redo" or "Nothing to undo" return end
  r.Main_OnCommand(redo and CMD_REDO or CMD_UNDO, 0)
  status = (redo and "Redo: " or "Undo: ") .. desc
end

---------------------------------------------------------------------------
-- FX chain library (.RfxChain) and templates
--   Chains: any .RfxChain under REAPER's FXChains folder.
--   Templates: chains saved from BeaRender also store the BeaRender settings
--   (handles, tail, mode, process, use in playlist, repeat) in a ".gbfras" file
--   next to the chain. Loading a template restores them too.
---------------------------------------------------------------------------
SEP = package.config:sub(1, 1)
CHAIN_ROOT = r.GetResourcePath() .. SEP .. "FXChains"
SAVE_DIR = CHAIN_ROOT .. SEP .. "GBFR BeaRender"
LIB = { items = {}, scanned = false }

function scanChains()
  local out = {}
  local function walk(dir, rel, depth)
    local i = 0
    while true do
      local f = r.EnumerateFiles(dir, i)
      if not f then break end
      if f:lower():match("%.rfxchain$") then
        local path = dir .. SEP .. f
        local base = path:gsub("%.[Rr][Ff][Xx][Cc][Hh][Aa][Ii][Nn]$", "")
        out[#out + 1] = {
          name = f:gsub("%.[^.]+$", ""), folder = rel, path = path,
          template = r.file_exists(base .. ".gbfras"),
        }
      end
      i = i + 1
    end
    if depth < 3 then
      i = 0
      while true do
        local d = r.EnumerateSubdirectories(dir, i)
        if not d then break end
        walk(dir .. SEP .. d, (rel == "") and d or (rel .. "/" .. d), depth + 1)
        i = i + 1
      end
    end
  end
  walk(CHAIN_ROOT, "", 0)
  table.sort(out, function(a, b)
    if a.template ~= b.template then return a.template end
    return a.name:lower() < b.name:lower()
  end)
  LIB.items, LIB.scanned = out, true
end

function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local t = f:read("*a")
  f:close()
  return t
end

function writeFile(path, data)
  local f = io.open(path, "wb")
  if not f then return false end
  f:write(data)
  f:close()
  return true
end

-- find the <FXCHAIN ...> block in a track chunk: returns start, end line indexes
function chunkLines(chunk)
  local lines = {}
  for l in (chunk .. "\n"):gmatch("(.-)\r?\n") do lines[#lines + 1] = l end
  return lines
end

function findFxChain(lines)
  for i, l in ipairs(lines) do
    if l:match("^%s*<FXCHAIN") then
      local depth = 0
      for j = i, #lines do
        local t = lines[j]:match("^%s*(.-)%s*$")
        if t:sub(1, 1) == "<" then depth = depth + 1
        elseif t == ">" then depth = depth - 1
          if depth == 0 then return i, j end
        end
      end
    end
  end
end

-- current BEARENDER chain as .RfxChain text
function chainText(holder)
  local ok, chunk = r.GetTrackStateChunk(holder, "", false)
  if not ok or type(chunk) ~= "string" then return nil end
  local lines = chunkLines(chunk)
  local s, e = findFxChain(lines)
  if not s then return nil end
  local out, started = {}, false
  for k = s + 1, e - 1 do
    local l = lines[k]
    if not started and l:match("^%s*BYPASS") then started = true end
    if started then out[#out + 1] = l end
  end
  return table.concat(out, "\n") .. "\n"
end

SETTINGS_KEYS = { "handle", "tail", "mode", "proc", "use", "times", "variN", "vary", "norm", "nameMode", "chMode" }

-- the per-plugin Chaos switches, one digit per plugin (1 = takes part, 0 = left alone); "" when all are on
local function chaosDigits(h)
  if not h then return "" end
  local n, t, any = r.TrackFX_GetCount(h), {}, false
  for i = 0, n - 1 do
    local on = varyOn(h, i)
    t[#t + 1] = on and "1" or "0"
    if not on then any = true end
  end
  return any and table.concat(t) or ""
end

-- the parameter choices of the Chaos / dice menu, per plugin position: "index|name=1;..."
local function varyOvrText(h)
  if not h then return "" end
  local t = {}
  for i = 0, r.TrackFX_GetCount(h) - 1 do
    local m = VARYOVR[varyKey(h, i)]
    if m then for nm, v in pairs(m) do t[#t + 1] = i .. "|" .. encKey(nm) .. "=" .. (v and "1" or "0") end end
  end
  return table.concat(t, ";")
end
local function applyVaryOvr(h, text, first)
  local line = text and text:match("varyovr=([^\n]*)")
  if not line or not h then return end
  for e in line:gmatch("[^;]+") do
    local i, nm, v = e:match("^(%d+)|(.-)=(%d)$")
    i = tonumber(i)
    if i and first + i < r.TrackFX_GetCount(h) then
      local k = varyKey(h, first + i)
      VARYOVR[k] = VARYOVR[k] or {}
      VARYOVR[k][decKey(nm)] = (v == "1")
    end
  end
  saveVaryOvr()
end

-- the settings file: the numbers of SETTINGS_KEYS plus the Chaos switches
local function settingsFileText(h)
  local t = {}
  for _, k in ipairs(SETTINGS_KEYS) do t[#t + 1] = k .. "=" .. tostring(cfg[k]) end
  local c = chaosDigits(h)
  if c ~= "" then t[#t + 1] = "chaosoff=" .. c end
  local vo = varyOvrText(h)
  if vo ~= "" then t[#t + 1] = "varyovr=" .. vo end
  return table.concat(t, "\n") .. "\n"
end

-- puts the saved Chaos switches back on the plugins that were just loaded (first = index of the first one)
local function applyChaosDigits(h, text, first)
  local c = text and text:match("chaosoff=([01]+)")
  if not c or not h then return end
  for j = 1, #c do
    if c:sub(j, j) == "0" and first + j - 1 < r.TrackFX_GetCount(h) then setVaryOn(h, first + j - 1, false) end
  end
end

function saveChain()
  if pv and pv.copies then status = "Stop the Preview before saving the chain" return end
  local h = findHolder()
  if not h or r.TrackFX_GetCount(h) == 0 then status = "Nothing to save: the chain is empty" return end
  local ok, name = r.GetUserInputs("Save FX chain", 2,
    "Name,Save BeaRender settings too (y/n),extrawidth=120", chainTag() .. ",y")
  if not ok then return end
  local nm, withSet = name:match("^(.-),(.*)$")
  nm = (nm or ""):gsub('[\\/:*?"<>|]', "_"):gsub("^%s+", ""):gsub("%s+$", "")
  if nm == "" then return end
  local txt = chainText(h)
  if not txt then status = "Could not read the chain" return end
  r.RecursiveCreateDirectory(SAVE_DIR, 0)
  local base = SAVE_DIR .. SEP .. nm
  if not writeFile(base .. ".RfxChain", txt) then status = "Could not write " .. nm return end
  if (withSet or "y"):lower():sub(1, 1) ~= "n" then
    writeFile(base .. ".gbfras", settingsFileText(h))
  else
    os.remove(base .. ".gbfras")
  end
  scanChains()
  status = "Saved " .. nm
end

-- load a chain into BEARENDER: replace (default) or append; apply template settings
function loadChain(entry, append, fxOnly)
  if not append then SLOT_ACTIVE = 0 end        -- another chain: no slot follows it any more
  local h = getHolder(true)
  local rfx = readFile(entry.path)
  if not rfx then status = "Could not read " .. entry.name return end
  local nBefore = append and r.TrackFX_GetCount(h) or 0
  rfx = rfx:gsub("\r\n", "\n"):gsub("\n%s*FXID[^\n]*", "")  -- new IDs are made on load

  r.Undo_BeginBlock()
  local ok, chunk = r.GetTrackStateChunk(h, "", false)
  local lines = chunkLines(chunk)
  local s, e = findFxChain(lines)
  local insert = chunkLines(rfx)
  while #insert > 0 and insert[#insert]:match("^%s*$") do insert[#insert] = nil end
  local new = {}
  if s then
    local firstFx = e
    for k = s + 1, e - 1 do
      if lines[k]:match("^%s*BYPASS") then firstFx = k break end
    end
    for k = 1, (append and (e - 1) or (firstFx - 1)) do new[#new + 1] = lines[k] end
    for _, l in ipairs(insert) do new[#new + 1] = l end
    for k = e, #lines do new[#new + 1] = lines[k] end
  else
    -- no chain yet: add one just before the track's closing ">"
    local last = #lines
    while last > 0 and not lines[last]:match("^%s*>%s*$") do last = last - 1 end
    for k = 1, last - 1 do new[#new + 1] = lines[k] end
    new[#new + 1] = "<FXCHAIN"
    new[#new + 1] = "SHOW 0"
    new[#new + 1] = "LASTSEL 0"
    new[#new + 1] = "DOCKED 0"
    for _, l in ipairs(insert) do new[#new + 1] = l end
    new[#new + 1] = ">"
    for k = last, #lines do new[#new + 1] = lines[k] end
  end
  r.SetTrackStateChunk(h, table.concat(new, "\n"), false)
  resetFxInfo()
  setHolderOnline(true)

  local applied = false
  if entry.template and not fxOnly then
    local base = entry.path:gsub("%.[Rr][Ff][Xx][Cc][Hh][Aa][Ii][Nn]$", "")
    local t = readFile(base .. ".gbfras")
    if t then
      for line in t:gmatch("[^\r\n]+") do
        local k, v = line:match("^(%w+)=([%d%.%-]+)$")         -- whole lines only: parameter names in other lines never match
        if k and cfg[k] ~= nil then cfg[k] = tonumber(v) or cfg[k] end
      end
      applyChaosDigits(h, t, nBefore)
      applyVaryOvr(h, t, nBefore)
      applied = true
    end
  end
  r.Undo_EndBlock("GBFR BeaRender: " .. (append and "append " or "load ") .. entry.name, -1)
  cfg.sel = 0
  status = (append and "Appended " or "Loaded ") .. entry.name .. (applied and " + settings" or "")
end

-- chain dropped in the plugin list: plugins inserted at that position
function insertChainAt(entry, gap)
  local h = getHolder(true)
  local n0 = r.TrackFX_GetCount(h)
  r.Undo_BeginBlock()
  loadChain(entry, true, true)                -- append, plugins only
  local n1 = r.TrackFX_GetCount(h)
  for k = 0, n1 - n0 - 1 do r.TrackFX_CopyToTrack(h, n0 + k, h, gap + k, true) end
  r.Undo_EndBlock("GBFR BeaRender: insert " .. entry.name, -1)
  cfg.sel = gap
  status = "Inserted " .. entry.name
end

---------------------------------------------------------------------------
-- Render history: every render keeps its chain and settings (last 30)
---------------------------------------------------------------------------
HIST_DIR = r.GetResourcePath() .. SEP .. "Data" .. SEP .. "GBFR BeaRender" .. SEP .. "History"
HIST_MAX = 30
HIST = { items = {} }

function scanHistory()
  local out, i = {}, 0
  while true do
    local f = r.EnumerateFiles(HIST_DIR, i)
    if not f then break end
    if f:lower():match("%.rfxchain$") then
      local base = f:gsub("%.[^.]+$", "")
      local when, tag = base:match("^(%d%d%d%d%-%d%d%-%d%d %d%d%.%d%d%.%d%d) (.*)$")
      out[#out + 1] = { file = base, name = tag or base, when = when or "",
                        path = HIST_DIR .. SEP .. f, template = true }
    end
    i = i + 1
  end
  table.sort(out, function(a, b) return a.file > b.file end)   -- newest first
  HIST.items = out
  HIST_SLOT_DIRTY = true
end

-- chain text without the IDs and window positions, to tell whether two chains are the same
local function chainKey(t)
  return (t:gsub("\r", ""):gsub("\n%s*FXID[^\n]*", ""):gsub("\n%s*FLOAT[^\n]*", ""):gsub("\n%s*WNDRECT[^\n]*", ""))
end

saveHistory = function(holder, tag)
  local txt = chainText(holder)
  if not txt then return end
  r.RecursiveCreateDirectory(HIST_DIR, 0)
  -- only chains: one that is already in the list is moved to the top, not added again
  scanHistory()
  local key = chainKey(txt)
  for _, e in ipairs(HIST.items) do
    local old = readFile(e.path)
    if old and chainKey(old) == key then
      os.remove(e.path)
      os.remove(HIST_DIR .. SEP .. e.file .. ".gbfras")
    end
  end
  local safe = tag:gsub('[\\/:*?"<>|]', "_")
  local base = HIST_DIR .. SEP .. os.date("%Y-%m-%d %H.%M.%S") .. " " .. safe
  writeFile(base .. ".RfxChain", txt)
  writeFile(base .. ".gbfras", settingsFileText(holder))
  scanHistory()
  for k = HIST_MAX + 1, #HIST.items do         -- keep the newest ones only
    local e = HIST.items[k]
    os.remove(e.path)
    os.remove(HIST_DIR .. SEP .. e.file .. ".gbfras")
  end
  scanHistory()
end

function clearHistory()
  scanHistory()
  for _, e in ipairs(HIST.items) do
    os.remove(e.path)
    os.remove(HIST_DIR .. SEP .. e.file .. ".gbfras")
  end
  scanHistory()
  status = "History cleared"
end

---------------------------------------------------------------------------
-- Chain slots 1..5: a whole chain (plugins, parameters, settings) kept in a slot.
-- The slot you loaded or saved follows every change you make (plugins and settings).
---------------------------------------------------------------------------
SLOT_N = 5
SLOT_DIR = r.GetResourcePath() .. SEP .. "Data" .. SEP .. "GBFR BeaRender" .. SEP .. "Slots"
SLOTS = {}                  -- SLOTS[k] = true when slot k holds a chain
SLOT_ACTIVE = 0             -- slot that follows the chain (0 = none)
SLOT_BASE, SLOT_SET = nil, nil
SLOT_HOLD = 0               -- no automatic update before this time (after a load or a render)
SLOT_T = 0

local function slotPath(k) return SLOT_DIR .. SEP .. "slot" .. k end
local function settingsText(h)
  return settingsFileText(h or findHolder())
end

function scanSlots()
  for k = 1, SLOT_N do SLOTS[k] = r.file_exists(slotPath(k) .. ".RfxChain") and true or false end
end

local function writeSlot(k, txt)
  r.RecursiveCreateDirectory(SLOT_DIR, 0)
  writeFile(slotPath(k) .. ".RfxChain", txt)
  writeFile(slotPath(k) .. ".gbfras", settingsText(findHolder()))
  SLOTS[k] = true
  HIST_SLOT_DIRTY = true
end

function saveSlot(k)
  if pv and pv.copies then status = "Stop the Preview before saving a slot" return end
  local h = findHolder()
  if not h or r.TrackFX_GetCount(h) == 0 then status = "Nothing to save: the chain is empty" return end
  local txt = chainText(h)
  if not txt then status = "Could not read the chain" return end
  writeSlot(k, txt)
  SLOT_ACTIVE, SLOT_BASE, SLOT_SET = k, chainKey(txt), settingsText()
  status = "Saved in slot " .. k .. "  ·  it follows your changes"
end

function loadSlot(k)
  if not SLOTS[k] then return end
  loadChain({ path = slotPath(k) .. ".RfxChain", name = "slot " .. k, template = true }, false, false)
  SLOT_ACTIVE, SLOT_BASE, SLOT_SET = k, nil, nil     -- the first look after the load becomes the reference
  SLOT_HOLD = r.time_precise() + 1.0
  status = "Slot " .. k .. "  ·  it follows your changes"
end

function clearSlot(k)
  os.remove(slotPath(k) .. ".RfxChain")
  os.remove(slotPath(k) .. ".gbfras")
  SLOTS[k] = false
  HIST_SLOT_DIRTY = true
  if SLOT_ACTIVE == k then SLOT_ACTIVE, SLOT_BASE, SLOT_SET = 0, nil, nil end
  status = "Slot " .. k .. " cleared"
end

-- every frame: a few times a second, compares the chain with the slot and rewrites the slot if it changed
function watchSlot()
  if SLOT_ACTIVE == 0 then return end
  local now = r.time_precise()
  if now < SLOT_HOLD or now - SLOT_T < 0.7 then return end
  SLOT_T = now
  if pv and pv.copies then return end                 -- the preview copies are not part of the chain
  if U.drag or U.cdrag or browser then return end
  local h = findHolder()
  if not h or r.TrackFX_GetCount(h) == 0 then return end
  local txt = chainText(h)
  if not txt then return end
  local key, set = chainKey(txt), settingsText(h)
  if SLOT_BASE == nil then SLOT_BASE, SLOT_SET = key, set return end
  if key ~= SLOT_BASE or set ~= SLOT_SET then
    writeSlot(SLOT_ACTIVE, txt)
    SLOT_BASE, SLOT_SET = key, set
  end
end

---------------------------------------------------------------------------
-- History: which slot already holds a chain, and saving a history entry as a chain or in a slot
---------------------------------------------------------------------------
HIST_SLOT_DIRTY = true
HIST_SLOTS = {}                       -- HIST_SLOTS[entry.file] = { slot numbers holding the same chain }

function refreshHistSlots()
  HIST_SLOT_DIRTY = false
  HIST_SLOTS = {}
  local keys, any = {}, false
  for k = 1, SLOT_N do
    if SLOTS[k] then
      local t = readFile(slotPath(k) .. ".RfxChain")
      if t then keys[k] = chainKey(t); any = true end
    end
  end
  if not any then return end
  for _, e in ipairs(HIST.items) do
    local t = readFile(e.path)
    if t then
      local ck = chainKey(t)
      for k = 1, SLOT_N do
        if keys[k] == ck then
          HIST_SLOTS[e.file] = HIST_SLOTS[e.file] or {}
          table.insert(HIST_SLOTS[e.file], k)
        end
      end
    end
  end
end

function historyToSlot(e, k)
  local txt = readFile(e.path)
  if not txt then status = "Could not read that history entry" return end
  local set = readFile(HIST_DIR .. SEP .. e.file .. ".gbfras") or settingsText()
  r.RecursiveCreateDirectory(SLOT_DIR, 0)
  writeFile(slotPath(k) .. ".RfxChain", txt)
  writeFile(slotPath(k) .. ".gbfras", set)
  SLOTS[k] = true
  HIST_SLOT_DIRTY = true
  if SLOT_ACTIVE == k then SLOT_ACTIVE, SLOT_BASE, SLOT_SET = 0, nil, nil end   -- the slot now holds another chain
  status = "Saved in slot " .. k
end

function historyToChain(e)
  local ok, name = r.GetUserInputs("Save FX chain", 1, "Name,extrawidth=120", e.name)
  if not ok then return end
  local nm = (name or ""):gsub('[\\/:*?"<>|]', "_"):gsub("^%s+", ""):gsub("%s+$", "")
  if nm == "" then return end
  local txt = readFile(e.path)
  if not txt then status = "Could not read that history entry" return end
  r.RecursiveCreateDirectory(SAVE_DIR, 0)
  local base = SAVE_DIR .. SEP .. nm
  if not writeFile(base .. ".RfxChain", txt) then status = "Could not write " .. nm return end
  local set = readFile(HIST_DIR .. SEP .. e.file .. ".gbfras")
  if set then writeFile(base .. ".gbfras", set) else os.remove(base .. ".gbfras") end
  scanChains()
  status = "Saved " .. nm .. " in FX Chains"
end

function historyDelete(e)
  os.remove(e.path)
  os.remove(HIST_DIR .. SEP .. e.file .. ".gbfras")
  scanHistory()
  status = "Removed from the history"
end
