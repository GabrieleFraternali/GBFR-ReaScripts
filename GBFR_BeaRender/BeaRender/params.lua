-- GBFR BeaRender - module "params" (dice, snapshot / restore of parameters around a render; loaded by GBFR_BeaRender.lua, shared environment)
---------------------------------------------------------------------------
-- Parameters: randomize (dice / chaos passes), snapshot and restore
---------------------------------------------------------------------------
-- parameters the dice never touches: mix, output level, bypass, and how the plugin window looks
SKIP_NAMES = { "wet", "dry", "mix", "bypass", "delta", "output", "out gain", "outgain", "master",
                     "volume", "level", "trim", "input", "ceiling", "oversampl", "quality", "preset", "midi", "solo", "mute", "listen",
                     -- looks of the plugin window, not the sound
                     "background", "bg ", "theme", "skin", "gui", "ui ", "interface", "zoom", "font", "layout",
                     "resize", "display", "dark mode", "language", "tooltip", "meter", "analyzer", "spectrum", "scope",
                     "color scheme", "colour scheme", "color mode", "ui color",
                     "opengl", "animation", "active", "show " }
math.randomseed(math.floor(r.time_precise() * 1000) % 2147483647)

-- Parameters the Chaos / dice leave alone: the built-in list above, changed by your own choices
-- (right-click the wave on a plugin row). Your choices are kept by plugin name and parameter name,
-- per plugin instance (its GUID): two plugins with the same name are chosen separately; saved with chains.
function encKey(s) return (tostring(s):gsub("[^%w _%-%.]", function(c) return string.format("%%%02X", c:byte()) end)) end
function decKey(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

function varyKey(hld, i)
  local g = hld and r.TrackFX_GetFXGUID and r.TrackFX_GetFXGUID(hld, i)
  if type(g) == "string" and g ~= "" then return g end
  return "name:" .. fxName(i)
end
VARYOVR = {}              -- VARYOVR[plugin][parameter] = true (always varies) / false (never varies)
for e in (r.GetExtState(SECTION, "varyovr") or ""):gmatch("[^;]+") do
  local a, b, v = e:match("^(.-)|(.-)=(%d)$")
  if a and a:sub(1, 1) == "%7B" or (a and a:sub(1, 1) == "{") then      -- instance keys (GUIDs); old per-name choices are dropped
    a, b = decKey(a), decKey(b)
    VARYOVR[a] = VARYOVR[a] or {}
    VARYOVR[a][b] = (v == "1")
  end
end
function saveVaryOvr()
  local t, nk = {}, 0
  for _ in pairs(VARYOVR) do nk = nk + 1 end
  if nk > 300 then VARYOVR = {} end                              -- a long-forgotten pile of old instances: start again
  for pn, m in pairs(VARYOVR) do
    for nm, v in pairs(m) do t[#t + 1] = encKey(pn) .. "|" .. encKey(nm) .. "=" .. (v and "1" or "0") end
  end
  r.SetExtState(SECTION, "varyovr", table.concat(t, ";"), true)
end

-- parameters that never vary whatever you choose (dry/wet, bypass, delta)
function lockedParams(hld, i)
  local lock = {}
  if r.TrackFX_GetParamFromIdent then
    for _, id in ipairs({ ":bypass" }) do      -- Wet and Delta are off by default (their names are in SKIP_NAMES) but can be switched on in the picker
      local k = r.TrackFX_GetParamFromIdent(hld, i, id)
      if k and k >= 0 then lock[k] = true end
    end
  end
  return lock
end

-- built-in decision for parameter number p named nm (lower case): true = left alone
-- a gain is a "band gain" (left to the dice) when it belongs to a band / filter of an EQ: Gain-Band 2, Low Shelf Gain, Gain 3...
-- A plain Gain, Global Gain, Makeup, Pre / Post gain stays untouched (it would change the loudness of the render)
local MASTER_GAIN = { "global", "master", "make", "pre", "post", "main", "total", "overall", "final", "output", "input", "in%f[%A]", "out%f[%A]" }
local BAND_WORDS = { "band", "shelf", "bell", "peak", "notch", "low", "mid", "high", "bass", "treble", "lf", "hf", "lmf", "hmf", "%d" }
local function isGainToSkip(nm)
  if not nm:find("gain", 1, true) then return false end
  for _, w in ipairs(MASTER_GAIN) do
    if nm:find("%f[%a]" .. w) then return true end          -- whole words / word starts only ("gain 1" is not "in")
  end
  for _, w in ipairs(BAND_WORDS) do
    if nm:find(w == "%d" and w or ("%f[%a]" .. w)) then return false end
  end
  return true
end

function defaultSkipped(nm)
  if isGainToSkip(nm) then return true end
  for _, w in ipairs(SKIP_NAMES) do
    if nm:find(w, 1, true) then return true end
  end
  return false
end

-- parameters of plugin i that Chaos and the dice must not touch (index -> true)
function skippedParams(hld, i)
  local skip = lockedParams(hld, i)
  local ov = VARYOVR[varyKey(hld, i)]
  for p = 0, r.TrackFX_GetNumParams(hld, i) - 1 do
    if not skip[p] then
      local _, nm = r.TrackFX_GetParamName(hld, i, p, "")
      nm = nm or ""
      local o = ov and ov[nm]
      if o == nil then
        if defaultSkipped(nm:lower()) then skip[p] = true end
      elseif o == false then
        skip[p] = true
      end
    end
  end
  return skip
end

-- per-plugin Chaos switch: plugins marked "off" are left alone by the Chaos passes.
-- It belongs to that one plugin instance (its GUID), so two plugins with the same name are switched separately;
-- kept between sessions.
NOVARY = {}
for g in (r.GetExtState(SECTION, "novary3") or ""):gmatch("[^;]+") do NOVARY[g] = true end
function varyOn(hld, i) return not NOVARY[varyKey(hld, i)] end
function setVaryOn(hld, i, on)
  NOVARY[varyKey(hld, i)] = (not on) or nil
  local t, n = {}, 0
  for g in pairs(NOVARY) do t[#t + 1] = g; n = n + 1 end
  if n > 400 then t = {} ; NOVARY = {} end                    -- a long-forgotten pile of old GUIDs: start again
  r.SetExtState(SECTION, "novary3", table.concat(t, ";"), true)
end

-- amount 0..1: how far each parameter may move from where it is (1 = anywhere)
function randomizeParams(hld, i, amount)
  local skip = skippedParams(hld, i)
  for p = 0, r.TrackFX_GetNumParams(hld, i) - 1 do
    if not skip[p] then
      local v
      if amount >= 0.999 then
        v = math.random()
      else
        v = r.TrackFX_GetParamNormalized(hld, i, p) + (math.random() * 2 - 1) * amount
      end
      r.TrackFX_SetParamNormalized(hld, i, p, math.max(0, math.min(1, v)))
    end
  end
end

function snapshotChain(hld)
  local snap = {}
  for i = 0, r.TrackFX_GetCount(hld) - 1 do
    local t = {}
    for p = 0, r.TrackFX_GetNumParams(hld, i) - 1 do t[p] = r.TrackFX_GetParamNormalized(hld, i, p) end
    snap[i] = t
  end
  return snap
end

-- puts every parameter back, in order, twice (some plugins move other parameters when one changes).
-- Returns how many parameters still differ from the snapshot.
function restoreChain(hld, snap)
  local bad = 0
  for round = 1, 2 do
    bad = 0
    for i = 0, r.TrackFX_GetCount(hld) - 1 do
      local t = snap[i]
      if t then
        for p = 0, r.TrackFX_GetNumParams(hld, i) - 1 do
          local v = t[p]
          if v then
            r.TrackFX_SetParamNormalized(hld, i, p, v)
            if round == 2 and math.abs(r.TrackFX_GetParamNormalized(hld, i, p) - v) > 0.002 then bad = bad + 1 end
          end
        end
      end
    end
  end
  return bad
end

-- some plugins ignore parameter changes made in the same moment as a render: set everything back
-- again for a few more frames, so the chain always ends up exactly as you left it
-- these later passes only touch what is still off: writing a value again would add an entry to the undo
-- history after the render, and one Ctrl+Z would no longer undo the render
local function restoreOff(hld, snap)
  for i = 0, r.TrackFX_GetCount(hld) - 1 do
    local t = snap[i]
    if t then
      for p = 0, r.TrackFX_GetNumParams(hld, i) - 1 do
        local v = t[p]
        if v and math.abs(r.TrackFX_GetParamNormalized(hld, i, p) - v) > 0.002 then
          r.TrackFX_SetParamNormalized(hld, i, p, v)
        end
      end
    end
  end
end

function scheduleRestore(hld, snap)
  local n = 0
  local function step()
    n = n + 1
    if not r.ValidatePtr(hld, "MediaTrack*") then return end
    restoreOff(hld, snap)
    if n < 4 then r.defer(step) end
  end
  r.defer(step)
end
