-- GBFR BeaRender - module "core": settings, BEARENDER track, plugin info, item / take helpers, take names (loaded by GBFR_BeaRender.lua; all modules share one environment)
r = reaper
IS_MAC = (r.GetOS():find("OSX") or r.GetOS():find("mac")) and true or false
-- shortcut names as the user sees them: Cmd / Opt on macOS, Ctrl / Alt elsewhere
function K(str)
  if not IS_MAC then return str end
  return (str:gsub("Ctrl", "Cmd"):gsub("Alt", "Opt"))
end
SECTION = "GBFR_BeaRender"
OLD_SECTION = "GBFR_AudioSuite"   -- settings of the old name, imported once
HOLDER_NAME = "BEARENDER"
OLD_HOLDER = "AUDIOSUITE"          -- track name used before the rename
VERSION = "1.1.12"
PV_MAX = 20                        -- most copies of the chain a Preview with Repeat plays (= Repeat maximum)
TITLE = "GBFR BeaRender"

CMD_APPLY_FX = 40209 -- Item: Apply track/take FX to items
CMD_APPLY_FX_MONO = 40361 -- Item: Apply track/take FX to items (mono output)
CH_OPTS = { "Stereo", "DownMix", "Mono L", "Mono R" }
CMD_TOGGLE_REV = 41051 -- Item properties: Toggle take reverse
CMD_DELETE_TAKE = 40129 -- Take: Delete active take from items
CMD_GLUE = 40362 -- Item: Glue items, ignoring time selection
CMD_PLAY_STOP = 40044 -- Transport: Play/stop

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
function getNum(key, def)
  local v = tonumber(r.GetExtState(SECTION, key))
  if v == nil then v = tonumber(r.GetExtState(OLD_SECTION, key)) end -- carried over from the old name
  if v == nil then return def end
  return v
end

cfg = {
  handle = getNum("handle", 1.0),
  tail   = getNum("tail", 0.0),
  mode   = getNum("mode", 1),   -- 1 normal, 2 reverse + tail
  proc   = getNum("proc", 1),   -- 1 clip by clip, 2 entire selection
  use    = getNum("use", 1),    -- 1 new take becomes active
  sel    = getNum("sel", 0),    -- plugin shown from the chain
  cleanSrc = getNum("cleanSrc", 1), -- 1 = no plugins left on the source take after a render
  matchLvl = getNum("matchLvl", 1), -- 1 = Chaos passes keep the level of the first pass
  keepCut  = getNum("keepCut", 0),  -- 1 = the item keeps its cut length; handles and tail stay hidden in the new take
  theme    = getNum("theme", 1),    -- 1 Midnight, 2 Dark, 3 Light
  accent   = getNum("accent", 0x13BD99), -- accent colour 0xRRGGBB
  layout   = getNum("layout", 0),   -- 0 standard window, 1 compact window
  sz0w = getNum("sz0w", 0), sz0h = getNum("sz0h", 0), sz1w = getNum("sz1w", 0), sz1h = getNum("sz1h", 0),   -- last floating size of each layout (at 100 % zoom)
  zoom     = getNum("zoom", 2),     -- 0 auto (from width and height), 1..5 = 75/100/125/150/200 % (100 % to start with)
  sepH     = getNum("sepH", 16),    -- separator height (logical px)
  times  = getNum("times", 1),  -- how many times to repeat the render
  resGap = getNum("resGap", 0.5), -- space between results placed in a row (Item right, At edit cursor), seconds
  snapMk = getNum("snapMk", 1),   -- 1 = results in a row go on the project markers
  variN  = getNum("variN", 0),  -- Variations: how many different renders from the original (0 = off)
  vary   = getNum("vary", 0),   -- variation amount 0..100 %: with Repeat > 1, N variations from the source
  norm   = getNum("norm", 1),   -- normalize the new take (index in NORM_OPTS)
  nameMode = getNum("nameMode", 1), -- take name pattern (index in NAME_OPTS)
  fadeIn  = -1,                      -- the fade controls were taken out of the window: always off
  fadeOut = -1,
  out    = getNum("out", 2),      -- where the render goes: 1 current item, 2 new item to the right, 3 new track, 4 new track + mute original
  chMode = getNum("chMode", 1),   -- output channels: 1 Stereo, 2 DownMix (mono L+R), 3 Mono L, 4 Mono R
  pvRow  = getNum("pvRow", 1),    -- Preview with several clips: 1 = one after the other, 0 = one clip in loop
  tips   = getNum("tips", 1),     -- 1 = tooltips shown, 0 = hidden
  guides = 0,                       -- alignment guides: development only, never shown
  pics   = getNum("pics", 1),      -- 1 = pictures taken from the UI Lab (Midnight + aqua), 0 = drawn shapes
  lastDock = getNum("lastDock", -1), -- last REAPER docker used (negative id)
}

-- factory values (Settings > Reset all settings)
CFG_DEFAULT = { handle = 1.0, tail = 0.0, mode = 1, proc = 1, use = 1, cleanSrc = 1, matchLvl = 1, keepCut = 0, theme = 1, accent = 0x13BD99,
  zoom = 2, layout = 0, sepH = 16, times = 1, variN = 0, resGap = 0.5, snapMk = 1, vary = 0, norm = 1, nameMode = 1, fadeIn = -1, fadeOut = -1, out = 2, chMode = 1, pvRow = 1, tips = 1, pics = 1,
  fontName = "default" }

-- can Chaos change a render? It needs a second pass (Repeat) or Variations.
-- The amount does not matter here: this also says when the Chaos bar is black and white
function chaosHasEffect()
  return math.floor(cfg.times) > 1 or math.floor(cfg.variN) > 0
end
-- Chaos is really going to move the plugins: the Preview cannot play that
function chaosOn()
  return cfg.vary > 0 and chaosHasEffect()
end

function saveCfg()
  for k, v in pairs(cfg) do r.SetExtState(SECTION, k, tostring(v), true) end
end

---------------------------------------------------------------------------
-- BEARENDER track (visible, created at the top only if missing)
---------------------------------------------------------------------------
local holderCache = nil
local holderCheckedAt = -1
-- the BEARENDER track is looked up once and remembered: the pointer is validated on every call (cheap),
-- its name only a few times a second (this function is called many times per frame), scanned only when lost
function findHolder()
  if holderCache and r.ValidatePtr(holderCache, "MediaTrack*") then
    local now = r.time_precise()
    if now - holderCheckedAt < 0.25 then return holderCache end
    local _, n = r.GetSetMediaTrackInfo_String(holderCache, "P_NAME", "", false)
    if n == HOLDER_NAME then holderCheckedAt = now return holderCache end
  end
  holderCache = scanHolder()
  holderCheckedAt = holderCache and r.time_precise() or -1
  return holderCache
end

function scanHolder()
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    local _, n = r.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
    if n == HOLDER_NAME then return tr end
  end
  -- track from before the rename: give it the new name, plugins stay where they are
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    local _, n = r.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
    if n == OLD_HOLDER then
      r.GetSetMediaTrackInfo_String(tr, "P_NAME", HOLDER_NAME, true)
      return tr
    end
  end
end

function getHolder(create)
  local tr = findHolder()
  if not tr and create then
    r.Undo_BeginBlock()
    r.PreventUIRefresh(1)
    local idx = 0 -- top of the project
    r.InsertTrackAtIndex(idx, false)
    tr = r.GetTrack(0, idx)
    r.GetSetMediaTrackInfo_String(tr, "P_NAME", HOLDER_NAME, true)
    r.SetMediaTrackInfo_Value(tr, "I_CUSTOMCOLOR", r.ColorToNative(0, 170, 150) | 0x1000000)
    r.PreventUIRefresh(-1)
    r.TrackList_AdjustWindows(false)
    r.Undo_EndBlock("GBFR BeaRender: create BEARENDER track", -1)
  end
  if tr then
    -- older versions hid it: make it visible again
    if r.GetMediaTrackInfo_Value(tr, "B_SHOWINTCP") == 0 or
       r.GetMediaTrackInfo_Value(tr, "B_SHOWINMIXER") == 0 then
      r.SetMediaTrackInfo_Value(tr, "B_SHOWINTCP", 1)
      r.SetMediaTrackInfo_Value(tr, "B_SHOWINMIXER", 1)
      r.TrackList_AdjustWindows(false)
    end
  end
  return tr
end

function fxCount()
  local h = findHolder()
  if not h then return 0 end
  if pv and pv.copies and pv.n then return pv.n end      -- the preview copies are not shown in the list
  return r.TrackFX_GetCount(h)
end

function setHolderOnline(online)
  local h = findHolder()
  if not h then return end
  for i = 0, r.TrackFX_GetCount(h) - 1 do r.TrackFX_SetOffline(h, i, not online) end
end

-- Ctrl+Z can bring back the moment the plugins went offline (window closed): put them online again
-- as soon as the script is used. Not at once, or every undo would be countered immediately
function ensureHolderOnline()
  local h = findHolder()
  if not h or not r.TrackFX_GetOffline then return end
  for i = 0, r.TrackFX_GetCount(h) - 1 do
    if r.TrackFX_GetOffline(h, i) then r.TrackFX_SetOffline(h, i, false) end
  end
end

function shortName(full)
  local n = full:gsub("^%w+i?:%s*", "")
  n = n:gsub("%s*%(.-%)%s*$", "")
  return n
end

-- plugin name / format / maker, read once per plugin (checked by its GUID, so always up to date)
local FXI = {}
function resetFxInfo() FXI = {} end          -- after the whole chain was replaced
function fxInfo(i)
  local h = findHolder()
  if not h or i >= r.TrackFX_GetCount(h) then return nil end
  local guid = r.TrackFX_GetFXGUID(h, i)
  local c = FXI[i]
  if c and c.guid == guid then return c end
  local _, nm = r.TrackFX_GetFXName(h, i, "")
  c = { guid = guid, name = shortName(nm), fmt = nm:match("^(%w+i?):") or "", maker = nm:match("%((.-)%)%s*$") or "" }
  FXI[i] = c
  return c
end

function fxName(i)
  local c = fxInfo(i)
  return c and c.name or "No plugin"
end

-- index of the dry/wet parameter of a plugin (-1 if none), looked up once per plugin
local WETI = {}
function wetIndex(hld, i)
  if not r.TrackFX_GetParamFromIdent then return -1 end
  local g = r.TrackFX_GetFXGUID(hld, i)
  if not g then return -1 end
  local v = WETI[g]
  if v == nil then v = r.TrackFX_GetParamFromIdent(hld, i, ":wet") or -1; WETI[g] = v end
  return v
end

-- Folder items (NVK folder items and the like): an item on a folder track, selected together with items of the
-- tracks inside that folder that lie under it. Selecting the folder item selects its children too, so by default only the
-- children are processed; Process > Folder mixes the folder down and processes that mix instead.
function selectedWork()
  local n = r.CountSelectedMediaItems(0)
  local all = {}
  for k = 0, n - 1 do
    local it = r.GetSelectedMediaItem(0, k)
    if it then all[#all + 1] = it end
  end
  local folders, isFolder, nTr = {}, {}, nil
  for _, it in ipairs(all) do
    local tr = r.GetMediaItem_Track(it)
    if tr and r.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") == 1 then
      nTr = nTr or r.CountTracks(0)
      local desc, d = {}, 1
      for i = math.floor(r.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")), nTr - 1 do
        local t2 = r.GetTrack(0, i)
        desc[t2] = true
        d = d + r.GetMediaTrackInfo_Value(t2, "I_FOLDERDEPTH")
        if d <= 0 then break end
      end
      local p0 = r.GetMediaItemInfo_Value(it, "D_POSITION")
      local p1 = p0 + r.GetMediaItemInfo_Value(it, "D_LENGTH")
      for _, o in ipairs(all) do
        if o ~= it and desc[r.GetMediaItem_Track(o)] then
          local q0 = r.GetMediaItemInfo_Value(o, "D_POSITION")
          if q0 < p1 and q0 + r.GetMediaItemInfo_Value(o, "D_LENGTH") > p0 then
            isFolder[it] = true; folders[#folders + 1] = it
            break
          end
        end
      end
    end
  end
  local kids = {}
  for _, it in ipairs(all) do if not isFolder[it] then kids[#kids + 1] = it end end
  return kids, folders, isFolder
end

-- the items a render or a preview works on: the children (or plain items), or the folder items themselves
function workItems()
  local kids, folders, isFolder = selectedWork()
  if cfg.proc == 3 and #folders > 0 then return folders, folders, isFolder end
  return kids, folders, isFolder
end

-- selected items: count and longest length, refreshed 5 times a second instead of every frame
local SELC = { t = -1, n = 0, longest = 0, folders = 0 }
function selInfo()
  local now = r.time_precise()
  if now - SELC.t > 0.2 then
    local work, folders = workItems()
    local lg = 0
    for k = 1, math.min(#work, 300) do
      lg = math.max(lg, r.GetMediaItemInfo_Value(work[k], "D_LENGTH"))
    end
    SELC = { t = now, n = #work, longest = lg, folders = #folders }
  end
  return SELC
end

function chainTag()
  local h = findHolder()
  local names = {}
  if h then
    for i = 0, r.TrackFX_GetCount(h) - 1 do
      if r.TrackFX_GetEnabled(h, i) then names[#names + 1] = fxName(i) end
    end
  end
  if #names == 0 then return "AS" end
  local t = names[1]
  if #names > 1 then t = t .. "+" .. (#names - 1) end
  return t
end

---------------------------------------------------------------------------
-- Utility item / take
---------------------------------------------------------------------------
function ipos(it) return r.GetMediaItemInfo_Value(it, "D_POSITION") end
function ilen(it) return r.GetMediaItemInfo_Value(it, "D_LENGTH") end

function selectOnly(item)
  r.SelectAllMediaItems(0, false)
  r.SetMediaItemSelected(item, true)
end

function takesShift(item, delta)
  for t = 0, r.CountTakes(item) - 1 do
    local tk = r.GetTake(item, t)
    if tk then
      local rate = r.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE")
      local so = r.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS")
      r.SetMediaItemTakeInfo_Value(tk, "D_STARTOFFS", so - delta * rate)
    end
  end
end

-- runs Apply FX respecting cfg.chMode (1=Stereo, 2=DownMix, 3=Mono L, 4=Mono R), always in ONE render:
-- DownMix and the mono modes use the "mono output" action; for Mono L / R the take channel mode is set to the
-- chosen side only while it renders, then put back. rawStereo=true forces stereo (intermediate reverse passes)
function applyFxMode(item, rawStereo)
  local cm = rawStereo and 1 or (cfg.chMode or 1)
  local before = r.GetActiveTake(item)
  selectOnly(item)
  local saved
  if (cm == 3 or cm == 4) and before then
    saved = r.GetMediaItemTakeInfo_Value(before, "I_CHANMODE")
    r.SetMediaItemTakeInfo_Value(before, "I_CHANMODE", cm)        -- 3 = mono left, 4 = mono right
  end
  r.Main_OnCommand(cm > 1 and CMD_APPLY_FX_MONO or CMD_APPLY_FX, 0)
  if saved then r.SetMediaItemTakeInfo_Value(before, "I_CHANMODE", saved) end
  local after = r.GetActiveTake(item)
  return (after ~= before) and after or nil
end

function applyOn(item, track, rawStereo)
  local home = r.GetMediaItem_Track(item)
  r.MoveMediaItemToTrack(item, track)
  local after = applyFxMode(item, rawStereo)
  r.MoveMediaItemToTrack(item, home)
  return after
end

function toggleReverse(item, take)
  r.SetActiveTake(take)
  selectOnly(item)
  r.Main_OnCommand(CMD_TOGGLE_REV, 0)
end

function copyChainToTake(holder, take)
  local first = r.TakeFX_GetCount(take)
  local n = r.TrackFX_GetCount(holder)
  for i = 0, n - 1 do
    r.TrackFX_CopyToTake(holder, i, take, r.TakeFX_GetCount(take), false)
  end
  for i = first, first + n - 1 do r.TakeFX_SetOffline(take, i, false) end
  return first, n
end

-- settings snapshot: bypassed and offline
function storeRecord(holder, take)
  if cfg.cleanSrc == 1 then return end -- keep the original take clean
  local first, n = copyChainToTake(holder, take)
  for i = first, first + n - 1 do
    r.TakeFX_SetEnabled(take, i, false)
    r.TakeFX_SetOffline(take, i, true)
  end
end

function removeRange(take, first, n)
  for i = first + n - 1, first, -1 do r.TakeFX_Delete(take, i) end
end

function neutralize(item, keepVol)
  local s = {}
  for _, k in ipairs({ "D_FADEINLEN", "D_FADEOUTLEN", "D_FADEINLEN_AUTO",
                       "D_FADEOUTLEN_AUTO", "D_VOL", "B_LOOPSRC" }) do
    s[k] = r.GetMediaItemInfo_Value(item, k)
  end
  for _, k in ipairs({ "D_FADEINLEN", "D_FADEOUTLEN", "D_FADEINLEN_AUTO",
                       "D_FADEOUTLEN_AUTO", "B_LOOPSRC" }) do
    r.SetMediaItemInfo_Value(item, k, 0)
  end
  if not keepVol then r.SetMediaItemInfo_Value(item, "D_VOL", 1) end
  return s
end

function restore(item, s)
  for k, v in pairs(s) do r.SetMediaItemInfo_Value(item, k, v) end
end

-- take name patterns (Output > Name)
NAME_OPTS = {
  { "Name [Chain]",    "Source name + the chain used, e.g. Hit [Pro-Q+1]. Repeated renders add x2, x3...", "[Chain]" },
  { "Name_01",         "Source name + a number that grows at every render, e.g. Hit_01, Hit_02.", "_01" },
  { "Name [Chain] 01", "Source name + chain + number, e.g. Hit [Pro-Q+1] 01.", "[C] 01" },
}
function rootName(nm)
  nm = nm:gsub("%.%w+$", "")
  nm = nm:gsub("%s*%[.*$", "")       -- " [chain ...] ..."
  nm = nm:gsub("_%d+$", "")          -- "_01"
  return nm
end
-- next free number for this root on the item (01, 02, ...)
function nextNumber(item, root)
  local esc = root:gsub("%p", "%%%0")
  local maxn = 0
  for t = 0, r.CountTakes(item) - 1 do
    local tk = r.GetTake(item, t)
    if tk then
      local _, nm = r.GetSetMediaItemTakeInfo_String(tk, "P_NAME", "", false)
      local n = nm:match("^" .. esc .. "_(%d+)$") or nm:match("^" .. esc .. " %[.-%] (%d+)$")
      if n then maxn = math.max(maxn, tonumber(n)) end
    end
  end
  return string.format("%02d", maxn + 1)
end

function nameNewTake(srcTk, newTk, tag)
  local _, nm = r.GetSetMediaItemTakeInfo_String(srcTk, "P_NAME", "", false)
  local out
  if cfg.nameMode == 2 or cfg.nameMode == 3 then
    local root = rootName(nm)
    local num = nextNumber(r.GetMediaItemTake_Item(newTk), root)
    out = (cfg.nameMode == 2) and (root .. "_" .. num) or (root .. " [" .. tag .. "] " .. num)
  else
    nm = nm:gsub("%.%w+$", "")
    local esc = tag:gsub("%p", "%%%0")
    local base, k = nm:match("^(.-) %[" .. esc .. " x(%d+)%]$")
    if base then
      out = base .. " [" .. tag .. " x" .. (tonumber(k) + 1) .. "]"
    else
      base = nm:match("^(.-) %[" .. esc .. "%]$")
      if base then out = base .. " [" .. tag .. " x2]" else out = nm .. " [" .. tag .. "]" end
    end
  end
  r.GetSetMediaItemTakeInfo_String(newTk, "P_NAME", out, true)
end
