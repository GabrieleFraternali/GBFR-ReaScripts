-- GBFR BeaRender - module "main_loop" (loaded by GBFR_BeaRender.lua; all modules share one environment)
---------------------------------------------------------------------------
-- Loop
---------------------------------------------------------------------------
lastStatus, statusT = "", 0

---------------------------------------------------------------------------
-- Calibration: draw test capitals, read the real pixels with js_ReaScriptAPI
---------------------------------------------------------------------------
CAL_TEXT = "HEHEH"
function toNative(x, y)
  if ImGui.PointConvertNative then
    local ok, nx, ny = pcall(ImGui.PointConvertNative, ctx, x, y, true)
    if ok and nx then return nx, ny end
  end
  return x, y
end

startCalibration = function()
  if not HAS_JS then return end
  U.cal = { frame = 0 }
end

-- automatic: when the text sizes in use (font + zoom) have not been measured yet, measure
-- them once, a moment after the window has settled. Each font/zoom is tried only once.
calTried = {}
function autoCalibrate()
  if not HAS_JS or U.cal or U.page or U.drag or U.cdrag then return end
  local missing = false
  for _, nm in ipairs({ "normal", "title", "small", "big", "cta" }) do
    ImGui.PushFont(ctx, U.F[nm])
    local _, lh = ImGui.CalcTextSize(ctx, "H")
    ImGui.PopFont(ctx)
    if not CAL[calKey(lh)] then missing = true break end
  end
  if not missing then U.calWait = nil return end
  local sig = (FONT or "") .. "@" .. tostring(U.S)
  if calTried[sig] then return end
  U.calWait = (U.calWait or 0) + 1
  if U.calWait < 20 then return end            -- let fonts and layout settle first
  U.calWait = nil
  calTried[sig] = true
  startCalibration()
end

-- runs inside the window every frame while calibrating
function calibrationStep()
  local C_ = U.cal
  C_.frame = C_.frame + 1
  local fg = ImGui.GetForegroundDrawList(ctx)
  local wx, wy = ImGui.GetWindowPos(ctx)
  local names = { "normal", "bold", "title", "small", "big", "cta" }
  local rowH = math.floor(px(44) + 0.5)
  local bw = math.floor(px(170) + 0.5)
  local x0 = math.floor(wx + px(20) + 0.5)
  local y0 = math.floor(wy + px(50) + 0.5)
  C_.rows = {}
  -- drawn in the window background colour with letters only a little lighter / darker:
  -- on screen for a few hundredths of a second and practically invisible
  local bgRGB = C.bg >> 8
  local lum = (((bgRGB >> 16) & 0xFF) + ((bgRGB >> 8) & 0xFF) + (bgRGB & 0xFF)) / 3
  local step = (lum < 128) and 28 or -28
  local function ch(v) return math.max(0, math.min(255, v + step)) end
  local inkRGB = (ch((bgRGB >> 16) & 0xFF) << 16) | (ch((bgRGB >> 8) & 0xFF) << 8) | ch(bgRGB & 0xFF)
  C_.bg, C_.step = bgRGB, step
  ImGui.DrawList_AddRectFilled(fg, x0 - 2, y0 - 2, x0 + bw + 2, y0 + rowH * #names + 2, C.bg)
  for i, nm in ipairs(names) do
    local st = U.F[nm]
    ImGui.PushFont(ctx, st)
    local tw, lh = ImGui.CalcTextSize(ctx, CAL_TEXT)
    local ty = y0 + (i - 1) * rowH + math.floor(px(10) + 0.5)
    local tx = x0 + math.floor(px(8) + 0.5)
    ImGui.DrawList_AddText(fg, tx, ty, (inkRGB << 8) | 0xFF, CAL_TEXT)
    ImGui.PopFont(ctx)
    C_.rows[i] = { lh = lh, tx = tx, ty = ty, tw = tw, y = y0 + (i - 1) * rowH }
  end
  if C_.frame < 4 then return end                -- let the overlay reach the screen first

  -- read the pixels of the overlay
  local nx0, ny0 = toNative(x0, y0)
  local nx1, ny1 = toNative(x0 + bw, y0 + rowH * #names)
  local sx = (nx1 - nx0) / bw
  local sy = (ny1 - ny0) / (rowH * #names)
  local W_, H_ = math.floor(math.abs(nx1 - nx0)), math.floor(math.abs(ny1 - ny0))
  local okAll, measured = pcall(function()
    local scr = r.JS_GDI_GetScreenDC()
    local bmp = r.JS_LICE_CreateBitmap(true, W_, H_)
    local dc = r.JS_LICE_GetDC(bmp)
    r.JS_GDI_Blit(dc, 0, 0, scr, math.floor(math.min(nx0, nx1)), math.floor(math.min(ny0, ny1)), W_, H_)
    local out = {}
    for i, row in ipairs(C_.rows) do
      -- native rows covered by this test line
      local a = math.floor((row.y - y0) * math.abs(sy))
      local b = math.floor((row.y + rowH - y0) * math.abs(sy)) - 1
      local cx0 = math.floor((row.tx - x0) * math.abs(sx))
      local cx1 = math.min(W_ - 1, math.floor((row.tx + row.tw - x0) * math.abs(sx)))
      local top, bot
      for yy = math.max(0, a), math.min(H_ - 1, b) do
        local py = (sy < 0) and (H_ - 1 - yy) or yy
        for xx = cx0, cx1 do
          local c = r.JS_LICE_GetPixel(bmp, xx, py)
          local rr, gg, bb = (c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF
          -- ink = at least half way from the background to the letter colour
          local d = (rr + gg + bb) - (((C_.bg >> 16) & 0xFF) + ((C_.bg >> 8) & 0xFF) + (C_.bg & 0xFF))
          if (C_.step > 0 and d >= C_.step * 1.5) or (C_.step < 0 and d <= C_.step * 1.5) then
            top = top or yy
            bot = yy
            break
          end
        end
      end
      if top and bot then
        local s_ = math.abs(sy)
        -- text top in native pixels, relative to the first captured row
        local _, nty = toNative(row.tx, row.ty)
        local tyN = (sy < 0) and (math.floor(math.max(ny0, ny1)) - nty) or (nty - math.floor(math.min(ny0, ny1)))
        out[i] = { lh = row.lh, asc = (bot + 1 - tyN) / s_, cap = (bot - top + 1) / s_ }
      end
    end
    r.JS_LICE_DestroyBitmap(bmp)
    pcall(r.JS_GDI_ReleaseDC, scr, scr)
    return out
  end)
  U.cal = nil
  local n = 0
  if okAll and measured then
    for _, m in pairs(measured) do
      -- sanity: capitals must fit in the line
      if m.cap > 1 and m.cap < m.lh and m.asc > 0 and m.asc <= m.lh * 1.2 then
        CAL[calKey(m.lh)] = { asc = m.asc, cap = m.cap }
        n = n + 1
      end
    end
  end
  if n > 0 then saveCal() end                  -- silent: nothing to show or click
end

function fontWork()
  if U.fontDirty then
    U.fontDirty = false
    FONT_FACES = makeFaces(FONT_CHOICES[fontIndex()][2])
    FM = readFontMetrics(FONT_CHOICES[fontIndex()][4])
    FONT = FONT_CHOICES[fontIndex()][2]
    loadCal()
    U.F = styles(U.S)
  end
end

function loop()
  fontWork()
  refreshKeys()
  -- commands from the helper scripts (global shortcuts)
  local cmd = r.GetExtState(SECTION, "cmd")
  if cmd ~= "" then
    r.DeleteExtState(SECTION, "cmd", false)
    if cmd == "preview" then togglePreview() elseif cmd == "render" then doRender()
    elseif cmd == "next" then previewStep(1) elseif cmd == "prev" then previewStep(-1)
    elseif cmd == "vari_next" then stepVari(1) elseif cmd == "vari_prev" then stepVari(-1) end
  end
  watchBrowser()
  watchSlot()
  if pv then
    pv.frames = pv.frames + 1
    if pv.frames > 10 and r.GetPlayState() & 1 == 0 then stopPreview() end
  end
  if pv and (chaosOn() or cfg.mode == 2) then stopPreview() end
  syncPreview()
  previewTick()
  variTick()
  -- status messages fade back to the hints after a few seconds
  if status ~= lastStatus then lastStatus, statusT = status, r.time_precise() end
  if status ~= "" and r.time_precise() - statusT > 4 then status = "" end

  local nc, nv = pushTheme()
  ImGui.PushFont(ctx, U.F.normal)
  if U.dockReq ~= nil then ImGui.SetNextWindowDockID(ctx, U.dockReq) U.dockReq = nil end
  if U.lastLayout ~= cfg.layout then          -- the layout was switched: the window gets the last size it had in that layout
    if U.lastLayout ~= nil and not U.lastDocked then
      local sw, sh = cfg["sz" .. cfg.layout .. "w"], cfg["sz" .. cfg.layout .. "h"]
      if sw and sh and sw > 0 and sh > 0 and sh * U.S < 5000 then U.resizeTo = { sw * U.S, sh * U.S } end
    end
    U.lastLayout = cfg.layout
  end
  if U.resizeTo then
    ImGui.SetNextWindowSize(ctx, U.resizeTo[1], U.resizeTo[2])
    U.resizeTo = nil
  else
    ImGui.SetNextWindowSize(ctx, 560, 710, ImGui.Cond_FirstUseEver)
  end
  -- the window is never taller than REAPER's own window: a runaway height (it was seen once, during a ReaPack sync) heals by itself
  local maxH = 10000
  do
    local okv, vh = pcall(function()
      local vp = ImGui.GetMainViewport(ctx)
      local _, h_ = ImGui.Viewport_GetWorkSize(vp)
      return h_
    end)
    if okv and type(vh) == "number" and vh > 300 then maxH = math.max(vh, px(900)) end
  end
  do
    -- the height can shrink to what the content needs with a one-row list; docked, or on the Settings page, no limit
    local minH = (not U.page and not U.isDocked and U.needH and U.needHL == cfg.layout and U.curListHL == cfg.layout and U.curListH and U.minListH) and (U.needH - U.curListH + U.minListH) or px(cfg.layout == 1 and 300 or 560)
  if cfg.layout == 1 then
    ImGui.SetNextWindowSizeConstraints(ctx, px(540), math.min(minH, maxH), math.max(px(540), U.maxWpx or px(900)), maxH)      -- width: from 540 px to where the menus are at their widest; the height from a one-row list upwards (the list grows with it)
  else
    ImGui.SetNextWindowSizeConstraints(ctx, px(520), math.min(minH, maxH), 10000, maxH)
  end
  end
  local flags = ImGui.WindowFlags_NoTitleBar | ImGui.WindowFlags_NoScrollbar
              | ImGui.WindowFlags_NoScrollWithMouse | ImGui.WindowFlags_NoCollapse
  local visible, open = ImGui.Begin(ctx, TITLE, true, flags)
  if visible then
    if not ImGui.IsWindowDocked(ctx) then
      local wx, wy = ImGui.GetWindowPos(ctx)
      local ww, wh = ImGui.GetWindowSize(ctx)
      wx, wy = math.floor(wx + 0.5), math.floor(wy + 0.5)      -- whole pixels: a sharp edge, no soft halo
      ww, wh = math.floor(ww + 0.5), math.floor(wh + 0.5)
      -- Lab frame: 3 px ink outline, 34 px corners
      local t3 = math.max(2, math.floor(px(4) + 0.5))      -- a little thicker, so it holds on a pale window
      ImGui.DrawList_AddRect(ImGui.GetForegroundDrawList(ctx), wx + t3 / 2, wy + t3 / 2, wx + ww - t3 / 2, wy + wh - t3 / 2,
                             C.ink, px(34) - t3 / 2, ImGui.DrawFlags_None, t3)      -- same centre as the window corner: no sliver of window colour outside the black
    end
    if ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_ChildWindows) and ImGui.IsMouseClicked(ctx, 0) then
      ensureHolderOnline()
    end
    drawWindow()
    do                                          -- remember the floating size of this layout (once the mouse is released)
      local docked_ = ImGui.IsWindowDocked(ctx)
      if U.lastDocked and not docked_ then      -- just undocked: back to the last floating size of this layout
        local sw, sh = cfg["sz" .. cfg.layout .. "w"], cfg["sz" .. cfg.layout .. "h"]
        if sw and sh and sw > 0 and sh > 0 and sh * U.S < 5000 then U.resizeTo = { sw * U.S, sh * U.S } end
      end
      U.lastDocked = docked_
      if not docked_ and not U.resizeTo and not ImGui.IsMouseDown(ctx, 0) then
        local w_, h_ = ImGui.GetWindowSize(ctx)
        local kw, kh = "sz" .. U.lastLayout .. "w", "sz" .. U.lastLayout .. "h"      -- the layout at the start of the frame (the button may just have switched cfg.layout)
        local nw, nh = math.floor(w_ / U.S + 0.5), math.floor(h_ / U.S + 0.5)
        if cfg[kw] ~= nw or cfg[kh] ~= nh then cfg[kw], cfg[kh] = nw, nh; saveCfg() end
      end
    end
    drawDragGhost()
    drawSparks()
    springPrune()
    if U.cal then calibrationStep() else autoCalibrate() end
    shortcuts()
    -- scale step from the window width (the list takes any extra height)
    local W, H = ImGui.GetWindowSize(ctx)
    local want = (cfg.layout == 1) and (W / BASE_W) or math.min(W / BASE_W, H / BASE_H)
    local si = 1
    for k, sc in ipairs(STEPS) do if want >= sc then si = k end end
    if cfg.zoom >= 1 and cfg.zoom <= #STEPS then si = cfg.zoom end
    if si ~= U.si then
      -- fixed zoom changed: grow/shrink the floating window with it
      if cfg.zoom >= 1 and not ImGui.IsWindowDocked(ctx) then
        local w_, h_ = ImGui.GetWindowSize(ctx)
        local k = STEPS[si] / U.S
        U.resizeTo = { w_ * k, h_ * k }
      end
      U.si, U.S, U.F = si, STEPS[si], styles(STEPS[si])
    end
    -- docked and narrower than the layout needs: everything shrinks to fit (down to half size), so nothing is cut or overlaps
    do
      local want_ = STEPS[si]
      if ImGui.IsWindowDocked(ctx) then
        local fit = W / ((cfg.layout == 1) and 540 or 520)
        if fit < want_ then want_ = math.max(0.5, math.floor(fit * 20) / 20) end
      end
      if math.abs(want_ - U.S) > 0.001 then U.S, U.F = want_, styles(want_) end
    end
    ImGui.End(ctx)
  end
  ImGui.PopFont(ctx)
  ImGui.PopStyleVar(ctx, nv)
  ImGui.PopStyleColor(ctx, nc)

  if open and U.open then r.defer(loop) end
end

function onExit()
  variClear()
  stopPreview()
  restoreTrackSel()
  setHolderOnline(false)
  r.DeleteExtState(SECTION, "running", false)
  saveCfg()
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
r.SetExtState(SECTION, "running", "1", false)
r.DeleteExtState(SECTION, "cmd", false)
getHolder(true)
recoverPreviewItems()                        -- items moved by a Preview that never stopped
removePreviewCopies(findHolder())            -- copies left by a preview that never stopped
setHolderOnline(true)
r.atexit(onExit)
r.defer(loop)

