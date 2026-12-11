-- GBFR BeaRender - module "gui_parts" (loaded by GBFR_BeaRender.lua; all modules share one environment)
---------------------------------------------------------------------------
-- Bear logo (vector, drawn with ImGui's anti-aliased shapes)
---------------------------------------------------------------------------
-- power symbol: arc open at the top + vertical stroke, snapped to whole pixels
-- so the two halves come out mirror-identical
function drawPower(dl, cx, cy, rad, col, thick)
  thick = math.max(1, math.floor(thick * 2 + 0.5) / 2)      -- half pixels allowed
  local off = (thick % 2 == 1) and 0.5 or 0      -- odd strokes sit on pixel centres
  rad = math.floor(rad * 2 + 0.5) / 2
  -- the stroke goes above the circle (a quarter of the radius), so the symbol is taller above than below:
  -- shift it so that what you see is centred on (cx, cy)
  local lift = rad * 0.25 / 2
  cx = math.floor(cx + 0.5) + off
  cy = math.floor(cy + lift + 0.5) + off
  local gap = 0.78                                -- the opening of the circle, like the symbols of the medals
  local a1, a2 = -math.pi / 2 + gap, math.pi * 1.5 - gap
  ImGui.DrawList_PathArcTo(dl, cx, cy, rad, a1, a2, 48)
  ImGui.DrawList_PathStroke(dl, col, ImGui.DrawFlags_None, thick)
  local cap = thick / 2
  ImGui.DrawList_AddCircleFilled(dl, cx + rad * math.cos(a1), cy + rad * math.sin(a1), cap, col, 12)
  ImGui.DrawList_AddCircleFilled(dl, cx + rad * math.cos(a2), cy + rad * math.sin(a2), cap, col, 12)
  local y1, y2 = cy - rad - rad * 0.25, cy - rad * 0.2
  ImGui.DrawList_AddRectFilled(dl, cx - thick / 2, y1, cx + thick / 2, y2, col)
  ImGui.DrawList_AddCircleFilled(dl, cx, y1, cap, col, 12)
  ImGui.DrawList_AddCircleFilled(dl, cx, y2, cap, col, 12)
end

-- loop symbol (render of the render): a rounded rectangle open at the top right, with an
-- arrow (open chevron) on the top line pointing right; round line ends.
-- Drawn on a 950 x 850 grid (line 100 wide) and scaled so its height = hgt px.
function loopWidth(hgt) return 950 * hgt / 850 end
function drawLoopFit(dl, x, midY, hgt, col)
  local u = hgt / 850
  local ox, oy = x, midY - hgt / 2
  local function P(px_, py_) return ox + px_ * u, oy + py_ * u end
  local t = math.max(1.5, 115 * u)
  local function arc(cx_, cy_, a0, a1)
    local X, Y = P(cx_, cy_)
    ImGui.DrawList_PathArcTo(dl, X, Y, 100 * u, a0, a1, 12)
  end
  -- track: from the arrow back to the left, around, and up to the opening
  ImGui.DrawList_PathLineTo(dl, P(500, 200))
  arc(150, 300, -math.pi / 2, -math.pi)
  arc(150, 700, math.pi, math.pi / 2)
  arc(800, 700, math.pi / 2, 0)
  arc(800, 300, 0, -math.pi / 2)
  ImGui.DrawList_PathLineTo(dl, P(675, 200))
  ImGui.DrawList_PathStroke(dl, col, ImGui.DrawFlags_None, t)
  -- arrow head (open chevron)
  ImGui.DrawList_PathLineTo(dl, P(350, 50))
  ImGui.DrawList_PathLineTo(dl, P(500, 200))
  ImGui.DrawList_PathLineTo(dl, P(350, 350))
  ImGui.DrawList_PathStroke(dl, col, ImGui.DrawFlags_None, t)
  -- round ends and round tip
  for _, q in ipairs({ { 675, 200 }, { 350, 50 }, { 350, 350 }, { 500, 200 } }) do
    local X, Y = P(q[1], q[2])
    ImGui.DrawList_AddCircleFilled(dl, X, Y, t / 2, col, 12)
  end
  return 950 * u
end

-- geometric bear: rounded-square head, round ears with a lighter inside, light muzzle, triangle nose,
-- pink cheeks. Only the head moves: it bobs, blinks, winks when the mouse is over it and jumps
-- for joy when a render starts (U.jump0). All shapes go through one transform (scale, tilt, move).
-- keyframes of the jump: { time 0..1, lift, scale x, scale y, tilt in degrees }
local JUMP = { { 0, 0, 1, 1, 0 }, { 0.12, 0.045, 1.16, 0.8, 0 }, { 0.34, -0.27, 0.9, 1.14, -9 }, { 0.54, -0.27, 0.92, 1.1, 9 },
               { 0.76, 0.03, 1.14, 0.84, 0 }, { 0.9, 0, 0.97, 1.04, 0 }, { 1, 0, 1, 1, 0 } }
local function jumpAt(k)
  for n = 1, #JUMP - 1 do
    local a, b = JUMP[n], JUMP[n + 1]
    if k >= a[1] and k <= b[1] then
      local f = (k - a[1]) / (b[1] - a[1])
      f = f * f * (3 - 2 * f)
      return a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f, a[5] + (b[5] - a[5]) * f
    end
  end
  return 0, 1, 1, 0
end

function drawBear(cx, cy, size, wink)
  -- exact copy of the bear of the UI Lab (SVG viewBox 0..100, ears/head/eyes/cheeks/muzzle/nose, highlight stroke)
  local dl = ImGui.GetWindowDrawList(ctx)
  local now = r.time_precise()
  -- idle bob (Lab: 3.4 s ease-in-out, -3 px and -3 deg at the middle)
  local ph = (now % 3.4) / 3.4
  local e = 0.5 - 0.5 * math.cos(ph * math.pi * 2)
  local lift, sx, sy, rot = -px(3) * e / size, 1, 1, -3 * e
  if U.jump0 and not U.happy0 then U.happy0 = U.jump0 end
  local happy = U.happy0 and (now - U.happy0) < 2.6
  if not happy then U.happy0 = nil end
  if U.jump0 then
    local j = (now - U.jump0) / 2.2                          -- two jumps of 1.1 s
    if j < 1 then lift, sx, sy, rot = jumpAt((j * 2) % 1) else U.jump0 = nil end
  end
  if U.boing0 and not U.jump0 then                          -- hover "boing": squash and stretch, 0.5 s
    local f = (now - U.boing0) / 0.5
    if f >= 1 then U.boing0 = nil
    else
      local function L(a, b, k) return a + (b - a) * k end
      if f < 0.3 then sx, sy = L(1, 1.2, f / 0.3), L(1, 0.84, f / 0.3)
      elseif f < 0.6 then sx, sy = L(1.2, 0.9, (f - 0.3) / 0.3), L(0.84, 1.15, (f - 0.3) / 0.3)
      else sx, sy = L(0.9, 1, (f - 0.6) / 0.4), L(1.15, 1, (f - 0.6) / 0.4) end
    end
  end
  -- blink (Lab: every 5 s, eyes squash to 10 % between 94 % and 100 % of the loop)
  local bp = (now % 5) / 5
  local eyeS = 1
  if bp > 0.94 then eyeS = 1 - 0.9 * (1 - math.abs(bp - 0.97) / 0.03) end
  local ca, sa = math.cos(math.rad(rot)), math.sin(math.rad(rot))
  local oy = 0.39 * size                                     -- pivot: 50% 92% of the head
  local function T(u, v)
    local x, y = (u - 0.5) * size, (v - 0.5) * size - oy
    x, y = x * sx, y * sy
    x, y = x * ca - y * sa, x * sa + y * ca
    return cx + x, cy + lift * size + y + oy + (SHY or 0)
  end
  local kk = size * (sx + sy) / 2
  local function circ(u, v, rr, col)
    local X, Y = T(u, v)
    ImGui.DrawList_AddCircleFilled(dl, X, Y, rr * kk, col, 28)
  end
  local function rrect(u1, v1, u2, v2, rad, col)             -- rounded rectangle as a polygon
    local pts = {}
    local function arc(cu, cv, a0)
      for k = 0, 8 do
        local a = a0 + (math.pi / 2) * k / 8
        pts[#pts + 1] = { cu + rad * math.cos(a), cv + rad * math.sin(a) }
      end
    end
    arc(u2 - rad, v1 + rad, -math.pi / 2); arc(u2 - rad, v2 - rad, 0); arc(u1 + rad, v2 - rad, math.pi / 2); arc(u1 + rad, v1 + rad, math.pi)
    for _, q in ipairs(pts) do ImGui.DrawList_PathLineTo(dl, T(q[1], q[2])) end
    ImGui.DrawList_PathFillConvex(dl, col)
  end
  local function ellipse(u, v, ru, rv, col)
    for k = 0, 19 do
      local a = math.pi * 2 * k / 20
      ImGui.DrawList_PathLineTo(dl, T(u + ru * math.cos(a), v + rv * math.sin(a)))
    end
    ImGui.DrawList_PathFillConvex(dl, col)
  end
  local function blend(c1, c2, t)                           -- c2 over c1 (0xRRGGBBAA)
    local function ch(sh) return math.floor(((c1 >> sh) & 255) * (1 - t) + ((c2 >> sh) & 255) * t + 0.5) end
    return (ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | 0xFF
  end
  local body, light, bgc = C.line, C.light, C.bg
  local cheek = 0xFF7FA8F2
  -- hard ink shadow under the whole silhouette (Lab: drop-shadow 0 4px 0 ink)
  SHY = px(4)
  circ(0.24, 0.26, 0.15, C.ink); circ(0.76, 0.26, 0.15, C.ink)
  rrect(0.10, 0.24, 0.90, 0.96, 0.26, C.ink)
  SHY = 0
  -- ears: body circle + lighter inner circle (opacity .55)
  circ(0.24, 0.26, 0.15, body)
  circ(0.76, 0.26, 0.15, body)
  circ(0.24, 0.26, 0.07, blend(body, light, 0.55))
  circ(0.76, 0.26, 0.07, blend(body, light, 0.55))
  rrect(0.10, 0.24, 0.90, 0.96, 0.26, body)                  -- head: rect 80 x 72, rx 26
  -- soft highlight on the forehead: M22 36 q8-9 22-9, white 50 %, width 5, round caps
  do
    local th = math.max(2, size * 0.05)
    local pts = {}
    for k = 0, 10 do
      local t = k / 10
      local u = (1 - t) ^ 2 * 0.22 + 2 * (1 - t) * t * 0.30 + t * t * 0.44
      local v = (1 - t) ^ 2 * 0.36 + 2 * (1 - t) * t * 0.27 + t * t * 0.27
      pts[#pts + 1] = { u, v }
    end
    local hc = blend(body, 0xFFFFFFFF, 0.5)
    for _, q in ipairs(pts) do ImGui.DrawList_PathLineTo(dl, T(q[1], q[2])) end
    ImGui.DrawList_PathStroke(dl, hc, ImGui.DrawFlags_None, th)
    circ(0.22, 0.36, 0.025, hc); circ(0.44, 0.27, 0.025, hc)
  end
  -- eyes
  if happy then
    local th = math.max(2, size * 0.05)
    for _, u0 in ipairs({ 0.28, 0.58 }) do                  -- M28 55 q7-9 14 0  (and 58 55 ...)
      for k = 0, 8 do
        local t = k / 8
        ImGui.DrawList_PathLineTo(dl, T(u0 + 0.14 * t, 0.55 + 2 * (1 - t) * t * (-0.09)))
      end
      ImGui.DrawList_PathStroke(dl, bgc, ImGui.DrawFlags_None, th)
      circ(u0, 0.55, 0.025, bgc); circ(u0 + 0.14, 0.55, 0.025, bgc)
    end
  else
    local cyE = 0.51                                         -- squash around the centre of the eyes
    for _, u0 in ipairs({ 0.35, 0.65 }) do
      ellipse(u0, cyE + (0.52 - cyE) * eyeS, 0.06, 0.06 * eyeS, bgc)
      ellipse(u0 + 0.02, cyE + (0.50 - cyE) * eyeS, 0.02, 0.02 * eyeS, 0xFFFFFFFF)
    end
  end
  ellipse(0.21, 0.68, 0.10, 0.065, cheek)
  ellipse(0.79, 0.68, 0.10, 0.065, cheek)
  rrect(0.34, 0.64, 0.66, 0.88, 0.12, light)                 -- muzzle: rect 32 x 24, rx 12
  local x1, y1 = T(0.43, 0.67); local x2, y2 = T(0.57, 0.67); local x3, y3 = T(0.50, 0.76)
  ImGui.DrawList_AddTriangleFilled(dl, x1, y1, x2, y2, x3, y3, bgc)   -- nose: M43 67 h14 l-7 9 z
end

---------------------------------------------------------------------------
-- Header: logo, title, version, item count, dock, close
---------------------------------------------------------------------------


function flatButton(id, label, w, h, hoverCol)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y, w, h = snap(x), snap(y), snap(w), snap(h)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local dl = ImGui.GetWindowDrawList(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local over = ImGui.IsItemHovered(ctx)
  if over then ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, hoverCol or C.hover, px(4)) end
  local tw, th = ImGui.CalcTextSize(ctx, label)
  ImGui.DrawList_AddText(dl, snap(x + (w - tw) / 2), textTop(y + h / 2, th), over and C.bright or C.dim, label)
  return pressed
end

-- settings gear, geometric like the bear: 6 rounded teeth + solid ring + round hole
function gearButton(id, size, active)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local dl = ImGui.GetWindowDrawList(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, size, size)
  local over = ImGui.IsItemHovered(ctx)
  local col = active and C.line or (over and C.bright or C.dim)
  local hole = C.header
  local cx, cy = x + size / 2, y + size / 2
  local g = size * 0.62                       -- gear diameter inside the button
  local ring, toothW, toothL = g * 0.34, g * 0.24, g * 0.5
  local turn = spring("gear", (over or active) and (math.pi / 2) or 0, 140, 11)   -- quarter turn on hover, with a little bounce
  for k = 0, 5 do                             -- teeth: rounded squares rotated around the centre
    local a = k * math.pi / 3 + turn
    local ca, sa = math.cos(a), math.sin(a)
    local function P(u, v) return cx + u * ca - v * sa, cy + u * sa + v * ca end
    local x1, y1 = P(ring * 0.6, -toothW / 2)
    local x2, y2 = P(toothL, -toothW / 2)
    local x3, y3 = P(toothL, toothW / 2)
    local x4, y4 = P(ring * 0.6, toothW / 2)
    ImGui.DrawList_AddQuadFilled(dl, x1, y1, x2, y2, x3, y3, x4, y4, col)
  end
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, ring + g * 0.04, col, 32)
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, g * 0.15, hole, 24)
  return pressed
end

-- close button: paper circle (gummy) with an X drawn from the exact centre (no font glyph offsets)
function closeButton(id, size, hgt)
  hgt = hgt or size
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local dl = ImGui.GetWindowDrawList(ctx)
  local pressed, over, held, by
  local c = x + size / 2
  local m
  if sprOn() then
    ImGui.SetCursorScreenPos(ctx, x, y)
    local T
    pressed, over, held, T = sprButton(id, x, y, size, { base = "xbtn" })
    by = y + T.ty
    c = c + T.tx
  else
    pressed = ImGui.InvisibleButton(ctx, id, size, hgt)
    over, held = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
    by = gummy(dl, x, y, size, hgt, hgt / 2, over and C.warn or C.paper, held and 2 or (over and 1 or 0))
  end
  m = by + hgt / 2
  local k = px(4)                             -- half length along each axis (Lab: 10 px cross)
  local t = math.max(1.4, px(2)) / 2 / math.sqrt(2)   -- half thickness, projected on x / y
  local col = C.paperT
  ImGui.DrawList_AddQuadFilled(dl, c - k - t, m - k + t, c - k + t, m - k - t, c + k + t, m + k - t, c + k - t, m + k + t, col)
  ImGui.DrawList_AddQuadFilled(dl, c + k - t, m - k - t, c + k + t, m - k + t, c - k + t, m + k + t, c - k - t, m + k - t, col)
  return pressed
end

-- nearest point of a rounded rectangle (0,0,W,H, corner radius R)
local function clampRR(x, y, W, H, R)
  x = math.max(0, math.min(W, x)); y = math.max(0, math.min(H, y))
  local cx, cy
  if x < R then cx = R elseif x > W - R then cx = W - R end
  if y < R then cy = R elseif y > H - R then cy = H - R end
  if cx and cy then
    local dx, dy = x - cx, y - cy
    local d = math.sqrt(dx * dx + dy * dy)
    if d > R then x, y = cx + dx / d * R, cy + dy / d * R end
  end
  return x, y
end

-- filled circle clipped to the rounded window shape (the Lab hides what leaves the frame)
function labCircle(dl, wx, wy, W, H, cx, cy, rad, col)
  -- one single convex polygon (a triangle fan shows thin seams between the triangles)
  local R = px(34)
  local n = 96
  for k = 0, n - 1 do
    local a = math.pi * 2 * k / n
    local x, y = clampRR(cx + rad * math.cos(a), cy + rad * math.sin(a), W, H, R)
    ImGui.DrawList_PathLineTo(dl, wx + x, wy + y)
  end
  ImGui.DrawList_PathFillConvex(dl, col)
end

HEADER_H = 88
CHIP_K = 1.2
-- the render controls under the plugin list back to their start values. Plugins, chains and the gear
-- settings are not touched
local RENDER_CONTROLS = { "handle", "tail", "times", "vary", "variN", "proc", "mode", "nameMode", "norm", "out", "chMode" }
function resetRenderControls()
  stopPreview()
  for _, k in ipairs(RENDER_CONTROLS) do cfg[k] = CFG_DEFAULT[k] end
  saveCfg()
  status = "Render controls reset  ·  plugins unchanged"
end

-- header button "Reset", same look as Dock. First click: orange "Sure?", a second one within 3 s resets.
-- x = where the button starts; it sits in the FX row, yellow
function resetButton(id, x, y, h)
  local armed = U.rsT ~= nil and r.time_precise() - U.rsT < 3
  local label = armed and "Sure?" or "Reset"
  local w = snap(ImGui.CalcTextSize(ctx, "Reset") + px(sprOn() and 20 or 22))   -- same width for both words
  ImGui.SetCursorScreenPos(ctx, x, y)
  local hit
  if sprOn() and not armed then
    hit = sprButton(id, x, y, w, { base = "dock", text = label, font = U.F.s12, col = C.paperT, keepBase = true, tintHover = 0xFFD64DFF })
  else
    hit = textButton(id, label, w, h, armed and "warn" or "hy")
  end
  tipFor("resetctl")
  if hit then
    if armed then
      resetRenderControls()
      U.rsT = nil
    else
      U.rsT = r.time_precise()
      status = "Click again to reset the render controls"
    end
  end
end

function drawHeader(W)
  local x0 = ImGui.GetCursorScreenPos(ctx)
  local wx, wy = ImGui.GetWindowPos(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  local H = snap(px(U.compact and 50 or HEADER_H))      -- a small window gets a slim header
  if ImGui.IsWindowDocked(ctx) then
    ImGui.DrawList_AddRectFilled(dl, wx, wy, wx + W, wy + H, C.header)
  else
    -- floating: the top corners follow the 34 px rounding of the frame
    ImGui.DrawList_AddRectFilled(dl, wx, wy, wx + W, wy + H, C.header, px(34), ImGui.DrawFlags_RoundCornersTop)
  end
  -- soft round shape behind the bear (clipped to the header)
  do
    local _, WH = ImGui.GetWindowSize(ctx)
    local bg0 = THEMES[cfg.theme] and THEMES[cfg.theme].bg or 0x181818
    labCircle(dl, wx, wy, W, WH, px(68), px(45), px(125), A(mix(bg0, cfg.accent, 0.20)))
    labCircle(dl, wx, wy, W, WH, px(156), px(61), px(35), A(mix(bg0, cfg.accent, 0.12)))
  end

  -- title row: every word on the same baseline; the chip row sits under it
  ImGui.PushFont(ctx, U.F.cta)
  local titleH = ImGui.GetTextLineHeight(ctx)
  ImGui.PopFont(ctx)
  local midT = snap(wy + px(28))                         -- centre line of the title row
  local baseline = textTop(midT, titleH) + ascPx(titleH)
  local midC = snap(wy + px(63))                         -- centre line of the chip row
  if cfg.guides == 1 then
    ImGui.DrawList_AddLine(dl, wx + px(12), midT, wx + W - px(12), midT, GUIDE_BOX, 1)
  end

  -- the bear (or the custom logo) at the left
  local logo = px(U.compact and 40 or 63.8)                -- Lab: viewBox 116 units in 74 px -> 100 units = 63.8 px
  local bx = wx + px(U.compact and 42 or 56)
  local by = wy + px(U.compact and 29 or 47)
  if LOGO then
    ImGui.SetCursorScreenPos(ctx, bx - logo / 2, by - logo / 2)
    ImGui.Image(ctx, LOGO, logo, logo)
  else
    if sprOn() then
      local box = px(74)
      local over = ImGui.IsWindowHovered(ctx) and
        ImGui.IsMouseHoveringRect(ctx, bx - box / 2, by - box / 2, bx + box / 2, by + box / 2)
      local S0 = U.S
      if U.compact then U.S = S0 * 0.58 end                 -- the small header has a small bear
      U.famLock = true; sprOn()                              -- the bear is always drawn from the full-size pictures (sharper when it is small)
      drawBearSpr(bx, by, over)
      U.famLock = nil
      U.S = S0
    else
    -- hover the bear: it winks (the mouse only has to enter; one wink at a time)
    local now = r.time_precise()
    local over = ImGui.IsWindowHovered(ctx) and
      ImGui.IsMouseHoveringRect(ctx, bx - logo / 2, by - logo / 2, bx + logo / 2, by + logo / 2)
    if over and not U.bearOver and now - (U.wink0 or -10) > 0.8 then U.wink0 = now; U.boing0 = now end
    U.bearOver = over
    local f = (now - (U.wink0 or -10)) / 0.8                -- 0 .. 1 over 0.8 s
    local w = 0
    if f >= 0 and f < 1 then
      if f < 0.2 then w = f / 0.2 elseif f < 0.65 then w = 1 else w = (1 - f) / 0.35 end
      w = w * w * (3 - 2 * w)                                  -- smooth
    end
    drawBear(bx, by, logo, w)
    end
  end

  -- GBFR BEA-RENDER  vX.Y.Z   (BEA in the accent colour, RENDER in white)
  local nSel = selInfo().n
  local tx = snap(wx + px(U.compact and 78 or 105))
  local tx0 = tx
  local function put(str, font, col)
    ImGui.PushFont(ctx, font)
    local w_, h_ = ImGui.CalcTextSize(ctx, str)
    ImGui.DrawList_AddText(dl, tx, topForBaseline(baseline, h_), col, str)
    ImGui.PopFont(ctx)
    tx = snap(tx + w_)
  end
  if sprOn() then
    -- Lab: the two title pieces are pictures (stroke + shadow baked); the version is plain text
    local k = px(1)
    local ty = snap(wy + px(17.5))
    local gw = sprSize("ttl_gbfr") * k
    local bw = sprSize("ttl_bea") * k
    sprDraw(dl, "ttl_gbfr", tx, ty, 0)
    sprDraw(dl, "ttl_bea", snap(tx + gw + px(7)), ty, 0)
    tx = snap(tx + gw + px(7) + bw + px(7))
    if pv then
      ImGui.DrawList_AddCircleFilled(dl, tx + snap(px(3)), wy + px(28), px(3), C.warn, 12)
      tx = tx + snap(px(6)) + snap(px(7))
    end
  else
  put("GBFR", U.F.s17, C.light)
  tx = tx + snap(px(7))
  put("BEA", U.F.s17, C.line)
  put("-RENDER", U.F.s17, C.bright)
  tx = tx + snap(px(7))
  if pv then
    ImGui.DrawList_AddCircleFilled(dl, tx + snap(px(3)), midT, px(3), C.warn, 12)
    tx = tx + snap(px(6)) + snap(px(7))
  end
  end

  -- items chip: yellow sticker right of the bear (a small window shows it in the FX row instead)
  do
    local str = nSel .. (nSel == 1 and " item selected" or " items selected")
    -- the chip is drawn a bit bigger than the rest (picture, text and size together), on the same centre line
    local limit = wx + W - px(290)                     -- a small window: the sticker must end before the Reset button
    local S0, F0 = U.S, U.F
    local centerY = U.compact and (wy + px(28)) or (wy + px(52) + px(23) / 2)     -- a small window: on the title row, right of the title
    local k = S0 * CHIP_K
    CHIP_STYLES = CHIP_STYLES or {}
    local key = math.floor(k * 1000 + 0.5) .. FONT
    CHIP_STYLES[key] = CHIP_STYLES[key] or styles(k)
    U.S, U.F = k, CHIP_STYLES[key]
    ImGui.PushFont(ctx, U.F.s12)
    local sw_, sh_ = ImGui.CalcTextSize(ctx, str)
    local sprite = sprOn()
    local cw_, ch_ = snap(sw_ + px(sprite and 28 or 24)), snap(px(sprite and 23 or 22))
    local cx_, cy_ = U.compact and (tx + snap(px(14))) or tx0, snap((sprite or U.compact) and (centerY - ch_ / 2) or (midC - ch_ / 2))
    local hide = false
    if U.compact and cx_ + cw_ > limit then              -- too long for the room: the short wording, and if that does not fit either, no sticker
      str = nSel .. (nSel == 1 and " item" or " items")
      sw_ = ImGui.CalcTextSize(ctx, str)
      cw_ = snap(sw_ + px(sprite and 28 or 24))
      hide = cx_ + cw_ > limit
    end
    if U.compact then hide = true end                      -- a small window: the sticker is always in the FX row
    U.chipHidden = hide
    if not hide then
    ImGui.SetCursorScreenPos(ctx, cx_, cy_)
    ImGui.InvisibleButton(ctx, "##chip", cw_, ch_)
    tipFor("chip")
    if sprite then
      sprDraw(dl, "chip", cx_, cy_, cw_)
      ImGui.DrawList_AddText(dl, snap(cx_ + (cw_ - sw_) / 2), textTop(cy_ + ch_ / 2 - px(0.5), sh_), 0x3A2C00FF, str)
    else
    local cby = gummy(dl, cx_, cy_, cw_, ch_, snap(ch_ / 2), nSel > 0 and C.chipY or C.ctrl, 0, { sh = snap(px(2)) })
    ImGui.DrawList_AddText(dl, snap(cx_ + (cw_ - sw_) / 2), textTop(cby + ch_ / 2, sh_), nSel > 0 and C.ink or C.dim, str)
    end
    end
    ImGui.PopFont(ctx)
    U.S, U.F = S0, F0
  end

  -- right: reset, gear, Dock, close
  ImGui.PushFont(ctx, U.F.s12)
  local docked = ImGui.IsWindowDocked(ctx)
  if docked then
    local did = ImGui.GetWindowDockID(ctx)
    if did and did < 0 and did ~= cfg.lastDock then cfg.lastDock = did; saveCfg() end
  end
  local dockLabel = docked and "Undock" or "Dock"
  local dw = snap(ImGui.CalcTextSize(ctx, dockLabel) + px(sprOn() and 30 or 32))
  local bs = snap(px(30))                                  -- Lab: gear 30x30, Dock 59x30, close 32x30
  local cwid = snap(px(32))
  local byy = snap(wy + px(13))
  local rightEdge = snap(wx + W - px(U.compact and 12 or 14))
  local closeX = rightEdge - cwid
  local gearX = closeX - px(6) - bs                         -- the gear is next to the close button; Dock / Undock is in the right-click menu
  do                                                       -- layout switch: standard / compact
    local lx, ly = snap(gearX - px(6) - cwid), byy                   -- left of the gear, on the title row
    ImGui.SetCursorScreenPos(ctx, lx, ly)
    local lhit, LT
    if sprOn() then                                           -- the round paper button of the close button, azure on hover
      lhit, _, _, LT = sprButton("##layout", lx, ly, cwid, { base = "xbtn", keepBase = true, tint = (cfg.layout == 1) and C.line or nil, tintHover = C.line })    -- azure while the compact layout is on
    else
      lhit = ImGui.InvisibleButton(ctx, "##layout", cwid, cwid)
      local lov, lheld = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
      local lby = gummy(ImGui.GetWindowDrawList(ctx), lx, ly, cwid, cwid, cwid / 2, (lov or cfg.layout == 1) and C.line or C.paper, lheld and 2 or (lov and 1 or 0))
      LT = { tx = 0, ty = lby - ly, ang = 0 }
    end
    tipFor("layout")
    local ldl = ImGui.GetWindowDrawList(ctx)
    local lhgt = sprOn() and select(2, sprSize("xbtn")) * px(1) or cwid        -- the picture is as high as the close button, not as wide
    local lcx, lcy, lo = lx + cwid / 2, ly + lhgt / 2, px(7)
    local lcol = C.paperT
    -- the symbol follows the button when it lifts, tilts and sinks
    local lT = LT or { tx = 0, ty = 0, ang = 0 }
    local lca, lsa = math.cos(lT.ang or 0), math.sin(lT.ang or 0)
    local function LP(dx, dy) return lcx + dx * lca - dy * lsa + (lT.tx or 0), lcy + dx * lsa + dy * lca + (lT.ty or 0) end
    local ax, ay = LP(-lo, -lo); local bx_, by_ = LP(lo, -lo); local cx_, cy_ = LP(lo, lo); local dx_, dy_ = LP(-lo, lo)
    ImGui.DrawList_AddQuad(ldl, ax, ay, bx_, by_, cx_, cy_, dx_, dy_, lcol, math.max(1.5, px(1.6)))
    local m1, m2 = lo - px(2.5), lo - px(2.5) - px(5)
    local ix1, iy1 = LP(-m1, m2); local ix2, iy2 = LP(-m1 + px(5), m2); local ix3, iy3 = LP(-m1 + px(5), m1); local ix4, iy4 = LP(-m1, m1)
    ImGui.DrawList_AddQuadFilled(ldl, ix1, iy1, ix2, iy2, ix3, iy3, ix4, iy4, lcol)
    if lhit then cfg.layout = 1 - cfg.layout; saveCfg() end
    local rsW = snap(ImGui.CalcTextSize(ctx, "Reset") + px(22))
    resetButton("##resetctl", lx - px(6) - rsW, byy, bs)      -- Reset (yellow), left of the layout button
  end
  ImGui.SetCursorScreenPos(ctx, gearX, byy)
  if gearButton("##gear", bs, U.page == "settings") then
    if U.page == "settings" then U.page = nil else U.page = "settings" end
  end
  tipFor("gear")
  -- the title says how to dock (this window has no title bar to drag into a dock)
  ImGui.SetCursorScreenPos(ctx, tx0, wy + px(6))
  ImGui.InvisibleButton(ctx, "##titlehint", math.max(snap(px(60)), tx - tx0), snap(px(28)))
  tipFor("dockhint")
  -- right-click on the header: Dock / Undock
  if ImGui.IsMouseClicked(ctx, ImGui.MouseButton_Right) and ImGui.IsWindowHovered(ctx)
     and ImGui.IsMouseHoveringRect(ctx, wx, wy, wx + W, wy + H) then
    ImGui.OpenPopup(ctx, "##hdrmenu")
  end
  -- the menu looks like the History one: dark panel, black outline, rounded; the entry is the same pill as Reset
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(10), px(10))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, math.max(2, snap(px(2))))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupRounding, snap(px(18)))
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, C.ink)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, C.bg)
  if ImGui.BeginPopup(ctx, "##hdrmenu") then
    local okm, errm = pcall(function()
      local entries = {
        { dockLabel, function() U.dockReq = docked and 0 or cfg.lastDock end },
        { (cfg.layout == 1) and "Standard layout" or "Compact layout", function() cfg.layout = 1 - cfg.layout; saveCfg() end },
        { "Settings", function() U.page = "settings" end },
        { "Close", function() U.open = false end },
      }
      local mw = 0
      for _, e in ipairs(entries) do mw = math.max(mw, tonumber((ImGui.CalcTextSize(ctx, e[1]))) or 0) end
      mw = snap(math.max(px(110), mw + px(40)))
      local mx, my = ImGui.GetCursorScreenPos(ctx)
      local rowH, rowGap = snap(px(34)), snap(px(6))
      for i, e in ipairs(entries) do
        local yy = my + (i - 1) * (rowH + rowGap)
        ImGui.SetCursorScreenPos(ctx, mx, yy)
        local hit
        if sprOn() then
          hit = sprButton("##hm" .. i, mx, yy, mw, { base = "dock", text = e[1], font = U.F.s12, col = C.paperT, keepBase = true, tintHover = C.line })
        else
          hit = textButton("##hm" .. i, e[1], mw, rowH, "hy")
        end
        if hit then e[2](); ImGui.CloseCurrentPopup(ctx) end
      end
      ImGui.SetCursorScreenPos(ctx, mx, my + #entries * (rowH + rowGap) - rowGap)
      ImGui.Dummy(ctx, mw, 1)
    end)
    if not okm then status = "Menu: " .. tostring(errm); ImGui.CloseCurrentPopup(ctx) end
    ImGui.EndPopup(ctx)
  end
  ImGui.PopStyleColor(ctx, 2)
  ImGui.PopStyleVar(ctx, 3)
  ImGui.SetCursorScreenPos(ctx, closeX, byy)
  if closeButton("##close", cwid, bs) then U.open = false end
  ImGui.PopFont(ctx)

  ImGui.SetCursorScreenPos(ctx, x0, wy + H + px(2))
end

---------------------------------------------------------------------------
-- CURRENT FX list
---------------------------------------------------------------------------
-- dice: random values for every parameter of a plugin (not wet / bypass / delta)
function randomizeFx(hld, i)
  r.Undo_BeginBlock()
  randomizeParams(hld, i, (cfg.vary > 0) and (cfg.vary / 100) or 1)
  r.Undo_EndBlock("GBFR BeaRender: randomize " .. fxName(i), -1)
  status = "Randomized " .. fxName(i)
end

-- dice icon: rounded square with pips; "face" 1..6, "ang" rotation, "sc" scale
FACES = {
  { { .5, .5 } },
  { { .3, .3 }, { .7, .7 } },
  { { .3, .3 }, { .5, .5 }, { .7, .7 } },
  { { .3, .3 }, { .7, .3 }, { .3, .7 }, { .7, .7 } },
  { { .3, .3 }, { .7, .3 }, { .5, .5 }, { .3, .7 }, { .7, .7 } },
  { { .3, .28 }, { .7, .28 }, { .3, .5 }, { .7, .5 }, { .3, .72 }, { .7, .72 } },
}
function drawDice(dl, x, y, size, col, face, ang, sc)
  face, ang, sc = face or 5, ang or 0, sc or 1
  local t = math.max(1, snap(px(2)))
  local cx, cy = x + size / 2, y + size / 2
  local hs = size / 2 * sc
  local ca, sa = math.cos(ang), math.sin(ang)
  local function P(u, v) -- u,v in 0..1 over the dice square
    local dx, dy = (u - 0.5) * 2 * hs, (v - 0.5) * 2 * hs
    return cx + dx * ca - dy * sa, cy + dx * sa + dy * ca
  end
  if math.abs(ang) < 0.001 and sc == 1 then
    ImGui.DrawList_AddRect(dl, x + 0.5, y + 0.5, x + size - 0.5, y + size - 0.5, col, snap(px(3)), ImGui.DrawFlags_None, t)
  else
    local x1, y1 = P(0.04, 0.04); local x2, y2 = P(0.96, 0.04)
    local x3, y3 = P(0.96, 0.96); local x4, y4 = P(0.04, 0.96)
    ImGui.DrawList_AddQuad(dl, x1, y1, x2, y2, x3, y3, x4, y4, col, t)
  end
  local pr = math.max(1, px(1.3)) * sc
  for _, pnt in ipairs(FACES[face]) do
    local qx, qy = P(pnt[1], pnt[2])
    ImGui.DrawList_AddCircleFilled(dl, qx, qy, pr, col, 10)
  end
end

-- Chaos symbol: a jagged, erratic line (list rows and the Chaos field share it)
VARY_W = 14
local CHAOS_PTS = { { 0, 0.1 }, { 0.14, -0.8 }, { 0.3, 0.9 }, { 0.46, -0.5 }, { 0.62, 1.0 }, { 0.8, -1.0 }, { 0.92, 0.4 }, { 1, -0.3 } }
function drawVaryIcon(dl, x, cy, col, sc)
  sc = sc or 1
  local wdt = snap(px(VARY_W))
  local amp = math.max(3, snap(px(4))) * sc
  local t = math.max(1, snap(px(2)))
  local w2 = wdt * sc
  x = x + (wdt - w2) / 2
  for _, p in ipairs(CHAOS_PTS) do
    ImGui.DrawList_PathLineTo(dl, x + p[1] * w2, cy - p[2] * amp)
  end
  ImGui.DrawList_PathStroke(dl, col, ImGui.DrawFlags_None, t)
end

-- Chaos panel (right-click the wave on a plugin row): which parameters of that plugin the Chaos moves
VP = nil
local function vpState(P, k)            -- k = 1..n: returns "varies", "locked"
  if P.lock[k - 1] then return false, true end
  local o = VARYOVR[P.key] and VARYOVR[P.key][P.names[k]]
  if o ~= nil then return o, false end
  return P.def[k], false
end
local function vpSet(P, k, want)
  if P.lock[k - 1] then return end
  local nm = P.names[k]
  if want == P.def[k] then
    local m = VARYOVR[P.key]
    if m then m[nm] = nil; if next(m) == nil then VARYOVR[P.key] = nil end end
  else
    VARYOVR[P.key] = VARYOVR[P.key] or {}
    VARYOVR[P.key][nm] = want
  end
end

function varyPanelOpen(i)
  local h = findHolder()
  if not h or i >= r.TrackFX_GetCount(h) then return end
  local n = r.TrackFX_GetNumParams(h, i)
  local P = { i = i, key = varyKey(h, i), name = fxName(i), n = n, names = {}, def = {}, lock = lockedParams(h, i), q = "", view = nil }
  for p = 0, n - 1 do
    local _, nm = r.TrackFX_GetParamName(h, i, p, "")
    nm = nm or ""
    P.names[p + 1] = nm
    P.def[p + 1] = not defaultSkipped(nm:lower())
  end
  local mx, my = ImGui.GetMousePos(ctx)
  P.mx, P.my = mx, my                       -- the panel opens where you clicked
  VP = P
end

-- parameters that are never listed: the MIDI controllers, REAPER's own Bypass and the plugin's own Bypass
local function vpHidden(P, k)
  local hay = (P.names[k] ~= "" and P.names[k] or ("Parameter " .. k)):lower()
  return hay:find("^midi") ~= nil or (P.lock and P.lock[k - 1]) or hay == "bypass"
end

local function vpView(P)
  if P.view and P.viewQ == P.q then return P.view end
  local words = {}
  for wd in P.q:lower():gmatch("%S+") do words[#words + 1] = wd end
  local v = {}
  for k = 1, P.n do
    local hay = (P.names[k] ~= "" and P.names[k] or ("Parameter " .. k)):lower()
    local ok = not vpHidden(P, k)
    for _, wd in ipairs(words) do if not hay:find(wd, 1, true) then ok = false break end end
    if ok then v[#v + 1] = k end
  end
  P.view, P.viewQ = v, P.q
  return v
end

function drawVaryPanel()
  if U.vpReq then
    varyPanelOpen(U.vpReq)
    U.vpReq = nil
    if VP then ImGui.OpenPopup(ctx, "##varypanel") end
  end
  if not VP then return end
  local P = VP
  local wx, wy = ImGui.GetWindowPos(ctx)
  local ww, wh = ImGui.GetWindowSize(ctx)
  local pw = math.min(px(300), ww - px(16))
  local ph = math.min(px(360), wh - px(16))
  local gx = math.max(wx + px(8), math.min((P.mx or wx) , wx + ww - pw - px(8)))
  local gy = math.max(wy + px(8), math.min((P.my or wy), wy + wh - ph - px(8)))
  ImGui.SetNextWindowPos(ctx, math.floor(gx + 0.5), math.floor(gy + 0.5), ImGui.Cond_Appearing)
  ImGui.SetNextWindowSize(ctx, pw, 0, ImGui.Cond_Always)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(10), px(10))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, 1)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(6), px(6))
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, C.border)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, C.popup)
  ImGui.PushStyleColor(ctx, ImGui.Col_Header, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_HeaderHovered, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_HeaderActive, 0)
  local open = ImGui.BeginPopup(ctx, "##varypanel", ImGui.WindowFlags_NoMove)
  if open then
    local CH = ImGui.GetFrameHeight(ctx)
    local innerW = ImGui.GetContentRegionAvail(ctx)
    local dl = ImGui.GetWindowDrawList(ctx)
    -- title: plugin name, and how many parameters vary
    local count = 0
    local shown = 0
    for k = 1, P.n do
      if not vpHidden(P, k) then
        shown = shown + 1
        if (vpState(P, k)) then count = count + 1 end
      end
    end
    local tx, ty = ImGui.GetCursorScreenPos(ctx)
    ImGui.PushFont(ctx, U.F.bold)
    local _, lh = ImGui.CalcTextSize(ctx, P.name)
    local info = count .. " of " .. shown .. " move"
    ImGui.PushFont(ctx, U.F.small)
    local iw = ImGui.CalcTextSize(ctx, info)
    ImGui.PopFont(ctx)
    ImGui.DrawList_PushClipRect(dl, tx, ty, tx + innerW - iw - px(8), ty + CH, true)
    ImGui.DrawList_AddText(dl, tx, textTop(ty + CH / 2, lh), C.bright, P.name)
    ImGui.DrawList_PopClipRect(dl)
    ImGui.PopFont(ctx)
    ImGui.PushFont(ctx, U.F.small)
    local _, sh = ImGui.CalcTextSize(ctx, info)
    ImGui.DrawList_AddText(dl, snap(tx + innerW - iw), textTop(ty + CH / 2, sh), C.dim, info)
    ImGui.PopFont(ctx)
    ImGui.Dummy(ctx, innerW, CH)
    -- search
    if ImGui.IsWindowAppearing(ctx) then ImGui.SetKeyboardFocusHere(ctx) end
    P.st = P.st or {}
    local _, q = searchField("##vpq", "Search parameters...", P.q, innerW, P.st)
    P.q = q or P.q
    local view = vpView(P)
    -- list
    local btnH = (sprOn() and SPRITES["dock"]) and (SPRITES["dock"].eh * px(1)) or CH        -- the window fits its content: list = what is left of ph after the rows and the buttons
    local listH = math.max(px(60), ph - px(20) - CH * 2 - btnH - px(18))
    local rowH = snap(px(20))
    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, C.panel)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(4), px(4))
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(6), 0)
    local vis = ImGui.BeginChild(ctx, "##vpl", innerW, listH, ImGui.ChildFlags_AlwaysUseWindowPadding)
    if vis then
      local cdl = ImGui.GetWindowDrawList(ctx)
      local total = #view
      local sy = ImGui.GetScrollY(ctx)
      local first = math.max(1, math.floor(sy / rowH))
      local last = math.min(total, first + math.ceil(listH / rowH) + 2)
      if first > 1 then ImGui.Dummy(ctx, 1, (first - 1) * rowH) end
      for vi = first, last do
        local k = view[vi]
        local on, locked = vpState(P, k)
        local x, y = ImGui.GetCursorScreenPos(ctx)
        local rw = ImGui.GetContentRegionAvail(ctx) - sbRoom()
        ImGui.PushID(ctx, k)
        if ImGui.Selectable(ctx, "##p", false, ImGui.SelectableFlags_None, rw, rowH) and not locked then
          vpSet(P, k, not on)
          saveVaryOvr()
        end
        ImGui.PopID(ctx)
        local cy = y + snap(rowH / 2)
        local bs = snap(px(12))
        local bx = x + snap(px(6))
        local by = cy - bs / 2
        local pover = ImGui.IsItemHovered(ctx) and not locked
        local pheld = ImGui.IsItemActive(ctx) and not locked
        if pover then                                    -- the whole row lights up under the mouse
          ImGui.DrawList_AddRectFilled(cdl, x, y, x + rw, y + rowH, C.hover, snap(px(8)))
        end
        -- only the LED answers the click: it grows while the button is down
        local lk = cssVec("vpled" .. k, { sc = pheld and 1.3 or 1 }, 0.18, EASE_SPRING).sc
        if sprOn() and SPRITES["led"] then
          -- the same round LED as the plugin cards: lit (aqua) = the parameter moves, grey = it stays
          local nmS = on and (pover and "led_h" or "led") or "led_byp"
          local S0, dd = U.S, snap(px(14))
          U.S = dd / SPRITES["led"].ew                 -- the picture is 18 px: scaled to the row, centred on the middle of the text line
          sprDraw(cdl, nmS, bx + (bs - dd) / 2, cy - dd / 2, 0, { sc = lk })
          U.S = S0
        elseif on then
          ImGui.DrawList_AddCircleFilled(cdl, bx + bs / 2, cy, bs / 2 * lk, pover and C.light or C.line, 20)
          ImGui.DrawList_AddCircle(cdl, bx + bs / 2, cy, (bs / 2 - LN / 2) * lk, C.ink, 20, LN)
        else
          ImGui.DrawList_AddCircleFilled(cdl, bx + bs / 2, cy, bs / 2 * lk, locked and C.faint or C.offLed, 20)
          ImGui.DrawList_AddCircle(cdl, bx + bs / 2, cy, (bs / 2 - LN / 2) * lk, C.ink, 20, LN)
        end
        local nm = P.names[k] ~= "" and P.names[k] or ("Parameter " .. k)
        ImGui.PushFont(ctx, U.F.s13)
        local lineH = ImGui.GetTextLineHeight(ctx)
        local nx = bx + bs + snap(px(8))
        local right = x + rw - snap(px(6))
        if locked then
          ImGui.PushFont(ctx, U.F.small)
          local lt = "always off"
          local lw, llh = ImGui.CalcTextSize(ctx, lt)
          ImGui.DrawList_AddText(cdl, snap(right - lw), textTop(cy, llh), C.faint, lt)
          ImGui.PopFont(ctx)
          right = right - lw - snap(px(8))
        end
        local o = VARYOVR[P.key] and VARYOVR[P.key][P.names[k]]
        ImGui.DrawList_PushClipRect(cdl, nx, y, right, y + rowH, true)
        ImGui.DrawList_AddText(cdl, nx, textTop(cy, lineH), locked and C.faint or (on and C.bright or C.dim), nm)       -- a parameter that stays still is darker
        ImGui.DrawList_PopClipRect(cdl)
        ImGui.PopFont(ctx)
      end
      if last < total then ImGui.Dummy(ctx, 1, (total - last) * rowH) end
      if total == 0 then
        ImGui.PushFont(ctx, U.F.small)
        ImGui.TextColored(ctx, C.dim, (P.n == 0) and "This plugin shows no parameters." or "No parameter matches.")
        ImGui.PopFont(ctx)
      end
      ImGui.EndChild(ctx)
    end
    ImGui.PopStyleVar(ctx, 2)
    ImGui.PopStyleColor(ctx)
    -- buttons: All / None act on what the search shows (the same room above them as below, down to the window edge)
    ImGui.SetCursorPosY(ctx, ImGui.GetCursorPosY(ctx) + px(10))
    local bw = snap(px(58))
    if textButton("##vpall", "All", bw, CH) then
      for _, k in ipairs(view) do vpSet(P, k, true) end
      saveVaryOvr()
    end
    tipFor("vpall")
    ImGui.SameLine(ctx, 0, px(6))
    if textButton("##vpnone", "None", bw, CH) then
      for _, k in ipairs(view) do vpSet(P, k, false) end
      saveVaryOvr()
    end
    tipFor("vpnone")
    ImGui.SameLine(ctx, 0, px(6))
    if textButton("##vpdef", "Default", snap(px(66)), CH) then
      VARYOVR[P.key] = nil
      saveVaryOvr()
    end
    tipFor("vpdef")
    ImGui.SameLine(ctx, 0, px(6))
    ImGui.SetCursorPosX(ctx, ImGui.GetCursorPosX(ctx) + math.max(0, innerW - (bw * 2 + snap(px(66)) + px(18)) - bw))
    if textButton("##vpdone", "Done", bw, CH, "accent") then ImGui.CloseCurrentPopup(ctx) end
    ImGui.EndPopup(ctx)
  end
  ImGui.PopStyleColor(ctx, 5)
  ImGui.PopStyleVar(ctx, 3)
  if not open then VP = nil end
end

function ctrlDown()
  if (ImGui.GetKeyMods(ctx) & ImGui.Mod_Ctrl) ~= 0 then return true end
  if ImGui.Key_LeftCtrl and (ImGui.IsKeyDown(ctx, ImGui.Key_LeftCtrl) or ImGui.IsKeyDown(ctx, ImGui.Key_RightCtrl)) then return true end
  if ImGui.Key_LeftSuper and r.GetOS():find("OSX") and (ImGui.IsKeyDown(ctx, ImGui.Key_LeftSuper) or ImGui.IsKeyDown(ctx, ImGui.Key_RightSuper)) then return true end
  return false
end

local function drawCurrentFxInner(w, h)
  local n = fxCount()
  if cfg.sel >= n then cfg.sel = math.max(0, n - 1) end
  local hld = findHolder()
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(6), px(6))
  local vis = ImGui.BeginChild(ctx, "##fxlist", w, h, ImGui.ChildFlags_AlwaysUseWindowPadding)
  ImGui.PopStyleVar(ctx)
  if vis then
    local dl = ImGui.GetWindowDrawList(ctx)
    local rowH = snap(px(44))
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(8), px(8))
    ImGui.PushStyleColor(ctx, ImGui.Col_Header, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_HeaderHovered, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_HeaderActive, 0)
    local step = rowH + px(8)
    local _, listTop = ImGui.GetCursorScreenPos(ctx)
    -- while dragging: where would the plugin go? (computed on the original rows, so the
    -- slot opening below does not make it jump)
    local NCc = 2                              -- columns of cards: 2 or 3 in both windows (cards at least 180 px wide in the small one, 230 px in the big one)
    do
      local av = ImGui.GetContentRegionAvail(ctx) - sbRoom()
      local g8 = snap(px(8))
      if U.compact then NCc = math.max(2, math.min(3, math.floor((av + g8) / (px(180 / COMPACT_K) + g8))))      -- cards at least 180 px wide (the list is drawn at COMPACT_K of its size)
      else NCc = math.max(2, math.min(4, math.floor((av + g8) / (px(230) + g8)))) end      -- the big window: 2 columns at its narrowest, up to 4 when wide
    end
    local GRID = U.compact or NCc > 1           -- cards in a grid (instead of one full row each)
    U.fxCols = NCc
    local gap
    local D = U.drag or U.cdrag                -- plugin being moved, or chain being inserted
    if D then
      local mx, my = ImGui.GetMousePos(ctx)
      local wx0, wy0 = ImGui.GetWindowPos(ctx)
      local ww, wh = ImGui.GetWindowSize(ctx)
      local m = px(16)
      local inside = mx > wx0 - m and mx < wx0 + ww + m and my > wy0 - m and my < wy0 + wh + m
      if U.drag then
        U.drag.copy = ctrlDown()
        U.drag.remove = not inside            -- dropped outside the list = remove
      end
      if inside and not GRID then
        gap = math.max(0, math.min(n, math.floor((my - listTop) / step + 0.5)))
      elseif inside then                       -- small window: the cards are in a grid of two columns
        local gcx = ImGui.GetCursorScreenPos(ctx)
        local colW = (ImGui.GetContentRegionAvail(ctx) - sbRoom()) / NCc
        local col = math.max(0, math.min(NCc - 1, math.floor((mx - gcx) / colW)))
        local row = math.max(0, math.floor((my - listTop) / step))
        gap = math.max(0, math.min(n, row * NCc + col))
      end
      D.gap = gap
      -- auto-scroll near the edges
      if inside and my < wy0 + px(10) then ImGui.SetScrollY(ctx, ImGui.GetScrollY(ctx) - px(4)) end
      if inside and my > wy0 + wh - px(10) then ImGui.SetScrollY(ctx, ImGui.GetScrollY(ctx) + px(4)) end
      -- slot animation: opens from 0 to a full row every time it moves
      local key = tostring(gap) .. (U.drag and tostring(U.drag.copy) or "c")
      if key ~= U.slotKey then U.slotKey, U.slotT = key, r.time_precise() end
    else
      U.slotKey = nil
    end
    local function slot()
      local k = math.min(1, (r.time_precise() - (U.slotT or 0)) / 0.12)
      k = 1 - (1 - k) ^ 3
      local sh = math.max(1, snap(rowH * k))
      local sx, sy = ImGui.GetCursorScreenPos(ctx)
      local sw = ImGui.GetContentRegionAvail(ctx) - sbRoom()
      ImGui.Dummy(ctx, sw, sh)
      local col = (U.drag and U.drag.copy) and C.warn or C.line
      local sr = math.min(snap(px(16)), sh / 2)
      ImGui.DrawList_AddRectFilled(dl, sx, sy, sx + sw - px(3), sy + sh, (col & 0xFFFFFF00) | 0x22, sr)
      dashedRRect(dl, sx + 1, sy + 1, sw - px(3) - 2, sh - 2, sr, col, 2, px(8), px(5))
      if k >= 0.99 then
        local lab = U.cdrag and "Insert chain here" or (U.drag.copy and "Copy here" or "Move here")
        local tw_, th_ = ImGui.CalcTextSize(ctx, lab)
        ImGui.DrawList_AddText(dl, snap(sx + (sw - tw_) / 2), textTop(sy + rowH / 2, th_), col, lab)
      end
    end
    local rmIdx                                -- plugin to remove (done after the loop: the rows below still use the old indexes)
    local SH = snap(px(4))                     -- hard shadow under every card (Lab: 4 px)
    local LN = math.max(2, snap(px(3)))        -- ink outline (Lab: 3 px)
    local cx0, cy0 = ImGui.GetCursorScreenPos(ctx)
    local gapC = snap(px(8))
    local plusGap = snap(px(16))
    local rwC = ImGui.GetContentRegionAvail(ctx) - sbRoom()
    local halfC = math.floor((rwC - gapC * (NCc - 1)) / NCc)
    local wideC = true                            -- every card has all its controls: the whole list is drawn smaller in a small window
    local pcC, prowC = 0, 0
    local function slotCell()                    -- small window: the place where the plugin lands is one more cell of the grid, that opens like the row of the big window
      local k = math.min(1, (r.time_precise() - (U.slotT or 0)) / 0.12)
      k = 1 - (1 - k) ^ 3
      local sx, sy = cx0 + pcC * (halfC + gapC), cy0 + prowC
      local sh = math.max(1, snap(rowH * k))
      local sy2 = sy + snap((rowH - sh) / 2)
      local col = (U.drag and U.drag.copy) and C.warn or C.line
      local sr = math.min(snap(px(16)), sh / 2)
      ImGui.DrawList_AddRectFilled(dl, sx, sy2, sx + halfC, sy2 + sh, (col & 0xFFFFFF00) | 0x22, sr)
      dashedRRect(dl, sx + 1, sy2 + 1, halfC - 2, sh - 2, sr, col, 2, px(8), px(5))
      if k >= 0.99 then
        local lab = U.cdrag and "Insert chain here" or (U.drag.copy and "Copy here" or "Move here")
        ImGui.PushFont(ctx, U.F.s12)
        local tw_, th_ = ImGui.CalcTextSize(ctx, lab)
        ImGui.DrawList_AddText(dl, snap(sx + (halfC - tw_) / 2), textTop(sy + rowH / 2, th_), col, lab)
        ImGui.PopFont(ctx)
      end
      pcC = pcC + 1; if pcC >= NCc then pcC = 0; prowC = prowC + step end
    end
    for i = 0, n - 1 do
      if D and gap == i then if GRID then slotCell() else slot() end end
      local isFull, itemW = true, nil
      if GRID then
        -- small window: the chosen plugin keeps its full row, the others are small cards, two by two
        isFull = wideC or (i == cfg.sel)
        if isFull and not wideC then
          if pcC ~= 0 then pcC = 0; prowC = prowC + step end
          itemW = rwC
          ImGui.SetCursorScreenPos(ctx, cx0, cy0 + prowC)
          prowC = prowC + step
        else
          itemW = halfC
          ImGui.SetCursorScreenPos(ctx, cx0 + pcC * (halfC + gapC), cy0 + prowC)
          pcC = pcC + 1; if pcC >= NCc then pcC = 0; prowC = prowC + step end
        end
      end
      local x, y = ImGui.GetCursorScreenPos(ctx)
      x, y = snap(x), snap(y)
      local rw = itemW or (ImGui.GetContentRegionAvail(ctx) - sbRoom())
      local cw_ = rw                           -- the card; the shadow hangs below
      local enabled = r.TrackFX_GetEnabled(hld, i)
      local dragged = U.drag and U.drag.src == i and not U.drag.copy
      if dragged then ImGui.PushStyleVar(ctx, ImGui.StyleVar_Alpha, 0.3) end
      ImGui.PushID(ctx, i)
      local rowHit = ImGui.Selectable(ctx, "##row", i == cfg.sel, ImGui.SelectableFlags_AllowOverlap, cw_, rowH) and not U.drag
      local hitMods = ImGui.GetKeyMods(ctx)
      local hitMx = ImGui.GetMousePos(ctx)
      tipFor("row")
      -- hover = the mouse is anywhere on the card (also over its little buttons), so the tint never flickers
      -- custom drag: start when the row is held and the mouse moves
      if not U.drag and ImGui.IsItemActive(ctx) and ImGui.IsMouseDragging(ctx, ImGui.MouseButton_Left, px(5)) then
        U.drag = { src = i, name = fxName(i) }
      end
      ImGui.PopID(ctx)
      -- the card: dark with an ink outline and a hard shadow; the selected one is tinted, with an aqua outline
      local sel = (i == cfg.sel)
      -- Lab: the card slides 3 px to the right when the mouse is over it
      local SP = sprOn()
      local rowOver = ImGui.IsMouseHoveringRect(ctx, x, y, x + cw_, y + rowH) and ImGui.IsWindowHovered(ctx) and not U.drag
      -- Lab: the card slides 3 px to the right when the mouse is over it, except the selected one (it stays still)
      local slide
      local want = (rowOver and not sel) and 1 or 0
      if SP then slide = cssVec("rowslide" .. i, { tx = want * 3 }, 0.2, EASE_SPRING).tx * px(1)
      else slide = snap(px(3) * spring("rowslide" .. i, want, 380, 24)) end
      local rr_ = snap(px(22))
      if SP then
        -- Lab picture of the card (outline, hard shadow, aqua ring when selected, grey when off); it slides 3 px on hover
        local nm = (not enabled) and "row_byp" or ((sel and "row_sel") or "row")
        if rowOver then nm = nm .. "_h" end
        sprDraw(dl, nm, x, y, cw_, { tx = slide })
      else
      if sel and enabled then          -- aqua ring around the selected card (Lab: 0 0 0 3px)
        ImGui.DrawList_AddRectFilled(dl, x + slide - SH + 1, y - SH + 1, x + slide + cw_ + SH - 1, y + rowH + SH - 1, C.line, rr_ + SH)
      end
      gummy(dl, x + slide, y, cw_, rowH, rr_, sel and C.selCard or (rowOver and C.hover or C.ctrl), 0,
            { sh = SH, line = LN, ink = C.ink })
      end
      x = x + slide
      -- row layout on a fixed grid, everything centred on the row's middle line:
      -- | number | gap | LED | gap | knob | gap | dice | gap | chaos | gap | name ........ tag  maker |
      local G     = snap(px(8))                 -- the one gap used between columns
      local cy    = y + snap(rowH / 2)
      local numD  = snap(px(34))
      local numX  = x + snap(px(9))
      local sq    = snap(px(18))
      local sqX   = numX + numD + G
      local kd    = snap(px(24))
      local kX    = sqX + sq + G
      local dS    = snap(px(20))
      local dX    = kX + kd + G
      local vS    = snap(px(VARY_W))
      local vX    = dX + dS + G
      local nameX = isFull and (vX + vS + G) or (sqX + sq + G)       -- a small card: number, LED and name only
      -- a click on one of the little buttons (LED, knob, dice, Chaos) only works that button:
      -- it does not select the plugin, open its window or move the card
      if rowHit and not (hitMx > numX + numD and hitMx < nameX - G / 2) then
        if hitMods & ImGui.Mod_Alt ~= 0 then rmIdx = i
        elseif hitMods & ImGui.Mod_Shift ~= 0 then toggleBypass(i)
        else cfg.sel = i; showPlugin(i) end
      end
      local function textY(font)
        ImGui.PushFont(ctx, font)
        local yy = textTop(cy, ImGui.GetTextLineHeight(ctx))
        ImGui.PopFont(ctx)
        return yy
      end
      -- baseline of the plugin name: smaller text in the row sits on it
      ImGui.PushFont(ctx, U.F.s15)
      local nameLH = ImGui.GetTextLineHeight(ctx)
      ImGui.PopFont(ctx)
      local rowBase = textTop(cy, nameLH) + ascPx(nameLH)
      local function baseY(font)
        ImGui.PushFont(ctx, font)
        local yy = topForBaseline(rowBase, ImGui.GetTextLineHeight(ctx))
        ImGui.PopFont(ctx)
        return yy
      end

      -- number: round badge, aqua (grey when the plugin is off)
      do
        local ncx = numX + numD / 2
        local NK = 0.92                                    -- the badge a little smaller than its slot
        local nlab = tostring(i + 1)
        local ndx = (nlab == "1") and px(0.6) or 0         -- the "1" has its mass on the left: a touch to the right
        if SP then
          local S0 = U.S
          U.S = S0 * NK
          sprDraw(dl, enabled and "num" or "num_byp", numX + numD * (1 - NK) / 2, cy - numD * NK / 2, 0)
          U.S = S0
          boxText(dl, numX + ndx, cy - numD / 2, numD, numD, enabled and C.inkT or C.offNumT, nlab, U.F.s14)
        else
        ImGui.DrawList_AddCircleFilled(dl, ncx, cy, numD * NK / 2, enabled and C.line or C.offNum, 28)
        ImGui.DrawList_AddCircle(dl, ncx, cy, numD * NK / 2 - LN / 2, C.ink, 28, LN)
        boxText(dl, numX + ndx, cy - numD / 2, numD, numD, enabled and C.inkT or C.offNumT, nlab, U.F.bold)
        end
      end
      -- right-hand columns on a fixed grid, same x on every row: | format | maker |
      local showMeta = false                                  -- no format tag and maker any more: the name gets the room
      local TK = 20 / 18                                              -- format tag and maker a little bigger
      local venW, fmtW = snap(px(100)), snap(px(44 * TK))
      local venX = x + cw_ - snap(px(15)) - venW
      local fmtX = venX - G - fmtW
      local metaX = (showMeta and fmtX or (x + cw_ - G)) - G
      local finfo = fxInfo(i)
      if showMeta and finfo then
        local tg = snap(px(17 * TK))
        if SP then
          local S0 = U.S
          U.S = S0 * TK                                      -- the tag picture grows with its size
          sprDraw(dl, enabled and "fmt" or "fmt_byp", fmtX, cy - tg / 2, fmtW)
          U.S = S0

        else gummy(dl, fmtX, cy - tg / 2, fmtW, tg, snap(tg / 2), enabled and C.paper or C.offNum, 0, { sh = 0, line = math.max(2, snap(px(2))) }) end
        ImGui.PushFont(ctx, U.F.s12)
        local _, sh_ = ImGui.CalcTextSize(ctx, finfo.fmt)
        boxText(dl, fmtX, cy - tg / 2, fmtW, tg, enabled and C.paperT or C.offTag, finfo.fmt)
        ImGui.PopFont(ctx)
        ImGui.PushFont(ctx, U.F.s13)
        ImGui.DrawList_PushClipRect(dl, venX, y, venX + venW, y + rowH, true)
        ImGui.DrawList_AddText(dl, venX, textTop(cy, ImGui.GetTextLineHeight(ctx)), enabled and C.dim or C.offTag, finfo.maker)   -- centred on its capitals like the name
        ImGui.DrawList_PopClipRect(dl)
        ImGui.PopFont(ctx)
      end

      local nextX, nextY = ImGui.GetCursorScreenPos(ctx)
      ImGui.PushID(ctx, i)
      -- on/off: round LED, aqua = on, grey = bypassed
      ImGui.SetCursorScreenPos(ctx, sqX - snap(px(3)), y)
      if ImGui.InvisibleButton(ctx, "##pwr", sq + snap(px(6)), rowH) then toggleBypass(i) end
      local pOver = ImGui.IsItemHovered(ctx)
      if pOver and cfg.tips ~= 0 then ImGui.SetTooltip(ctx, enabled and "Bypass this plugin" or "Turn this plugin on") end
      do
        local lcx = sqX + sq / 2
        if SP then
          -- Lab: the LED has no transition: it jumps to 1.25 and lights up when the mouse is over it
          local nm = enabled and (pOver and "led_h" or "led") or "led_byp"
          sprDraw(dl, nm, sqX, cy - sq / 2, 0, { sc = pOver and 1.25 or 1 })
        else
        local lk = spring("led" .. i, pOver and 1.25 or 1, 380, 18)
        ImGui.DrawList_AddCircleFilled(dl, lcx, cy, sq / 2 * lk, enabled and (pOver and C.light or C.line) or (pOver and C.dim or C.offLed), 24)
        ImGui.DrawList_AddCircle(dl, lcx, cy, (sq / 2 - LN / 2) * lk, C.ink, 24, LN)
        end
      end

      -- dry/wet knob: drag up/down (Shift = fine), wheel, double-click or right-click = 100 %
      local wetLabel = nil
      local wetIdx = wetIndex(hld, i)
      if isFull and wetIdx and wetIdx >= 0 then
        local wet = r.TrackFX_GetParamNormalized(hld, i, wetIdx)
        ImGui.SetCursorScreenPos(ctx, kX - snap(px(2)), y)
        ImGui.InvisibleButton(ctx, "##wet", kd + snap(px(4)), rowH)
        local kOver, kActive = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
        local nw = wet
        if kActive then
          local _, dy = ImGui.GetMouseDelta(ctx)
          local fine = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0
          nw = nw - dy * (fine and 0.001 or 0.006)
        end
        if kOver then
          local wheel = ImGui.GetMouseWheel(ctx)
          if wheel ~= 0 then nw = nw + (wheel > 0 and 0.05 or -0.05) end
          if ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) or ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then nw = 1 end
        end
        nw = math.max(0, math.min(1, nw))
        if nw ~= wet then
          r.TrackFX_SetParamNormalized(hld, i, wetIdx, nw)
          wet = nw
        end
        if ImGui.IsItemDeactivated(ctx) or (kOver and ImGui.GetMouseWheel(ctx) ~= 0) then
          r.Undo_OnStateChangeEx("GBFR BeaRender: dry/wet " .. fxName(i), 2, -1)
        end
        if kOver or kActive then wetLabel = string.format("Wet %d%%", math.floor(wet * 100 + 0.5)) end
        -- 270 degree arc, open at the bottom, centred in its square
        local th_ = math.max(3, snap(px(3)))
        local kr = (kd / 2 - th_ / 2) * spring("knob" .. i, (kOver or kActive) and 1.2 or 1, 380, 18)
        -- the arc is open at the bottom: shift it down so what you see is centred
        local kcx, kcy = kX + kd / 2, cy + kr * 0.22
        local a0, a1 = math.pi * 0.75, math.pi * 2.25
        ImGui.DrawList_PathArcTo(dl, kcx, kcy, kr, a0, a1, 40)
        ImGui.DrawList_PathStroke(dl, (kOver or kActive) and C.knobH or C.knob, ImGui.DrawFlags_None, th_)
        if wet > 0.001 then
          ImGui.DrawList_PathArcTo(dl, kcx, kcy, kr, a0, a0 + (a1 - a0) * wet, 40)
          ImGui.DrawList_PathStroke(dl, enabled and ((kOver or kActive) and C.light or C.line) or C.offLed,
                                    ImGui.DrawFlags_None, th_)
        end
      end
      if isFull then
      -- dice: randomize every parameter of this plugin
      ImGui.SetCursorScreenPos(ctx, dX - snap(px(2)), y)
      local key = r.TrackFX_GetFXGUID and r.TrackFX_GetFXGUID(hld, i) or tostring(i)
      U.dice = U.dice or {}
      local st = U.dice[key] or { face = 5, t0 = -10 }
      U.dice[key] = st
      if ImGui.InvisibleButton(ctx, "##dice", dS + snap(px(4)), rowH) then
        randomizeFx(hld, i)
        st.t0 = r.time_precise()
        local f = st.face
        while f == st.face do f = math.random(1, 6) end
        st.face = f
      end
      if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then U.vpReq = i end   -- the same parameter menu as the Chaos switch
      local dOver = ImGui.IsItemHovered(ctx)
      tipFor("dice")
      -- roll: one turn with ease-out, a small pop, teal flash, lands on a new face
      local k = (r.time_precise() - st.t0) / 0.45
      if k < 1 then
        local e = 1 - (1 - k) ^ 3
        local face = (k < 0.7) and (math.floor(k * 14) % 6 + 1) or st.face
        drawDice(dl, dX, cy - dS / 2, dS, C.light, face, (1 - e) * math.pi * 2, 1 + 0.25 * math.sin(k * math.pi))
      else
        local dv = spring("dice" .. key, dOver and 1 or 0, 380, 18)
        drawDice(dl, dX, cy - dS / 2, dS, dOver and C.bright or (enabled and C.text or C.offTag), st.face, -0.244 * dv, 1 + 0.25 * dv)
      end
      -- Chaos switch: this plugin takes part in the Chaos passes (aqua) or is left alone (dark)
      ImGui.SetCursorScreenPos(ctx, vX - snap(px(3)), y)
      if ImGui.InvisibleButton(ctx, "##vary", vS + snap(px(6)), rowH) then
        setVaryOn(hld, i, not varyOn(hld, i))
      end
      if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then U.vpReq = i end
      local vOver = ImGui.IsItemHovered(ctx)
      tipFor("varyfx")
      local vOn = varyOn(hld, i)
      -- switched on it lights up; switched off it stays dark under the mouse; both grow a little on hover
      do
        -- one slight grow on hover, like the dice (no wobble)
        local hv = spring("vary" .. i, vOver and 1 or 0, 380, 18)
        drawVaryIcon(dl, vX, cy, vOn and (vOver and C.light or (enabled and C.line or C.offLed)) or C.faint, 1 + 0.25 * hv)
      end
      end
      ImGui.PopID(ctx)
      ImGui.SetCursorScreenPos(ctx, nextX, nextY)

      -- name (or the wet value while the knob is used)
      local nf = U.F.s15
      local nyy = textY(nf)
      ImGui.PushFont(ctx, nf)
      ImGui.DrawList_PushClipRect(dl, nameX, y, metaX, y + rowH, true)
      ImGui.DrawList_AddText(dl, nameX, nyy,
                             wetLabel and C.line or (enabled and C.bright or C.offName),
                             wetLabel or (fxName(i) .. (enabled and "" or "  (off)")))
      ImGui.DrawList_PopClipRect(dl)
      ImGui.PopFont(ctx)
      if dragged then
        ImGui.DrawList_AddRectFilled(dl, x, y, x + cw_, y + rowH, C.fade, snap(px(22)))  -- fade the row being moved
        ImGui.PopStyleVar(ctx)
      end
    end
    if rmIdx then removePlugin(rmIdx) end
    if D and gap == n then if GRID then slotCell() else slot() end end
    local dropOnAdd                               -- (the drop place is a cell of the grid now: no outline over the "+")
    -- "+" row right under the last plugin: dashed outline
    do
      local rw = ImGui.GetContentRegionAvail(ctx) - sbRoom()      -- the same width as the plugin cards
      if GRID then                                 -- grid: the "+" is one more card
        rw = (n == 0 and not (D and gap)) and rwC or halfC      -- no plugin yet: one big bar across the list; otherwise one more card in the next free place
        local mC = n + ((D and gap) and 1 or 0)         -- the cell after the last plugin (and after the drop place)
        ImGui.SetCursorScreenPos(ctx, cx0 + (mC % NCc) * (halfC + gapC), cy0 + (mC // NCc) * step)
      end
      local x, y = ImGui.GetCursorScreenPos(ctx)
      x, y = snap(x), snap(y)
      if ImGui.InvisibleButton(ctx, "##addrow", rw, rowH) then addPlugin() end
      local over = ImGui.IsItemHovered(ctx)
      local addHeld = ImGui.IsItemActive(ctx)
      tipFor("add")
      local cw_ = rw
      -- small button animation: the outline rises a little on hover and sinks when pressed; the "+" grows
      local AT = sprMove("addrow", over or dropOnAdd, addHeld, { ty = -2, ang = 0 }, { ty = 2, ang = 0 })
      local plusK = cssVec("addplus", { sc = (over or dropOnAdd) and 1.3 or 1 }, 0.2, EASE_SPRING).sc
      if sprOn() then
        -- the same dashes as at rest, only tinted: the picture is grey, so it is multiplied by accent / grey (the picture of the
        -- hover state has stray lines above and below)
        local tint = 0xFFFFFFFF
        if over or dropOnAdd then
          ImGui.DrawList_AddRectFilled(dl, x + 1, y + 1 + AT.ty, x + cw_ - 1, y + rowH - 1 + AT.ty, C.hover, snap(rowH / 2))      -- the inside gets lighter, as in the original
          local function ch(c, sh) return (c >> sh) & 0xFF end
          local out = 0
          for _, sh in ipairs({ 24, 16, 8 }) do
            local g = math.max(1, ch(C.faint, sh))
            out = (out << 8) | math.min(255, math.floor(ch(dropOnAdd or C.line, sh) * 255 / g + 0.5))
          end
          tint = (out << 8) | 0xFF
        end
        sprDraw(dl, "addrow", x, y, cw_, { col = tint, ty = AT.ty })
      else
      local ay = y + AT.ty
      if over then ImGui.DrawList_AddRectFilled(dl, x, ay, x + cw_, ay + rowH, C.hover, snap(px(22))) end
      dashedRRect(dl, x + LN / 2, ay + LN / 2, cw_ - LN, rowH - LN, snap(px(22)), over and C.line or C.faint, LN, px(9), px(6))
      end
      -- plus: two bars crossing at the exact centre
      local pcx, pcy = x + snap(px(22)), y + snap(rowH / 2) + AT.ty   -- left, like the Lab
      local pc = (over and not sprOn()) and C.light or C.line
      ImGui.PushFont(ctx, U.F.s20)                           -- a "+" of the UI font, centred on the same point
      local ptw, pth = ImGui.CalcTextSize(ctx, "+")
      local pty = textTop(pcy - px(1.5), pth)
      ImGui.PopFont(ctx)
      ImGui.PushFont(ctx, U.F.s20.font, U.F.s20.size * plusK)        -- it grows around its own centre
      local gw, gh = ImGui.CalcTextSize(ctx, "+")
      ImGui.DrawList_AddText(dl, snap(pcx - gw / 2), snap(pty + pth / 2 - gh / 2), pc, "+")      -- the glyph sits a little low in its line: lifted to the middle of the card
      ImGui.PopFont(ctx)
    end
    if GRID then local mC = n + ((D and gap) and 1 or 0); ImGui.SetCursorScreenPos(ctx, cx0, cy0 + (mC // NCc + 1) * step) end
    ImGui.Dummy(ctx, 0, 0) -- closes the layout after the last row (cursor was moved by hand)
    if U.drag then
      if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape, false) then
        U.drag = nil
      elseif not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
        local d = U.drag
        U.drag = nil
        if d.remove then removePlugin(d.src)
        elseif d.gap then dropPlugin(d.src, d.gap, d.copy) end
      end
    end
    if U.cdrag then
      if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape, false) then
        U.cdrag = nil
      elseif not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
        local d = U.cdrag
        U.cdrag = nil
        if d.gap then insertChainAt(d.entry, d.gap) end
      end
    end
    ImGui.PopStyleVar(ctx)
    ImGui.PopStyleColor(ctx, 3)
    ImGui.EndChild(ctx)
  end
  ImGui.PopStyleColor(ctx)
  U.hoverList = ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenBlockedByActiveItem)
end

-- the plugin list is drawn a little smaller than the rest (rows, text and symbols scale together)
LIST_K = 1.0
COMPACT_K = 0.9                      -- scale of the plugin cards in the Compact layout
local LIST_STYLES = {}
function drawCurrentFx(w, h)
  local S0, F0 = U.S, U.F
  local k = S0 * (U.compact and COMPACT_K or LIST_K)       -- a small window draws the list smaller, so two cards fit side by side
  local key = math.floor(k * 1000 + 0.5) .. FONT
  U.S = k
  LIST_STYLES[key] = LIST_STYLES[key] or styles(k)
  U.F = LIST_STYLES[key]
  -- the rows are inset by the child's padding and their shadow: widen the child so their outlines line up
  -- with the edges of the sliders and tiles below
  local dL, dR = snap(S0 * 5), snap(S0 * 6)
  ImGui.SetCursorPosX(ctx, ImGui.GetCursorPosX(ctx) - dL)
  local ok, err = pcall(drawCurrentFxInner, w + dL + dR, h)
  U.S, U.F = S0, F0
  if not ok then error(err, 0) end
end

---------------------------------------------------------------------------
-- FX CHAINS browser
---------------------------------------------------------------------------
function chainMatches()
  local words = {}
  for wd in U.search:lower():gmatch("%S+") do words[#words + 1] = wd end
  local out = {}
  for _, e in ipairs(LIB.items) do
    local hay = (e.name .. " " .. e.folder):lower()
    local ok = true
    for _, wd in ipairs(words) do
      if not hay:find(wd, 1, true) then ok = false break end
    end
    if ok then out[#out + 1] = e end
  end
  return out
end

-- list row as a small gummy card (History, FX Chains)
-- height of a list card: the picture of the plugin cards when it can be drawn, else the plain 34 px card
function listRowH()
  if sprOn() and SPRITES["row"] then return snap(SPRITES["row"].eh * px(1)) end
  return snap(px(34))
end

-- With the pictures on, the card is the same one as the plugin cards (outline, hard shadow) and it slides 3 px under the
-- mouse; returns how far it slid, so the text can follow it. `key` names the slide of that row.
function listCard(dl, x, y, w, h, over, key)
  if sprOn() and SPRITES["row"] and math.abs(h - SPRITES["row"].eh * px(1)) < 1.5 then
    local slide = key and (cssVec("lslide" .. key, { tx = over and 3 or 0 }, 0.2, EASE_SPRING).tx * px(1)) or 0
    sprDraw(dl, over and "row_h" or "row", x, y, w, { tx = slide })
    return slide
  end
  gummy(dl, x, y, w, h, snap(px(14)), over and C.hover or C.ctrl, 0, { sh = snap(px(2)) })
  return 0
end

-- search field in the script's look: the dark pill of the tabs behind, bold text on top.
-- st holds the state of the last frame ({}), tip is the tooltip id. Returns Enter pressed, the text.
function searchField(id, hint, text, w, st, tip)
  local dl = ImGui.GetWindowDrawList(ctx)
  local sx, sy = ImGui.GetCursorScreenPos(ctx)
  sx, sy = math.floor(sx + 0.5), math.floor(sy + 0.5)
  local fh = ImGui.GetFrameHeight(ctx)
  local _, fpy = ImGui.GetStyleVar(ctx, ImGui.StyleVar_FramePadding)
  local lit = st.active or st.hover
  if sprOn() and SPRITES["tab_off"] then
    local eh = SPRITES["tab_off"].eh * px(1)
    sprDraw(dl, lit and "tab_off_h" or "tab_off", sx, sy + (fh - eh) / 2, w, {})
  else
    gummy(dl, sx, sy, w, fh, snap(fh / 2), lit and C.hover or C.ctrl, 0)
  end
  ImGui.PushFont(ctx, U.F.s14)
  local lh = ImGui.GetTextLineHeight(ctx)
  local dy = textTop(sy + fh / 2, lh) - math.floor(sy + fpy + 0.5)     -- the typed capitals sit on the same centre line as every other label
  ImGui.SetCursorScreenPos(ctx, sx, sy + dy)
  ImGui.SetNextItemWidth(ctx, w)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBgHovered, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBgActive, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameBorderSize, 0)
  local enter, s = ImGui.InputText(ctx, id, text, ImGui.InputTextFlags_EnterReturnsTrue)
  ImGui.PopStyleVar(ctx)
  ImGui.PopStyleColor(ctx, 3)
  st.active = ImGui.IsItemActive(ctx)
  st.hover = ImGui.IsItemHovered(ctx)
  if tip then tipFor(tip) end
  if s == "" and not st.active then
    local fpx = ImGui.GetStyleVar(ctx, ImGui.StyleVar_FramePadding)
    ImGui.DrawList_AddText(dl, math.floor(sx + fpx + 0.5), textTop(sy + fh / 2, lh), C.faint, hint)
  end
  ImGui.PopFont(ctx)
  ImGui.SetCursorScreenPos(ctx, sx + w, sy)
  ImGui.Dummy(ctx, 0, fh)
  return enter, s
end

function historyClick(e)
  local mods = ImGui.GetKeyMods(ctx)
  loadChain(e, false, false)
  U.wantTab = 1
  if (mods & ImGui.Mod_Ctrl) ~= 0 then doRender() end
end

-- right-click menu on a history row: keep that chain as a file in FX Chains, or in one of the slots
-- the right-click menus: the frame of the History popup, every entry a card like the list rows
local MENU_SAVE
local function menuBegin(id)
  -- drawn smaller than the lists, like the cards of FX Chains
  MENU_SAVE = { U.S, U.F }
  local ck = U.S * 0.7
  local key = math.floor(ck * 1000 + 0.5) .. FONT
  LIST_STYLES[key] = LIST_STYLES[key] or styles(ck)
  U.S, U.F = ck, LIST_STYLES[key]
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(10), px(10))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, math.max(2, snap(px(2))))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupRounding, snap(px(18)))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(6), px(6))
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, C.ink)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, C.bg)
  ImGui.PushStyleColor(ctx, ImGui.Col_Header, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_HeaderHovered, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_HeaderActive, 0)
  ImGui.SetNextWindowSizeConstraints(ctx, px(270), 0, px(270), 10000)
  return ImGui.BeginPopupContextItem(ctx, id)
end
local function menuEnd(open)
  if open then ImGui.EndPopup(ctx) end
  ImGui.PopStyleColor(ctx, 5)
  ImGui.PopStyleVar(ctx, 4)
  U.S, U.F = MENU_SAVE[1], MENU_SAVE[2]
end
local function menuItem(id, label, note)
  local rowH = listRowH()
  local sx, sy = ImGui.GetCursorScreenPos(ctx)
  sx, sy = snap(sx), snap(sy)
  local rw = ImGui.GetContentRegionAvail(ctx) - snap(px(3))
  local hit = ImGui.Selectable(ctx, id, false, ImGui.SelectableFlags_None, rw, rowH)
  local over = ImGui.IsItemHovered(ctx)
  local wdl = ImGui.GetWindowDrawList(ctx)
  local slide = listCard(wdl, sx, sy, rw, rowH, over, id)
  ImGui.PushFont(ctx, U.F.s15)
  local th = ImGui.GetTextLineHeight(ctx)
  ImGui.DrawList_AddText(wdl, snap(sx + px(16)) + slide, textTop(sy + rowH / 2, th), C.bright, label)
  ImGui.PopFont(ctx)
  if note then
    ImGui.PushFont(ctx, U.F.small)
    local nw, nh = ImGui.CalcTextSize(ctx, note)
    ImGui.DrawList_AddText(wdl, snap(sx + rw - px(16) - nw) + slide, textTop(sy + rowH / 2, nh), C.dim, note)
    ImGui.PopFont(ctx)
  end
  return hit
end

-- right-click menu on a History row: save it as a chain / in a slot, or remove it (the Variations rows have no remove)
function historyMenu(e, vari)
  local open = menuBegin("##hmenu")
  if open then
    if menuItem("##hm_chain", "Save as chain...") then historyToChain(e) end
    for k = 1, SLOT_N do
      if menuItem("##hm_slot" .. k, "Save in slot " .. k, SLOTS[k] and "replaces" or "empty") then historyToSlot(e, k) end
    end
    if not vari then
      if menuItem("##hm_del", "Remove from history") then historyDelete(e) end
    end
  end
  menuEnd(open)
end

-- right-click menu on a slot button: save the current FX chain there (same as Ctrl+click)
function slotMenu(k)
  local open = menuBegin("##slotmenu" .. k)
  if open then
    if menuItem("##sm_save" .. k, "Save current FX chain", SLOTS[k] and "replaces" or "empty") then saveSlot(k); ImGui.CloseCurrentPopup(ctx) end
  end
  menuEnd(open)
end

-- one History row (loop badge, chain name, slot numbers, date), painted into a card
local function histRow(dl, x, y, rw, rowH, e)
  local G = snap(px(8))
  local cy = y + snap(rowH / 2)
  local bX, bW = x + snap(px(12)), snap(px(14))
  local nameX = bX + bW + G
  do
    local ch = math.min(capPx(ImGui.GetTextLineHeight(ctx)), bW * 850 / 950)
    drawLoopFit(dl, bX + (bW - loopWidth(ch)) / 2, cy, ch, C.dim)
  end
  local lineH = ImGui.GetTextLineHeight(ctx)
  local base = textTop(cy, lineH) + ascPx(lineH)
  ImGui.PushFont(ctx, U.F.small)
  local slh = ImGui.GetTextLineHeight(ctx)
  local when = e.when:gsub("^%d%d%d%d%-", ""):gsub("%.(%d%d)%.%d%d$", ":%1"):gsub("(%d%d)%.(%d%d)$", "%1:%2")
  local fw = ImGui.CalcTextSize(ctx, when)
  ImGui.DrawList_AddText(dl, snap(x + rw - G - snap(px(6)) - fw), topForBaseline(base, slh), C.dim, when)
  ImGui.PopFont(ctx)
  local nameRight = x + rw - fw - G * 2
  local sl = HIST_SLOTS[e.file]
  if sl then
    local bs = snap(px(16))
    local bxr = snap(x + rw - G - fw) - G
    for n = #sl, 1, -1 do
      local bx2 = bxr - bs
      local by2 = cy - bs / 2
      ImGui.DrawList_AddCircleFilled(dl, bx2 + bs / 2, by2 + bs / 2, bs / 2, C.line, 20)
      ImGui.DrawList_AddCircle(dl, bx2 + bs / 2, by2 + bs / 2, bs / 2 - 1, C.ink, 20, 2)
      boxText(dl, bx2, by2, bs, bs, C.inkT, tostring(sl[n]), U.F.small)
      bxr = bx2 - snap(px(3))
    end
    nameRight = bxr - G + snap(px(3))
  end
  ImGui.PushFont(ctx, U.F.s15)
  local nlh = ImGui.GetTextLineHeight(ctx)
  ImGui.DrawList_PushClipRect(dl, nameX, y, nameRight, y + rowH, true)
  ImGui.DrawList_AddText(dl, nameX, textTop(cy, nlh), C.bright, e.name)
  ImGui.DrawList_PopClipRect(dl)
  ImGui.PopFont(ctx)
end

-- one Variations row: play / stop on the left, then the card that loads its plugins
local function variRow(dl, k, e, rw, rowH)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  local gapX = snap(px(6))
  local here = #variItems(e) > 0
  local playing = VPLAY and VPLAY.e == e
  ImGui.PushID(ctx, 1000 + k)
  if ImGui.InvisibleButton(ctx, "##vplay", rowH, rowH) and here then playVari(e) end
  local over = ImGui.IsItemHovered(ctx)
  tipFor(here and "variplay" or "varigone")
  local held = ImGui.IsItemActive(ctx)
  tipFor(here and "variplay" or "varigone")
  -- the play button is a round badge like the numbers of the plugin cards: it rises on hover and sinks when pressed
  local cx, cy = x + snap(rowH / 2), y + snap(rowH / 2)
  local a = snap(px(6))
  local lit = over and here
  local col = (not here) and C.faint or (playing and 0xF0504DFF or (lit and C.light or C.line))   -- green play sign, red while it plays
  local ty = 0
  if sprOn() and SPRITES["num"] then
    local d = SPRITES["num"].ew * px(1)
    local T = sprMove("vplay" .. k, lit, lit and held, { ty = -2, ang = 0 }, { ty = 3, ang = 0 })
    ty = T.ty
    sprDraw(dl, "num_byp", cx - d / 2, cy - d / 2, 0, { ty = ty })       -- the dark disc of the script: only the sign is coloured
    cy = cy + ty
  else
    local rr = snap(px(15))
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, rr, C.offNum, 28)
    ImGui.DrawList_AddCircle(dl, cx, cy, rr - LN / 2, C.ink, 28, LN)
  end
  if playing then
    ImGui.DrawList_AddRectFilled(dl, cx - a * 0.8, cy - a * 0.8, cx + a * 0.8, cy + a * 0.8, col, px(1.5))
  else
    ImGui.DrawList_AddTriangleFilled(dl, cx - a * 0.55, cy - a * 0.95, cx - a * 0.55, cy + a * 0.95, cx + a * 0.95, cy, col)
  end
  local nx, nw = x + rowH + gapX, rw - rowH - gapX
  ImGui.SetCursorScreenPos(ctx, nx, y)
  if ImGui.Selectable(ctx, "##vload", false, ImGui.SelectableFlags_None, nw, rowH) then
    loadVari(e)
    U.wantTab = 1
    U.histClose = true
  end
  local slide = listCard(dl, nx, y, nw, rowH, ImGui.IsItemHovered(ctx), "v" .. k)
  tipFor("varirow")
  historyMenu(e, true)
  ImGui.PopID(ctx)
  ImGui.PushFont(ctx, U.F.s15)
  local lineH = ImGui.GetTextLineHeight(ctx)
  cy = y + snap(rowH / 2)
  ImGui.DrawList_PushClipRect(dl, nx + snap(px(12)), y, nx + nw - snap(px(40)), y + rowH, true)
  ImGui.DrawList_AddText(dl, nx + snap(px(14)) + slide, textTop(cy, lineH), C.bright, e.name)
  ImGui.DrawList_PopClipRect(dl)
  ImGui.PopFont(ctx)
  if e.times > 1 then
    local note = "x" .. e.times
    ImGui.PushFont(ctx, U.F.small)
    local tw, th = ImGui.CalcTextSize(ctx, note)
    ImGui.DrawList_AddText(dl, snap(nx + nw - tw - px(16)) + slide, textTop(cy, th), C.dim, note)
    ImGui.PopFont(ctx)
  end
end

-- History: a drop-down under the History button (replaces the old History tab).
-- Two lists: Variations (the versions of the last render, temporary; shown first) and Chains (kept on disk).
-- Click a row = load that chain and go back to Current FX; Ctrl+click = load and render;
-- right-click = save as chain / in a slot / remove; "Clear history" at the bottom.
local function historyPopupInner(ax, ay, aw, ah)
  if U.histReq then
    U.histReq = nil
    U.histOpenT = r.time_precise()
    U.histTab = nil                               -- it always opens on Variations
    scanHistory(); HIST.scanned = true
    ImGui.OpenPopup(ctx, "##histpop")
  end
  if not ImGui.IsPopupOpen(ctx, "##histpop") then return end
  if not HIST.scanned then scanHistory(); HIST.scanned = true end
  if HIST_SLOT_DIRTY then refreshHistSlots() end
  local ww = ImGui.GetWindowSize(ctx)
  local popW = snap(math.min(px(370), ww - px(16)))
  local rowH, gapY = listRowH(), snap(px(6))
  local vari = (U.histTab ~= 1)
  local rows = vari and VARI.list or HIST.items
  local n = #rows
  local listH = (n == 0) and snap(px(34)) or math.min(n * (rowH + gapY), snap(px(330)))
  local CH = ImGui.GetFrameHeight(ctx)
  local ka = math.min(1, (r.time_precise() - (U.histOpenT or -9)) / 0.18)
  ka = 1 - (1 - ka) ^ 3
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_Alpha, ka)
  ImGui.SetNextWindowPos(ctx, snap(ax + aw - popW), snap(ay + ah + px(8) - px(8) * (1 - ka)), ImGui.Cond_Always)
  ImGui.SetNextWindowSize(ctx, popW, 0, ImGui.Cond_Always)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(10), px(10))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, math.max(2, snap(px(2))))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupRounding, snap(px(18)))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(6), px(6))
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, C.ink)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, C.bg)
  if ImGui.BeginPopup(ctx, "##histpop", ImGui.WindowFlags_NoMove) then
    local pdl = ImGui.GetWindowDrawList(ctx)
    local innerW = ImGui.GetContentRegionAvail(ctx)
    -- title row
    local tx, ty = ImGui.GetCursorScreenPos(ctx)
    ImGui.PushFont(ctx, U.F.s17)
    local _, th = ImGui.CalcTextSize(ctx, "History")
    ImGui.DrawList_AddText(pdl, snap(tx + px(4)), textTop(ty + CH / 2, th), C.bright, "History")
    ImGui.PopFont(ctx)
    ImGui.PushFont(ctx, U.F.small)
    local info = vari and ((n == 0) and "" or "last render") or ((n == 0) and "no renders yet" or ("last " .. n))
    local iw, ih = ImGui.CalcTextSize(ctx, info)
    ImGui.DrawList_AddText(pdl, snap(tx + innerW - iw - px(4)), textTop(ty + CH / 2, ih), C.dim, info)
    ImGui.PopFont(ctx)
    ImGui.Dummy(ctx, innerW, CH)
    local half = math.floor((innerW - px(6)) / 2)
    -- the two tabs look like the tabs of the window (aqua pill when open, grey when not; the grey one rises on hover)
    local function histTab(id, label, w, on)
      if not sprOn() then return textButton(id, label, w, CH, on and "accent" or nil) end
      local x, y = ImGui.GetCursorScreenPos(ctx)
      x, y = snap(x), snap(y)
      local hit = ImGui.InvisibleButton(ctx, id, w, CH)
      local over = ImGui.IsItemHovered(ctx)
      local ty = ((not on and over) and -snap(px(2))) or 0
      sprDraw(pdl, on and "tab_on" or (over and "tab_off_h" or "tab_off"), x, y, w, { tx = 0, ty = ty, ang = 0, sc = 1 })
      ImGui.PushFont(ctx, U.F.s14)
      boxText(pdl, x, y + ty - snap(px(4.5)), w, CH, on and C.inkT or (over and C.bright or C.text), label, U.F.s17)      -- the pill body is a little above the middle of its box (outline and shadow below)
      ImGui.PopFont(ctx)
      return hit
    end
    if histTab("##tabvari", "Variations", half, vari) then U.histTab = 2 end
    ImGui.SameLine(ctx)
    if histTab("##tabchains", "Chains", half, not vari) then U.histTab = 1 end
    if n > 0 then
      ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0)
      ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 0, 0)
      local vis = ImGui.BeginChild(ctx, "##histlist", innerW, listH)
      ImGui.PopStyleVar(ctx)
      if vis then
        local dl = ImGui.GetWindowDrawList(ctx)
        ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(8), gapY)
        ImGui.PushStyleColor(ctx, ImGui.Col_Header, 0)
        ImGui.PushStyleColor(ctx, ImGui.Col_HeaderHovered, 0)
        ImGui.PushStyleColor(ctx, ImGui.Col_HeaderActive, 0)
        for k, e in ipairs(rows) do
          if vari then
            variRow(dl, k, e, ImGui.GetContentRegionAvail(ctx) - snap(px(3)) - sbRoom(), rowH)
          else
          local x, y = ImGui.GetCursorScreenPos(ctx)
          x, y = snap(x), snap(y)
          local rw = ImGui.GetContentRegionAvail(ctx) - snap(px(3)) - sbRoom()
          ImGui.PushID(ctx, k)
          if ImGui.Selectable(ctx, "##h", false, ImGui.SelectableFlags_None, rw, rowH) then
            historyClick(e)
            U.histClose = true
          end
          local slide = listCard(dl, x, y, rw, rowH, ImGui.IsItemHovered(ctx), "h" .. k)
          tipFor("histrow")
          historyMenu(e)
          ImGui.PopID(ctx)
          histRow(dl, x + slide, y, rw, rowH, e)
          end
        end
        ImGui.PopStyleColor(ctx, 3)
        ImGui.PopStyleVar(ctx)
        ImGui.EndChild(ctx)
      end
      ImGui.PopStyleColor(ctx)
      -- clear
      if not vari then
        if textButton("##histclear", "Clear history", innerW, CH) then
          clearHistory()
        end
        tipFor("histclear")
      end
    else
      -- empty list: the message is larger and lighter, aligned left like the title (two lines when it does not fit)
      ImGui.PushFont(ctx, U.F.s15)
      local msg = vari and "Render with Variations to list them here." or "Render something and it shows up here."
      local lines = { msg }
      if ImGui.CalcTextSize(ctx, msg) > innerW - px(12) then
        local mid = #msg // 2
        local cut = msg:find(" ", mid, true) or mid
        lines = { msg:sub(1, cut - 1), msg:sub(cut + 1) }
      end
      local mx0, my0 = ImGui.GetCursorScreenPos(ctx)
      local lhh = ImGui.GetTextLineHeight(ctx)
      local boxH = snap(px(16)) * 2 + #lines * lhh
      for li, ln in ipairs(lines) do
        local tw = ImGui.CalcTextSize(ctx, ln)
        ImGui.DrawList_AddText(pdl, snap(mx0 + px(4)), snap(my0 + px(16) + (li - 1) * lhh), C.text, ln)
      end
      ImGui.Dummy(ctx, innerW, boxH)
      ImGui.PopFont(ctx)
    end
    if U.histClose then U.histClose = nil; ImGui.CloseCurrentPopup(ctx) end
    ImGui.EndPopup(ctx)
  end
  ImGui.PopStyleColor(ctx, 2)
  ImGui.PopStyleVar(ctx, 5)
end

-- the History popup is drawn a little smaller than the window (more rows in the same space)
function historyPopup(ax, ay, aw, ah)
  local S0, F0 = U.S, U.F
  local k = S0 * 0.85
  local key = math.floor(k * 1000 + 0.5) .. FONT
  LIST_STYLES[key] = LIST_STYLES[key] or styles(k)
  U.S, U.F = k, LIST_STYLES[key]
  local ok, err = pcall(historyPopupInner, ax, ay, aw, ah)
  U.S, U.F = S0, F0
  if not ok then error(err, 0) end
end

function chainClick(e)
  local mods = ImGui.GetKeyMods(ctx)
  loadChain(e, (mods & ImGui.Mod_Ctrl) ~= 0, (mods & ImGui.Mod_Shift) ~= 0)
  U.wantTab = 1
end

function drawChains(w, h)
  if not LIB.scanned then scanChains() end
  local rbw = px(70)
  if U.focusSearch then ImGui.SetKeyboardFocusHere(ctx) U.focusSearch = false end
  -- search field: background and hint drawn by hand; the typed text is moved so its
  -- capitals sit on the same centre line as every other label
  local sw = w - rbw - px(6)
  U.searchSt = U.searchSt or {}
  local enter, s = searchField("##search", "Search chains...", U.search, sw, U.searchSt, "search")
  U.search = s
  U.matches = chainMatches()
  if enter and U.matches[1] then chainClick(U.matches[1]) end
  ImGui.SameLine(ctx, 0, px(6))
  if textButton("##rescan", "Rescan", rbw, ImGui.GetFrameHeight(ctx)) then scanChains(); status = #LIB.items .. " chains found" end
  tipFor("rescan")

  local lh = h - ImGui.GetFrameHeight(ctx) - px(6)
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(6), px(6))
  local vis = ImGui.BeginChild(ctx, "##chains", w, lh, ImGui.ChildFlags_AlwaysUseWindowPadding)
  ImGui.PopStyleVar(ctx)
  if vis then
    local dl = ImGui.GetWindowDrawList(ctx)
    local rowH = listRowH()
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(8), px(7))
    ImGui.PushStyleColor(ctx, ImGui.Col_Header, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_HeaderHovered, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_HeaderActive, 0)
    if #U.matches == 0 then
      ImGui.TextColored(ctx, C.dim, (#LIB.items == 0) and "No .RfxChain files yet  ·  use Save chain"
                                                      or "No chain matches the search")
    end
    -- two columns when the window is wide enough
    local X0, Y0 = ImGui.GetCursorScreenPos(ctx)
    X0, Y0 = snap(X0), snap(Y0)
    local totW = ImGui.GetContentRegionAvail(ctx) - snap(px(3)) - sbRoom()
    -- the cards are drawn smaller than the plugin cards so that more of them fit; 2 columns, 3 when the window is wide
    local CHK = 0.78
    local S0c, F0c = U.S, U.F
    local gapC, gapR = snap(S0c * 8), snap(S0c * 6)
    local NC = math.max(1, math.min(3, math.floor((totW + gapC) / (S0c * 215 + gapC))))
    if NC == 1 and totW >= S0c * 330 then NC = 2 end
    local ck = S0c * CHK
    local ckey = math.floor(ck * 1000 + 0.5) .. FONT
    LIST_STYLES[ckey] = LIST_STYLES[ckey] or styles(ck)
    U.S, U.F = ck, LIST_STYLES[ckey]
    rowH = listRowH()
    local colW = (totW - gapC * (NC - 1)) // NC
    for k, e in ipairs(U.matches) do
      local x, y, rw = X0, Y0 + (k - 1) * (rowH + gapR), totW
      if NC >= 2 then
        x, y = X0 + ((k - 1) % NC) * (colW + gapC), Y0 + ((k - 1) // NC) * (rowH + gapR)
        rw = colW
        ImGui.SetCursorScreenPos(ctx, x, y)
      else
        x, y = ImGui.GetCursorScreenPos(ctx); x, y = snap(x), snap(y)
      end
      ImGui.PushID(ctx, k)
      if ImGui.Selectable(ctx, "##c", false, ImGui.SelectableFlags_None, rw, rowH) and not U.cdrag then chainClick(e) end
      local over = ImGui.IsItemHovered(ctx)
      local slide = listCard(dl, x, y, rw, rowH, over, "c" .. k)
      tipFor(e.template and "chainrowT" or "chainrow")
      if not U.cdrag and ImGui.IsItemActive(ctx) and ImGui.IsMouseDragging(ctx, ImGui.MouseButton_Left, px(5)) then
        U.cdrag = { entry = e, name = e.name }
      end
      ImGui.PopID(ctx)
      -- same grid as CURRENT FX: | badge | gap | name ........ folder |
      local G = snap(px(8))
      local cy = y + snap(rowH / 2)
      local bX, bW = x + snap(px(12)) + slide, snap(px(14))
      local nameX = bX + bW + G
      local spr = sprOn()
      if e.template then
        local bh = snap(px(16))
        if spr and SPRITES["num"] then
          local S0 = U.S
          U.S = bh / SPRITES["num"].ew
          sprDraw(dl, "num", bX + (bW - bh) / 2, cy - bh / 2, 0)
          U.S = S0
        else
          ImGui.DrawList_AddCircleFilled(dl, bX + bW / 2, cy, bh / 2, C.line, 20)
          ImGui.DrawList_AddCircle(dl, bX + bW / 2, cy, bh / 2 - 1, C.ink, 20, 2)
        end
        boxText(dl, bX, cy - bh / 2, bW, bh, C.inkT, "T", U.F.small)
      elseif spr and SPRITES["led"] then
        local sq, S0 = snap(px(12)), U.S
        U.S = sq / SPRITES["led"].ew                    -- the picture is 18 px: scaled to 12 and centred on the row
        sprDraw(dl, over and "led_h" or "led", bX + (bW - sq) / 2, cy - sq / 2, 0, { sc = over and 1.25 or 1 })
        U.S = S0
      else
        ImGui.DrawList_AddCircleFilled(dl, bX + bW / 2, cy, snap(px(2.5)), C.dim)
      end
      ImGui.PushFont(ctx, U.F.small)
      local sth = ImGui.GetTextLineHeight(ctx)
      local fw = (e.folder ~= "") and ImGui.CalcTextSize(ctx, e.folder) or 0
      if fw > 0 then
        ImGui.DrawList_AddText(dl, snap(x + slide + rw - G - snap(px(6)) - fw), textTop(cy, sth), C.dim, e.folder)
      end
      ImGui.PopFont(ctx)
      ImGui.PushFont(ctx, U.F.s15)
      local nlh = ImGui.GetTextLineHeight(ctx)
      ImGui.DrawList_PushClipRect(dl, nameX, y, x + slide + rw - (fw > 0 and (fw + G * 2 + snap(px(6))) or G), y + rowH, true)
      ImGui.DrawList_AddText(dl, nameX, textTop(cy, nlh), C.bright, e.name)
      ImGui.DrawList_PopClipRect(dl)
      ImGui.PopFont(ctx)
    end
    if NC >= 2 then ImGui.SetCursorScreenPos(ctx, X0, Y0 + ((#U.matches + NC - 1) // NC) * (rowH + gapR)) end
    ImGui.Dummy(ctx, 0, 0)
    U.S, U.F = S0c, F0c
    ImGui.PopStyleColor(ctx, 3)
    ImGui.PopStyleVar(ctx)
    ImGui.EndChild(ctx)
  end
  ImGui.PopStyleColor(ctx)
  U.hoverChains = ImGui.IsItemHovered(ctx)
end


-- the bear jumps for joy whenever a render starts (button, Enter or the helper script)
do
  local rawRender = doRender
  doRender = function(...)
    -- (the bear no longer jumps when a render starts)
    local res = rawRender(...)
    -- the burst only when a render really ran (not when it refused to start, e.g. Reverse without a Tail)
    if U.rbRect and status:find("^Render") and not status:find("^Render stopped") then
      renderBurst(U.rbRect.x, U.rbRect.y, U.rbRect.w, U.rbRect.h)
    end
    return res
  end
end
