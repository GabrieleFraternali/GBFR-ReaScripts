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
  { "New item right",    "The original item is left as it was; the render goes on the same track, right after it.", "Item right" },
  { "New track",         "The original item is left as it was; the render goes on a new track below it.", "New track" },
  { "New track + mute",  "Like New track, and the original item is muted so you hear only the render.", "Track+mute" },
}
-- the list the Result drop-down shows (a value saved by an older version that is no longer in the list goes back to the first)
function outOpts()
  if cfg.out > #OUT_OPTS then cfg.out = 1 end
  return OUT_OPTS
end

-- sends the render of an item somewhere else: the finished item is copied (chunk), only the rendered take is kept in
-- the copy, and the original item goes back exactly as it was before the render
function redirectOutput(items, orig, startTakes)
  local newItems, trackFor = {}, {}
  local mode = cfg.out
  for _, it in ipairs(items) do
    local o = orig[it]
    if o and r.ValidatePtr(it, "MediaItem*") then
      local tk = r.GetActiveTake(it)
      if tk and tk ~= startTakes[it] then
        local src = r.GetMediaItem_Track(it)
        local dest = src
        if mode ~= 2 then
          dest = trackFor[src]
          if not dest then
            local idx = math.floor(r.GetMediaTrackInfo_Value(src, "IP_TRACKNUMBER"))   -- 1-based = index of the track below
            r.InsertTrackAtIndex(idx, false)
            dest = r.GetTrack(0, idx)
            local _, nm = r.GetSetMediaTrackInfo_String(src, "P_NAME", "", false)
            r.GetSetMediaTrackInfo_String(dest, "P_NAME", "BR " .. (nm ~= "" and nm or "render"), true)
            r.SetMediaTrackInfo_Value(dest, "I_CUSTOMCOLOR", r.GetMediaTrackInfo_Value(src, "I_CUSTOMCOLOR"))
            trackFor[src] = dest
          end
        end
        -- a brand new item with one take only: the rendered one (same audio file, same offset)
        local n = r.AddMediaItemToTrack(dest)
        local pos = (mode == 2) and (o.pos + o.len) or ipos(it)
        r.SetMediaItemInfo_Value(n, "D_POSITION", pos)
        r.SetMediaItemInfo_Value(n, "D_LENGTH", ilen(it))
        for _, k in ipairs({ "D_FADEINLEN", "D_FADEOUTLEN", "D_VOL", "D_FADEINDIR", "D_FADEOUTDIR",
                             "C_FADEINSHAPE", "C_FADEOUTSHAPE" }) do
          r.SetMediaItemInfo_Value(n, k, r.GetMediaItemInfo_Value(it, k))
        end
        local nt = r.AddTakeToMediaItem(n)
        local fn = r.GetMediaSourceFileName(r.GetMediaItemTake_Source(tk))
        r.SetMediaItemTake_Source(nt, r.PCM_Source_CreateFromFile(fn))
        for _, k in ipairs({ "D_STARTOFFS", "D_PLAYRATE", "D_VOL", "D_PAN", "D_PITCH", "B_PPITCH" }) do
          r.SetMediaItemTakeInfo_Value(nt, k, r.GetMediaItemTakeInfo_Value(tk, k))
        end
        local _, tnm = r.GetSetMediaItemTakeInfo_String(tk, "P_NAME", "", false)
        r.GetSetMediaItemTakeInfo_String(nt, "P_NAME", tnm, true)
        r.SetActiveTake(nt)
        -- the original item as it was
        r.SetItemStateChunk(it, o.chunk, false)
        if mode == 4 then r.SetMediaItemInfo_Value(it, "B_MUTE", 1) end
        newItems[#newItems + 1] = n
      end
    end
  end
  return newItems
end

-- Folder mix: renders what a folder track plays (its children together) under a folder item into one audio item on a
-- new track after the folder, using REAPER's own "render selected area of tracks to stereo post-fader stem" action, so the
-- plugins then work on the sum of the children and not on each child alone. Returns the new items, or nil and a message.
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

local function makeFolderMix(folders)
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
    r.SetMediaTrackInfo_Value(ftr, "B_MUTE", muteBefore)       -- the action mutes the original: put it back
    local stemTr
    for i = 0, r.CountTracks(0) - 1 do
      local t = r.GetTrack(0, i)
      if not had[t] then stemTr = t break end
    end
    local it = stemTr and r.CountTrackMediaItems(stemTr) > 0 and r.GetTrackMediaItem(stemTr, 0)
    if not it then
      r.GetSet_LoopTimeRange(true, false, ts, te, false)
      return nil, "The folder mix could not be rendered"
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

-- Mix of the selected tracks over the time selection (no folder item): a temporary track receives a send from every
-- selected track, and that track is rendered to a stereo stem, which is the sum.
local function makeSelectionMix(holder)
  local act = findActionByName("Render selected area of tracks to stereo post-fader stem tracks", "mono")
  if not act then return nil, "REAPER's stem render action was not found" end
  local ts, te = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if not ts or te - ts < 0.001 then return nil, "Folder: select a folder item, or tracks and a time selection" end
  local srcs, lastNum = {}, 0
  for i = 0, r.CountSelectedTracks(0) - 1 do
    local t = r.GetSelectedTrack(0, i)
    if t ~= holder then
      srcs[#srcs + 1] = t
      lastNum = math.max(lastNum, math.floor(r.GetMediaTrackInfo_Value(t, "IP_TRACKNUMBER")))
    end
  end
  if #srcs == 0 then return nil, "Folder: select a folder item, or tracks and a time selection" end
  local had = {}
  for i = 0, r.CountTracks(0) - 1 do had[r.GetTrack(0, i)] = true end
  r.InsertTrackAtIndex(r.CountTracks(0), false)
  local mixTr = r.GetTrack(0, r.CountTracks(0) - 1)
  had[mixTr] = true
  for _, t in ipairs(srcs) do r.CreateTrackSend(t, mixTr) end
  r.SetOnlyTrackSelected(mixTr)
  r.Main_OnCommand(act, 0)
  local stemTr
  for i = 0, r.CountTracks(0) - 1 do
    local t = r.GetTrack(0, i)
    if not had[t] then stemTr = t break end
  end
  r.DeleteTrack(mixTr)
  local it = stemTr and r.CountTrackMediaItems(stemTr) > 0 and r.GetTrackMediaItem(stemTr, 0)
  if not it then return nil, "The folder mix could not be rendered" end
  r.SetOnlyTrackSelected(stemTr)
  r.ReorderSelectedTracks(lastNum, 0)                    -- right below the last selected track
  r.SetMediaTrackInfo_Value(stemTr, "I_FOLDERDEPTH", 0)
  r.SetMediaTrackInfo_Value(stemTr, "B_MUTE", 0)
  r.GetSetMediaTrackInfo_String(stemTr, "P_NAME", "BR mix", true)
  for _, t in ipairs(srcs) do r.SetTrackSelected(t, true) end
  return { it }
end

function doRender()
  stopPreview()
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
  local work, folderList = workItems()
  local nSel = #work
  if nSel == 0 and cfg.proc ~= 3 then status = "No items selected" return end
  local reverse = (cfg.mode == 2)
  if reverse and cfg.tail <= 0 then status = "Reverse needs a manual Tail (above 0)" return end
  if reverse and cfg.proc == 2 then
    status = "Reverse only works in Clip by clip or Folder" return
  end
  -- folder mix: the folder item is replaced by the mix of its children, on a new track; the chain works on that
  local folderMix = (cfg.proc == 3)
  local OUTM = folderMix and 1 or cfg.out         -- where the render goes once the items are known
  local undoOpen = false
  if folderMix then
    r.Undo_BeginBlock(); undoOpen = true
    r.PreventUIRefresh(1)
    local mix, err
    if #folderList > 0 then mix, err = makeFolderMix(work) else mix, err = makeSelectionMix(holder) end
    r.PreventUIRefresh(-1)
    if not mix then
      r.Undo_EndBlock("GBFR BeaRender: folder mix failed", -1)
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
  local orig = {}                                  -- state of every item before the render (for the other outputs)
  if OUTM > 1 then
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
  local varying = (cfg.vary > 0 and times > 1)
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
  local okPass, errPass = pcall(function()
    for pass = 1, times do
      if snap and pass > 1 then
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
  end)
  -- the plugins always go back to your settings, even if a pass failed
  local notBack = 0
  if snap then
    notBack = restoreChain(holder, snap)
    scheduleRestore(holder, snap)
  end
  if not okPass then
    -- a pass failed: clean up, keep what was done (Ctrl+Z undoes it), say what happened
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

  -- repeated render: keep only the source take and the last one, delete the rest
  if times > 1 then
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

  normalizeActive()
  -- fades on the rendered items: off / automatic (short, against clicks) / manual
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
  local newItems = nil
  if OUTM > 1 then newItems = redirectOutput(items, orig, startTakes) end
  -- Use in Playlist OFF: the source take becomes active again
  if cfg.use ~= 1 and OUTM == 1 then
    for it, tk in pairs(startTakes) do
      if r.ValidatePtr(it, "MediaItem*") and tk and r.ValidatePtr(tk, "MediaItem_Take*") then
        r.SetActiveTake(tk)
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
