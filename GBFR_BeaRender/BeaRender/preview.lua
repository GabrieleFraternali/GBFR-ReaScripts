-- GBFR BeaRender - module "preview" (Preview and Preview with Repeat; loaded by GBFR_BeaRender.lua, shared environment)
---------------------------------------------------------------------------
-- Preview
---------------------------------------------------------------------------
pv = nil
status = ""

-- Preview with Repeat: the chain is copied after itself (Repeat - 1 times) on the BEARENDER track, so
-- REAPER's own audio engine plays the render-of-the-render live. Copies are tagged, hidden from the
-- list, kept in step with the real plugins, and deleted when the preview stops.
PV_TAG = "BR_PREVIEW"
function removePreviewCopies(h)
  if not h or not r.ValidatePtr(h, "MediaTrack*") then return end
  for i = r.TrackFX_GetCount(h) - 1, 0, -1 do
    local ok, nm = r.TrackFX_GetNamedConfigParm(h, i, "renamed_name")
    if ok == true and (nm == PV_TAG or nm == "__BR_PREVIEW__") then r.TrackFX_Delete(h, i) end
  end
end

-- copy parameter changes (and bypass) of the real plugins onto the copies. Every 0.1 s only the parameter
-- you touched last is followed; every 0.5 s all of them are compared (plugins can have thousands)
function syncPreview()
  if not pv or not pv.copies then return end
  local now = r.time_precise()
  if now - (pv.syncT or 0) < 0.1 then return end
  pv.syncT = now
  local h = pv.holder
  if not r.ValidatePtr(h, "MediaTrack*") then return end
  if r.TrackFX_GetCount(h) ~= pv.n * pv.times then
    stopPreview()                               -- a plugin was added or removed: start again
    startPreview()
    return
  end
  local function follow(i, p)
    local c = pv.cache[i]
    if not c then c = {}; pv.cache[i] = c end
    local v = r.TrackFX_GetParamNormalized(h, i, p)
    if c[p] ~= v then
      c[p] = v
      for rep = 1, pv.times - 1 do r.TrackFX_SetParamNormalized(h, rep * pv.n + i, p, v) end
    end
  end
  for i = 0, pv.n - 1 do                        -- bypass: one call per plugin
    local c = pv.cache[i]
    if not c then c = {}; pv.cache[i] = c end
    local en = r.TrackFX_GetEnabled(h, i)
    if c.en ~= en then
      c.en = en
      for rep = 1, pv.times - 1 do r.TrackFX_SetEnabled(h, rep * pv.n + i, en) end
    end
  end
  if now - (pv.fullT or 0) >= 0.5 then
    pv.fullT = now
    for i = 0, pv.n - 1 do
      for p = 0, r.TrackFX_GetNumParams(h, i) - 1 do follow(i, p) end
    end
  elseif r.GetLastTouchedFX then
    local ok, trk, fxi, prm = r.GetLastTouchedFX()
    if ok == true and type(trk) == "number" and (trk >> 16) == 0 and (trk & 0xFFFF) == r.CSurf_TrackToID(h, false)
       and type(fxi) == "number" and fxi >= 0 and fxi < pv.n then
      follow(fxi, prm)
    end
  end
end

-- the items of a Preview are moved onto BEARENDER: where they came from is also written in the project,
-- so if REAPER closes during a Preview the next start puts everything back
function recoverPreviewItems()
  local _, st = r.GetProjExtState(0, SECTION, "pv_state")
  if not st or st == "" then return end
  r.SetProjExtState(0, SECTION, "pv_state", "")
  local h = findHolder()
  if not h then return end
  local map, solo, send, first = {}, nil, nil, true
  for part in st:gmatch("[^;]+") do
    if first then solo, send = part:match("^([^,]+),([^,]+)$"); first = false
    else
      local ig, tg = part:match("^(.-)=(.*)$")
      if ig then map[ig] = tg end
    end
  end
  local tracks = {}
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    tracks[r.GetTrackGUID(tr)] = tr
  end
  local moved = 0
  r.PreventUIRefresh(1)
  for i = r.CountTrackMediaItems(h) - 1, 0, -1 do
    local it = r.GetTrackMediaItem(h, i)
    local _, ig = r.GetSetMediaItemInfo_String(it, "GUID", "", false)
    local tr = map[ig] and tracks[map[ig]]
    if tr then r.MoveMediaItemToTrack(it, tr); moved = moved + 1 end
  end
  if tonumber(solo) and tonumber(send) then
    r.SetMediaTrackInfo_Value(h, "I_SOLO", tonumber(solo))
    r.SetMediaTrackInfo_Value(h, "B_MAINSEND", tonumber(send))
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  if moved > 0 then status = "Put " .. moved .. " item(s) back after an interrupted Preview" end
end

-- Preview and REAPER's undo history: everything the Preview changes goes into one entry, and when it
-- stops that entry is undone, so the history is as if you never previewed. What you changed on the
-- plugins meanwhile is saved first and recorded again, so Ctrl+Z can still take it back.
PV_UNDO = "BR Preview"

local function realFxCount(h)
  local n = 0
  for i = 0, r.TrackFX_GetCount(h) - 1 do
    local ok, nm = r.TrackFX_GetNamedConfigParm(h, i, "renamed_name")
    if not (ok == true and (nm == PV_TAG or nm == "__BR_PREVIEW__")) then n = n + 1 end
  end
  return n
end

-- history entries that may be rolled back: the Preview itself and plugin tweaks made while it played.
-- Anything else (an edit of yours) is never undone
local function pvMayUndo(d)
  if d == PV_UNDO then return true end
  local l = d:lower()
  for _, w in ipairs({ "dry/wet", "randomize", "bypass", "enable" }) do
    if l:find("gbfr bearender: " .. w, 1, true) == 1 then return true end
  end
  if not l:find("fx", 1, true) then return false end
  if l:find("add", 1, true) and not l:find("adjust", 1, true) then return false end
  if l:find("remove", 1, true) or l:find("delete", 1, true) or l:find("move", 1, true) then return false end
  return (l:find("adjust", 1, true) or l:find("param", 1, true) or l:find("edit", 1, true)
          or l:find("bypass", 1, true) or l:find("preset", 1, true) or l:find("config", 1, true)) ~= nil
end

local function saveFx(h, n)
  local t = {}
  for i = 0, n - 1 do
    local e = { en = r.TrackFX_GetEnabled(h, i), prm = {} }
    for _, key in ipairs({ "vst_chunk", "clap_chunk" }) do      -- full plugin state, where REAPER gives it
      local ok, c = r.TrackFX_GetNamedConfigParm(h, i, key)
      if ok == true and c ~= "" then e.key, e.chunk = key, c break end
    end
    for p = 0, r.TrackFX_GetNumParams(h, i) - 1 do e.prm[p] = r.TrackFX_GetParamNormalized(h, i, p) end
    t[i] = e
  end
  return t
end

-- is any plugin different from the saved state?
local function fxDiffers(h, t, n)
  for i = 0, math.min(n, r.TrackFX_GetCount(h)) - 1 do
    local e = t[i]
    if r.TrackFX_GetEnabled(h, i) ~= e.en then return true end
    if e.key then
      local ok, c = r.TrackFX_GetNamedConfigParm(h, i, e.key)
      if ok == true and c ~= e.chunk then return true end
    end
    for p = 0, r.TrackFX_GetNumParams(h, i) - 1 do
      local v = e.prm[p]
      if v and math.abs(r.TrackFX_GetParamNormalized(h, i, p) - v) > 1e-6 then return true end
    end
  end
  return false
end

local function loadFx(h, t, n)
  for i = 0, math.min(n, r.TrackFX_GetCount(h)) - 1 do
    local e = t[i]
    if e.key then
      local ok, c = r.TrackFX_GetNamedConfigParm(h, i, e.key)
      if ok == true and c ~= e.chunk then r.TrackFX_SetNamedConfigParm(h, i, e.key, e.chunk) end
    end
    for p = 0, r.TrackFX_GetNumParams(h, i) - 1 do
      local v = e.prm[p]
      if v and math.abs(r.TrackFX_GetParamNormalized(h, i, p) - v) > 1e-6 then r.TrackFX_SetParamNormalized(h, i, p, v) end
    end
    if r.TrackFX_GetEnabled(h, i) ~= e.en then r.TrackFX_SetEnabled(h, i, e.en) end
  end
end

local function saveSelection()
  local t = { items = {}, tracks = {} }
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    if r.IsMediaItemSelected(it) then
      local _, g = r.GetSetMediaItemInfo_String(it, "GUID", "", false)
      t.items[g] = true
    end
  end
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    if r.IsTrackSelected(tr) then t.tracks[r.GetTrackGUID(tr)] = true end
  end
  return t
end

local function loadSelection(t)
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    local _, g = r.GetSetMediaItemInfo_String(it, "GUID", "", false)
    r.SetMediaItemSelected(it, t.items[g] == true)
  end
  for i = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, i)
    r.SetTrackSelected(tr, t.tracks[r.GetTrackGUID(tr)] == true)
  end
end

-- true = the Preview was rolled back through the history
local function undoPreview()
  local h = pv.holder
  if not r.ValidatePtr(h, "MediaTrack*") then return false end
  local n = pv.nfx
  if realFxCount(h) ~= n then return false end       -- plugins added or removed: keep the history
  local top = r.Undo_CanUndo2(0)
  if not top or not pvMayUndo(top) then return false end
  local sel = saveSelection()
  local steps = {}                                  -- plugin state after each entry, newest first
  local done, found = 0, false
  while done < 300 do
    local d = r.Undo_CanUndo2(0)
    if not d or not pvMayUndo(d) then break end
    local th = findHolder()
    if th then steps[#steps + 1] = { name = d, fx = saveFx(th, n) } end
    r.Undo_DoUndo2(0)
    done = done + 1
    if d == PV_UNDO then found = true break end
  end
  if not found then
    for _ = 1, done do r.Undo_DoRedo2(0) end        -- not ours to undo after all: everything back
    return false
  end
  h = findHolder()                                  -- undo rebuilds tracks and items
  -- replay your plugin changes, oldest first: one history entry each, with its own name
  for k = #steps, 1, -1 do
    local st = steps[k]
    if h and fxDiffers(h, st.fx, n) then
      local name = (st.name == PV_UNDO or st.name:find(PV_TAG, 1, true)) and "BR Preview: plugin changes" or st.name
      r.Undo_BeginBlock()
      loadFx(h, st.fx, n)
      r.Undo_EndBlock(name, -1)
    end
  end
  loadSelection(sel)
  return true
end

function stopPreview()
  if not pv then return end
  r.OnStopButton()
  r.PreventUIRefresh(1)
  local undone = undoPreview()
  r.SetProjExtState(0, SECTION, "pv_state", "")
  if not undone then
  if pv.copies then removePreviewCopies(pv.holder) end
  for _, e in ipairs(pv.items) do
    if not e.stay and r.ValidatePtr(e.item, "MediaItem*") and r.ValidatePtr(e.track, "MediaTrack*") then
      r.MoveMediaItemToTrack(e.item, e.track)
    end
  end
  for _, sd in ipairs(pv.sends or {}) do          -- Folder: temporary send removed, the folder as it was
    if r.ValidatePtr(sd.tr, "MediaTrack*") then
      for i = r.GetTrackNumSends(sd.tr, 0) - 1, 0, -1 do
        if r.GetTrackSendInfo_Value(sd.tr, 0, i, "P_DESTTRACK") == pv.holder then r.RemoveTrackSend(sd.tr, 0, i) break end
      end
      r.SetMediaTrackInfo_Value(sd.tr, "B_MAINSEND", sd.main)
      r.SetMediaTrackInfo_Value(sd.tr, "I_SOLO", sd.solo)
    end
  end
  local h = pv.holder
  if r.ValidatePtr(h, "MediaTrack*") then
    r.SetMediaTrackInfo_Value(h, "I_SOLO", pv.solo)
    r.SetMediaTrackInfo_Value(h, "B_MAINSEND", pv.send)
  end
  end -- not undone
  r.GetSet_LoopTimeRange(true, true, pv.ls, pv.le, false)
  r.GetSet_LoopTimeRange(true, false, pv.ts, pv.te, false)
  r.GetSetRepeat(pv.rep)
  r.SetEditCurPos(pv.cur, false, false)
  r.PreventUIRefresh(-1)
  r.TrackList_AdjustWindows(false)
  r.UpdateArrange()
  pv = nil
  status = "Preview stopped"
end

function startPreview()
  if chaosOn() then status = "Preview is off while Chaos is on" return end
  if cfg.mode == 2 then status = "Preview is off in Reverse + tail mode" return end
  local h = findHolder()
  if not h or r.TrackFX_GetCount(h) == 0 then status = "No plugin loaded" return end
  ensureHolderOnline()
  -- Folder: the folder item has no audio. The folder track plays as it is (children, their plugins, the folder's own)
  -- and a temporary send brings it to the plugin track, so the chain works on the real mix.
  local kids, folders = selectedWork()
  if cfg.proc == 3 and #folders == 0 then
    -- only the folder item is selected, not its children: it is still a folder (the render treats it so)
    for _, it in ipairs(kids) do
      if r.GetMediaTrackInfo_Value(r.GetMediaItem_Track(it), "I_FOLDERDEPTH") == 1 then folders[#folders + 1] = it end
    end
  end
  local fmode = (cfg.proc == 3 and #folders > 0)
  local work = fmode and folders or kids
  local n = #work
  if n == 0 then status = "No items selected" return end
  if r.GetPlayState() & 1 == 1 then r.OnStopButton() end

  local ts, te = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
  local ls, le = r.GetSet_LoopTimeRange(false, true, 0, 0, false)
  pv = {
    holder = h, items = {}, frames = 0,
    ts = ts, te = te, ls = ls, le = le,
    rep = r.GetSetRepeat(-1), cur = r.GetCursorPosition(),
    solo = r.GetMediaTrackInfo_Value(h, "I_SOLO"),
    send = r.GetMediaTrackInfo_Value(h, "B_MAINSEND"),
  }
  local s, e = math.huge, -math.huge
  removePreviewCopies(h)                        -- leftovers of a crashed preview
  pv.nfx = realFxCount(h)
  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)
  for i = 1, n do
    local it = work[i]
    pv.items[#pv.items + 1] = { item = it, track = r.GetMediaItem_Track(it), stay = fmode }
    s = math.min(s, ipos(it))
    e = math.max(e, ipos(it) + ilen(it))
  end
  local mem = { string.format("%g,%g", pv.solo, pv.send) }
  for _, en in ipairs(pv.items) do
    local _, ig = r.GetSetMediaItemInfo_String(en.item, "GUID", "", false)
    local tg = r.GetTrackGUID(en.track)
    if type(ig) == "string" and ig ~= "" and type(tg) == "string" then mem[#mem + 1] = ig .. "=" .. tg end
  end
  r.SetProjExtState(0, SECTION, "pv_state", table.concat(mem, ";"))
  for _, en in ipairs(pv.items) do if not en.stay then r.MoveMediaItemToTrack(en.item, h) end end
  r.SetMediaTrackInfo_Value(h, "I_SOLO", 1)
  r.SetMediaTrackInfo_Value(h, "B_MAINSEND", 1)
  pv.sends = {}
  if fmode then
    local seen = {}
    for _, en in ipairs(pv.items) do
      local ft = en.track
      if not seen[ft] and ft ~= h then
        seen[ft] = true
        if r.CreateTrackSend(ft, h) >= 0 then
          pv.sends[#pv.sends + 1] = { tr = ft, main = r.GetMediaTrackInfo_Value(ft, "B_MAINSEND"),
                                      solo = r.GetMediaTrackInfo_Value(ft, "I_SOLO") }
          r.SetMediaTrackInfo_Value(ft, "B_MAINSEND", 0)     -- the folder is heard only through the chain
          r.SetMediaTrackInfo_Value(ft, "I_SOLO", 1)         -- soloed with its children
        end
      end
    end
  end
  -- Repeat above 1 (and Chaos off, Normal mode): the chain is repeated, live
  local times = math.max(1, math.floor(cfg.times))
  local capped = times > PV_MAX
  times = math.min(times, PV_MAX)                -- every copy is one more instance of every plugin
  pv.times = 1
  if times > 1 and cfg.mode == 1 then
    local n = r.TrackFX_GetCount(h)
    for rep = 1, times - 1 do
      for i = 0, n - 1 do
        r.TrackFX_CopyToTrack(h, i, h, r.TrackFX_GetCount(h), false)
        r.TrackFX_SetNamedConfigParm(h, r.TrackFX_GetCount(h) - 1, "renamed_name", PV_TAG)
      end
    end
    pv.n, pv.times, pv.copies, pv.cache = n, times, true, {}
  end
  -- clips to hear: clips that overlap form one block; every block plays from its start to its end
  -- (plus the tail) or to the start of the next block, whichever comes first
  local extra = ((cfg.tail > 0) and cfg.tail or 2) * pv.times
  local list = {}
  for _, en in ipairs(pv.items) do list[#list + 1] = { s = ipos(en.item), e = ipos(en.item) + ilen(en.item) } end
  table.sort(list, function(a, b) return a.s < b.s end)
  pv.spans = {}
  for _, b in ipairs(list) do
    local last = pv.spans[#pv.spans]
    if last and b.s < last.e then last.e = math.max(last.e, b.e) else pv.spans[#pv.spans + 1] = { s = b.s, e = b.e } end
  end
  for k, sp in ipairs(pv.spans) do
    local nxt = pv.spans[k + 1]
    sp.e = sp.e + extra
    if nxt and nxt.s < sp.e then sp.e = nxt.s end
  end
  pv.ci = 1
  pv.row = (cfg.pvRow == 1)
  if pv.row then
    r.GetSet_LoopTimeRange(true, true, pv.spans[1].s, pv.spans[#pv.spans].e, false)
  else
    r.GetSet_LoopTimeRange(true, true, pv.spans[1].s, pv.spans[1].e, false)
  end
  r.GetSetRepeat(1)
  r.SetEditCurPos(pv.spans[1].s, false, false)
  r.PreventUIRefresh(-1)
  r.Undo_EndBlock(PV_UNDO, -1)
  r.TrackList_AdjustWindows(false)
  r.OnPlayButton()
  if pv.copies then
    status = K("Previewing x" .. pv.times .. (capped and (" (limit; Render does x" .. math.floor(cfg.times) .. ")") or "")
               .. "  ·  Ctrl+Space to stop")
  else
    status = K("Previewing... (Ctrl+Space to stop)")
  end
  if pv.copies and cfg.matchLvl == 1 then
    status = status .. "  ·  Keep the level is not heard in Preview, only Render applies it"
  end
  if #pv.spans > 1 then
    status = status .. "  ·  Left / Right = other clip"
  end
end

-- go to another clip while previewing (d = +1 next, -1 previous, wraps around)
function previewStep(d)
  if not pv or not pv.spans or #pv.spans < 2 then return end
  local n = #pv.spans
  pv.ci = ((pv.ci - 1 + d) % n) + 1
  local sp = pv.spans[pv.ci]
  if not pv.row then r.GetSet_LoopTimeRange(true, true, sp.s, sp.e, false) end
  r.SetEditCurPos(sp.s, false, true)            -- moves the play position too
  status = "Clip " .. pv.ci .. " / " .. n
end

-- every frame: in a row mode, when a block has played to its end jump to the start of the next one
-- (the loop of the whole range brings it back to the first one after the last)
function previewTick()
  if not pv or not pv.spans or not pv.row or #pv.spans < 2 then return end
  if r.GetPlayState() & 1 == 0 then return end
  local pos = r.GetPlayPosition()
  local sp = pv.spans[pv.ci]
  if pos >= sp.e - 0.01 and pv.ci < #pv.spans then
    pv.ci = pv.ci + 1
    r.SetEditCurPos(pv.spans[pv.ci].s, false, true)
  elseif pv.ci == #pv.spans and pos < sp.s - 0.05 then
    pv.ci = 1                                    -- the loop came back to the first block
  end
end

function togglePreview()
  stopVariPlay()
  if pv then stopPreview() else startPreview() end
end
