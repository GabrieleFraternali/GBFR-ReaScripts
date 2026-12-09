-- GBFR BeaRender - module "gui_window" (loaded by GBFR_BeaRender.lua; all modules share one environment)
---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------
function pushTheme()
  local cols = {
    { ImGui.Col_WindowBg, C.bg }, { ImGui.Col_ChildBg, C.panel }, { ImGui.Col_PopupBg, C.popup },
    { ImGui.Col_Border, (C.edge ~= 0) and C.edge or C.border }, { ImGui.Col_ResizeGrip, 0 }, { ImGui.Col_ResizeGripHovered, 0 }, { ImGui.Col_ResizeGripActive, 0 }, { ImGui.Col_Text, C.text }, { ImGui.Col_TextDisabled, C.dim },
    { ImGui.Col_FrameBg, C.ctrl }, { ImGui.Col_FrameBgHovered, C.hover }, { ImGui.Col_FrameBgActive, C.hover },
    { ImGui.Col_Button, C.ctrl }, { ImGui.Col_ButtonHovered, C.hover }, { ImGui.Col_ButtonActive, C.hover2 },
    { ImGui.Col_SliderGrab, C.line }, { ImGui.Col_SliderGrabActive, C.light },
    { ImGui.Col_Header, C.tabOn }, { ImGui.Col_HeaderHovered, C.hover }, { ImGui.Col_HeaderActive, C.hover2 },
    { ImGui.Col_ScrollbarBg, 0x00000000 }, { ImGui.Col_ScrollbarGrab, C.border },
    { ImGui.Col_ScrollbarGrabHovered, C.knobH }, { ImGui.Col_ScrollbarGrabActive, C.line },
    { ImGui.Col_DragDropTarget, C.line }, { ImGui.Col_CheckMark, C.line },
    { ImGui.Col_TextSelectedBg, (C.line & 0xFFFFFF00) | 0x55 }, { ImGui.Col_NavCursor, 0 },
    { ImGui.Col_Separator, C.border },
  }
  for _, c in ipairs(cols) do ImGui.PushStyleColor(ctx, c[1], c[2]) end
  local vars = {
    { ImGui.StyleVar_WindowPadding, px(7), px(0) }, { ImGui.StyleVar_FramePadding, px(12), px(10) },
    { ImGui.StyleVar_ItemSpacing, px(8), px(10) }, { ImGui.StyleVar_FrameRounding, px(14) },
    { ImGui.StyleVar_ChildRounding, px(14) }, { ImGui.StyleVar_GrabRounding, px(8) },
    { ImGui.StyleVar_PopupRounding, px(14) }, { ImGui.StyleVar_WindowRounding, px(34) },
    { ImGui.StyleVar_ScrollbarSize, px(8) }, { ImGui.StyleVar_ScrollbarRounding, px(4) },
    { ImGui.StyleVar_FrameBorderSize, (C.edge ~= 0) and 1 or 0 }, { ImGui.StyleVar_ChildBorderSize, (C.edge ~= 0) and 1 or 0 },
    { ImGui.StyleVar_WindowBorderSize, U.isDocked and 1 or 0 }, { ImGui.StyleVar_PopupBorderSize, 0 },
    { ImGui.StyleVar_CellPadding, px(0), px(0) },
    { ImGui.StyleVar_ButtonTextAlign, 0.5, 0.3 },
  }
  for _, v in ipairs(vars) do ImGui.PushStyleVar(ctx, v[1], v[2], v[3]) end
  return #cols, #vars
end

-- shortcuts the user assigned to the helper scripts (shown in hints and tooltips)
KEYS = { preview = K("Ctrl+Space"), render = "Enter", ids = {}, t = -100, scanT = -100 }

function findActionId(scriptFile)
  if not r.kbd_enumerateActions then return nil end
  local sec = r.SectionFromUniqueID(0)
  local i = 0
  while true do
    local id, name = r.kbd_enumerateActions(sec, i)
    if not id or id == 0 then break end
    if name and name:find(scriptFile, 1, true) then return id end
    i = i + 1
  end
end

function shortcutOf(key, scriptFile)
  local now = r.time_precise()
  if not KEYS.ids[key] and now - KEYS.scanT > 60 then
    KEYS.ids[key] = findActionId(scriptFile)
  end
  local id = KEYS.ids[key]
  if not id then return nil end
  local sec = r.SectionFromUniqueID(0)
  if r.CountActionShortcuts(sec, id) < 1 then return nil end
  local ok, a, b = pcall(r.GetActionShortcutDesc, sec, id, 0, "")
  local desc = (type(a) == "string") and a or b
  if ok and type(desc) == "string" and desc ~= "" then return desc end
end

function refreshKeys()
  local now = r.time_precise()
  if now - KEYS.t < 3 then return end
  KEYS.t = now
  KEYS.preview = shortcutOf("preview", "GBFR_BeaRender - Preview.lua") or K("Ctrl+Space")
  KEYS.render = shortcutOf("render", "GBFR_BeaRender - Render.lua") or "Enter"
  if not (KEYS.ids.preview and KEYS.ids.render) and now - KEYS.scanT > 60 then KEYS.scanT = now end
  TIPS.preview = TIP_PREVIEW .. "|" .. KEYS.preview .. "=Start / stop"
  TIPS.render = TIP_RENDER .. "|" .. KEYS.render .. "=Render"
end

BASE_W = 560 -- the UI is the compact size below this width (or height) and grows only when the window is wider
BASE_H = 687

-- small chevron (down, or up while open) on the History button
function histChevron(dl, cx, cy, col, up)
  local k = px(3.5)
  local d = 1 - 2 * spring("histchev", up and 1 or 0, 300, 20)       -- flips with a bounce
  ImGui.DrawList_AddLine(dl, cx - k, cy - d * k / 2, cx, cy + d * k / 2, col, px(2))
  ImGui.DrawList_AddLine(dl, cx, cy + d * k / 2, cx + k, cy - d * k / 2, col, px(2))
end

-- tabs: the open one is an aqua gummy pill; slots 1..5 are round (dashed grey = empty, aqua outline = full, filled = open)
function drawTabs()
  local labels = { "Current FX", "FX Chains", "History" }
  local dl = ImGui.GetWindowDrawList(ctx)
  local newTab = U.wantTab or U.tab
  U.wantTab = nil
  local x0, y0 = ImGui.GetCursorScreenPos(ctx)
  x0, y0 = snap(x0), snap(y0)
  local rightEdge = x0 + ImGui.GetContentRegionAvail(ctx)
  local ws, hh = {}, snap(px(34))
  for i, lab in ipairs(labels) do
    ImGui.PushFont(ctx, U.F.s14)
    ws[i] = ImGui.CalcTextSize(ctx, lab) + px(38) + ((i == 3) and px(17) or 0)   -- History carries a chevron
    ImGui.PopFont(ctx)
  end
  -- Current FX and FX Chains on the left; slots 1..5 and History on the right edge
  local sd, sg = snap(px(25)), snap(px(8))                    -- slots: 25 px (the pictures are exported at exactly this size), 8 px apart
  local gapS = px(12)
  local xs = { x0, x0 + ws[1] + px(4), rightEdge - ws[3] }
  -- a narrow window hides the slots from the last one (5) towards the first (1) instead of overlapping the tabs
  local minX = xs[2] + ws[2] + px(4)
  local nVis = math.max(0, math.min(SLOT_N, math.floor((xs[3] - gapS - minX + sg) / (sd + sg))))
  local slotsW = nVis * sd + math.max(0, nVis - 1) * sg
  local slotX0 = xs[3] - gapS - slotsW
  for i, lab in ipairs(labels) do
    local x, y = snap(xs[i]), y0
    ImGui.SetCursorScreenPos(ctx, x, y)
    local w, h = snap(ws[i]), hh
    if ImGui.InvisibleButton(ctx, "##tab" .. i, w, h) then
      if i == 3 then
        if ImGui.IsPopupOpen(ctx, "##histpop") then U.histClose = true else U.histReq = true end
      else
        newTab = i
      end
    end
    tipFor("tab" .. i)
    local over = ImGui.IsItemHovered(ctx)
    if i == 3 then HB = { x = x, y = y, w = w, h = h } end
    if U.cdrag and i == 1 and ImGui.IsMouseHoveringRect(ctx, x, y, x + w, y + h) then newTab = 1; over = true end
    local on = (i == U.tab)
    local open = (i == 3) and ImGui.IsPopupOpen(ctx, "##histpop")
    if sprOn() then
      -- Lab: the open tab is a picture that tilts -2.5 deg and grows 5 % (spring, 0.2 s); idle tabs rise 2 px on hover
      local k = px(1)
      local isOn = on or open
      -- every tab has the same tilt (-2.5 deg, +5 %); the open one is aqua, the others grey (they rise 2 px on hover)
      local tv = cssVec("tab" .. i, { ty = (not isOn and over) and -2 or 0, ang = -2.5, sc = 1.05 }, 0.2, EASE_SPRING)
      local T = { tx = 0, ty = tv.ty * k, ang = math.rad(tv.ang), sc = tv.sc }
      local ccx, ccy = x + w / 2, y + h / 2
      -- the tilted corners must not be cut by the window clip
      ImGui.DrawList_PushClipRect(dl, x - px(14), y - px(16), x + w + px(14), y + h + px(16), true)
      if isOn then
        sprDraw(dl, "tab_on", x, y, w, T)
        sprLabel(dl, "lbl_tab" .. i, x, y, w, h, T, (i == 3) and -px(8) or 0)       -- History: the word sits left of the chevron, turning with the tab
      else
        sprDraw(dl, over and "tab_off_h" or "tab_off", x, y, w, T)
        sprLabel(dl, "lbl_tab" .. i .. (over and "_h" or "_i"), x, y, w, h, T, (i == 3) and -px(8) or 0)
      end
      ImGui.DrawList_PopClipRect(dl)
      if i == 3 then
        -- the chevron follows the tab transform (rotation about the tab centre)
        local ca, sa = math.cos(T.ang), math.sin(T.ang)
        local cx0, cy0 = x + w - px(21) - ccx, y + h / 2 - ccy
        local cx1 = ccx + (cx0 * ca - cy0 * sa) * T.sc
        local cy1 = ccy + (cx0 * sa + cy0 * ca) * T.sc + T.ty
        histChevron(dl, cx1, cy1, isOn and C.inkT or (over and C.bright or C.dim), open)
      end
    elseif on or open then
      -- open tab: tilts -2.5 deg and grows 5 % with a bounce, like the Lab
      local tv = spring("tabon" .. i, 1, 260, 14)
      local lift = (over and snap(px(2)) or 0)
      tiltPill(dl, x, y, w, h, -0.0436 * tv, 1 + 0.05 * tv, over and C.light or C.line, lift)
      local by = y - lift
      boxText(dl, x, by, (i == 3) and (w - px(17)) or w, h, C.inkT, lab, U.F.s14)
      if i == 3 then histChevron(dl, x + w - px(17), by + h / 2, C.inkT, open) end
    else
      spring("tabon" .. i, 0, 260, 14)
      -- idle tab: rises 2 px and turns white on hover
      local lv = spring("tabup" .. i, over and 1 or 0, 420, 24)
      local ty = y - snap(px(2)) * lv
      boxText(dl, x, ty, (i == 3) and (w - px(17)) or w, h, over and C.bright or C.text, lab, U.F.s14)
      if i == 3 then histChevron(dl, x + w - px(17), ty + h / 2, over and C.bright or C.dim, false) end
    end
  end
  -- chain slots
  if not U.slotsScanned then scanSlots(); U.slotsScanned = true end
  for k = 1, nVis do
    local x, y = snap(slotX0 + (k - 1) * (sd + sg)), y0 + snap((hh - sd) / 2)
    ImGui.SetCursorScreenPos(ctx, x, y)
    if ImGui.InvisibleButton(ctx, "##slot" .. k, sd, sd) then
      local mods = ImGui.GetKeyMods(ctx)
      if (mods & ImGui.Mod_Alt) ~= 0 then
        if SLOTS[k] then clearSlot(k) end
      elseif (mods & ImGui.Mod_Ctrl) ~= 0 or not SLOTS[k] then
        saveSlot(k)
      else
        loadSlot(k); newTab = 1; U.wantTab = nil
      end
    end
    tipFor("slot")
    slotMenu(k)
    local over = ImGui.IsItemHovered(ctx)
    local full, on = SLOTS[k], (SLOT_ACTIVE == k)
    local cx, cy = x + sd / 2, y + sd / 2
    local lw = math.max(2, snap(px(2)))
    local numCol
    if sprOn() then
      -- Lab: dashed grey (empty), aqua ring (full), filled aqua (open, grows 8 %); hover lifts 2 px (spring)
      local kk = px(1)
      local nm = on and "slot_on" or (full and "slot_full" or "slot_empty")
      if not on and over then nm = nm .. "_h" end
      nm = nm .. k                                   -- the picture carries its own digit (centred by the browser)
      local v = cssVec("slot" .. k, on and { ty = 0, sc = 1.08 } or { ty = over and -2 or 0, sc = 1 }, 0.2, EASE_SPRING)
      local T = { ty = v.ty * kk, sc = v.sc }
      local nat = sprSize(nm) * kk                    -- the picture is exported at the slot size: drawn 1:1, no scaling
      sprDraw(dl, nm, x + (sd - nat) / 2, y + (sd - nat) / 2, nat, T)
      goto slotDone
    end
    if on then
      local by = gummy(dl, x, y, sd, sd, sd / 2, over and C.light or C.line, over and 1 or 0)
      cy = by + sd / 2
      numCol = C.inkT
    elseif full then
      if over then ImGui.DrawList_AddCircleFilled(dl, cx, cy, sd / 2, (C.line & 0xFFFFFF00) | 0x26, 28) end
      ImGui.DrawList_AddCircle(dl, cx, cy, sd / 2 - lw / 2, C.line, 28, lw)
      numCol = C.line
    else
      dashedRRect(dl, x + lw / 2, y + lw / 2, sd - lw, sd - lw, sd / 2, over and C.dim or C.faint, lw, px(5), px(4))
      numCol = over and C.dim or C.faint
    end
    boxText(dl, x, cy - sd / 2, sd, sd, numCol, tostring(k), U.F.bold)
    ::slotDone::
  end
  ImGui.SetCursorScreenPos(ctx, x0, y0 + hh + snap(px(2)))
  ImGui.Dummy(ctx, 0, 0)
  if newTab == 2 and U.tab ~= 2 then scanChains(); U.focusSearch = true end
  U.tab = (newTab == 2) and 2 or 1
  if HB then historyPopup(HB.x, HB.y, HB.w, HB.h) end
end

-- Chaos bar colour: your accent colour -> yellow -> red as the amount grows.
-- With a warm accent (red, orange, yellow) the start would look like the end, so it starts from green.
function heatColor(t)
  t = math.max(0, math.min(1, t))
  local ac = cfg.accent
  local rr, gg, bb = (ac >> 16) & 0xFF, (ac >> 8) & 0xFF, ac & 0xFF
  local mx, mn = math.max(rr, gg, bb), math.min(rr, gg, bb)
  local hue = 0
  if mx > mn then
    local d = mx - mn
    if mx == rr then hue = ((gg - bb) / d) % 6 elseif mx == gg then hue = (bb - rr) / d + 2 else hue = (rr - gg) / d + 4 end
    hue = hue * 60
  end
  local warm = (hue < 70 or hue > 335)
  local base = warm and 0x2FA866 or ac
  local y, rd = 0xE0B030, 0xD8372F
  local c = (t < 0.5) and mix(base, y, t * 2) or mix(y, rd, (t - 0.5) * 2)
  local T = THEMES[cfg.theme] or THEMES[1]
  return A(mix(c, 0x000000, T.light and 0.15 or 0))   -- bright, like the aqua fill of the other sliders
end

-- field + label on its right
function labelled(label, tipId, fn, default)
  local fw = math.floor(U.colW + 0.5)
  ImGui.SetNextItemWidth(ctx, fw)
  local v = fn(label)
  if default ~= nil and ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then v = default end
  tipFor(tipId)
  return v
end

function section(title)
  ImGui.PushFont(ctx, U.F.bold)
  ImGui.TextColored(ctx, C.text, title)
  ImGui.PopFont(ctx)
end

function wheelNudge(v, minv, maxv, step, fine)
  do return v end                              -- the mouse wheel does not move the sliders any more: it only scrolls
  if ImGui.IsItemHovered(ctx) then
    local wheel = ImGui.GetMouseWheel(ctx)
    if wheel ~= 0 then
      local f = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0
      v = math.max(minv, math.min(maxv, v + (wheel > 0 and 1 or -1) * (f and fine or step)))
      v = math.floor(v * 100 + 0.5) / 100
    end
  end
  return v
end

-- slider: gummy bar. The label sits inside on the left (capitals), the value on the right; the aqua fill shows the amount
function fillSlider(id, v, minv, maxv, fmt, isInt, label, valueText, fillCol, noInput, fillFrac, segs)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local w = snap(ImGui.CalcItemWidth(ctx))
  local h = snap(px(36))                                    -- Lab: 36 px bars
  local dl = ImGui.GetWindowDrawList(ctx)
  local t = math.max(2, snap(px(3)))
  local rr = snap(h / 2)
  U.slHov = U.slHov or {}
  local useSpr = sprOn() and SPRITES["sl_t"] and SPRITES["sl_fill"]
  local frac = fillFrac
  if type(frac) == "function" then frac = frac(v) end
  frac = frac or math.max(0, math.min(1, (v - minv) / (maxv - minv)))
  if useSpr then
    -- sprites are drawn right after the widget, so the fill follows the mouse in the same frame (no lift, no fade)
  else
  local by0 = gummy(dl, x, y, w, h, rr, C.track, U.slHov[id] and 1 or 0)
  y = by0                                                    -- bar, fill and text follow the lift
  if frac > 0.002 then                                      -- nothing at all when the value is zero
    local inner = h - t * 2
    local fw = math.max(inner, (w - t * 2) * frac)
    ImGui.DrawList_PushClipRect(dl, x, y - 4, x + t + (w - t * 2) * frac, y + h + 4, true)
    local fr = math.max(2, rr - t)
    ImGui.DrawList_AddRectFilled(dl, x + t, y + t, x + t + fw, y + h - t, (type(fillCol) == "function" and fillCol(v) or fillCol) or C.line, fr)
    ImGui.DrawList_AddRectFilled(dl, x + t + fr * 0.7, y + t + snap(px(2)), x + t + fw - fr * 0.7, y + t + snap(px(4)), 0xFFFFFF3C, px(1.5))
    -- the lower third of the fill is a little darker (Lab: linear-gradient 66 % -> #0003), clipped to the pill shape
    local x1, y1, x2, y2 = x + t, y + t, x + t + fw, y + h - t
    ImGui.DrawList_PushClipRect(dl, x1, y1 + (y2 - y1) * 0.66, x2, y2, true)
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, 0x00000033, fr)
    ImGui.DrawList_PopClipRect(dl)
    ImGui.DrawList_PopClipRect(dl)
  end
  end
  -- the value is drawn by hand (centred like all other text); ImGui's own text is shown
  -- only while a value is being typed (Ctrl+click / double-click)
  U.typing = U.typing or {}
  local typing = U.typing[id]
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, typing and C.bright or 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, typing and 0xFFFFFF1E or 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBgHovered, 0xFFFFFF0D)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBgActive, 0xFFFFFF14)
  ImGui.PushStyleColor(ctx, ImGui.Col_SliderGrab, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_SliderGrabActive, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_GrabMinSize, 1)
  if typing then
    -- typing a value: the text field starts after the label, so the label stays readable
    ImGui.PushFont(ctx, U.F.s14)
    local lh_ = ImGui.GetTextLineHeight(ctx)
    local lw_ = label and spacedWidth(label:upper(), px(1.1)) or 0
    ImGui.PopFont(ctx)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, snap(px(16) + lw_ + px(16)), math.max(0, snap((h - lh_) / 2)))
    ImGui.PushFont(ctx, U.F.s14)
  end
  local nv
  local sf = ImGui.SliderFlags_AlwaysClamp | (noInput and (ImGui.SliderFlags_NoInput or 0) or 0)
  if isInt then
    _, nv = ImGui.SliderInt(ctx, id, math.floor(v), minv, maxv, fmt, sf)
  else
    _, nv = ImGui.SliderDouble(ctx, id, v, minv, maxv, fmt, ImGui.SliderFlags_AlwaysClamp)
  end
  if typing then ImGui.PopFont(ctx); ImGui.PopStyleVar(ctx) end
  ImGui.PopStyleVar(ctx)
  ImGui.PopStyleColor(ctx, 6)
  -- active with the mouse up = text input mode
  U.typing[id] = ImGui.IsItemActive(ctx) and not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) or nil
  U.slHov[id] = ImGui.IsItemHovered(ctx) or ImGui.IsItemActive(ctx)
  U.slAct = U.slAct or {}; U.slAct[id] = ImGui.IsItemActive(ctx) or nil
  if useSpr then
    local fr_ = fillFrac
    if type(fr_) == "function" then fr_ = fr_(nv) end
    fr_ = fr_ or math.max(0, math.min(1, (nv - minv) / (maxv - minv)))
    local fc = fillCol
    if type(fc) == "function" then fc = fc(nv) end
    sprDraw(dl, "sl_t", x, y, w, { tx = 0, ty = 0, ang = 0, sc = 1 })
    if fr_ > 0.002 then
      -- the pill never gets narrower than its height, so while the value is small it is revealed from the left
      -- (clipped at the exact position of the value): it grows smoothly, no step at the start of a drag
      local fw = math.max(h - t * 2, (w - t * 2) * fr_)
      local edge = x + t + (w - t * 2) * fr_
      if segs then
        -- a stepped bar: the green is a real pill that ends exactly at the step (no clipped half pill)
        sprDraw(dl, "sl_fill", x + t, y + t, math.max(px(10), (w - t * 2) * fr_), { tx = 0, ty = 0, ang = 0, sc = 1, col = fc or C.line })
      else
      ImGui.DrawList_PushClipRect(dl, x, y - 4, edge, y + h + 4, true)
      sprDraw(dl, "sl_fill", x + t, y + t, fw, { tx = 0, ty = 0, ang = 0, sc = 1, col = fc or C.line })
      ImGui.DrawList_PopClipRect(dl)
      end
    end
  end
  if segs and not typing then
    -- a stepped bar: thin cuts divide it into "segs" portions, one for every value
    local sw_ = math.max(1, snap(px(1.5)))
    for i = 1, math.min(segs - 1, math.floor(nv + 0.5) - 2) do      -- a cut at every step inside the green (the last step is the rounded end itself)
      local sx_ = snap(x + t + (w - t * 2) * i / segs)
      local hh_ = (h - t * 2) / 2 - px(5)                  -- each cut is a small crescent, curved like the ring of the bubble
      local ang_ = 0.75
      local r_ = hh_ / math.sin(ang_)
      ImGui.DrawList_PathArcTo(dl, sx_ - r_, y + h / 2, r_, -ang_, ang_, 8)
      ImGui.DrawList_PathStroke(dl, (C.track & 0xFFFFFF00) | 0x90, ImGui.DrawFlags_None, sw_)
    end
  end
  if typing then
    -- edit mode: the bar gets an outline in the accent colour, the label stays, the value is typed after it
    local lightT_ = THEMES[cfg.theme] and THEMES[cfg.theme].light
    ImGui.DrawList_AddRect(dl, x + 1, y + 1, x + w - 1, y + h - 1, C.line, rr, ImGui.DrawFlags_None, math.max(2, snap(px(2))))
    if label then
      ImGui.PushFont(ctx, U.F.s14)
      local _, lh = ImGui.CalcTextSize(ctx, label)
      spacedText(dl, math.floor(x + snap(px(16)) + 0.5), textTop(y + h / 2, lh), lightT_ and C.ink or C.white, label:upper(), px(1.1), (not lightT_) and "mid" or false)
      ImGui.PopFont(ctx)
    end
  end
  if not typing then
    local lightT = THEMES[cfg.theme] and THEMES[cfg.theme].light
    local txtC, txtInk = lightT and C.ink or C.white, (not lightT) and "mid" or false      -- Light: dark text on a pale field, no outline
    if U.dimId == id then txtC = lightT and 0x6F7573FF or 0xA9AFAEFF end                -- a bar that has no effect right now
    local str = valueText and valueText(nv) or (isInt and string.format(fmt, math.floor(nv)) or string.format(fmt, nv))
    str = str:upper()
    ImGui.PushFont(ctx, U.F.s14)                       -- the UI font (follows the Font setting), a size bigger than before
    local padX = snap(px(16))
    local spL = px(1.1)
    if label then
      -- label left, value right
      local _, lh = ImGui.CalcTextSize(ctx, label)
      spacedText(dl, math.floor(x + padX + 0.5), textTop(y + h / 2, lh), txtC, label:upper(), spL, txtInk)
      local vw, vh = spacedWidth(str, spL), select(2, ImGui.CalcTextSize(ctx, str))
      spacedText(dl, math.floor(x + w - padX - vw + 0.5), textTop(y + h / 2, vh), txtC, str, spL, txtInk)
      guideBox(dl, x, y, w, h)
      guideCaps(dl, math.floor(x + w - padX - vw + 0.5), textTop(y + h / 2, vh), vw, vh)
    else
      boxText(dl, x, y, w, h, txtC, str, nil, txtInk)
    end
    ImGui.PopFont(ctx)
  end
  return nv
end

-- big pill (Preview / Render): returns pressed and the top of the body (it rises on hover)
-- the Repeat symbol: an open circle with an arrow head, "round again". map(x, y) moves every point
-- (used to follow a button that lifts and tilts)
function drawRepeatIcon(dl, cx, cy, rad, col, map, thick, mirrored)
  local function M(qx, qy) if map then return map(qx, qy) end return qx, qy end
  local t = thick or math.max(1.6, rad * 0.36)
  local a0, a1 = math.rad(-15), math.rad(275)
  for i = 0, 40 do
    local a = a0 + (a1 - a0) * i / 40
    ImGui.DrawList_PathLineTo(dl, M(cx + rad * math.cos(a), cy + rad * math.sin(a)))
  end
  ImGui.DrawList_PathStroke(dl, col, ImGui.DrawFlags_None, t)
  local sx, sy = M(cx + rad * math.cos(a0), cy + rad * math.sin(a0))   -- round start of the line
  ImGui.DrawList_AddCircleFilled(dl, sx, sy, t / 2, col, 12)
  local ex, ey = cx + rad * math.cos(a1), cy + rad * math.sin(a1)
  local tx, ty = -math.sin(a1), math.cos(a1)                 -- direction of travel at the end of the arc
  local nx, ny = math.cos(a1), math.sin(a1)
  local k = rad * 0.8
  local x1, y1 = M(ex + tx * k, ey + ty * k)
  local x2, y2 = M(ex - nx * k * 0.75, ey - ny * k * 0.75)
  local x3, y3 = M(ex + nx * k * 0.75, ey + ny * k * 0.75)
  if mirrored then x2, y2, x3, y3 = x3, y3, x2, y2 end        -- keep the winding, for smooth edges
  ImGui.DrawList_AddTriangleFilled(dl, x1, y1, x2, y2, x3, y3, col)
end

-- a symbol written on a slider, with the same dark outline as its lettering (none on the Light theme).
-- draw(dx, dy, col) draws the symbol shifted by dx, dy
local function sliderSymbol(draw, col)
  if not (THEMES[cfg.theme] and THEMES[cfg.theme].light) then
    local d = math.max(2, snap(math.max(1.6, px(1.9))))
    for dx = -d, d do
      for dy = -d, d do
        if dx * dx + dy * dy <= d * d + 1 then draw(dx, dy, C.ink) end
      end
    end
  end
  draw(0, 0, col)
end

-- why the Render button is off (nil = it can render): the tooltip that explains it
local function renderOffTip()
  if selInfo().n == 0 then return "renderoff" end        -- nothing selected: there is nothing to render
  if math.floor(cfg.variN) <= 0 then return nil end
  if cfg.vary <= 0 then return "renderoffchaos" end      -- Variations would all sound the same
  local h = findHolder()
  local count = h and r.TrackFX_GetCount(h) or 0
  for i = 0, count - 1 do if varyOn(h, i) then return nil end end
  if count > 0 then return "renderoffplugins" end
end

-- second line of the Render button: what you get, in words (nil = just RENDER)
function renderSummary()
  local times = math.max(1, math.floor(cfg.times))
  local vari = math.max(0, math.floor(cfg.variN))
  if times <= 1 and vari == 0 then return nil end
  local n = selInfo().n
  if n == 0 then return nil, (times > 1) and ("X" .. times) or nil end   -- nothing selected: only the Repeat tag
  local files = n * math.max(1, vari)
  local t = files .. ((files == 1) and " item" or " items")
  if times > 1 then return t, "X" .. times end   -- plain letters: spaced text cannot draw others
  return t
end

-- right of the word RENDER: two tags like the VST3 one, one above the other: "(symbol) x4" over "3 items"
local TAG_GAP = 14                                           -- between the word and the tags (logical px)
-- width of "(symbol) X 5": symbol, space, "X", a hair of space, number
local function againParts(again)
  local rad = px(4.4)
  local x_, num = again:sub(1, 1), again:sub(2)
  local iw, sp1, sp2 = rad * 2 + math.max(2.2, px(2.4)), px(3), px(3)    -- the same space on both sides of the X
  local xw, nw = ImGui.CalcTextSize(ctx, x_), ImGui.CalcTextSize(ctx, num)
  return rad, x_, num, iw, sp1, sp2, xw, nw, iw + sp1 + xw + sp2 + nw
end
local function tagsWidth(str, again)
  ImGui.PushFont(ctx, U.F.s15)
  local w = str and (ImGui.CalcTextSize(ctx, str) + px(20)) or 0
  if again then w = math.max(w, select(9, againParts(again)) + px(22)) end
  ImGui.PopFont(ctx)
  return snap(math.max(w, px(66)))
end

-- a capsule drawn as a polygon, so it can lift and tilt with the button
local function capsule(dl, map, x, y, w, h, col)
  local rad = h / 2
  for side = 0, 1 do
    local ccx = (side == 0) and (x + w - rad) or (x + rad)
    for i = 0, 12 do
      local a = math.rad(-90 + side * 180 + 180 * i / 12)    -- clockwise on screen: smooth edges
      ImGui.DrawList_PathLineTo(dl, map(ccx + rad * math.cos(a), y + rad + rad * math.sin(a)))
    end
  end
  ImGui.DrawList_PathFillConvex(dl, col)
end

-- T, ox, oy: the movement of the button and its centre (nil = it does not move)
local function drawTags(dl, tx, y, h, tw, str, again, T, ox, oy)
  local function map(qx, qy)
    if not T then return qx, qy end
    local ang, sc = T.ang or 0, T.sc or 1
    local dx, dy = (qx - ox) * sc, (qy - oy) * sc
    local ca, sa = math.cos(ang), math.sin(ang)
    return ox + (T.tx or 0) + dx * ca - dy * sa, oy + (T.ty or 0) + dx * sa + dy * ca
  end
  ImGui.PushFont(ctx, U.F.s15)
  local th, gap, line = snap(px(22)), snap(px(2)), math.max(2, snap(px(2)))
  tx = snap(tx)
  local ty = snap(y + (h - ((again and str) and (th * 2 + gap) or th)) / 2)
  local function tag(yy)
    capsule(dl, map, tx, yy, tw, th, C.ink)
    capsule(dl, map, tx + line, yy + line, tw - line * 2, th - line * 2, C.paper)
  end
  local function text(left, mid, str_)                        -- on whole pixels, so the letters stay sharp
    local nx, ny = map(left, mid)
    local _, lh = ImGui.CalcTextSize(ctx, str_)
    ImGui.DrawList_AddText(dl, math.floor(nx + 0.5), textTop(math.floor(ny + 0.5), lh), C.ink, str_)
  end
  if again then
    tag(ty)
    local rad, x_, num, iw, sp1, sp2, xw, _, total = againParts(again)
    local sx, mid = tx + (tw - total) / 2, ty + th / 2
    -- the arrow head sticks out above the circle: the circle sits a touch lower, so the symbol is centred
    drawRepeatIcon(dl, sx + iw / 2, mid + rad * 0.16, rad, C.ink, map, math.max(2.2, px(2.4)))
    text(sx + iw + sp1, mid, x_)
    text(sx + iw + sp1 + xw + sp2, mid, num)
    ty = ty + th + gap
  end
  if str then
    tag(ty)
    text(tx + (tw - ImGui.CalcTextSize(ctx, str)) / 2, ty + th / 2, str)
  end
  ImGui.PopFont(ctx)
end

-- a button word and its tags, both turning around the centre of the button
local function wordAndTags(dl, lbl, inkW, x, y, w, h, T, str, again)
  local k = px(1)
  local ls = SPRITES[lbl]
  local tw, gap = tagsWidth(str, again), px(w < px(260) and TAG_GAP * 0.55 or TAG_GAP)    -- a narrow button: the tags sit closer to the word
  local shift = (gap + tw) / 2
  local off = px(2)                                        -- and the whole group a little to the right: the word was too near the left edge
  local ox, oy = x + w / 2, y + h / 2
  sprDraw(dl, lbl, x + off - shift + (w - ls.ew * k) / 2, y + (h - ls.eh * k) / 2, 0,
          { tx = T.tx, ty = T.ty, ang = T.ang, sc = T.sc, cx = ox, cy = oy })
  drawTags(dl, x + off + (w - inkW - gap - tw) / 2 + inkW + gap, y, h, tw, str, again, T, ox, oy)
end

function pill(label, w, h, accent, style, suffix, sub, again)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y, w, h = snap(x), snap(y), snap(w), snap(h)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local dl = ImGui.GetWindowDrawList(ctx)
  local pressed = ImGui.InvisibleButton(ctx, "##pill" .. label, w, h)
  local over, held = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  if sprOn() and (style == nil) and SPRITES["prev"] and SPRITES["rend"] then
    local base = accent and "rend" or "prev"
    local nm = base .. (held and "_d" or (over and "_h" or ""))
    local T = sprMove("pill" .. base, over, held, { ty = -3, ang = accent and 1 or -1 }, { ty = 5, ang = 0 })
    sprDraw(dl, nm, x, y, w, T)
    local lbl = accent and "lbl_rend" or ((label == "Preview") and "lbl_prev" or nil)
    if lbl and SPRITES[lbl] and (sub or again) then
      wordAndTags(dl, lbl, 120.5 * px(1), x, y, w, h, T, sub, again)    -- word on the left, tags on its right
    elseif lbl and SPRITES[lbl] and suffix and not accent then
      wordAndTags(dl, lbl, 88 * px(1), x, y, w, h, T, nil, suffix)
    elseif lbl and SPRITES[lbl] then
      local gl = nil
      if suffix then
        -- "X3" / "x3" written with the glyphs of the very same font (exported from the Lab, 0..9 and X)
        local pre = accent and "rg_" or "pg_"
        gl = { pre .. "x" }
        for d in suffix:sub(2):gmatch("%d") do gl[#gl + 1] = pre .. d end
        for _, g in ipairs(gl) do if not SPRITES[g] then gl = nil break end end
        if gl and not SPRITES[lbl].adv then gl = nil end
      end
      if gl then
        local k = px(1)
        local nGap = px(accent and 6.5 or 4.5)                   -- a little room between the X and the number
        local nSp = px(accent and 5 or 2.5)                    -- and between the word and the X
        local extra = nGap + nSp
        for _, g in ipairs(gl) do extra = extra + SPRITES[g].ew * k end
        local advL = SPRITES[lbl].adv * k
        local ls = SPRITES[lbl]
        local cx, cy = x + w / 2, y + h / 2
        local o = { tx = T.tx, ty = T.ty, ang = T.ang, sc = T.sc, cx = cx, cy = cy }
        sprDraw(dl, lbl, x + (w - ls.ew * k) / 2 - extra / 2, y + (h - ls.eh * k) / 2, 0, o)
        local gx = cx + advL / 2 - extra / 2 + nSp
        for n, g in ipairs(gl) do
          local gs = SPRITES[g]
          sprDraw(dl, g, gx, y + (h - gs.eh * k) / 2, 0, o)
          gx = gx + gs.ew * k + ((n == 1) and nGap or 0)
        end
      elseif suffix then
        -- (fallback without the glyph sprites) the label moves left and "X3" is written after it
        local fnt = accent and U.F.s26 or U.F.s20
        local sp = px(accent and 3.6 or 2.4)
        ImGui.PushFont(ctx, fnt)
        local nGap = px(accent and 5 or 3)                       -- a little extra room between the X and the number
        local sw, sth = spacedWidth(suffix, sp) + nGap, select(2, ImGui.CalcTextSize(ctx, suffix))
        local inkW = (accent and 120.5 or 88) * px(1)          -- width of the drawn letters inside the label sprite
        local gap = px(accent and 12 or 9)
        local total = inkW + gap + sw
        sprLabel(dl, lbl, x - (gap + sw) / 2, y, w, h, T)
        local sx = math.floor(x + T.tx + (w - total) / 2 + inkW + gap + 0.5)
        local sy = textTop(y + T.ty + h / 2, sth) + (accent and px(1.5) or 0)
        local xs, ns = suffix:sub(1, 1), suffix:sub(2)
        local nx = sx + spacedWidth(xs, sp) + sp + nGap
        if accent then
          spacedText(dl, sx, sy, C.white, xs, sp, px(2.7)); spacedText(dl, nx, sy, C.white, ns, sp, px(2.7))
        else
          spacedText(dl, sx, sy, C.paperT, xs, sp); spacedText(dl, nx, sy, C.paperT, ns, sp)
        end
        ImGui.PopFont(ctx)
      else
        sprLabel(dl, lbl, x, y, w, h, T)
      end
    elseif not accent then
      boxText(dl, x + T.tx, y + T.ty, w, h, C.paperT, label .. (suffix and (" " .. suffix) or ""), U.F.s20)
    end
    return pressed, y + T.ty
  end
  local fill, fg
  if style == "warn" then fill, fg = over and C.warnH or C.warn, C.inkT
  elseif style == "off" then fill, fg, pressed = C.ctrl, C.faint, false
  elseif accent then fill, fg = over and C.light or C.line, C.white
  else fill, fg = over and C.paperH or C.paper, C.paperT end
  local st = (style == "off") and 0 or (held and 2 or (over and 1 or 0))
  local by = gummy(dl, x, y, w, h, snap(h / 2), fill, st, { hi = (accent or style == "warn") and true or false })
  if not accent and label ~= "" then
    -- letter-spaced label, centred on the whole word (with the Repeat tag beside it)
    ImGui.PushFont(ctx, U.F.s20)
    local sp = px(2.4)
    local tw, th = 0, 0
    local ws = {}
    for ch in label:gmatch(".") do
      local cw = ImGui.CalcTextSize(ctx, ch)
      ws[#ws + 1] = { ch, cw }
      tw = tw + cw + sp
      th = select(2, ImGui.CalcTextSize(ctx, ch))
    end
    tw = tw - sp
    local tagW = suffix and tagsWidth(nil, suffix) or 0
    local tx, ty = snap(x + (w - tw - (suffix and (px(TAG_GAP) + tagW) or 0)) / 2), textTop(by + h / 2, th)
    local tagX = tx + tw + px(TAG_GAP)
    for _, e in ipairs(ws) do
      ImGui.DrawList_AddText(dl, tx, ty, fg, e[1])
      tx = tx + e[2] + sp
    end
    ImGui.PopFont(ctx)
    if suffix then drawTags(dl, tagX, by, h, tagW, nil, suffix) end
  end
  return pressed, by
end

function drawDragGhost()
  local G_ = U.drag or U.cdrag
  if not G_ then return end
  local fg = ImGui.GetForegroundDrawList(ctx)
  local mx, my = ImGui.GetMousePos(ctx)
  ImGui.PushFont(ctx, U.F.bold)
  local nw = ImGui.CalcTextSize(ctx, G_.name)
  ImGui.PopFont(ctx)
  ImGui.PushFont(ctx, U.F.small)
  local badge = U.cdrag and "CHAIN" or (U.drag.remove and "REMOVE" or (U.drag.copy and "COPY" or "MOVE"))
  local bw, bh = ImGui.CalcTextSize(ctx, badge)
  ImGui.PopFont(ctx)
  local h = px(24)
  local w = nw + bw + px(36)
  local x, y = snap(mx + px(12)), snap(my - h / 2)
  local col = U.drag and ((U.drag.remove and C.warn) or (U.drag.copy and C.bypass) or C.line) or C.line
  ImGui.DrawList_AddRectFilled(fg, x, y, x + w, y + h, C.ghost, snap(px(5)))
  ImGui.DrawList_AddRect(fg, x + 0.5, y + 0.5, x + w - 0.5, y + h - 0.5, col, snap(px(5)), ImGui.DrawFlags_None, 1)
  ImGui.PushFont(ctx, U.F.bold)
  ImGui.DrawList_AddText(fg, x + px(10), textTop(y + h / 2, ImGui.GetTextLineHeight(ctx)), C.bright, G_.name)
  ImGui.PopFont(ctx)
  local bx = x + px(10) + nw + px(8)
  local bh2 = bh + px(4)
  local byy = snap(y + (h - bh2) / 2)
  ImGui.DrawList_AddRectFilled(fg, bx, byy, bx + bw + px(8), byy + bh2, col, snap(bh2 / 2))
  boxText(fg, bx, byy, bw + px(8), bh2, C.bg, badge, U.F.small)
end

-- on/off switch with label and description
function switch(id, label, desc, on)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local dl = ImGui.GetWindowDrawList(ctx)
  local w, h = snap(px(46)), snap(px(26))
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local over = ImGui.IsItemHovered(ctx)
  local by = gummy(dl, x, y, w, h, h / 2, on and (over and C.light or C.line) or (over and C.hover or C.track), 0, { sh = snap(px(2)) })
  local kr = h / 2 - px(5)
  local kx = on and (x + w - h / 2) or (x + h / 2)
  ImGui.DrawList_AddCircleFilled(dl, kx, by + h / 2, kr, on and C.ink or C.dim, 20)
  local tx = x + w + snap(px(12))
  ImGui.PushFont(ctx, U.F.bold)
  local _, lh = ImGui.CalcTextSize(ctx, label)
  ImGui.DrawList_AddText(dl, tx, textTop(y + h / 2, lh), C.text, label)
  ImGui.PopFont(ctx)
  if desc then
    ImGui.SetCursorScreenPos(ctx, tx, y + h + px(4))
    ImGui.PushTextWrapPos(ctx, ImGui.GetWindowWidth(ctx) - px(14))
    ImGui.TextColored(ctx, C.dim, desc)
    ImGui.PopTextWrapPos(ctx)
  end
  if pressed then return not on end
  return on
end

function settingsCaption(str)
  ImGui.Dummy(ctx, 0, px(4))
  ImGui.PushFont(ctx, U.F.small)
  ImGui.TextColored(ctx, C.dim, str)
  ImGui.PopFont(ctx)
  ImGui.Dummy(ctx, 0, px(2))
end

function settingsRow(label)
  frameText(label, C.text)
  ImGui.SameLine(ctx, px(70))
end

-- every option of the window back to its factory value (chains, slots, history and your Chaos choices are kept)
function resetAllSettings()
  for k, v in pairs(CFG_DEFAULT) do cfg[k] = v end
  U.fontDirty = true
  status = "All settings are back to the factory values"
end

function drawSettings()
  local pad = px(14)
  local W = ImGui.GetContentRegionAvail(ctx) + pad * 2
  local cw = W - pad * 2
  local fieldW = math.min(cw - px(70), px(260))
  local CH = ImGui.GetFrameHeight(ctx)
  local changed = false

  settingsCaption("APPEARANCE")
  -- theme
  settingsRow("Theme")
  local t = segmented("theme", { "Midnight", "Dark", "Light" }, cfg.theme, fieldW, CH)
  if t ~= cfg.theme then cfg.theme = t; changed = true end
  -- accent: colour dots + custom
  settingsRow("Color")
  do
    local dl = ImGui.GetWindowDrawList(ctx)
    local d = snap(px(16))
    local gap = snap(px(6))
    local x0, y0 = ImGui.GetCursorScreenPos(ctx)
    local cy = y0 + CH / 2
    for k, ac in ipairs(ACCENTS) do
      local x = x0 + (k - 1) * (d + gap)
      ImGui.SetCursorScreenPos(ctx, x, y0)
      if ImGui.InvisibleButton(ctx, "##ac" .. k, d, CH) then cfg.accent = ac; changed = true end
      local on = (cfg.accent == ac)
      ImGui.DrawList_AddCircleFilled(dl, x + d / 2, cy, d / 2 - px(1), A(ac), 24)
      if on then
        ImGui.DrawList_AddCircle(dl, x + d / 2, cy, d / 2 + px(1.5), C.bright, 24, px(1.5))
      elseif ImGui.IsItemHovered(ctx) then
        ImGui.DrawList_AddCircle(dl, x + d / 2, cy, d / 2 + px(1.5), C.faint, 24, px(1.5))
      end
    end
    ImGui.SetCursorScreenPos(ctx, x0, y0)
    ImGui.Dummy(ctx, 1, CH)
  end
  -- zoom
  settingsRow("Zoom")
  ImGui.SetNextItemWidth(ctx, fieldW)
  local z = dropdown("##zoom", { { "Auto", "The interface grows with the window width." },
    { "75 %", "Compact size, for small spaces." }, { "100 %", "Normal size." }, { "125 %", "A bit bigger." },
    { "150 %", "Bigger." }, { "200 %", "Double size." } },
    cfg.zoom + 1) - 1
  if z ~= cfg.zoom then cfg.zoom = z; changed = true end
  -- layout
  settingsRow("Layout")
  ImGui.SetNextItemWidth(ctx, fieldW)
  local lv = dropdown("##layoutset", { { "Standard", "The full window." },
    { "Compact", "A smaller window for small spaces: bubbles instead of sliders, plugins in two columns, a slim header." } },
    cfg.layout + 1) - 1
  if lv ~= cfg.layout then cfg.layout = lv; changed = true end
  -- font
  settingsRow("Font")
  ImGui.SetNextItemWidth(ctx, fieldW)
  local items = {}
  for k, f in ipairs(FONT_CHOICES) do
    items[k] = { f[1], (k == 1) and "Default font of the interface (Fredoka if installed, otherwise Segoe UI)." or "Font of the whole interface (only fonts installed on this computer are listed)." }
  end
  local cur = fontIndex()
  local fsel = dropdown("##font", items, cur)
  if fsel ~= cur then cfg.fontName = FONT_CHOICES[fsel][3]; changed = true; U.fontDirty = true end

  ImGui.Dummy(ctx, 0, px(2))
  ImGui.SetCursorPosX(ctx, pad + px(70))
  if textButton("##resetapp", "Reset appearance", px(140), CH) then
    cfg.theme, cfg.accent, cfg.zoom, cfg.fontName, cfg.sepH = 1, 0x13BD99, 2, "default", 16
    U.fontDirty = true
    changed = true
  end

  settingsCaption("RENDER")
  local nt = switch("##usenew", "Use the new take",
    "After a render the new take is the active one. Turn off to keep the original active, with the render " ..
    "kept for comparison. Applies to Result > Current item.", cfg.use == 1)
  if (nt and 1 or 0) ~= cfg.use then cfg.use = nt and 1 or 0; changed = true end
  local sm = switch("##snapmk", "Snap to markers",
    "Result > Item right and At cursor: every new item goes on the next free project marker. " ..
    "With no marker left they follow each other. Regions are ignored.", cfg.snapMk == 1)
  if (sm and 1 or 0) ~= cfg.snapMk then cfg.snapMk = sm and 1 or 0; changed = true end
  settingsRow("Gap")
  ImGui.SetNextItemWidth(ctx, fieldW)
  do
    local gaps = { 0, 0.1, 0.25, 0.5, 1, 2 }
    local opts, cur = {}, 4
    for k, g in ipairs(gaps) do
      opts[k] = { (g == 0) and "No gap" or (tostring(g) .. " s"),
                  "Space between the new items of a row (Item right, At cursor) when they are not placed on a marker." }
      if math.abs(cfg.resGap - g) < 0.001 then cur = k end
    end
    local k = dropdown("##resgap", opts, cur)
    if gaps[k] ~= cfg.resGap and k ~= cur then cfg.resGap = gaps[k]; changed = true end
  end
  local ml = switch("##matchlvl", "Keep the level",
    "With Repeat, every pass is normalized to the target chosen in the Normalize menu; with Normalize Off, " ..
    "every pass is brought back to the level of the first pass (take volume). " ..
    "The sound does not get quieter or louder at each repeat. Turn off to let the level move freely.", cfg.matchLvl == 1)
  if (ml and 1 or 0) ~= cfg.matchLvl then cfg.matchLvl = ml and 1 or 0; changed = true end

  local v = switch("##clean", "Keep the original take clean",
    "After a render no plugins are left on the source take, so the original stays exactly as it was. " ..
    "Turn off to keep a bypassed copy of the chain on it, as a reference.", cfg.cleanSrc == 1)
  if (v and 1 or 0) ~= cfg.cleanSrc then cfg.cleanSrc = v and 1 or 0; changed = true end
  local kc = switch("##keepcut", "Keep the whole file",
    "The item keeps your cut, but the whole audio file goes through the chain and stays inside the new take: " ..
    "drag the edge of the item to see the rest, processed. Fades stay as item fades (not printed into the audio). " ..
    "Clip by clip, Normal mode only. Turn off to render only the clip, handles and tail.", cfg.keepCut == 1)
  if (kc and 1 or 0) ~= cfg.keepCut then cfg.keepCut = kc and 1 or 0; changed = true end

  settingsCaption("PREVIEW")
  local pr = switch("##pvrow", "Several clips: one after the other",
    "With more than one clip selected, the Preview plays them in a row, skipping the silence between them, " ..
    "then starts again. Turn off to loop one clip at a time. Left / Right arrow = other clip.", cfg.pvRow == 1)
  if (pr and 1 or 0) ~= cfg.pvRow then cfg.pvRow = pr and 1 or 0; changed = true end

  settingsCaption("HELP")
  local tp = switch("##tips", "Show tooltips",
    "The small help boxes that appear when the mouse rests on a button or field. Turn off once you know the window.", cfg.tips ~= 0)
  if (tp and 1 or 0) ~= cfg.tips then cfg.tips = tp and 1 or 0; changed = true end

  settingsCaption("RESET")
  local confirm = U.resetT and (r.time_precise() - U.resetT < 4)
  if textButton("##resetall", confirm and "Click again to reset" or "Reset all settings", px(170), CH, confirm and "warn" or nil) then
    if confirm then resetAllSettings(); U.resetT = nil; changed = true else U.resetT = r.time_precise() end
  end
  tipFor("resetall")
  settingsCaption("GBFR BeaRender  v" .. VERSION)

  ImGui.Dummy(ctx, 0, px(8))
  if textButton("##back", "Back", px(80), CH) then U.page = nil end
  ImGui.Dummy(ctx, 0, px(24))                    -- room under Back, so the rounded edge does not cut it

  if changed then applyTheme(); saveCfg() end
end

-- everything under the header lives in one child window: when the window is too small
-- (or docked in a short space) the content scrolls instead of being cut
function drawWindow()
  local W, WH = ImGui.GetWindowSize(ctx)
  U.compact = (cfg.layout == 1)                      -- the layout is the user's choice (header button or Settings)
  U.isDocked = ImGui.IsWindowDocked(ctx)
  U.tileH = snap(px(48))
  drawHeader(W)
  local aw, ah = ImGui.GetContentRegionAvail(ctx)
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, C.bg)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(U.compact and 11 or 11), px(0))      -- slimmer side margins
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ChildRounding, px(34))
  local vis = ImGui.BeginChild(ctx, "##body" .. (U.page or ""), aw, ah, ImGui.ChildFlags_AlwaysUseWindowPadding)
  ImGui.PopStyleVar(ctx, 2)
  if vis then
    ImGui.SetCursorPosY(ctx, ImGui.GetCursorPosY(ctx) + px(8))      -- room above the tabs: their lift is not cut by the rounded top of the body
    if U.page == "settings" then drawSettings() else
      drawBody()
      U.needH = (WH - ah) + ImGui.GetCursorPosY(ctx)      -- the height the whole body needs (used by the compact layout)
      U.needHL = cfg.layout                    -- ...measured in which layout
    end
    ImGui.EndChild(ctx)
  end
  ImGui.PopStyleColor(ctx)
  drawVaryPanel()
end

-- messages that say a render could not start are written in red (and, in a small window, still get their own line)
function statusIsError(info)
  local ERR = { "^Reverse needs", "^Reverse only works", "^Variations need", "^Variations: Chaos is", "^No plugin", "^No items selected", "^REAPER's stem", "^The folder mix", "FX chain is off", "is offline", "^Render stopped", "^Could not" }
  for _, pat in ipairs(ERR) do if (info or ""):find(pat) then return true end end
  return false
end

-- compact window: the "items selected" sticker, drawn next to the FX button (the header is too slim for it)
function itemsChip(x, midY)
  local nSel = selInfo().n
  local str = nSel .. (nSel == 1 and " item selected" or " items selected")
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.PushFont(ctx, U.F.s12)
  local sw_, sh_ = ImGui.CalcTextSize(ctx, str)
  local sprite = sprOn()
  local cw_, ch_ = snap(sw_ + px(sprite and 28 or 24)), snap(px(sprite and 23 or 22))
  local cx_, cy_ = snap(x), snap(midY - ch_ / 2)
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
  ImGui.PopFont(ctx)
  return cw_
end

-- compact window: a slider becomes a "bubble", a ring that fills with the value (drag up / down, right-click or double-click = reset)
function bubble(id, x, y, d, v, minv, maxv, isInt, txt, col, label, tipId, default, sym, symCol, ask, segs)
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, id, d, d)
  local act, hov = ImGui.IsItemActive(ctx), ImGui.IsItemHovered(ctx)
  U.bubF = U.bubF or {}
  if ImGui.IsItemActivated(ctx) then U.bubF[id] = v end
  if act and U.bubF[id] then
    local _, dy = ImGui.GetMouseDelta(ctx)
    U.bubF[id] = math.max(minv, math.min(maxv, U.bubF[id] - dy * (maxv - minv) / px(150)))
    v = isInt and math.floor(U.bubF[id] + 0.5) or math.floor(U.bubF[id] * 100 + 0.5) / 100
  end
  if hov and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then v = default end
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then v = default end
  tipFor(tipId)
  local dl = ImGui.GetWindowDrawList(ctx)
  local cx, cy = x + d / 2, y + d / 2
  local t = math.max(3, snap(px(7)))
  local rad = d / 2 - t / 2
  local light = THEMES[cfg.theme] and THEMES[cfg.theme].light
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, d / 2, light and 0xFFFFFF22 or 0x00000040, 40)
  if segs then
    -- a stepped ring: "segs" portions, one for every value; the lit ones are as many as the value
    ImGui.DrawList_AddCircle(dl, cx, cy, rad, C.track, 40, t)
    local nl_ = math.max(0, math.floor(v + 0.5) - 1)      -- the first value (x1) is an empty ring
    if nl_ > 0 then                                  -- one smooth arc, as long as the value
      ImGui.DrawList_PathArcTo(dl, cx, cy, rad, -math.pi / 2, -math.pi / 2 + math.pi * 2 * nl_ / segs, 48)
      ImGui.DrawList_PathStroke(dl, col or C.line, ImGui.DrawFlags_None, t)
    end
    local nw_ = math.max(1.5, px(1.6))               -- thin radial notches mark the steps (also at the top when the ring is full)
    for k = 1, math.min(nl_, segs) do
      local an_ = -math.pi / 2 + math.pi * 2 * k / segs
      local ca_, sa_ = math.cos(an_), math.sin(an_)
      ImGui.DrawList_AddLine(dl, cx + ca_ * (rad - t / 2 - 0.5), cy + sa_ * (rad - t / 2 - 0.5), cx + ca_ * (rad + t / 2 + 0.5), cy + sa_ * (rad + t / 2 + 0.5), (C.track & 0xFFFFFF00) | 0xB0, nw_)
    end
  else
  ImGui.DrawList_AddCircle(dl, cx, cy, rad, light and 0xD5DAD8FF or C.track, 40, t)      -- Light: a pale track, so the fill stands out
  local frac = math.max(0, math.min(1, (v - minv) / (maxv - minv)))
  if frac > 0.004 then
    if light then                                          -- Light: the fill has a dark edge, like the other gummy shapes
      ImGui.DrawList_PathArcTo(dl, cx, cy, rad, -math.pi / 2, -math.pi / 2 + math.pi * 2 * frac, 48)
      ImGui.DrawList_PathStroke(dl, C.ink, ImGui.DrawFlags_None, t + math.max(2, snap(px(2))))
    end
    ImGui.DrawList_PathArcTo(dl, cx, cy, rad, -math.pi / 2, -math.pi / 2 + math.pi * 2 * frac, 48)
    ImGui.DrawList_PathStroke(dl, col or C.line, ImGui.DrawFlags_None, t)
  end
  end
  if ask then                                              -- Variations on but Chaos at zero: orange outline that breathes, like the bar
    local alpha = math.floor(150 + 105 * math.sin(r.time_precise() * 5))
    ImGui.DrawList_AddCircle(dl, cx, cy, d / 2 - px(1), (C.warnH & 0xFFFFFF00) | alpha, 40, math.max(2, px(2)))   -- inside the bubble: it never reaches the names around it
  end
  ImGui.PushFont(ctx, U.F.s14)
  local tc = ask and C.warnH or (light and C.ink or C.white)
  local tw, th = ImGui.CalcTextSize(ctx, txt)
  ImGui.DrawList_AddText(dl, math.floor(cx - tw / 2 + 0.5), textTop(cy, th), tc, txt)
  ImGui.PopFont(ctx)
  ImGui.PushFont(ctx, U.F.s12)
  local lw, lh = ImGui.CalcTextSize(ctx, label)
  local iw = sym and snap(px(15)) or 0                      -- room for the Repeat / Chaos symbol after the name
  local lx = math.floor(cx - (lw + iw) / 2 + 0.5)
  local ly = y + d + snap(px(2))
  ImGui.DrawList_AddText(dl, lx, ly, C.text, label)
  if sym then
    local icx, icy = math.floor(lx + lw + px(10) + 0.5), ly + lh / 2
    sliderSymbol(function(dx, dy, c)
      if sym == "rep" then drawRepeatIcon(dl, icx + dx, icy + dy + px(1), px(4.5), c) else drawVaryIcon(dl, icx + dx, icy + dy, c) end
    end, symCol or (light and C.ink or C.white))
  end
  ImGui.PopFont(ctx)
  return v
end

function drawBody()
  local pad = px(11)                  -- the same as the padding of the body child in drawWindow
  local W = ImGui.GetContentRegionAvail(ctx) + pad * 2
  local cw = W - pad * 2
  local SH = snap(px(3))                                  -- hard shadow of the gummy shapes
  local CH = snap(px(34))                                 -- height of the small buttons

  drawTabs()

  -- the list grows with the window height; the controls below keep their size
  local below = U.belowH or px(400)
  local _, availH = ImGui.GetContentRegionAvail(ctx)
  local minListH = px(52 * LIST_K) * (U.compact and 1.5 or 2) - px(2) + CH + px(4)
  local listH = math.max(minListH, availH - below)     -- never less than two rows: the controls below keep their size
  if U.tab == 1 then
    -- the list is only as tall as its cards need (they are in columns), the extra height stays below the controls
    local rk = U.compact and 0.8 or LIST_K                              -- card scale of the list
    local rowsN = fxCount() // (U.fxCols or 2) + 1                      -- the "+" card takes the next place of the grid
    local need = px(52 * rk) * rowsN + px(12) + CH + px(4)
    U.minListH = px(52 * rk) + px(12) + CH + px(4)       -- the shortest list: one row of cards; the list has the bar as soon as the plugins do not fit
    listH = math.max(U.minListH, availH - below)          -- the list takes the height of the window: drag the window down to see more plugins
  end
  U.curListH = listH
  U.curListHL = cfg.layout
  U.slack = U.belowH and (availH - below - minListH) or nil   -- how much shorter the window could be

  if U.tab == 1 then
    ImGui.SetCursorPosX(ctx, pad)
    drawCurrentFx(cw, listH - CH - px(4))
    ImGui.SetCursorPosX(ctx, pad)
    ImGui.SetCursorPosY(ctx, ImGui.GetCursorPosY(ctx) - px(6))      -- Lab: 4 px between the list and the tool row
    TOOLS_Y = ImGui.GetCursorPosY(ctx)
    local fxw = snap(px(66))
    local rbw = snap(px(108))
    local rowX, rowY = ImGui.GetCursorScreenPos(ctx)
    rowX, rowY = snap(rowX), snap(rowY)
    local dl = ImGui.GetWindowDrawList(ctx)
    local HOV, DN = { ty = -2, ang = -1.5 }, { ty = 3, ang = 0 }
    if sprOn() and SPRITES["btn"] and SPRITES["fx"] then
      local on = chainOn()
      local pr, _, _, T = sprButton("##fxsw", rowX, rowY, fxw, { base = on and "fx" or "fx_off", lbl = on and "lbl_fx" or "lbl_fx_off", lblDx = -px(9), hov = HOV, dn = DN })
      if pr then toggleChain() end
      do -- power symbol (vector), carried along by the button's transform
        ImGui.PushFont(ctx, U.F.bold)
        local tw = ImGui.CalcTextSize(ctx, "FX")
        ImGui.PopFont(ctx)
        -- the group "FX + symbol" is centred in the pill: FX ink is 17 px wide, then a gap, then the symbol
        local ir, it = px(4.5), math.max(2, px(2.5))          -- bold, like the letters FX
        local iconW, gap, fxInk = ir * 2 + it, snap(px(6)), px(17)
        local ix = rowX + (fxw - (fxInk + gap + iconW)) / 2 + fxInk + gap + iconW / 2 - px(0.95)
        local iy = rowY + CH / 2
        local cx, cy = rowX + fxw / 2, rowY + CH / 2
        local dx, dy = ix - cx, iy - cy
        local ca, sa = math.cos(T.ang), math.sin(T.ang)
        drawPower(dl, cx + dx * ca - dy * sa + T.tx, cy + dx * sa + dy * ca + T.ty, ir, C.inkT, it)
      end
      tipFor("fxswitch")
      local rgX = rowX + cw - rbw * 2 - snap(px(9))
      if sprButton("##save", rgX, rowY, rbw, { base = "btn", lbl = "lbl_save", hov = HOV, dn = DN }) then saveChain() end
      tipFor("save")
      if sprButton("##fxwin", rgX + rbw + snap(px(9)), rowY, rbw, { base = "btn", lbl = "lbl_fxwin", hov = HOV, dn = DN }) then openChain() end
      tipFor("chain")
    else
      do -- FX chain switch: aqua = on, yellow = bypassed
        local on = chainOn()
        local bx, by = rowX, rowY
        ImGui.SetCursorScreenPos(ctx, bx, by)
        if ImGui.InvisibleButton(ctx, "##fxsw", fxw, CH) then toggleChain() end
        local over, held = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
        local top = gummy(dl, bx, by, fxw, CH, snap(CH / 2),
          on and (over and C.light or C.line) or (over and C.bypassH or C.bypass), held and 2 or (over and 1 or 0), { hi = true })
        local fg = C.inkT
        ImGui.PushFont(ctx, U.F.bold)
        local tw, th = ImGui.CalcTextSize(ctx, "FX")
        local ir = snap(px(5))
        local it = math.max(1, snap(px(2)))
        local iconW = ir * 2 + 1                  -- visible width of the power symbol (measured)
        local gap = snap(px(6))
        local group = tw + gap + iconW
        -- the text box has ~1 px of side bearing on the left: compensate so the ink is centred
        local gx = snap(bx + (fxw - group) / 2 - px(1))
        ImGui.DrawList_AddText(dl, gx, textTop(top + CH / 2, th), fg, "FX")
        ImGui.PopFont(ctx)
        -- the stroke on top makes the symbol taller than its circle: centre what you see
        drawPower(dl, gx + tw + gap + iconW / 2 - 1, top + CH / 2, ir, fg, it)
        tipFor("fxswitch")
      end
      -- right group, aligned to the right edge
      local rgX = rowX + cw - rbw * 2 - snap(px(9))
      ImGui.SetCursorScreenPos(ctx, rgX, rowY)
      if textButton("##save", "Save chain", rbw, CH) then saveChain() end
      tipFor("save")
      ImGui.SetCursorScreenPos(ctx, rgX + rbw + snap(px(9)), rowY)
      if textButton("##fxwin", "FX window", rbw, CH) then openChain() end
      tipFor("chain")
    end
    if U.compact then
      itemsChip(rowX + fxw + snap(px(10)), rowY + CH / 2)       -- a small window shows no status text at all
    end
  elseif U.tab == 2 then
    drawChains(cw, listH)
  end

  local controlsTop = ImGui.GetCursorPosY(ctx)
  if U.tab == 1 and TOOLS_Y then ImGui.SetCursorPosY(ctx, TOOLS_Y + CH + px(U.compact and 6 or 16)) else ImGui.Dummy(ctx, 0, px(4)) end

  -- fade slider on a 0..1000 scale: Off and Auto each get a wide zone (about 10 % of the width),
  -- the milliseconds (1..500) the rest, so Off / Auto can be reached by dragging
  local function fadeRaw(v)
    if v < 0 then return 0 elseif v == 0 then return 150 end
    return math.floor(200 + v * 1.6 + 0.5)
  end
  local function fadeVal(s)
    if s < 100 then return -1 elseif s < 200 then return 0 end
    return math.max(1, math.min(500, math.floor((s - 200) / 1.6 + 0.5)))
  end
  local function fadeText(s)
    local v = fadeVal(s)
    if v < 0 then return "Off" elseif v == 0 then return "Auto" end
    return v .. " ms"
  end
  local function fadeSlider(id, v, l)
    -- Off and Auto show no fill (only real milliseconds fill the bar)
    local nv = fadeVal(fillSlider(id, fadeRaw(v), 0, 1000, "%d", true, l, fadeText, nil, true, function(n) return (fadeVal(n) > 0) and ((n - 200) / 800) or 0 end))
    -- wheel moves through the steps: Off, Auto, then 5 ms (Shift = 1 ms) at a time
    local wheel = 0                                    -- the mouse wheel never moves a slider (it only scrolls)
    if wheel ~= 0 then
      local up = wheel > 0
      local st = ((ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0) and 1 or 5
      if v < 0 then nv = up and 0 or -1
      elseif v == 0 then nv = up and st or -1
      else nv = v + (up and st or -st); if nv < 1 then nv = 0 end end
      nv = math.min(500, nv)
    end
    return nv
  end

  if U.compact then
    -- small window: the four sliders become bubbles on the left (two by two), the tiles go to their right
    local yb = ImGui.GetCursorPosY(ctx)
    ImGui.SetCursorPos(ctx, pad, yb)
    local sx, sy = ImGui.GetCursorScreenPos(ctx)
    sx, sy = snap(sx), snap(sy)
    local d = snap(px(58))
    local rowB = d + snap(px(20))
    local gT = snap(px(5))
    U.chW = snap(px(48))
    -- a wide window: the tiles in three columns (two rows) with the channel strip under them, as in the normal window;
    -- a narrow one: two columns of tiles (three rows) and the channels as a column on the right
    U.bubW = 2 * (d + snap(px(16)))
    U.bubH = rowB * 2
    U.nc = ((cw - U.bubW - snap(px(10)) - 3 * gT) / 3 >= px(175)) and 3 or 2
    sy = sy + snap(math.max(0, (3 * (U.tileH + gT) - gT - U.bubH) / 2))     -- centred against the rows of tiles
    local cell = U.bubW / 2
    local function bx(k) return snap(sx + cell * k + (cell - d) / 2) end
    local BX, BY = {}, {}
    for k = 0, 3 do BX[k], BY[k] = bx(k % 2), sy + (k // 2) * rowB end
    cfg.handle = bubble("##bh", BX[0], BY[0], d, cfg.handle, 0, 5, false, string.format("%.1fs", cfg.handle), nil, "Handles", "handles", 1.0)
    cfg.tail = bubble("##bt", BX[1], BY[1], d, cfg.tail, 0, 20, false,
      (cfg.tail <= 0.0001) and "Auto" or string.format("%.1fs", cfg.tail), nil, "Tail", "tail", 0)
    local tb = cfg.times
    cfg.times = bubble("##br", BX[2], BY[2], d, cfg.times, 1, 20, true, "x" .. math.floor(cfg.times), nil, "Repeat", "repeat_", 1, "rep")
    if cfg.times ~= tb then
      local n = math.floor(cfg.times)
      status = (n <= 1) and "Repeat off: FX run once" or ("Repeat x" .. n .. ": FX run " .. n .. " times in a row")
    end
    local dim = not chaosHasEffect()
    local ask = math.floor(cfg.variN) > 0 and cfg.vary <= 0
    cfg.vary = bubble("##bv", BX[3], BY[3], d, cfg.vary, 0, 100, true,
      (cfg.vary == 0) and (ask and "Raise" or "OFF") or string.format("%d%%", cfg.vary),
      dim and 0x6B7270FF or heatColor(cfg.vary / 100), "Chaos", "vary", 0, "vary", dim and 0xA9AFAEFF or nil, ask)
    ImGui.SetCursorPos(ctx, pad, yb)
  else
  -- four sliders in two columns: Handles | Tail, Repeat | Chaos
  local gapC = snap(px(14))
  local half = math.floor((cw - gapC) / 2)
  U.colW = half
  local y0 = ImGui.GetCursorPosY(ctx)
  local fh = snap(px(36))
  local stepY = snap(px(48))
  local function at(c, row) ImGui.SetCursorPos(ctx, pad + c * (half + gapC), y0 + row * stepY) end
  at(0, 0)
  cfg.handle = labelled("Handles", "handles", function(l)
    local v = fillSlider("##handle", cfg.handle, 0, 5, "%.2f s", false, l)
    return wheelNudge(v, 0, 5, 0.1, 0.01)
  end, 1.0)
  at(1, 0)
  cfg.tail = labelled("Tail", "tail", function(l)
    local v = fillSlider("##tail", cfg.tail, 0, 20, "%.2f s", false, l,
      function(t) return (t <= 0.0001) and "Auto" or string.format("%.2f s", t) end)
    return wheelNudge(v, 0, 20, 0.1, 0.01)
  end, 0)
  at(0, 1)
  local timesBefore = cfg.times
  cfg.times = labelled("Repeat", "repeat_", function(l)
    local rx0, ry0 = ImGui.GetCursorScreenPos(ctx)
    local v = fillSlider("##repeat", cfg.times, 1, 20, "x%d", true, l)
    ImGui.PushFont(ctx, U.F.s14)
    local lw = spacedWidth(l:upper(), px(1.1))
    ImGui.PopFont(ctx)
    local idl, rad = ImGui.GetWindowDrawList(ctx), px(5.5)
    local icx = math.floor(rx0 + snap(px(16)) + lw + px(18) + 0.5)
    -- the arrow head sticks out above the circle: the circle goes a little lower, so the whole symbol is centred
    local icy = snap(ry0) + snap(px(36)) / 2 + rad * 0.3
    sliderSymbol(function(dx, dy, col) drawRepeatIcon(idl, icx + dx, icy + dy, rad, col) end,
                 (THEMES[cfg.theme] and THEMES[cfg.theme].light) and C.ink or C.white)
    return math.floor(wheelNudge(v, 1, 20, 1, 1))
  end, 1)
  if cfg.times ~= timesBefore then
    local n = math.floor(cfg.times)
    status = (n <= 1) and "Repeat off: FX run once" or ("Repeat x" .. n .. ": FX run " .. n .. " times in a row")
  end
  at(1, 1)
  cfg.vary = labelled("Chaos", "vary", function(l)
    local fx0, fy0 = ImGui.GetCursorScreenPos(ctx)
    -- Chaos does nothing with a single pass and no Variations: black and white (it still sets the dice amount)
    local dim = not chaosHasEffect()
    U.dimId = dim and "##vary" or nil
    -- Variations on but Chaos at zero: the Render would not start, so this bar asks to be raised
    local ask = math.floor(cfg.variN) > 0 and cfg.vary <= 0
    local sw = snap(ImGui.CalcItemWidth(ctx))
    local v = fillSlider("##vary", cfg.vary, 0, 100, "%d %%", true, l,
      function(n) if n == 0 then return ask and "Raise me!" or "OFF" end return string.format("%d %%", n) end,
      function(n) if dim then return 0x6B7270FF end return heatColor(n / 100) end)
    U.dimId = nil
    if ask then                                              -- orange outline that breathes
      local x1, y1, sh_ = snap(fx0), snap(fy0), snap(px(36))
      local alpha = math.floor(150 + 105 * math.sin(r.time_precise() * 5))
      ImGui.DrawList_AddRect(ImGui.GetWindowDrawList(ctx), x1, y1, x1 + sw, y1 + sh_,
                             (C.warnH & 0xFFFFFF00) | alpha, snap(sh_ / 2), ImGui.DrawFlags_None, math.max(2, px(3)))
      -- a bouncing arrow under the bar, pointing up at it; on top of everything, the tiles come later
      if not ImGui.IsPopupOpen(ctx, "", ImGui.PopupFlags_AnyPopup) then
        local fg = ImGui.GetForegroundDrawList(ctx)
        local ax = x1 + sw * 0.6
        local tip = y1 + sh_ - px(4) + math.abs(math.sin(r.time_precise() * 4)) * px(6)
        local hw, hh, tw_, tl = px(10), px(11), px(4), px(10)     -- head and tail of the arrow
        local o = px(2.5)                                          -- dark outline
        ImGui.DrawList_AddTriangleFilled(fg, ax, tip - o, ax + hw + o, tip + hh + o * 0.5, ax - hw - o, tip + hh + o * 0.5, C.ink)
        ImGui.DrawList_AddRectFilled(fg, ax - tw_ - o, tip + hh, ax + tw_ + o, tip + hh + tl + o, C.ink, px(3))
        ImGui.DrawList_AddTriangleFilled(fg, ax, tip + px(1), ax + hw, tip + hh, ax - hw, tip + hh, C.warnH)
        ImGui.DrawList_AddRectFilled(fg, ax - tw_, tip + hh - px(1), ax + tw_, tip + hh + tl, C.warnH, px(2))
      end
    end
    -- same symbol as the per-plugin Chaos switch in the list, right after the label
    ImGui.PushFont(ctx, U.F.s14)                         -- the same font and spacing as the slider label
    local lw = spacedWidth(l:upper(), px(1.1))
    ImGui.PopFont(ctx)
    local vdl = ImGui.GetWindowDrawList(ctx)
    local vx, vy = math.floor(fx0 + snap(px(16)) + lw + px(14) + 0.5), snap(fy0) + snap(fh) / 2
    sliderSymbol(function(dx, dy, col) drawVaryIcon(vdl, vx + dx, vy + dy, col) end,
                 dim and 0xA9AFAEFF or ((THEMES[cfg.theme] and THEMES[cfg.theme].light) and C.ink or C.white))
    return math.floor(wheelNudge(v, 0, 100, 5, 1))
  end, 0)
  ImGui.SetCursorPos(ctx, pad, y0 + 2 * stepY - px(6))
  ImGui.Dummy(ctx, 0, 0)
  end

  -- six dropdown tiles, three per row: Process | Mode | Variations, Name | Normalize | Result
  local gapT = snap(px(U.compact and 5 or 12))     -- small window: tighter rows
  local third = math.floor((cw - gapT * 2) / 3)
  local RX = 0
  local NC = (U.compact and U.nc) or 2
  local NR = 3
  if U.compact then
    RX = U.bubW + snap(px(10))
    if NC == 3 then third = math.min(snap(px(250)), math.floor((cw - RX - gapT * 2) / 3))
    else third = math.min(snap(px(250)), math.floor((cw - RX - U.chW - gapT * 2) / 2)) end
  end
  U.colW = third
  if U.compact then      -- the widest window: the menus are at their widest (250 px) and reach the right edge, like the buttons and Render
    U.maxWpx = RX + 3 * snap(px(250)) + 2 * gapT + 2 * pad + 2 * px(7)
  end
  local fullLbl = (not U.compact) or third >= snap(px(150))      -- a small window: the short names only when the tiles are narrow
  local y1 = ImGui.GetCursorPosY(ctx)
  local tileH = U.tileH or snap(px(48))
  local stepT = tileH + gapT
  local function at3(c, row)
    if U.compact and NC == 2 then c, row = (row * 3 + c) % 2, (row * 3 + c) // 2 end      -- two columns, three rows
    ImGui.SetCursorPos(ctx, pad + RX + c * (third + gapT), y1 + row * stepT)
  end
  at3(0, 0)
  cfg.proc = labelled(fullLbl and "Process" or "Proc", "process", function(l)
    local k = dropdown("##proc", {
      { "Clip by clip", "Each item is rendered on its own. With a folder item selected, only its child clips are rendered, not the folder.", "Clip" },
      { "Folder", "Mixes the selected folder item down first, then renders that mix on a new track.", "Folder" },
    }, (cfg.proc == 3) and 2 or 1, l)
    return (k == 2) and 3 or 1                      -- internal values: 1 Clip by clip, 3 Folder (2 was Selection, removed)
  end, 1)
  at3(1, 0)
  cfg.mode = labelled("Mode", "mode", function(l)
    return dropdown("##mode", {
      { "Normal", "Prints the plugins as they are." },
      { "Reverse + tail", "Reverse, process, reverse again: the tail plays before the sound. Needs a manual Tail.", "Reverse" },
    }, cfg.mode, l)
  end, 1)
  at3(2, 0)
  do                                              -- Variations: a counter, 0 = Off
    local v = counterTile("##vari", math.floor(cfg.variN), "Variations", "vari", 99, true)
    if v ~= cfg.variN then
      cfg.variN = v
      status = (v == 0) and "Variations off" or ("Variations: " .. v .. ((cfg.vary <= 0) and "  ·  raise Chaos" or ""))
    end
  end
  at3(0, 1)
  cfg.nameMode = labelled("Name", "naming", function(l)
    return dropdown("##naming", NAME_OPTS, math.min(cfg.nameMode, #NAME_OPTS), l)
  end, 1)
  at3(1, 1)
  cfg.norm = labelled(fullLbl and "Normalize" or "Norm", "norm", function(l)
    return dropdown("##norm", NORM_OPTS, math.min(cfg.norm, #NORM_OPTS), l)
  end, 1)
  at3(2, 1)
  cfg.out = labelled(fullLbl and "Result" or "Res", "outmode", function(l)
    if cfg.proc == 3 then                         -- Folder: the result is always on the new track made by the mixdown
      local k = dropdown("##outmode", { OUT_OPTS[3], OUT_OPTS[4] }, (cfg.out == 4) and 2 or 1, l)
      return (k == 2) and 4 or 3
    end
    local oo = outOpts()
    local order = { 2, 1, 3, 4, 5 }               -- shown order: New item right first (the saved values do not change)
    local list, cur = {}, 1
    for k, v in ipairs(order) do
      list[k] = oo[v]
      if v == cfg.out then cur = k end
    end
    return order[dropdown("##outmode", list, cur, l)]
  end, 2)
  ImGui.SetCursorPos(ctx, pad, y1 + (U.compact and math.max(U.bubH, NR * stepT) or 2 * stepT) - snap(px(2)))
  if U.compact and NC == 2 then
    -- small window: the channels become a column of four buttons, to the right of the tiles
    ImGui.SetCursorPos(ctx, pad + RX + NC * (third + gapT), y1)
    local x0, y0 = ImGui.GetCursorScreenPos(ctx)
    x0, y0 = snap(x0), snap(y0)
    local H = NR * stepT - gapT
    local dl = ImGui.GetWindowDrawList(ctx)
    if sprOn() and SPRITES["tile"] then
      -- the same picture as the tiles, turned a quarter: the shadow falls to the right
      local ccx, ccy = x0 + U.chW / 2, y0 + H / 2
      local eh = SPRITES["tile"].eh * px(1)
      sprDraw(dl, "tile", ccx - H / 2, ccy - eh / 2, H, { tx = 0, ty = 0, ang = -math.pi / 2, sc = 1, cx = ccx, cy = ccy })
    else
      gummy(dl, x0, y0, U.chW, H, snap(px(20)), C.paper, 0)
    end
    local cur = math.max(1, math.min(#CH_OPTS, cfg.chMode or 1))
    local res = cur
    -- four round cards, evenly spaced in the column and a little smaller than the column is wide
    local dD = math.min(snap(px(30)), U.chW - snap(px(14)))
    local mY = snap(px(8))
    local slotH = (H - mY * 2) / 4
    for i, lab in ipairs(CH_OPTS) do
      local bx_ = snap(x0 + (U.chW - dD) / 2)
      local by = snap(y0 + mY + (i - 1) * slotH + (slotH - dD) / 2)
      ImGui.SetCursorScreenPos(ctx, bx_, by)
      if ImGui.InvisibleButton(ctx, "##chmode" .. i, dD, dD) then res = i end
      if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then res = 1 end
      tipFor("channels")
      local over = ImGui.IsItemHovered(ctx)
      if i == cur then
        gummy(dl, bx_, by, dD, dD, snap(dD / 2), over and C.light or C.line, 0, { sh = 0, line = math.max(1, snap(px(1.5))) })
      elseif over then
        ImGui.DrawList_AddRectFilled(dl, bx_, by, bx_ + dD, by + dD, C.paperH, snap(dD / 2))
      end
      boxText(dl, bx_, by, dD, dD, (i == cur) and C.inkT or C.paperT, ({ "ST", "DM", "L", "R" })[i], U.F.s15)
    end
    if res ~= cur then
      cfg.chMode = res
      saveCfg()
      status = "Channels: " .. CH_OPTS[res]
    end
    ImGui.SetCursorPos(ctx, pad, y1 + math.max(U.bubH, NR * stepT) - snap(px(2)))
  end
  -- Channels strip under the tiles: Stereo | DownMix | Mono L | Mono R
  -- same tile, border and medal as the drop-downs; the chosen option is a small card, like the lists
  if (not U.compact) or NC == 3 then
    if U.compact then ImGui.SetCursorPos(ctx, pad + RX, y1 + 2 * stepT) end     -- wide: the strip sits under the three columns of tiles
    local x0, y0 = ImGui.GetCursorScreenPos(ctx)
    x0, y0 = snap(x0), snap(y0)
    local h = tileH
    local scw = (U.compact and NC == 3) and (third * 3 + gapT * 2) or cw
    local dl = ImGui.GetWindowDrawList(ctx)
    local cur = math.max(1, math.min(#CH_OPTS, cfg.chMode or 1))
    local res = cur
    if sprOn() and SPRITES["tile"] then
      sprDraw(dl, "tile", x0, y0, scw, { tx = 0, ty = 0, ang = 0, sc = 1 })
    else
      gummy(dl, x0, y0, scw, h, snap(px(24)), C.paper, 0)
    end
    -- the four options share the whole tile
    local sx0 = snap(x0 + px(12))
    local sx1 = snap(x0 + scw - px(12))
    local sw = (sx1 - sx0) / #CH_OPTS
    local cardH = math.min(snap(px(32)), h - snap(px(6)))
    local cy0 = snap(y0 + (h - cardH) / 2)
    for i, lab in ipairs(CH_OPTS) do
      local a = snap(sx0 + (i - 1) * sw)
      local b = (i == #CH_OPTS) and sx1 or snap(sx0 + i * sw)
      ImGui.SetCursorScreenPos(ctx, a, cy0)
      if ImGui.InvisibleButton(ctx, "##chmode" .. i, b - a, cardH) then res = i end
      if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then res = 1 end
      tipFor("channels")
      local over = ImGui.IsItemHovered(ctx)
      if i == cur then
        -- the chosen option: the same accent card as the other segmented controls
        gummy(dl, a, cy0, b - a, cardH, snap(cardH / 2), over and C.light or C.line, 0, { sh = 0, line = math.max(1, snap(px(1.5))) })
      elseif over then
        ImGui.DrawList_AddRectFilled(dl, a, cy0, b, cy0 + cardH, C.paperH, snap(cardH / 2))
      end
      boxText(dl, a, cy0, b - a, cardH, (i == cur) and C.inkT or C.paperT, lab, U.F.s15)
    end
    if res ~= cur then
      cfg.chMode = res
      saveCfg()
      status = "Channels: " .. CH_OPTS[res]
    end
    ImGui.SetCursorScreenPos(ctx, x0, y0 + h + snap(px(U.compact and 4 or 10)))
  end
  if U.compact and NC == 3 then ImGui.SetCursorPos(ctx, pad, y1 + math.max(U.bubH, NR * stepT) - snap(px(2))) end
  ImGui.Dummy(ctx, 0, 0)

  -- Preview and Render: two equal pills
  local playing = pv ~= nil
  local gapA = snap(px(16))
  local pvW = math.floor((cw - gapA) / 2)
  local rdW = cw - gapA - pvW
  local ph = snap(px(58))
  local rep = math.floor(cfg.times)
  local pvNone = (not playing) and selInfo().n == 0    -- nothing selected: there is nothing to hear
  local pvOff = (not playing) and (pvNone or chaosOn() or cfg.mode == 2)
  local pvLabel = playing and "Stop" or "Preview"
  local pvSuffix = (not playing and rep > 1 and cfg.mode == 1) and ("X" .. math.min(rep, PV_MAX)) or nil
  local pbx, pby = ImGui.GetCursorScreenPos(ctx)
  if pill(pvLabel, pvW, ph, false, playing and "warn" or (pvOff and "off" or nil), pvSuffix) then togglePreview() end
  tipFor(pvOff and ((pvNone and "previewoffsel") or (chaosOn() and "previewoff") or "previewoffrev") or "preview")
  ImGui.SameLine(ctx, 0, gapA)
  local rx = ImGui.GetCursorScreenPos(ctx)
  local rbx, rby = ImGui.GetCursorScreenPos(ctx)
  U.rbRect = { x = rbx, y = rby, w = rdW, h = ph }
  local sub, again = renderSummary()
  local offTip = renderOffTip()
  local rdOff = offTip ~= nil
  local clicked, ry = pill("##render", rdW, ph, true, rdOff and "off" or nil, nil, sub, again)
  if clicked then doRender() end
  tipFor(offTip or "render")
  do
    local dl = ImGui.GetWindowDrawList(ctx)
    local bh = ph
    ImGui.PushFont(ctx, U.F.s26)
    local spR = px(3.6)
    local tw, th = spacedWidth("RENDER", spR), select(2, ImGui.CalcTextSize(ctx, "RENDER"))
    ImGui.PopFont(ctx)
    local label = "RENDER"
    ImGui.PushFont(ctx, U.F.s26)
    local lw_ = spacedWidth(label, spR)
    ImGui.PopFont(ctx)
    local tags = sub or again
    local tagW = tags and tagsWidth(sub, again) or 0
    local shift = tags and (px(TAG_GAP) + tagW) / 2 or 0
    local tx = math.floor(rx + (rdW - lw_) / 2 - shift + 0.5)
    if rdOff or not (sprOn() and SPRITES["lbl_rend"] and SPRITES["rend"]) then  -- the off button has no picture
      ImGui.PushFont(ctx, U.F.s26)
      spacedText(dl, tx, textTop(ry + bh / 2, th), rdOff and C.faint or C.white, label, spR, (not rdOff) and "heavy" or nil)
      ImGui.PopFont(ctx)
      if tags then drawTags(dl, tx + lw_ + px(TAG_GAP), ry, bh, tagW, sub, again) end
    end
    guideBox(dl, rx, ry, rdW, bh)
    guideCaps(dl, tx, textTop(ry + bh / 2, th), lw_, th)
  end
  ImGui.SetCursorScreenPos(ctx, pbx, pby + ph + snap(px(U.compact and 8 or 12)))      -- room under Render
  ImGui.Dummy(ctx, 0, 0)

  -- under the controls, on one line: expected length on the left, the hint / status on the right
  -- (a small window skips the line, unless there is a message to read)
  if not U.compact then
    local dl = ImGui.GetWindowDrawList(ctx)
    local x0, y0 = ImGui.GetCursorScreenPos(ctx)
    x0, y0 = snap(x0), snap(y0)
    local avail = ImGui.GetContentRegionAvail(ctx)
    local rh = snap(px(13))                    -- the line sits close under Render, with a little room above the bottom edge
    local est = estimateText()
    local info = status
    local col = C.ok
    -- messages that say a render could not start are written in red
    local ERR = { "^Reverse needs", "^Reverse only works", "^Variations need", "^Variations: Chaos is", "^No plugin", "^No items selected", "^REAPER's stem", "^The folder mix", "FX chain is off", "is offline", "^Render stopped", "^Could not" }
    for _, pat in ipairs(ERR) do if info:find(pat) then col = 0xE5483DFF break end end
    if info == "" then
      col = C.text
      if U.tab == 2 and U.hoverChains then
        info = K("Click load · Ctrl+click append · Shift+click plugins only")
      else
        info = KEYS.preview .. " preview  ·  " .. KEYS.render .. " render"
      end
    end
    ImGui.PushFont(ctx, U.F.s12)
    local th = ImGui.GetTextLineHeight(ctx)
    local ey = textTop(y0 - px(4), th)
    local ew = 0
    if est ~= "" then
      ew = ImGui.CalcTextSize(ctx, est)
      ImGui.DrawList_AddText(dl, x0 + snap(px(6)), ey, C.text, est)
    end
    -- the hint sits at the right corner (it is clipped before it could run into the length on the left)
    local iw = ImGui.CalcTextSize(ctx, info)
    local hx = snap(x0 + avail - iw - snap(px(2)))
    local lo = x0 + snap(px(6)) + ew + px(10)
    ImGui.DrawList_PushClipRect(dl, lo, y0 - px(14), x0 + avail, y0 + px(14), true)
    ImGui.DrawList_AddText(dl, math.max(hx, lo), ey, col, info)
    ImGui.DrawList_PopClipRect(dl)
    ImGui.PopFont(ctx)
    ImGui.SetCursorScreenPos(ctx, x0, y0)
    ImGui.Dummy(ctx, avail, rh)
  end
  U.belowH = ImGui.GetCursorPosY(ctx) - controlsTop + px(4)
end

-- keyboard shortcuts while the window has focus and nothing is being typed
function shortcuts()
  if not ImGui.IsWindowFocused(ctx, ImGui.FocusedFlags_RootAndChildWindows) then return end
  if ImGui.IsAnyItemActive(ctx) then return end
  local mods = ImGui.GetKeyMods(ctx)
  local ctrl, shift = (mods & ImGui.Mod_Ctrl) ~= 0, (mods & ImGui.Mod_Shift) ~= 0
  if ImGui.IsKeyPressed(ctx, ImGui.Key_Space, false) then
    if ctrl then togglePreview()
    elseif pv then stopPreview()
    else r.Main_OnCommand(CMD_PLAY_STOP, 0) end
  end
  if ImGui.IsKeyPressed(ctx, ImGui.Key_Enter, false) or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter, false) then
    doRender()
  end
  if ctrl and ImGui.IsKeyPressed(ctx, ImGui.Key_Z, false) then undoRedo(shift) end
  if ctrl and ImGui.IsKeyPressed(ctx, ImGui.Key_Y, false) then undoRedo(true) end
  if pv and ImGui.IsKeyPressed(ctx, ImGui.Key_RightArrow, true) then previewStep(1) end
  if pv and ImGui.IsKeyPressed(ctx, ImGui.Key_LeftArrow, true) then previewStep(-1) end
  if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape, false) then U.open = false end
end

