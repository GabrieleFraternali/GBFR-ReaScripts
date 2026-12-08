-- GBFR BeaRender - module "render" (auto tail, the three render paths, normalize, doRender and undo; loaded by GBFR_BeaRender.lua, shared environment)
---------------------------------------------------------------------------
-- Auto tail (Tail = 0): render a long tail, then cut where the sound has died away
---------------------------------------------------------------------------
AUTO_TAIL_MAX = 8.0         -- seconds rendered when the tail is automatic
AUTO_TAIL_DB = -60         -- the tail ends when the level stays below this
function tailLen() return (cfg.tail > 0) and cfg.tail or AUTO_TAIL_MAX end

-- time (from the item start) of the last sample louder than AUTO_TAIL_DB, nil if silent
function lastLoudTime(take, upTo)
  local acc = r.CreateTakeAudioAccessor(take)
  if not acc then return nil end
  local src = r.GetMediaItemTake_Source(take)
  local sr = r.GetMediaSourceSampleRate(src)
  if not sr or sr <= 0 then sr = 48000 end
  local nch = math.max(1, r.GetMediaSourceNumChannels(src))
  local thr = 10 ^ (AUTO_TAIL_DB / 20)
  local block = 4096
  local buf = r.new_array(block * nch)
  local t1 = math.min(upTo, r.GetAudioAccessorEndTime(acc))
  local t0 = r.GetAudioAccessorStartTime(acc)
  local found
  local t = t1 - block / sr                    -- scan backwards, block by block
  while t > t0 - block / sr and not found do
    local ts = math.max(t0, t)
    buf.clear()
    r.GetAudioAccessorSamples(acc, sr, nch, ts, block, buf)
    local data = buf.table()
    for k = #data, 1, -1 do
      local v = data[k]
      if v > thr or v < -thr then
        found = ts + math.floor((k - 1) / nch) / sr
        break
      end
    end
    t = t - block / sr
  end
  r.DestroyAudioAccessor(acc)
  return found
end

-- automatic tail: shorten the item to the end of the sound (never shorter than it was)
function trimAutoTail(item, take, origLen)
  if cfg.tail > 0 or not take then return end
  local last = lastLoudTime(take, ilen(item))
  local newLen = math.max(origLen, (last or 0) + 0.02)
  r.SetMediaItemInfo_Value(item, "D_LENGTH", math.min(ilen(item), newLen))
end

---------------------------------------------------------------------------
-- Render: clip by clip
---------------------------------------------------------------------------
function processNormal(item, holder, tmp)
  local tk = r.GetActiveTake(item)
  local pos, len = ipos(item), ilen(item)
  local rate = r.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE")
  local so = r.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS")
  local srcLen = r.GetMediaSourceLength(r.GetMediaItemTake_Source(tk))

  local hs = math.max(0, math.min(cfg.handle, so / rate, pos))
  local he = math.max(0, math.min(cfg.handle, (srcLen - so) / rate - len))
  local extra = 0
  if cfg.keepCut == 1 then
    -- the whole audio file goes through the chain; the item is only moved while it renders
    hs = math.max(0, so / rate)
    he = math.max(0, (srcLen - so) / rate - len)
    extra = math.max(0, hs - pos)
  end

  local first, n = copyChainToTake(holder, tk)
  takesShift(item, hs)
  r.SetMediaItemInfo_Value(item, "D_POSITION", pos - hs + extra)
  r.SetMediaItemInfo_Value(item, "D_LENGTH", len + hs + he + tailLen())

  local newTk = applyOn(item, tmp)

  takesShift(item, -hs)
  r.SetMediaItemInfo_Value(item, "D_POSITION", pos)
  r.SetMediaItemInfo_Value(item, "D_LENGTH", len + tailLen())
  if cfg.keepCut == 1 then
    r.SetMediaItemInfo_Value(item, "D_LENGTH", len)         -- the cut stays: tail and handles wait inside the take
  else
    trimAutoTail(item, newTk, len)
  end

  if cfg.cleanSrc == 1 then
    removeRange(tk, first, n)            -- source take stays exactly as it was
  else
    -- the FX used for the render stay on the source take as a reference (bypassed + offline)
    for i = first, first + n - 1 do
      r.TakeFX_SetEnabled(tk, i, false)
      r.TakeFX_SetOffline(tk, i, true)
    end
  end
  return tk, newTk
end

function processReverse(item, holder, tmp)
  local src = r.GetActiveTake(item)
  local pos, len = ipos(item), ilen(item)
  local tail = cfg.tail

  toggleReverse(item, src)
  local t1 = applyOn(item, tmp, true)
  toggleReverse(item, src)
  if not t1 then return src, nil end
  r.SetActiveTake(t1)

  r.SetMediaItemInfo_Value(item, "D_LENGTH", len + tail)
  copyChainToTake(holder, t1)
  local t2 = applyOn(item, tmp, true)
  if not t2 then return src, nil end

  toggleReverse(item, t2)
  local t3 = applyOn(item, tmp, false)
  if not t3 then return src, nil end

  for _, t in ipairs({ t1, t2 }) do
    r.SetActiveTake(t)
    selectOnly(item)
    r.Main_OnCommand(CMD_DELETE_TAKE, 0)
  end
  r.SetActiveTake(t3)

  local shift = math.min(tail, pos)
  takesShift(item, shift)
  r.SetMediaItemTakeInfo_Value(t3, "D_STARTOFFS", tail - shift)
  r.SetMediaItemInfo_Value(item, "D_POSITION", pos - shift)
  r.SetMediaItemInfo_Value(item, "D_LENGTH", len + shift)

  storeRecord(holder, src)
  return src, t3
end

---------------------------------------------------------------------------
-- Render: entire selection (one continuous file per track)
---------------------------------------------------------------------------
function processSelection(items, holder, tmp, tag)
  local groups, order = {}, {}
  for _, it in ipairs(items) do
    local tk = r.GetActiveTake(it)
    if tk and not r.TakeIsMIDI(tk) then
      local tr = r.GetMediaItem_Track(it)
      if not groups[tr] then groups[tr] = {}; order[#order + 1] = tr end
      table.insert(groups[tr], it)
    end
  end

  local done = 0
  for _, tr in ipairs(order) do
    local g = groups[tr]
    table.sort(g, function(a, b) return ipos(a) < ipos(b) end)

    -- copy the items to the temp track
    local copies, lastIdx, lastEnd = {}, 1, -1
    for i, it in ipairs(g) do
      local _, chunk = r.GetItemStateChunk(it, "", false)
      chunk = chunk:gsub("\n%s*IGUID[^\n]*", ""):gsub("\n%s*GUID[^\n]*", "")
      local c = r.AddMediaItemToTrack(tmp)
      r.SetItemStateChunk(c, chunk, false)
      neutralize(c)
      copies[i] = c
      local e = ipos(it) + ilen(it)
      if e > lastEnd then lastEnd, lastIdx = e, i end
    end

    -- handles on the first and last item
    local f = copies[1]
    local ftk = r.GetActiveTake(f)
    local fso = r.GetMediaItemTakeInfo_Value(ftk, "D_STARTOFFS")
    local frate = r.GetMediaItemTakeInfo_Value(ftk, "D_PLAYRATE")
    local hs = math.max(0, math.min(cfg.handle, fso / frate, ipos(f)))
    takesShift(f, hs)
    r.SetMediaItemInfo_Value(f, "D_POSITION", ipos(f) - hs)
    r.SetMediaItemInfo_Value(f, "D_LENGTH", ilen(f) + hs)

    local l = copies[lastIdx]
    local ltk = r.GetActiveTake(l)
    local lso = r.GetMediaItemTakeInfo_Value(ltk, "D_STARTOFFS")
    local lrate = r.GetMediaItemTakeInfo_Value(ltk, "D_PLAYRATE")
    local lsrc = r.GetMediaSourceLength(r.GetMediaItemTake_Source(ltk))
    local he = math.max(0, math.min(cfg.handle, (lsrc - lso) / lrate - ilen(l)))
    r.SetMediaItemInfo_Value(l, "D_LENGTH", ilen(l) + he)

    -- glue into one file, then apply the chain
    r.SelectAllMediaItems(0, false)
    for _, c in ipairs(copies) do r.SetMediaItemSelected(c, true) end
    r.Main_OnCommand(CMD_GLUE, 0)
    local glued = r.GetSelectedMediaItem(0, 0)
    if glued then
      local spanStart = ipos(glued)
      local gtk = r.GetActiveTake(glued)
      r.SetMediaItemInfo_Value(glued, "B_LOOPSRC", 0)
      r.SetMediaItemInfo_Value(glued, "D_LENGTH", ilen(glued) + tailLen())
      copyChainToTake(holder, gtk)
      local outTk = applyFxMode(glued, false)
      if outTk and outTk ~= gtk then
        local fn = r.GetMediaSourceFileName(r.GetMediaItemTake_Source(outTk))
        for i, it in ipairs(g) do
          local srcTk = r.GetActiveTake(it)
          local nt = r.AddTakeToMediaItem(it)
          r.SetMediaItemTake_Source(nt, r.PCM_Source_CreateFromFile(fn))
          r.SetMediaItemTakeInfo_Value(nt, "D_STARTOFFS", ipos(it) - spanStart)
          nameNewTake(srcTk, nt, tag)
          if i == lastIdx then
            local l0 = ilen(it)
            if cfg.keepCut == 1 then
              r.SetMediaItemInfo_Value(it, "D_LENGTH", l0)
            else
              r.SetMediaItemInfo_Value(it, "D_LENGTH", l0 + tailLen())
              trimAutoTail(it, nt, l0)
            end
          end
          storeRecord(holder, srcTk)
          r.SetActiveTake((cfg.use == 1) and nt or srcTk)
          done = done + 1
        end
      end
    end
  end
  return done
end

---------------------------------------------------------------------------
-- Fades are printed into the audio (Off = nothing is applied)
---------------------------------------------------------------------------
-- A copy of the item (fades only, no volume) is glued on the temp track and its audio
-- replaces the source of the rendered take; the item itself ends with no fade property.
function bakeFades(item, tmp, fi, fo)
  local tk = r.GetActiveTake(item)
  if not tk or r.TakeIsMIDI(tk) then return end
  local len = ilen(item)
  local _, chunk = r.GetItemStateChunk(item, "", false)
  chunk = chunk:gsub("\n%s*IGUID[^\n]*", ""):gsub("\n%s*GUID[^\n]*", "")
  local c = r.AddMediaItemToTrack(tmp)
  r.SetItemStateChunk(c, chunk, false)
  local ctk = r.GetActiveTake(c)
  if not ctk then r.DeleteTrackMediaItem(tmp, c) return end
  neutralize(c)
  r.SetMediaItemTakeInfo_Value(ctk, "D_VOL", 1)            -- take volume stays a property of the take
  r.SetMediaItemInfo_Value(c, "D_FADEINLEN", fi and math.min(fi, len / 2) or 0)
  r.SetMediaItemInfo_Value(c, "D_FADEOUTLEN", fo and math.min(fo, len / 2) or 0)
  r.SelectAllMediaItems(0, false)
  r.SetMediaItemSelected(c, true)
  r.Main_OnCommand(CMD_GLUE, 0)
  local glued = r.GetSelectedMediaItem(0, 0)
  local gtk = glued and r.GetActiveTake(glued)
  local fn = gtk and r.GetMediaSourceFileName(r.GetMediaItemTake_Source(gtk))
  if fn and fn ~= "" and fn ~= r.GetMediaSourceFileName(r.GetMediaItemTake_Source(tk)) then
    r.SetMediaItemTake_Source(tk, r.PCM_Source_CreateFromFile(fn))
    r.SetMediaItemTakeInfo_Value(tk, "D_STARTOFFS", 0)
    r.SetMediaItemTakeInfo_Value(tk, "D_PLAYRATE", 1)
    r.SetMediaItemInfo_Value(item, "D_FADEINLEN", 0)
    r.SetMediaItemInfo_Value(item, "D_FADEOUTLEN", 0)
    r.SetMediaItemInfo_Value(item, "D_FADEINLEN_AUTO", 0)
    r.SetMediaItemInfo_Value(item, "D_FADEOUTLEN_AUTO", 0)
  else
    -- glue did not give a new file: keep the fades as item properties so nothing is lost
    if fi then r.SetMediaItemInfo_Value(item, "D_FADEINLEN", math.min(fi, len / 2)) end
    if fo then r.SetMediaItemInfo_Value(item, "D_FADEOUTLEN", math.min(fo, len / 2)) end
  end
  for k = r.CountTrackMediaItems(tmp) - 1, 0, -1 do
    r.DeleteTrackMediaItem(tmp, r.GetTrackMediaItem(tmp, k))
  end
end

---------------------------------------------------------------------------
-- Normalize the rendered take (take volume, nothing is rewritten)
---------------------------------------------------------------------------
NORM_OPTS = {
  { "Off",          "The new take keeps the level the chain gives it." },
  { "Peak 0 dB",    "Take volume set so the loudest sample hits 0 dBFS.", "0 dB" },
  { "Peak -1 dB",   "Take volume set so the loudest sample hits -1 dBFS.", "-1 dB" },
  { "Peak -3 dB",   "Take volume set so the loudest sample hits -3 dBFS.", "-3 dB" },
  { "-16 LUFS",     "Integrated loudness -16 LUFS (REAPER 6.x, or the SWS extension).", "-16 LU" },
  { "-23 LUFS",     "Integrated loudness -23 LUFS (REAPER 6.x, or the SWS extension).", "-23 LU" },
}
NORM_TARGET = { nil, { "peak", 0 }, { "peak", -1 }, { "peak", -3 }, { "lufs", -16 }, { "lufs", -23 } }

-- gain (linear) that brings the take to a target, measured by REAPER itself (fast); nil when not available
-- mode: 0 = integrated LUFS, 2 = peak
local function fastGain(take, mode, target)
  if not r.CalculateNormalization or not take then return nil end
  local src = r.GetMediaItemTake_Source(take)
  local it = r.GetMediaItemTake_Item(take)
  if not src or not it then return nil end
  local so = r.GetMediaItemTakeInfo_Value(take, "D_STARTOFFS")
  local rate = r.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")
  local ok, g = pcall(r.CalculateNormalization, src, mode, target, so, so + r.GetMediaItemInfo_Value(it, "D_LENGTH") * rate)
  if ok and type(g) == "number" and g > 0 and g < 1e7 then return g end
  return nil
end

-- slow way (sample by sample), only if the fast one is not there
local function takePeakSlow(take)
  local acc = r.CreateTakeAudioAccessor(take)
  if not acc then return nil end
  local src = r.GetMediaItemTake_Source(take)
  local sr = r.GetMediaSourceSampleRate(src)
  if not sr or sr <= 0 then sr = 48000 end
  local nch = math.max(1, r.GetMediaSourceNumChannels(src))
  local t0, t1 = r.GetAudioAccessorStartTime(acc), r.GetAudioAccessorEndTime(acc)
  local block = 8192
  local buf = r.new_array(block * nch)
  local peak = 0
  local t = t0
  while t < t1 do
    buf.clear()
    r.GetAudioAccessorSamples(acc, sr, nch, t, block, buf)
    local data = buf.table()
    for k = 1, #data do
      local v = data[k]
      if v < 0 then v = -v end
      if v > peak then peak = v end
    end
    t = t + block / sr
  end
  r.DestroyAudioAccessor(acc)
  return peak
end

function takePeak(take)
  local g = fastGain(take, 2, 0)                  -- gain to 0 dB peak = 1 / peak
  if g then return 1 / g end
  return takePeakSlow(take)
end

-- returns false when the chosen mode cannot run (LUFS without SWS)
-- the item volume is shared by every take: the take volume has to leave it out
function itemVolOf(take)
  local it = take and r.GetMediaItemTake_Item(take)
  local v = it and r.GetMediaItemInfo_Value(it, "D_VOL") or 1
  return (v and v > 0.0001) and v or 1
end

function normalizeTake(take)
  local target = NORM_TARGET[cfg.norm]
  if not target or not take then return true end
  local iv = itemVolOf(take)
  r.SetMediaItemTakeInfo_Value(take, "D_VOL", 1 / iv)
  if target[1] == "peak" then
    local pk = takePeak(take)
    if pk and pk > 0 then
      r.SetMediaItemTakeInfo_Value(take, "D_VOL", 10 ^ (target[2] / 20) / pk / iv)
    end
  else
    local g = fastGain(take, 0, target[2])        -- REAPER's own loudness gain: no SWS needed
    if g then
      r.SetMediaItemTakeInfo_Value(take, "D_VOL", g / iv)
    else
      if not r.NF_AnalyzeTakeLoudness_IntegratedOnly then return false end
      local ok, lufs = r.NF_AnalyzeTakeLoudness_IntegratedOnly(take)
      if ok and lufs and lufs > -150 then
        r.SetMediaItemTakeInfo_Value(take, "D_VOL", 10 ^ ((target[2] - lufs) / 20) / iv)
      end
    end
  end
  return true
end

---------------------------------------------------------------------------
-- Render
---------------------------------------------------------------------------
-- one render pass over all items (the new take always becomes active)
local ABORT = "BR_ABORT"

local function selectedGuids()
  local t = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do
    local _, g = r.GetSetMediaItemInfo_String(r.GetSelectedMediaItem(0, i), "GUID", "", false)
    t[g] = true
  end
  return t
end

-- Cancel: closes the render's undo block, undoes it and selects what you had selected.
-- Only if that block is really on top of the undo list, so nothing of yours is ever undone
local function rollBack(desc, selWas)
  r.Undo_EndBlock(desc, -1)
  if r.Undo_CanUndo2(0) == desc then r.Undo_DoUndo2(0) end
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    local _, g = r.GetSetMediaItemInfo_String(it, "GUID", "", false)
    r.SetMediaItemSelected(it, selWas[g] == true)
  end
  r.UpdateArrange()
end

function renderPass(items, holder, tmp, tag, reverse)
  local done = 0
  if cfg.proc == 2 then
    local keepUse = cfg.use
    cfg.use = 1
    done = processSelection(items, holder, tmp, tag)
    cfg.use = keepUse
  else
    for _, item in ipairs(items) do
      local tk = r.GetActiveTake(item)
      if tk and not r.TakeIsMIDI(tk) then
        -- Normal mode: the item volume stays on during the render, so it is the input level of the chain
        local st = neutralize(item, not reverse)
        local srcTk, newTk
        if reverse then
          srcTk, newTk = processReverse(item, holder, tmp)
        else
          srcTk, newTk = processNormal(item, holder, tmp)
        end
        restore(item, st)
        -- no new take: Cancel in REAPER's render window (or the render failed). Everything stops here
        if not newTk then error(ABORT, 0) end
        if newTk and not reverse and math.abs(st.D_VOL - 1) > 0.0001 and st.D_VOL > 0 then
          -- the volume is inside the render now: the item goes back to 0 dB and the new take plays at its
          -- own level; the source take goes back to full volume too (the lower volume stays only inside the render)
          r.SetMediaItemInfo_Value(item, "D_VOL", 1)
        end
        if newTk then
          nameNewTake(srcTk, newTk, tag)
          r.SetActiveTake(newTk)
          done = done + 1
        end
      end
    end
  end
  return done
end


-- undo of the last render, as one click (only while it is still the last thing in REAPER's undo list)
LAST_RENDER = nil
function canUndoRender()
  return LAST_RENDER ~= nil and r.Undo_CanUndo2(0) == LAST_RENDER
end
function undoLastRender()
  if not canUndoRender() then LAST_RENDER = nil status = "Nothing to undo" return end
  r.Main_OnCommand(40029, 0)
  LAST_RENDER = nil
  status = "Render undone"
end

-- how long the rendered items will be (shown under the plugin list)
function estimateText()
  local s = selInfo()
  if s.n == 0 then return "" end
  if cfg.keepCut == 1 and cfg.mode == 1 then
    return string.format("Longest item %.2f s  ·  cut kept", s.longest)
  end
  if cfg.tail > 0 then
    local times = math.max(1, math.floor(cfg.times))
    return string.format("Longest item %.2f s  ·  result %.2f s", s.longest, s.longest + cfg.tail * times)
  end
  return string.format("Longest item %.2f s  ·  result + auto tail", s.longest)
end

-- where the render goes (Output > Result)
OUT_OPTS = {
  { "Current item",      "The render becomes a new take of the item (the original take stays in it).", "Current" },
  { "New item right",    "The original item is left as it was; the render goes on the same track, after it (on the next marker, if Snap to markers is on).", "Item right" },
  { "New track",         "The original item is left as it was; the render goes on a new track below it.", "New track" },
  { "New track + mute",  "Like New track, and the original item is muted so you hear only the render.", "Track+mute" },
  { "At edit cursor",    "The original item is left as it was; the render goes on the same track, from the edit cursor (or the next marker, if Snap to markers is on).", "At cursor" },
}
-- the list the Result drop-down shows (a value saved by an older version that is no longer in the list goes back to the first)
function outOpts()
  if cfg.out > #OUT_OPTS then cfg.out = 1 end
  return OUT_OPTS
end

-- sends the render of an item somewhere else: the finished item is copied (chunk), only the rendered take is kept in
-- the copy, and the original item goes back exactly as it was before the render
-- the rendered take of an item as plain data, so it can be put anywhere later
local REC_ITEM = { "D_FADEINLEN", "D_FADEOUTLEN", "D_VOL", "D_FADEINDIR", "D_FADEOUTDIR", "C_FADEINSHAPE", "C_FADEOUTSHAPE" }
local REC_TAKE = { "D_STARTOFFS", "D_PLAYRATE", "D_VOL", "D_PAN", "D_PITCH", "B_PPITCH" }
function takeRecord(it)
  local tk = r.GetActiveTake(it)
  local rec = { pos = ipos(it), len = ilen(it), item = {}, take = {} }
  for _, k in ipairs(REC_ITEM) do rec.item[k] = r.GetMediaItemInfo_Value(it, k) end
  for _, k in ipairs(REC_TAKE) do rec.take[k] = r.GetMediaItemTakeInfo_Value(tk, k) end
  rec.file = r.GetMediaSourceFileName(r.GetMediaItemTake_Source(tk))
  local _, nm = r.GetSetMediaItemTakeInfo_String(tk, "P_NAME", "", false)
  rec.name = nm
  return rec
end

local function addRecordTake(item, rec, name)
  local nt = r.AddTakeToMediaItem(item)
  r.SetMediaItemTake_Source(nt, r.PCM_Source_CreateFromFile(rec.file))
  for _, k in ipairs(REC_TAKE) do r.SetMediaItemTakeInfo_Value(nt, k, rec.take[k]) end
  r.GetSetMediaItemTakeInfo_String(nt, "P_NAME", name or rec.name, true)
  return nt
end

-- a brand new item with one take only: the rendered one (same audio file, same offset)
local function addRecordItem(track, pos, rec, name)
  local n = r.AddMediaItemToTrack(track)
  r.SetMediaItemInfo_Value(n, "D_POSITION", pos)
  r.SetMediaItemInfo_Value(n, "D_LENGTH", rec.len)
  for _, k in ipairs(REC_ITEM) do r.SetMediaItemInfo_Value(n, k, rec.item[k]) end
  r.SetActiveTake(addRecordTake(n, rec, name))
  return n
end

-- Variations: which item (and take) each version ended up in, for the Variations list in History
local function notePlaced(placed, v, item, take)
  if not placed then return end
  local _, ig = r.GetSetMediaItemInfo_String(item, "GUID", "", false)
  local _, tg = r.GetSetMediaItemTakeInfo_String(take or r.GetActiveTake(item), "GUID", "", false)
  placed[v] = placed[v] or {}
  table.insert(placed[v], { item = ig, take = tg })
end

local function newResultTrack(src, below, suffix)
  local idx = math.floor(r.GetMediaTrackInfo_Value(src, "IP_TRACKNUMBER")) + below   -- 1-based = index of the track below
  r.InsertTrackAtIndex(idx, false)
  local dest = r.GetTrack(0, idx)
  local _, nm = r.GetSetMediaTrackInfo_String(src, "P_NAME", "", false)
  r.GetSetMediaTrackInfo_String(dest, "P_NAME", "BR " .. (nm ~= "" and nm or "render") .. suffix, true)
  r.SetMediaTrackInfo_Value(dest, "I_CUSTOMCOLOR", r.GetMediaTrackInfo_Value(src, "I_CUSTOMCOLOR"))
  local above = r.GetTrack(0, idx - 1)             -- under the last track of a folder: the new one stays inside
  local depth = above and r.GetMediaTrackInfo_Value(above, "I_FOLDERDEPTH") or 0
  if depth < 0 then
    r.SetMediaTrackInfo_Value(above, "I_FOLDERDEPTH", 0)
    r.SetMediaTrackInfo_Value(dest, "I_FOLDERDEPTH", depth)
  end
  return dest
end

-- earliest first: rows made at the edit cursor keep the order of the originals
local function byPosition(items, orig)
  local t = {}
  for _, it in ipairs(items) do if orig[it] then t[#t + 1] = it end end
  table.sort(t, function(a, b) return orig[a].pos < orig[b].pos end)
  return t
end

-- project markers (not regions), earliest first
local function markerList()
  local t, i = {}, 0
  while true do
    local ret, isRegion, pos = r.EnumProjectMarkers(i)
    if not ret or ret == 0 then break end
    if not isRegion then t[#t + 1] = pos end
    i = i + 1
  end
  table.sort(t)
  return t
end

-- where the results of a row start (Item right, At edit cursor). lens = their lengths, in order.
-- With Snap to markers each one goes on the next marker that is free (never on top of the one before);
-- with no marker left they follow each other, with the gap in between
local function rowPositions(freeFrom, fallback, lens)
  local gap = math.max(0, cfg.resGap)
  local marks = (cfg.snapMk == 1) and markerList() or {}
  local out = {}
  for i, len in ipairs(lens) do
    local pos
    for _, m in ipairs(marks) do
      if m >= freeFrom - 0.000001 then pos = m break end
    end
    pos = pos or fallback
    out[i] = pos
    freeFrom = pos + len
    fallback = freeFrom + gap
  end
  return out
end

-- At edit cursor: one row per track, from the cursor; results with the same place in their row start together.
-- lists[item] = records; returns at[item][n]
local function cursorRows(order, lists, editPos)
  local rows, tracks, lens = {}, {}, {}
  for _, it in ipairs(order) do
    if lists[it] and r.ValidatePtr(it, "MediaItem*") then
      local tr = r.GetMediaItem_Track(it)
      if not rows[tr] then rows[tr] = {}; tracks[#tracks + 1] = tr end
      for v, rec in ipairs(lists[it]) do table.insert(rows[tr], { it = it, v = v, len = rec.len }) end
    end
  end
  for _, tr in ipairs(tracks) do
    for j, e in ipairs(rows[tr]) do lens[j] = math.max(lens[j] or 0, e.len) end
  end
  local pos = rowPositions(editPos, editPos, lens)
  local at = {}
  for _, tr in ipairs(tracks) do
    for j, e in ipairs(rows[tr]) do
      at[e.it] = at[e.it] or {}
      at[e.it][e.v] = pos[j]
    end
  end
  return at
end

-- the items under a selected folder item, on the tracks inside that folder, move as one block:
-- groupOf[item] = { s, e } of its folder item (the outermost one when folders are nested)
local function folderGroups(items, folders)
  local list = {}
  for _, f in ipairs(folders) do
    local tr = r.GetMediaItem_Track(f)
    local desc, d = {}, 1
    for i = math.floor(r.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")), r.CountTracks(0) - 1 do
      local t2 = r.GetTrack(0, i)
      desc[t2] = true
      d = d + r.GetMediaTrackInfo_Value(t2, "I_FOLDERDEPTH")
      if d <= 0 then break end
    end
    list[#list + 1] = { item = f, track = tr, s = ipos(f), e = ipos(f) + ilen(f), desc = desc,
                        n = r.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER") }
  end
  table.sort(list, function(a, b) return a.n < b.n end)
  local groupOf = {}
  for _, it in ipairs(items) do
    local tr, p0 = r.GetMediaItem_Track(it), ipos(it)
    for _, g in ipairs(list) do
      if g.desc[tr] and p0 < g.e and p0 + ilen(it) > g.s then groupOf[it] = g break end
    end
  end
  return groupOf
end

-- New item right / At edit cursor with folder children: each block keeps the distances between its items.
-- lists[item] = records (pos, len); returns at[item][n]. An item outside any folder is a block of its own
local function blockPlaces(order, orig, lists, groupOf, mode, editPos)
  local blocks, byKey = {}, {}
  for _, it in ipairs(order) do
    if lists[it] and r.ValidatePtr(it, "MediaItem*") then
      local g, o = groupOf[it], orig[it]
      local key = g or it
      local b = byKey[key]
      if not b then
        b = { items = {}, e = g and g.e or (o.pos + o.len), n = 0 }
        byKey[key] = b; blocks[#blocks + 1] = b
      end
      b.items[#b.items + 1] = it
      b.e = math.max(b.e, o.pos + o.len)
      b.n = math.max(b.n, #lists[it])
    end
  end
  local at, gap = {}, math.max(0, cfg.resGap)
  local function span(b, v)                           -- where version v of the block starts and ends now
    local s, e
    for _, it in ipairs(b.items) do
      local rec = lists[it][v]
      if rec then
        s = math.min(s or rec.pos, rec.pos)
        e = math.max(e or (rec.pos + rec.len), rec.pos + rec.len)
      end
    end
    return s or 0, e or 0
  end
  local function put(b, v, start)
    local s = span(b, v)
    for _, it in ipairs(b.items) do
      local rec = lists[it][v]
      if rec then
        at[it] = at[it] or {}
        at[it][v] = start + (rec.pos - s)
      end
    end
  end
  local all, lens = {}, {}
  for _, b in ipairs(blocks) do
    if mode == 2 then all, lens = {}, {} end
    for v = 1, b.n do
      local s, e = span(b, v)
      all[#all + 1] = { b = b, v = v }
      lens[#lens + 1] = e - s
    end
    if mode == 2 then                                 -- right of its own block
      local pos = rowPositions(b.e, b.e + gap, lens)
      for j, x in ipairs(all) do put(x.b, x.v, pos[j]) end
    end
  end
  if mode == 5 then                                   -- one single row from the edit cursor
    local pos = rowPositions(editPos, editPos, lens)
    for j, x in ipairs(all) do put(x.b, x.v, pos[j]) end
  end
  return at
end

-- New track with folder children: one copy of the whole folder per version (tracks, their settings and the folder
-- item), holding that version of the clips. lists[item] = records; nameFor(item, v, rec) = take name or nil.
-- Returns the new items and handled[item] = true for the items dealt with here
local function folderCopies(order, lists, groupOf, mute, nameFor, placed)
  local newItems, handled, groups, members = {}, {}, {}, {}
  for _, it in ipairs(order) do
    local g = groupOf[it]
    if g and lists[it] and r.ValidatePtr(it, "MediaItem*") then
      if not members[g] then members[g] = {}; groups[#groups + 1] = g end
      table.insert(members[g], it)
    end
  end
  for _, g in ipairs(groups) do
    -- the tracks of the folder; "extra" = parent folders that its last track closes too
    local first = math.floor(r.GetMediaTrackInfo_Value(g.track, "IP_TRACKNUMBER")) - 1
    local tracks, d = { g.track }, 1
    for i = first + 1, r.CountTracks(0) - 1 do
      local t = r.GetTrack(0, i)
      tracks[#tracks + 1] = t
      d = d + r.GetMediaTrackInfo_Value(t, "I_FOLDERDEPTH")
      if d <= 0 then break end
    end
    local extra = math.max(0, -d)
    local last = tracks[#tracks]
    local lastDepth = r.GetMediaTrackInfo_Value(last, "I_FOLDERDEPTH") + extra
    r.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", lastDepth)   -- close this folder only, so the copies sit beside it
    local indexOf = {}
    for j, t in ipairs(tracks) do indexOf[t] = j end
    local n = 0
    for _, it in ipairs(members[g]) do n = math.max(n, #lists[it]) end
    local _, fname = r.GetSetMediaTrackInfo_String(g.track, "P_NAME", "", false)
    local fpos, flen = ipos(g.item), ilen(g.item)
    local tail                                                    -- last track of the lowest copy
    for v = n, 1, -1 do                                           -- each copy goes right under the original: 1 ends on top
      local had = {}
      for i = 0, r.CountTracks(0) - 1 do had[r.GetTrack(0, i)] = true end
      r.SetOnlyTrackSelected(tracks[1])
      for j = 2, #tracks do r.SetTrackSelected(tracks[j], true) end
      r.Main_OnCommand(40062, 0)                                  -- Track: Duplicate tracks
      local copy = {}
      for i = 0, r.CountTracks(0) - 1 do
        local t = r.GetTrack(0, i)
        if not had[t] then copy[#copy + 1] = t end
      end
      if #copy ~= #tracks then error("the folder could not be duplicated") end
      tail = tail or copy[#copy]
      for j, t in ipairs(copy) do                                 -- only the folder item stays, the clips are the new ones
        local kept = false
        for k = r.CountTrackMediaItems(t) - 1, 0, -1 do
          local x = r.GetTrackMediaItem(t, k)
          if j == 1 and not kept and math.abs(ipos(x) - fpos) < 0.000001 and math.abs(ilen(x) - flen) < 0.000001 then
            kept = true
            r.SetMediaItemInfo_Value(x, "B_MUTE", 0)
            newItems[#newItems + 1] = x
          else
            r.DeleteTrackMediaItem(t, x)
          end
        end
      end
      r.GetSetMediaTrackInfo_String(copy[1], "P_NAME",
        "BR " .. (fname ~= "" and fname or "folder") .. ((n > 1) and (" " .. v) or ""), true)
      for _, it in ipairs(members[g]) do
        local rec = lists[it][v]
        if rec then
          local dest = copy[indexOf[r.GetMediaItem_Track(it)]]
          newItems[#newItems + 1] = addRecordItem(dest, rec.pos, rec, nameFor and nameFor(it, v, rec))
          notePlaced(placed, v, newItems[#newItems])
        end
      end
    end
    if tail and extra > 0 then                                    -- the parent folders close after the last copy
      r.SetMediaTrackInfo_Value(tail, "I_FOLDERDEPTH", r.GetMediaTrackInfo_Value(tail, "I_FOLDERDEPTH") - extra)
    elseif extra > 0 then
      r.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", lastDepth - extra)
    end
    if mute then r.SetMediaTrackInfo_Value(g.track, "B_MUTE", 1) end
    for _, it in ipairs(members[g]) do handled[it] = true end
  end
  return newItems, handled
end

function redirectOutput(items, orig, startTakes, editPos, groupOf)
  local newItems, trackFor = {}, {}
  local mode = cfg.out
  local order = byPosition(items, orig)
  local blocks = groupOf and next(groupOf) ~= nil and (mode == 2 or mode == 5)
  local atCursor, atBlock
  if mode == 5 or blocks then                       -- all the lengths first: the rows are laid out together
    local lists = {}
    for _, it in ipairs(order) do
      if r.ValidatePtr(it, "MediaItem*") then
        local tk = r.GetActiveTake(it)
        if tk and tk ~= startTakes[it] then lists[it] = { { pos = ipos(it), len = ilen(it) } } end
      end
    end
    if blocks then atBlock = blockPlaces(order, orig, lists, groupOf, mode, editPos)
    else atCursor = cursorRows(order, lists, editPos) end
  end
  local handled = {}
  if (mode == 3 or mode == 4) and groupOf and next(groupOf) ~= nil then   -- folder children: a copy of the folder
    local lists = {}
    for _, it in ipairs(order) do
      if groupOf[it] and r.ValidatePtr(it, "MediaItem*") then
        local tk = r.GetActiveTake(it)
        if tk and tk ~= startTakes[it] then
          lists[it] = { takeRecord(it) }
          r.SetItemStateChunk(it, orig[it].chunk, false)
        end
      end
    end
    newItems, handled = folderCopies(order, lists, groupOf, mode == 4)
  end
  for _, it in ipairs(order) do
    local o = orig[it]
    if not handled[it] and r.ValidatePtr(it, "MediaItem*") then
      local tk = r.GetActiveTake(it)
      if tk and tk ~= startTakes[it] then
        local rec = takeRecord(it)
        local src = r.GetMediaItem_Track(it)
        local dest, pos = src, rec.pos
        if atBlock then
          pos = atBlock[it][1]
        elseif mode == 2 then
          pos = rowPositions(o.pos + o.len, o.pos + o.len + math.max(0, cfg.resGap), { rec.len })[1]
        elseif mode == 5 then
          pos = atCursor[it][1]
        else
          trackFor[src] = trackFor[src] or newResultTrack(src, 0, "")
          dest = trackFor[src]
        end
        local n = addRecordItem(dest, pos, rec)
        -- the original item as it was
        r.SetItemStateChunk(it, o.chunk, false)
        if mode == 4 then r.SetMediaItemInfo_Value(it, "B_MUTE", 1) end
        newItems[#newItems + 1] = n
      end
    end
  end
  return newItems
end

-- Variations: results[item] holds one record per variation; the original items are already as before
function placeVariations(items, orig, results, editPos, tag, groupOf, folderMix, placed)
  local newItems, trackFor = {}, {}
  local mode = folderMix and 6 or cfg.out           -- 6: the versions of a folder mix, in a row on its new track
  local order = byPosition(items, orig)
  local atBlock = groupOf and next(groupOf) ~= nil and (mode == 2 or mode == 5)
                  and blockPlaces(order, orig, results, groupOf, mode, editPos) or nil
  local atCursor = (mode == 5 and not atBlock) and cursorRows(order, results, editPos) or nil
  local function namer(it)                          -- take names of the variations of one item
    local _, srcName = r.GetSetMediaItemTakeInfo_String(r.GetActiveTake(it), "P_NAME", "", false)
    local root = rootName(srcName)
    local first = tonumber(nextNumber(it, root))
    return function(v, rec)
      if cfg.nameMode == 2 then return root .. "_" .. string.format("%02d", first + v - 1) end
      if cfg.nameMode == 3 then return root .. " [" .. tag .. "] " .. string.format("%02d", first + v - 1) end
      return rec.name .. "_" .. string.format("%02d", v)
    end
  end
  local handled = {}
  if (mode == 3 or mode == 4) and groupOf and next(groupOf) ~= nil then   -- folder children: copies of the folder
    local names = {}
    for _, it in ipairs(order) do
      if groupOf[it] and results[it] and r.ValidatePtr(it, "MediaItem*") then names[it] = namer(it) end
    end
    newItems, handled = folderCopies(order, results, groupOf, mode == 4,
                                     function(it, v, rec) return names[it](v, rec) end, placed)
  end
  for _, it in ipairs(order) do
    local o, list = orig[it], results[it]
    if list and not handled[it] and r.ValidatePtr(it, "MediaItem*") then
      local src = r.GetMediaItem_Track(it)
      local was = r.GetActiveTake(it)
      local nameFor = namer(it)
      if mode == 1 then
        -- one take per variation on the item itself
        local rec1, len = list[1], ilen(it)
        for _, rec in ipairs(list) do len = math.max(len, rec.len) end
        if math.abs(o.pos - rec1.pos) > 0.000001 then      -- Reverse + tail: the item starts earlier
          takesShift(it, o.pos - rec1.pos)
          r.SetMediaItemInfo_Value(it, "B_LOOPSRC", 0)
          r.SetMediaItemInfo_Value(it, "D_POSITION", rec1.pos)
        end
        for _, k in ipairs(REC_ITEM) do r.SetMediaItemInfo_Value(it, k, rec1.item[k]) end
        r.SetMediaItemInfo_Value(it, "D_LENGTH", len)
        local firstTake
        for v, rec in ipairs(list) do
          local nt = addRecordTake(it, rec, nameFor(v, rec))
          firstTake = firstTake or nt
          notePlaced(placed, v, it, nt)
        end
        r.SetActiveTake((cfg.use == 1) and firstTake or was)
        newItems[#newItems + 1] = it
      else
        local right
        if mode == 6 and #list > 0 then            -- the first one where the folder is, the others after it
          local lens = {}
          for v = 2, #list do lens[v - 1] = list[v].len end
          local free = list[1].pos + list[1].len
          right = rowPositions(free, free + math.max(0, cfg.resGap), lens)
          table.insert(right, 1, list[1].pos)
        elseif mode == 2 and not atBlock then
          local lens = {}
          for v, rec in ipairs(list) do lens[v] = rec.len end
          right = rowPositions(o.pos + o.len, o.pos + o.len + math.max(0, cfg.resGap), lens)
        end
        for v, rec in ipairs(list) do
          local dest, pos = src, rec.pos
          if atBlock then
            pos = atBlock[it][v]
          elseif mode == 2 or mode == 6 then
            pos = right[v]
          elseif mode == 5 then
            pos = atCursor[it][v]
          else
            trackFor[src] = trackFor[src] or {}
            trackFor[src][v] = trackFor[src][v] or newResultTrack(src, v - 1, " " .. v)
            dest = trackFor[src][v]
          end
          newItems[#newItems + 1] = addRecordItem(dest, pos, rec, nameFor(v, rec))
          notePlaced(placed, v, newItems[#newItems])
        end
        if mode == 4 then r.SetMediaItemInfo_Value(it, "B_MUTE", 1) end
        if mode == 6 then r.DeleteTrackMediaItem(src, it) end   -- only the versions stay, not the plain mix
      end
    end
  end
  return newItems
end

local function findActionByName(part, avoid)
  local sec = r.SectionFromUniqueID(0)
  local i = 0
  while true do
    local id, name = r.kbd_enumerateActions(sec, i)
    if not id or id == 0 then break end
    if name and name:find(part, 1, true) and not (avoid and name:find(avoid, 1, true)) then return id end
    i = i + 1
  end
end

local function moveAfterFolder(stemTr, ftr)
  local tracks = {}
  for i = 0, r.CountTracks(0) - 1 do
    local t = r.GetTrack(0, i)
    if t ~= stemTr then tracks[#tracks + 1] = t end
  end
  local pos
  for i, t in ipairs(tracks) do if t == ftr then pos = i break end end
  if not pos then return end
  local d, last = 1, pos
  for i = pos + 1, #tracks do
    d = d + r.GetMediaTrackInfo_Value(tracks[i], "I_FOLDERDEPTH")
    last = i
    if d <= 0 then break end
  end
  local nextTr = tracks[last + 1]
  local before = r.CountTracks(0)
  if nextTr then before = math.floor(r.GetMediaTrackInfo_Value(nextTr, "IP_TRACKNUMBER")) - 1 end
  r.SetOnlyTrackSelected(stemTr)
  r.ReorderSelectedTracks(before, 0)
  r.SetMediaTrackInfo_Value(stemTr, "I_FOLDERDEPTH", 0)
end

local function makeFolderMix(folders, muteOrig)
  local act = findActionByName("Render selected area of tracks to stereo post-fader stem tracks", "mono")
  if not act then return nil, "REAPER's stem render action was not found" end
  local ts, te = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
  local selT = {}
  for i = 0, r.CountSelectedTracks(0) - 1 do selT[#selT + 1] = r.GetSelectedTrack(0, i) end
  local out = {}
  for _, fi in ipairs(folders) do
    local ftr = r.GetMediaItem_Track(fi)
    local p0 = ipos(fi)
    local muteBefore = r.GetMediaTrackInfo_Value(ftr, "B_MUTE")
    local had = {}
    for i = 0, r.CountTracks(0) - 1 do had[r.GetTrack(0, i)] = true end
    r.GetSet_LoopTimeRange(true, false, p0, p0 + ilen(fi), false)
    r.SetOnlyTrackSelected(ftr)
    r.Main_OnCommand(act, 0)
    -- the action mutes the original: put it back, unless Result is "New track + mute"
    r.SetMediaTrackInfo_Value(ftr, "B_MUTE", muteOrig and 1 or muteBefore)
    local stemTr
    for i = 0, r.CountTracks(0) - 1 do
      local t = r.GetTrack(0, i)
      if not had[t] then stemTr = t break end
    end
    local it = stemTr and r.CountTrackMediaItems(stemTr) > 0 and r.GetTrackMediaItem(stemTr, 0)
    if not it then
      r.GetSet_LoopTimeRange(true, false, ts, te, false)
      return nil, "Render cancelled: everything is as before"
    end
    moveAfterFolder(stemTr, ftr)
    local _, nm = r.GetSetMediaTrackInfo_String(ftr, "P_NAME", "", false)
    r.GetSetMediaTrackInfo_String(stemTr, "P_NAME", "BR " .. (nm ~= "" and nm or "folder"), true)
    r.SetMediaTrackInfo_Value(stemTr, "B_MUTE", 0)
    out[#out + 1] = it
  end
  r.GetSet_LoopTimeRange(true, false, ts, te, false)
  r.SetOnlyTrackSelected(selT[1] or r.GetTrack(0, 0))
  for i = 2, #selT do r.SetTrackSelected(selT[i], true) end
  return out
end

function doRender()
  stopVariPlay()
  stopPreview()
  ensureHolderOnline()
  local holder = findHolder()
  if not holder or r.TrackFX_GetCount(holder) == 0 then
    status = "No plugin: click '+ Add plugin'" return
  end
  if r.GetMediaTrackInfo_Value(holder, "I_FXEN") == 0 then
    status = "The FX chain is off: switch FX on to render" return
  end
  if r.TrackFX_GetOffline then
    for i = 0, r.TrackFX_GetCount(holder) - 1 do
      if r.TrackFX_GetOffline(holder, i) then status = fxName(i) .. " is offline: put it online and render again" return end
    end
  end
  if cfg.proc == 2 then cfg.proc = 1 end         -- Selection was removed (an old saved setting)
  local work, folderList = workItems()
  local nSel = #work
  if nSel == 0 then
    status = (cfg.proc == 3) and "Folder: select a folder item" or "No items selected" return
  end
  local reverse = (cfg.mode == 2)
  if reverse and cfg.tail <= 0 then status = "Reverse needs a manual Tail (above 0)" return end
  if reverse and cfg.proc == 2 then
    status = "Reverse only works in Clip by clip or Folder" return
  end
  -- Variations: N renders, each from the original, each with its own Chaos
  local variOn = math.floor(cfg.variN) > 0
  local nVar = variOn and math.floor(cfg.variN) or 1
  if variOn then
    if cfg.vary <= 0 then status = "Variations need Chaos above 0, or they all sound the same" return end
    local any = false
    for i = 0, r.TrackFX_GetCount(holder) - 1 do if varyOn(holder, i) then any = true end end
    if not any then status = "Variations: Chaos is switched off on every plugin" return end
  end
  local editPos = r.GetCursorPosition()
  local selWas = selectedGuids()
  -- folder mix: the folder item is replaced by the mix of its children, on a new track; the chain works on that
  local folderMix = (cfg.proc == 3)
  local OUTM = folderMix and 1 or cfg.out         -- where the render goes once the items are known
  local undoOpen = false
  if folderMix then
    r.Undo_BeginBlock(); undoOpen = true
    r.PreventUIRefresh(1)
    local mix, err = makeFolderMix(work, cfg.out == 4)
    r.PreventUIRefresh(-1)
    if not mix then
      rollBack("GBFR BeaRender: folder mix failed", selWas)
      status = err return
    end
    work = mix
  end

  local items, startTakes = {}, {}
  for _, it in ipairs(work) do
    items[#items + 1] = it
    startTakes[it] = r.GetActiveTake(it)
  end
  -- takes that existed before the render (never touched)
  local existing = {}
  for _, it in ipairs(items) do
    for t = 0, r.CountTakes(it) - 1 do
      local tk = r.GetTake(it, t)
      if tk then existing[tostring(tk)] = true end
    end
  end
  local groupOf = (not folderMix) and folderGroups(items, folderList) or {}
  local orig = {}                                  -- state of every item before the render (for the other outputs)
  if OUTM > 1 or variOn then
    for _, it in ipairs(items) do
      local _, ch = r.GetItemStateChunk(it, "", false)
      orig[it] = { chunk = ch, pos = ipos(it), len = ilen(it) }
    end
  end
  SLOT_HOLD = r.time_precise() + 3600           -- the slot is not touched while the render runs
  local tag = chainTag() .. (reverse and " rev" or "")
  local times = math.max(1, math.floor(cfg.times))

  if not undoOpen then r.Undo_BeginBlock() end
  r.PreventUIRefresh(1)
  r.InsertTrackAtIndex(r.CountTracks(0), false)
  local tmp = r.GetTrack(0, r.CountTracks(0) - 1)

  local done = 0
  local normFail = false
  local normDone = {}                    -- takes already normalized by the last pass: no second measurement
  local function normalizeActive()
    for _, it in ipairs(items) do
      if r.ValidatePtr(it, "MediaItem*") then
        local tk = r.GetActiveTake(it)
        if tk ~= startTakes[it] and not normDone[tostring(tk)] and not normalizeTake(tk) then normFail = true end
      end
    end
  end
  -- render of the render: every pass processes the take made by the pass before.
  -- Pass 1 always uses your settings; with Chaos above 0 the following passes move the
  -- parameters around your settings, so each one goes through a slightly different chain.
  -- At the end every plugin is put back exactly as you set it.
  local varying = (cfg.vary > 0 and (times > 1 or variOn))
  local snap = varying and snapshotChain(holder) or nil
  -- with Repeat every pass keeps the level of the first one: the peak of pass 1 is the reference,
  -- every following pass is brought back to it with the take volume
  local match = (times > 1) and cfg.matchLvl == 1
  local refPeak = {}
  local function matchLevels(pass)
    for _, it in ipairs(items) do
      if r.ValidatePtr(it, "MediaItem*") then
        local tk = r.GetActiveTake(it)
        if tk and tk ~= startTakes[it] and not r.TakeIsMIDI(tk) then
          local iv = itemVolOf(tk)
          r.SetMediaItemTakeInfo_Value(tk, "D_VOL", 1 / iv)
          local pk = takePeak(tk)
          if pass == 1 then
            refPeak[it] = pk
          elseif pk and pk > 0 and refPeak[it] and refPeak[it] > 0 then
            r.SetMediaItemTakeInfo_Value(tk, "D_VOL", refPeak[it] / pk / iv)
          end
        end
      end
    end
  end
  local function runPasses()
    for pass = 1, times do
      if snap and (pass > 1 or variOn) then
        restoreChain(holder, snap)
        for fx = 0, r.TrackFX_GetCount(holder) - 1 do
          if varyOn(holder, fx) then randomizeParams(holder, fx, cfg.vary / 100) end
        end
      end
      done = renderPass(items, holder, tmp, tag, reverse)
      if done == 0 then break end
      if match then
        -- Normalize on: every pass is normalized to the target chosen in the Normalize menu;
        -- Normalize off (or LUFS without SWS): every pass is brought back to the level of the first one
        local byMenu = NORM_TARGET[cfg.norm] ~= nil
        if byMenu then
          for _, it in ipairs(items) do
            if r.ValidatePtr(it, "MediaItem*") then
              local tk = r.GetActiveTake(it)
              if tk and tk ~= startTakes[it] and not r.TakeIsMIDI(tk) then
                if not normalizeTake(tk) then byMenu = false break end
                normDone[tostring(tk)] = true
              end
            end
          end
        end
        if not byMenu then matchLevels(pass) end
      end
    end
  end

  -- repeated render: keep only the source take and the last one, delete the rest
  local function keepLast()
    if times <= 1 then return end
    for _, it in ipairs(items) do
      if r.ValidatePtr(it, "MediaItem*") then
        local final = r.GetActiveTake(it)
        local toDelete = {}
        for t = 0, r.CountTakes(it) - 1 do
          local tk = r.GetTake(it, t)
          if tk and tk ~= final and not existing[tostring(tk)] then toDelete[#toDelete + 1] = tk end
        end
        for _, tk in ipairs(toDelete) do
          r.SetActiveTake(tk)
          selectOnly(it)
          r.Main_OnCommand(CMD_DELETE_TAKE, 0)
        end
        if final then
          r.SetActiveTake(final)
          -- numbered names: the kept take gets the next number after the source
          if (cfg.nameMode == 2 or cfg.nameMode == 3) and startTakes[it] then
            r.GetSetMediaItemTakeInfo_String(final, "P_NAME", "", true)
            nameNewTake(startTakes[it], final, tag)
          end
        end
      end
    end
  end

  -- fades on the rendered items: off / automatic (short, against clicks) / manual
  local function printFades()
    local function fadeLen(v, auto) if v < 0 then return nil end return (v == 0) and auto or v / 1000 end
    local fi, fo = fadeLen(cfg.fadeIn, 0.003), fadeLen(cfg.fadeOut, 0.015)
    for _, it in ipairs(items) do
      if r.ValidatePtr(it, "MediaItem*") and (fi or fo) then
        if cfg.keepCut == 1 and cfg.mode == 1 then
          -- no printing: it would cut the take down to the item; the fades stay as item fades
          local l = ilen(it)
          if fi then r.SetMediaItemInfo_Value(it, "D_FADEINLEN", math.min(fi, l / 2)) end
          if fo then r.SetMediaItemInfo_Value(it, "D_FADEOUTLEN", math.min(fo, l / 2)) end
        else
          bakeFades(it, tmp, fi, fo)
        end
      end
    end
  end

  local function putBack()                          -- the items as they were before the render
    for _, it in ipairs(items) do
      if r.ValidatePtr(it, "MediaItem*") then r.SetItemStateChunk(it, orig[it].chunk, false) end
    end
  end

  local results, made = {}, 0                       -- Variations: records per item, finished variations
  local states = {}                                 -- Variations: the plugins as each version left them
  local okPass, errPass = true, nil
  for v = 1, nVar do
    if v > 1 then                                   -- the items were put back: their takes are new objects
      normDone, existing = {}, {}
      for _, it in ipairs(items) do
        startTakes[it] = r.GetActiveTake(it)
        for t = 0, r.CountTakes(it) - 1 do existing[tostring(r.GetTake(it, t))] = true end
      end
    end
    okPass, errPass = pcall(function()
      runPasses()
      if done == 0 then return end
      keepLast()
      normalizeActive()
      printFades()
    end)
    if not okPass or done == 0 then break end
    if variOn then
      for _, it in ipairs(items) do
        if r.ValidatePtr(it, "MediaItem*") then
          local tk = r.GetActiveTake(it)
          if tk and tk ~= startTakes[it] then
            results[it] = results[it] or {}
            table.insert(results[it], takeRecord(it))
          end
        end
      end
      states[v] = variCapture(holder)             -- before the next version moves the plugins again
      putBack()
    end
    made = v
  end
  -- the plugins always go back to your settings, even if a pass failed
  local notBack = 0
  if snap then
    notBack = restoreChain(holder, snap)
    scheduleRestore(holder, snap)
  end
  if not okPass and errPass == ABORT then        -- Cancel: the project goes back as it was, nothing is kept
    r.DeleteTrack(tmp)
    r.PreventUIRefresh(-1)
    rollBack("GBFR BeaRender: render cancelled", selWas)
    LAST_RENDER = nil
    SLOT_HOLD = r.time_precise() + 3.0
    SLOT_BASE = nil
    status = "Render cancelled: everything is as before"
    return
  end
  if not okPass then
    -- a pass failed: clean up, keep what was done (Ctrl+Z undoes it), say what happened
    if variOn then
      putBack()
      placeVariations(items, orig, results, editPos, tag, groupOf, folderMix)
    end
    r.DeleteTrack(tmp)
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    r.Undo_EndBlock("GBFR BeaRender: render stopped", -1)
    LAST_RENDER = nil
    SLOT_HOLD = r.time_precise() + 3.0
    SLOT_BASE = nil
    status = "Render stopped: " .. (tostring(errPass):gsub("^.-:%d+:%s*", "")) .. (snap and "  ·  plugins are back to your settings" or "")
    return
  end

  local newItems = nil
  if variOn then
    done = 0
    for _, it in ipairs(items) do if results[it] then done = done + 1 end end
    local placed = {}
    newItems = placeVariations(items, orig, results, editPos, tag, groupOf, folderMix, placed)
    variStore(states, placed, made, times)
  elseif OUTM > 1 then
    newItems = redirectOutput(items, orig, startTakes, editPos, groupOf)
  end
  -- Use in Playlist OFF: the source take becomes active again
  if cfg.use ~= 1 and OUTM == 1 and not variOn then
    for it, tk in pairs(startTakes) do
      if r.ValidatePtr(it, "MediaItem*") and tk and r.ValidatePtr(tk, "MediaItem_Take*") then
        r.SetActiveTake(tk)
      end
    end
  end

  -- Folder: only the result stays on the stem track (the mixdown take it started from is removed)
  if folderMix and done > 0 then
    for it, st in pairs(startTakes) do
      if r.ValidatePtr(it, "MediaItem*") and st and r.ValidatePtr(st, "MediaItem_Take*") and r.CountTakes(it) > 1 then
        local last = r.GetTake(it, r.CountTakes(it) - 1)
        r.SelectAllMediaItems(0, false)
        r.SetMediaItemSelected(it, true)
        r.SetActiveTake(st)
        r.Main_OnCommand(40129, 0)                  -- Take: Delete active take from items
        if r.ValidatePtr(it, "MediaItem*") then
          local n = r.CountTakes(it)
          if n > 0 then r.SetActiveTake(r.GetTake(it, n - 1)) end
        end
      end
    end
  end
  r.DeleteTrack(tmp)
  r.SelectAllMediaItems(0, false)
  for _, item in ipairs(newItems or items) do
    if r.ValidatePtr(item, "MediaItem*") then r.SetMediaItemSelected(item, true) end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  local xs = (times > 1) and (" x" .. times .. (varying and " (chaos " .. cfg.vary .. " %)" or "")) or ""
  if variOn then xs = " " .. made .. " variation" .. ((made == 1) and "" or "s") .. ((times > 1) and (" x" .. times) or "") .. " (chaos " .. cfg.vary .. " %)" end
  local undoDesc = "GBFR BeaRender: " .. tag .. xs .. " (" .. done .. " item)"
  r.Undo_EndBlock(undoDesc, -1)
  LAST_RENDER = (done > 0) and undoDesc or nil

  SLOT_HOLD = r.time_precise() + 3.0              -- plugins are put back over the next frames: wait
  SLOT_BASE = nil
  if done > 0 then saveHistory(holder, tag .. ((times > 1) and (" x" .. times) or "")) end
  local skipped = #items - done
  if done == 0 and folderMix then status = "The folder mix could not be processed" return end
  status = "Render" .. xs .. ": " .. done .. " item" .. (skipped > 0 and (", skipped " .. skipped) or "")
  if OUTM > 1 then status = status .. "  ·  " .. OUT_OPTS[OUTM][3] end
  if folderMix then status = status .. "  ·  Folder mix" end
  if cfg.chMode and cfg.chMode > 1 and CH_OPTS[cfg.chMode] then status = status .. "  ·  " .. CH_OPTS[cfg.chMode] end
  if normFail then status = status .. "  ·  LUFS needs the SWS extension" end
  if varying then
    status = status .. (notBack > 0 and ("  ·  " .. notBack .. " parameters did not return exactly") or "  ·  plugins back to your settings")
  end
end
