-- GBFR BeaRender - module "sprites" (loaded by GBFR_BeaRender.lua; all modules share one environment)
-- Pictures exported from the UI Lab (BeaRender/img/atlas.png, made by lab2/export.py from the real Lab page),
-- drawn with the same CSS motion (cubic-bezier easings, translate / rotate / scale) as the Lab.
local SEP = package.config:sub(1, 1)
SPR_OK = false
local ATLAS_IMGS = {}
local ATLAS_DIR
local SETS = {}                 -- the two picture families: "n" (2x, for the normal sizes) and "c" (filtered for the compact size)
local FAMILY = "n"
do
  local dir = (SCRIPT_DIR or "") .. "BeaRender" .. SEP
  ATLAS_DIR = dir .. "img" .. SEP
  local function load(file, tag, atlas0)
    if not (r.file_exists(dir .. file) and r.file_exists(ATLAS_DIR .. atlas0)) then return end
    local chunk = loadfile(dir .. file, "t", _ENV)
    if chunk and pcall(chunk) and SPRITES and SPRITE_ATLAS then
      SETS[tag] = { sprites = SPRITES, atlas = SPRITE_ATLAS, dsf = SPRITE_DSF, bear = SPRITE_BEAR }
    end
  end
  load("sprites_data_c.lua", "c", "atlas_c_0_5.png")     -- first, so that the normal set ends up as the current one
  load("sprites_data.lua", "n", "atlas_0_5.png")
  if SETS.n then
    SPRITES, SPRITE_ATLAS, SPRITE_DSF, SPRITE_BEAR = SETS.n.sprites, SETS.n.atlas, SETS.n.dsf, SETS.n.bear
    SPR_OK = true
  end
end

-- the compact size (zoom step below 0.85) has its own pictures, filtered once to the size they have on screen
local function useFamily()
  local want = (U and U.S and U.S < 0.85 and SETS.c and not U.famLock) and "c" or "n"
  if want ~= FAMILY then
    FAMILY = want
    local f = SETS[want]
    SPRITES, SPRITE_ATLAS, SPRITE_DSF, SPRITE_BEAR = f.sprites, f.atlas, f.dsf, f.bear
  end
end

-- position of the current accent in the list of accents (the pictures exist for those only), 0 if it is a custom colour
local function accentIdx()
  for i, c in ipairs(ACCENTS) do if c == cfg.accent then return i end end
  return 0
end

-- the listed accent closest to the current colour (used for the symbols only, which do not depend on the accent)
local function nearestAccentIdx()
  local function ch(c, sh) return (c >> sh) & 0xFF end
  local best, bd = 1, math.huge
  for i, c in ipairs(ACCENTS) do
    local d = (ch(c, 16) - ch(cfg.accent, 16)) ^ 2 + (ch(c, 8) - ch(cfg.accent, 8)) ^ 2 + (ch(c, 0) - ch(cfg.accent, 0)) ^ 2
    if d < bd then best, bd = i, d end
  end
  return best
end
local SPR_NEAR = false

-- the picture sheet of the current theme + accent (made the first time that pair is used)
local function atlasImg()
  local key = (FAMILY == "c" and "c_" or "") .. (cfg.theme - 1) .. "_" .. (SPR_NEAR and nearestAccentIdx() or accentIdx())
  local img = ATLAS_IMGS[key]
  if img == nil then
    img = false
    local file = ATLAS_DIR .. "atlas_" .. key .. ".png"
    if r.file_exists(file) then
      local ok, im = pcall(ImGui.CreateImage, file)
      if ok and im then ImGui.Attach(ctx, im); img = im end
    end
    ATLAS_IMGS[key] = img
  end
  return img
end

-- the pictures are the Lab's look in the three themes and the nine accent colours; a custom colour uses the drawn shapes
function sprOn()
  if SPR_OK then useFamily() end
  return SPR_OK and cfg.pics ~= 0 and cfg.theme >= 1 and cfg.theme <= 3 and accentIdx() > 0 and atlasImg() and true or false
end

-- a baked symbol (the medals of the dropdown tiles) with a custom accent colour: same picture as always,
-- taken from the sheet of the nearest listed accent. Returns false when it cannot be drawn.
function sprSymbolAnyAccent(dl, name, x, y, w)
  if not (SPR_OK and cfg.pics ~= 0 and cfg.theme >= 1 and cfg.theme <= 3 and SPRITES[name]) then return false end
  SPR_NEAR = true
  local ok = atlasImg() and sprDraw(dl, name, x, y, w, { tx = 0, ty = 0, ang = 0, sc = 1 })
  SPR_NEAR = false
  return ok and true or false
end

---------------------------------------------------------------------------
-- CSS easing and transitions
---------------------------------------------------------------------------
local function bezier(x1, y1, x2, y2)
  return function(t)
    if t <= 0 then return 0 elseif t >= 1 then return 1 end
    local lo, hi, s = 0, 1, t
    for _ = 1, 22 do
      local u = 1 - s
      local cx = 3 * u * u * s * x1 + 3 * u * s * s * x2 + s * s * s
      if cx < t then lo = s else hi = s end
      s = (lo + hi) / 2
    end
    local u = 1 - s
    return 3 * u * u * s * y1 + 3 * u * s * s * y2 + s * s * s
  end
end
EASE_SPRING = bezier(0.34, 1.56, 0.64, 1)       -- the Lab's --spring
EASE_INOUT  = bezier(0.42, 0, 0.58, 1)          -- CSS ease-in-out
EASE_EASE   = bezier(0.25, 0.1, 0.25, 1)        -- CSS ease

local TW = {}
-- a CSS transition of a transform: tx, ty (css px), ang (degrees), sc; it restarts from the current
-- value whenever the target changes, and always lasts the full duration (like the browser)
function cssVec(key, tgt, dur, ease)
  dur, ease = dur or 0.2, ease or EASE_SPRING
  local now = r.time_precise()
  local s = TW[key]
  local function cur(st)
    local e = ease(math.min(1, (now - st.t0) / dur))
    local o = {}
    for k, v in pairs(st.to) do o[k] = (st.from[k] or 0) + (v - (st.from[k] or 0)) * e end
    return o
  end
  if not s then
    s = { from = tgt, to = tgt, t0 = now - 100 }
    TW[key] = s
  end
  local same = true
  for k, v in pairs(tgt) do if s.to[k] ~= v then same = false end end
  if not same then
    s.from = cur(s); s.to = tgt; s.t0 = now
    for k in pairs(s.to) do if s.from[k] == nil then s.from[k] = 0 end end
  end
  local o = cur(s)
  o.sc = o.sc or 1
  return o
end

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
local function uvOf(p)
  local aw, ah = SPRITE_ATLAS.w, SPRITE_ATLAS.h
  return p[1] / aw, p[2] / ah, (p[1] + p[3]) / aw, (p[2] + p[4]) / ah
end

function sprSize(name)
  local s = SPRITES and SPRITES[name]
  if not s then return 0, 0 end
  return s.ew, s.eh
end

-- draw sprite `name` for an element box at x, y (screen px; w = width for stretchable sprites).
-- o: tx, ty (screen px), ang (radians), sc, col (tint), cx, cy (centre of the transform; default = the box centre),
-- dx (shift of a fixed sprite inside its box, screen px)
function sprDraw(dl, name, x, y, w, o)
  local s = SPRITES[name]
  if not s then return false end
  o = o or {}
  local k = px(1)
  local f = k / SPRITE_DSF
  local pad = s.pad * k
  local eh = s.eh * k
  local fixed = not s.cl
  if fixed then w = s.ew * k end
  local ang, sc, tx, ty = o.ang or 0, o.sc or 1, o.tx or 0, o.ty or 0
  local ccx, ccy = o.cx or (x + w / 2), o.cy or (y + eh / 2)
  local ca, sa = math.cos(ang), math.sin(ang)
  local plain = (ang == 0 and sc == 1)
  local col = o.col or 0xFFFFFFFF
  local y0, y1 = y - pad, y + eh + pad
  local function T(qx, qy)
    local ddx, ddy = (qx - ccx) * sc, (qy - ccy) * sc
    return ccx + tx + ddx * ca - ddy * sa, ccy + ty + ddx * sa + ddy * ca
  end
  local function part(p, x0, x1, insL, insR)
    local u0, v0, u1, v1 = uvOf(p)
    local half = 0.5 / SPRITE_ATLAS.w                    -- stay inside the texels that touch another part (no seams)
    if insL then u0 = u0 + half end
    if insR then u1 = u1 - half end
    if plain then
      ImGui.DrawList_AddImage(dl, atlasImg(), x0 + tx, y0 + ty, x1 + tx, y1 + ty, u0, v0, u1, v1, col)
    else
      local ax, ay = T(x0, y0); local bx, by = T(x1, y0)
      local cx2, cy2 = T(x1, y1); local dx2, dy2 = T(x0, y1)
      ImGui.DrawList_AddImageQuad(dl, atlasImg(), ax, ay, bx, by, cx2, cy2, dx2, dy2, u0, v0, u1, v0, u1, v1, u0, v1, col)
    end
  end
  if fixed then
    local X0 = x - pad + (o.dx or 0)
    part(s.p[1], X0, X0 + s.p[1][3] * f)
  else
    local X0, X1 = x - pad, x + w + pad
    local lw, rw = s.p[1][3] * f, s.p[3][3] * f
    part(s.p[1], X0, X0 + lw, false, true)
    if s.tile then
      -- dashed border: the middle piece is one period of the dash pattern, repeated (slightly stretched to fit)
      local m0, m1 = X0 + lw, X1 - rw
      local n = math.max(1, math.floor((m1 - m0) / (s.p[2][3] * f) + 0.5))
      local tw = (m1 - m0) / n
      for i = 0, n - 1 do part(s.p[2], m0 + tw * i, m0 + tw * (i + 1), true, true) end
    else
      part(s.p[2], X0 + lw, X1 - rw, true, true)
    end
    part(s.p[3], X1 - rw, X1, true, false)
  end
  return true
end

-- a baked label (same box as its element) drawn with the element's transform; centred in a box of width w
function sprLabel(dl, name, x, y, w, h, T, dx)
  local s = SPRITES[name]
  if not s then return end
  local k = px(1)
  T = T or {}
  sprDraw(dl, name, x + (w - s.ew * k) / 2 + (dx or 0), y + (h - s.eh * k) / 2, 0,
          { tx = T.tx, ty = T.ty, ang = T.ang, sc = T.sc, cx = x + w / 2, cy = y + h / 2, col = T.col })
end

-- the usual transform of a pill button: lifts on hover (and tilts), sinks when pressed; css values in px / degrees
function sprMove(key, over, held, hov, dn)
  local k = px(1)
  local t
  if held then t = dn or { ty = 3, ang = 0 }
  elseif over then t = hov or { ty = -2, ang = 0 }
  else t = { ty = 0, ang = 0 } end
  local v = cssVec(key, { tx = t.tx or 0, ty = t.ty or 0, ang = t.ang or 0, sc = t.sc or 1 }, 0.2, EASE_SPRING)
  return { tx = v.tx * k, ty = v.ty * k, ang = math.rad(v.ang), sc = v.sc }
end

-- a fixed sprite whose four corners go through fn(lx, ly): local css px (origin = top-left of the element box) -> screen
function sprDrawFn(dl, name, fn, col)
  local s = SPRITES[name]
  if not s then return false end
  local u0, v0, u1, v1 = uvOf(s.p[1])
  local pad, w, h = s.pad, s.ew, s.eh
  local ax, ay = fn(-pad, -pad)
  local bx, by = fn(w + pad, -pad)
  local cx, cy = fn(w + pad, h + pad)
  local dx, dy = fn(-pad, h + pad)
  ImGui.DrawList_AddImageQuad(dl, atlasImg(), ax, ay, bx, by, cx, cy, dx, dy, u0, v0, u1, v0, u1, v1, u0, v1, col or 0xFFFFFFFF)
  return true
end

---------------------------------------------------------------------------
-- the bear (Lab: #bear, keyframes bob / boing / bjump, blink)
---------------------------------------------------------------------------
local JUMPK = { { 0, 0, 1, 1, 0 }, { 0.12, 3, 1.16, 0.8, 0 }, { 0.34, -20, 0.9, 1.14, -9 }, { 0.54, -20, 0.92, 1.1, 9 },
                { 0.76, 2, 1.14, 0.84, 0 }, { 0.9, 0, 0.97, 1.04, 0 }, { 1, 0, 1, 1, 0 } }
local function jumpAt(p)
  for n = 1, #JUMPK - 1 do
    local a, b = JUMPK[n], JUMPK[n + 1]
    if p >= a[1] and p <= b[1] then
      local e = EASE_INOUT((p - a[1]) / (b[1] - a[1]))
      return a[2] + (b[2] - a[2]) * e, a[3] + (b[3] - a[3]) * e, a[4] + (b[4] - a[4]) * e, a[5] + (b[5] - a[5]) * e
    end
  end
  return 0, 1, 1, 0
end
local BOING = { { 0, 1, 1 }, { 0.3, 1.2, 0.84 }, { 0.6, 0.9, 1.15 }, { 1, 1, 1 } }
local function boingAt(p)
  for n = 1, #BOING - 1 do
    local a, b = BOING[n], BOING[n + 1]
    if p >= a[1] and p <= b[1] then
      local e = EASE_SPRING((p - a[1]) / (b[1] - a[1]))
      return a[2] + (b[2] - a[2]) * e, a[3] + (b[3] - a[3]) * e
    end
  end
  return 1, 1
end

-- bx, by: centre of the 74 px logo box (screen); over: mouse over the logo
function drawBearSpr(bx, by, over)
  local dl = ImGui.GetWindowDrawList(ctx)
  local k = px(1)
  local now = r.time_precise()
  local B = SPRITE_BEAR
  local x0, y0 = bx - B.w / 2 * k, by - B.w / 2 * k
  U.blink0 = U.blink0 or now
  U.bob0 = U.bob0 or now
  local ty, sx, sy, deg = 0, 1, 1, 0
  local happy = false
  if U.jump0 then
    local t = now - U.jump0
    happy = t < 2.6
    if t < 2.2 then
      ty, sx, sy, deg = jumpAt((t % 1.1) / 1.1)
    elseif t >= 2.6 then                                  -- the Lab redraws the bear: bob and blink start again
      U.jump0 = nil; U.bob0 = now; U.blink0 = now
      if over then U.boing0 = now end
    end
  end
  if over ~= U.bearOver then
    if over and not U.jump0 then U.boing0 = now end
    if not over then U.bob0 = now end
    U.bearOver = over
  end
  if not U.jump0 then
    if over then
      local t = now - (U.boing0 or -10)
      if t < 0.5 then sx, sy = boingAt(t / 0.5) end
    else
      local p = ((now - U.bob0) % 3.4) / 3.4
      local e = (p < 0.5) and EASE_INOUT(p * 2) or (1 - EASE_INOUT((p - 0.5) * 2))
      ty, deg = -3 * e, -3 * e
    end
  end
  local ca, sa = math.cos(math.rad(deg)), math.sin(math.rad(deg))
  local function head(shadow, eyeS)
    return function(lx, ly)
      if eyeS then ly = B.ey + (ly - B.ey) * eyeS end
      local dx, dy = lx - B.hx, ly - B.hy
      local rx, ry = dx * ca - dy * sa, dx * sa + dy * ca
      rx, ry = rx * sx, ry * sy
      return x0 + (B.hx + rx) * k, y0 + (B.hy + ry + ty + (shadow and 4 or 0)) * k
    end
  end
  sprDrawFn(dl, "bear_sil", head(true))
  sprDrawFn(dl, "bear_body", head(false))
  if happy then
    sprDrawFn(dl, "bear_happy", head(false))
  else
    local p = ((now - U.blink0) % 5) / 5
    local es = 1
    if p > 0.94 and p < 0.97 then es = 1 - 0.9 * EASE_EASE((p - 0.94) / 0.03)
    elseif p >= 0.97 then es = 0.1 + 0.9 * EASE_EASE((p - 0.97) / 0.03) end
    sprDrawFn(dl, "bear_eyes", head(false, es))
  end
end

-- a pill button made of Lab pictures. c: base sprite name ("btn" -> btn / btn_h / btn_d), hov / dn = css transform of the
-- hover / pressed state, lbl = baked label sprite (turns with the button), text + font + col = live label.
-- Returns pressed, over, held, transform.
function sprButton(id, x, y, w, c)
  local k = px(1)
  local _, eh = sprSize(c.base)
  local hgt = eh * k
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local pressed = ImGui.InvisibleButton(ctx, id, w, hgt)
  local over, held = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  local name = c.keepBase and c.base or (c.base .. (held and "_d" or (over and "_h" or "")))     -- keepBase: one picture for every state, tinted on hover
  if c.dis then name = c.base .. "_dis"; pressed = false; over = false; held = false end
  if not SPRITES[name] then name = c.base end
  local T = sprMove(id, over, held, c.hov, c.dn)
  T.col = (over and c.tintHover) or c.tint
  sprDraw(dl, name, x, y, w, T)
  if c.lbl then
    local TL = T
    if c.lblDx then TL = {}; for k, v in pairs(T) do TL[k] = v end; TL.tx = (T.tx or 0) + c.lblDx end
    sprLabel(dl, c.lbl, x, y, w, hgt, TL)
  elseif c.text then
    boxText(dl, x + T.tx, y + T.ty, w, hgt, c.col, c.text, c.font)
  end
  return pressed, over, held, T
end
