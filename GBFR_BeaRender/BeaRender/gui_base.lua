-- GBFR BeaRender - module "gui_base" (loaded by GBFR_BeaRender.lua; all modules share one environment)
---------------------------------------------------------------------------
-- GUI: ReaImGui
---------------------------------------------------------------------------
ImGui = nil
if r.ImGui_GetBuiltinPath then
  package.path = r.ImGui_GetBuiltinPath() .. "/?.lua;" .. package.path
  -- native ReaImGui 0.10 API (dynamic fonts: one font object, any size at PushFont)
  local ok, mod = pcall(function() return require "imgui" "0.10" end)
  if not ok then
    r.MB("GBFR BeaRender needs ReaImGui 0.10 or newer.\n\nUpdate it from Extensions > ReaPack > " ..
         "Synchronize packages, then restart REAPER.", TITLE, 0)
    return false
  end
  ImGui = mod
else
  r.MB("GBFR BeaRender needs ReaImGui.\n\nInstall it from Extensions > ReaPack > Browse packages\n" ..
       "(search \"ReaImGui\"), then restart REAPER.", TITLE, 0)
  if r.ReaPack_BrowsePackages then r.ReaPack_BrowsePackages("ReaImGui") end
  return false
end

ctx = ImGui.CreateContext(TITLE)

-- while the window is being docked / undocked it can be 0 px wide for a frame:
-- ReaImGui refuses buttons of size 0, so every invisible button gets at least 1 px
do
  local rawInvisibleButton = ImGui.InvisibleButton
  ImGui.InvisibleButton = function(c, id, w, h, flags)
    local pressed = rawInvisibleButton(c, id, math.max(1, w or 1), math.max(1, h or 1), flags)
    -- (no sparks on clicks: only a finished Render has its burst)
    return pressed
  end
end

-- colours (0xRRGGBBAA) come from a theme + an accent colour (Settings > Appearance)
THEMES = {
  { name = "Midnight", bg = 0x181818, panel = 0x1F1F1F, ctrl = 0x252525, hover = 0x303030, tabOff = 0x242424, tabOn = 0x2C2C2C,
    text = 0xCCCCCC, bright = 0xE6E6E6, dim = 0xA9B2B2, faint = 0x74807F, popup = 0x1E1E1E, border = 0x3A3A3A,
    sel = 0x2E2E2E, hover2 = 0x383838, knob = 0x3A3A3A, knobH = 0x4A4A4A, light = false },
  { name = "Dark", bg = 0x282828, panel = 0x2F2F2F, ctrl = 0x363636, hover = 0x404040, tabOff = 0x323232, tabOn = 0x3C3C3C,
    text = 0xD0D0D0, bright = 0xEDEDED, dim = 0x949494, faint = 0x6A6A6A, popup = 0x2D2D2D, border = 0x494949,
    sel = 0x3E3E3E, hover2 = 0x474747, knob = 0x4A4A4A, knobH = 0x5A5A5A, light = false },
  { name = "Light", bg = 0xE4E4E4, panel = 0xD6D6D6, ctrl = 0xFFFFFF, hover = 0xCACACA, tabOff = 0xD4D4D4, tabOn = 0xFFFFFF,
    text = 0x2B2B2B, bright = 0x0F0F0F, dim = 0x5E5E5E, faint = 0x8E8E8E, popup = 0xF7F7F7, border = 0x8A8A8A,
    sel = 0xFFFFFF, hover2 = 0xC2C2C2, knob = 0xB8B8B8, knobH = 0xA0A0A0, light = true },
}
ACCENTS = { 0xE06C75, 0xE0884A, 0xC9A227, 0x7FB24A, 0x13BD99, 0x17A9D6, 0x6C8EF5, 0xA77BE0, 0xE06C9F }

function mix(a, b, t) -- 0xRRGGBB colours, t = amount of b
  local function ch(c, sh) return (c >> sh) & 0xFF end
  local function m(sh) return math.floor(ch(a, sh) * (1 - t) + ch(b, sh) * t + 0.5) end
  return (m(16) << 16) | (m(8) << 8) | m(0)
end
function A(rgb, alpha) return (rgb << 8) | (alpha or 0xFF) end

C = {}
function applyTheme()
  local T = THEMES[cfg.theme] or THEMES[1]
  local ac = cfg.accent
  for _, k in ipairs({ "bg", "panel", "ctrl", "hover", "tabOff", "tabOn", "text", "bright", "dim", "faint",
                       "popup", "border", "sel", "hover2", "knob", "knobH" }) do
    C[k] = A(T[k])
  end
  C.header  = C.bg
  C.line    = A(T.light and mix(ac, 0x000000, 0.15) or ac)        -- highlight, logo, tab line
  C.accent  = A(mix(ac, 0x000000, T.light and 0.15 or 0.38))      -- button background
  C.accentH = A(mix(ac, 0x000000, T.light and 0.05 or 0.25))
  C.accentA = A(mix(ac, 0x000000, T.light and 0.25 or 0.45))
  C.accentT = A(T.light and 0xFFFFFF or mix(ac, 0xFFFFFF, 0.88))  -- text on buttons
  C.light   = A(T.light and mix(ac, 0x000000, 0.3) or mix(ac, 0xFFFFFF, 0.55))
  C.badge   = A(mix(ac, 0x000000, 0.7))
  C.darkTeal = A(mix(ac, 0x000000, 0.4))
  C.warn    = 0xD9773AFF
  C.warnH   = 0xE88A50FF
  C.ok      = A(T.light and 0x2E8B57 or 0x6FC59B)
  C.bypass  = A(T.light and 0xD4A21E or 0xE8C14A)
  C.bypassH = A(T.light and 0xE0B23A or 0xF2D26B)
  C.fade    = A(T.panel, 0xB0)
  C.edge    = T.light and A(0x1A2B28) or 0   -- outline of fields/buttons (Light theme only): dark, like the ink
  C.ghost   = A(T.tabOn, 0xD8)
  -- gummy look: dark ink outlines + hard shadow, paper-white stickers, aqua for the active things
  C.ink     = A(T.light and 0x1A2B28 or 0x04120F)
  C.paper   = A(T.light and 0xFFFFFF or mix(ac, 0xFFFFFF, 0.94))
  C.paperH  = A(T.light and 0xE6F4F1 or mix(ac, 0xFFFFFF, 0.80))
  C.paperT  = A(0x0B2B25)                                      -- text on paper
  C.paperD  = A(0x4A6B64)                                      -- small text on paper
  C.inkT    = A(0x04201B)                                      -- text on aqua
  C.white   = A(0xFFFFFF)
  C.pink, C.yellow, C.lilac, C.mint = A(0xFF9EC4), A(0xFFD966), A(0xB9A6FF), A(0x8FF2DF)
  C.chipY   = A(0xFFD966)
  C.track   = A(T.light and 0x77837F or T.ctrl)                 -- empty part of sliders / switches (white lettering on top)
  C.selCard = A(mix(ac, T.panel, 0.78))                        -- selected plugin card
  -- plugin switched off: no colour at all
  C.offNum, C.offNumT, C.offLed, C.offName, C.offTag = A(0x2A302F), A(0x5D6968), A(0x4A5453), A(0x6F7B7A), A(0x5D6968)
end
applyTheme()

---------------------------------------------------------------------------
-- Fonts: Segoe UI by default; the list shows only the fonts installed on this computer
-- created at a few scale steps so the whole UI can grow with the window
---------------------------------------------------------------------------
-- one scan of the font folders: file names in lower case, without spaces / - / _
FONT_FILES = nil
function fontFiles()
  if FONT_FILES then return FONT_FILES end
  FONT_FILES = {}
  local dirs
  if r.GetOS():find("Win") then
    local win = os.getenv("WINDIR") or "C:\\Windows"
    local lad = os.getenv("LOCALAPPDATA") or ""
    dirs = { win .. "\\Fonts", lad .. "\\Microsoft\\Windows\\Fonts" }
  else
    local home = os.getenv("HOME") or ""
    dirs = { home .. "/Library/Fonts", "/Library/Fonts", "/System/Library/Fonts",
             "/System/Library/Fonts/Supplemental", home .. "/.local/share/fonts", "/usr/share/fonts" }
  end
  for _, d in ipairs(dirs) do
    local i = 0
    while true do
      local f = r.EnumerateFiles(d, i)
      if not f then break end
      FONT_FILES[#FONT_FILES + 1] = { key = (f:lower():gsub("[%s_%-]", "")), path = d .. SEP .. f }
      i = i + 1
    end
  end
  return FONT_FILES
end
-- first font file whose name matches a Lua pattern
function fontInstalled(pattern)
  for _, e in ipairs(fontFiles()) do
    if e.key:find(pattern) then return e.key, e.path end
  end
end

-- vertical metrics of a .ttf / .otf / .ttc (first face): ascender, descender, cap height
-- (used to put the capitals of any font exactly on the centre line of a box)
function readFontMetrics(path)
  if not path then return nil end
  local f = io.open(path, "rb")
  if not f then return nil end
  local function rd(off, n) f:seek("set", off); return f:read(n) end
  local ok, res = pcall(function()
    local base = 0
    if rd(0, 4) == "ttcf" then base = string.unpack(">I4", rd(12, 4)) end
    local numTables = string.unpack(">I2", rd(base + 4, 2))
    local dir = rd(base + 12, numTables * 16)
    local T = {}
    for i = 0, numTables - 1 do
      local tag, _, off = string.unpack(">c4I4I4", dir, i * 16 + 1)
      T[tag] = off
    end
    if not (T.head and T.hhea) then return nil end
    local upm = string.unpack(">I2", rd(T.head + 18, 2))
    local asc, desc = string.unpack(">i2i2", rd(T.hhea + 4, 4))
    local cap
    if T["OS/2"] then
      local ver = string.unpack(">I2", rd(T["OS/2"], 2))
      if asc == 0 and desc == 0 then asc, desc = string.unpack(">i2i2", rd(T["OS/2"] + 68, 4)) end
      if ver >= 2 then cap = string.unpack(">i2", rd(T["OS/2"] + 88, 2)) end
    end
    if not cap or cap <= 0 then cap = math.floor(upm * 0.7) end
    if asc - desc <= 0 then return nil end
    return { asc = asc, desc = desc, cap = cap, upm = upm }
  end)
  f:close()
  if ok then return res end
end

IS_WIN = r.GetOS():find("Win")

-- Avenir (the default): find the family name that is really installed
AVENIR, AVENIR_PATH = nil, nil
if IS_MAC then
  AVENIR = "Avenir Next"
  AVENIR_PATH = select(2, fontInstalled("^avenirnext")) or select(2, fontInstalled("^avenir"))
else
  local f, fp = fontInstalled("^avenir")
  AVENIR_PATH = fp
  if f then
    if f:find("^avenirnextltpro") then AVENIR = "Avenir Next LT Pro"
    elseif f:find("^avenirltstd") then AVENIR = "Avenir LT Std"
    elseif f:find("^avenirltpro") then AVENIR = "Avenir LT Pro"
    elseif f:find("^avenirnext") then AVENIR = "Avenir Next"
    else AVENIR = "Avenir" end
  end
end
-- Fredoka travels with the script (BeaRender/fonts, SIL Open Font License): the look no longer depends on what is installed
BUNDLE = nil
do
  local _, spath = r.get_action_context()
  local sdir = (spath or ""):match("^(.*[/\\])") or ""
  local fdir = sdir .. "BeaRender" .. SEP .. "fonts" .. SEP
  if r.file_exists(fdir .. "Fredoka-Regular.ttf") and r.file_exists(fdir .. "Fredoka-Bold.ttf") and ImGui.CreateFontFromFile then
    BUNDLE = { reg = fdir .. "Fredoka-Regular.ttf", bold = fdir .. "Fredoka-Bold.ttf" }
  end
end
SYSTEM_FONT = IS_WIN and "Segoe UI" or (IS_MAC and "Helvetica Neue" or "sans-serif")
SYSTEM_PATH = select(2, fontInstalled(IS_WIN and "^segoeui%." or "^helveticaneue"))
-- the rounded look is made for Fredoka: used as the default when it is installed
DEFAULT_LABEL = IS_WIN and "Segoe UI" or SYSTEM_FONT
do
  local fk, fp = fontInstalled("^fredoka")
  if BUNDLE then SYSTEM_FONT, SYSTEM_PATH, DEFAULT_LABEL = "Fredoka", BUNDLE.reg, "Fredoka"
  elseif fk then SYSTEM_FONT, SYSTEM_PATH, DEFAULT_LABEL = "Fredoka", fp, "Fredoka" end
end

-- the most used UI fonts; only the ones installed on this computer are listed
-- { label, family name, file-name pattern (nil = always there on that system) }
FONT_CANDIDATES = {
  { "Segoe UI",       "Segoe UI",       "^segoeui%." },
  { "M PLUS Rounded 1c", "M PLUS Rounded 1c", "^mplusrounded" },
  { "Baloo 2",        "Baloo 2",        "^baloo2" },
  { "Helvetica Neue", "Helvetica Neue", "^helveticaneue" },
  { "Helvetica",      "Helvetica",      "^helvetica%." },
  { "Arial",          "Arial",          "^arial%." },
  { "Inter",          "Inter",          "^inter[rbvm%.]" },
  { "Roboto",         "Roboto",         "^roboto[rbvm%.]" },
  { "Open Sans",      "Open Sans",      "^opensans" },
  { "Lato",           "Lato",           "^lato" },
  { "Montserrat",     "Montserrat",     "^montserrat" },
  { "Calibri",        "Calibri",        "^calibri%." },
  { "Verdana",        "Verdana",        "^verdana%." },
  { "Tahoma",         "Tahoma",         "^tahoma%." },
  { "Futura",         "Futura",         "^futura" },
  { "Inclusive Sans", "Inclusive Sans", "^inclusivesans" },
}
-- { label, family, saved name, font file (for the metrics) }
-- default: Segoe UI (on macOS, where it does not exist, Helvetica Neue)
FONT_CHOICES = {
  { DEFAULT_LABEL, SYSTEM_FONT, "default", SYSTEM_PATH },
}
if AVENIR then FONT_CHOICES[#FONT_CHOICES + 1] = { "Avenir", AVENIR, "avenir", AVENIR_PATH } end
for _, c in ipairs(FONT_CANDIDATES) do
  local key, path = fontInstalled(c[3])
  if key and c[2] ~= SYSTEM_FONT then FONT_CHOICES[#FONT_CHOICES + 1] = { c[1], c[2], c[2], path } end
end
-- the choice is saved by name, so it survives fonts being added or removed
cfg.fontName = r.GetExtState(SECTION, "fontName")
-- 1.2.11: Segoe UI becomes the default (also for whoever had the old Avenir default)
if cfg.fontName == "" or r.GetExtState(SECTION, "fontDefault2") ~= "1" then
  cfg.fontName = "default"
  r.SetExtState(SECTION, "fontDefault2", "1", true)
end
function fontIndex()
  for k, f in ipairs(FONT_CHOICES) do if f[3] == cfg.fontName then return k end end
  return 1
end
FONT = FONT_CHOICES[fontIndex()][2]
-- metrics of the font in use (nil = unknown: a measured average is used)
FM = readFontMetrics(FONT_CHOICES[fontIndex()][4])
FS = 13  -- base text size (fixed)

STEPS = { 0.75, 1.0, 1.25, 1.5, 2.0 }      -- shown as 75 % (compact), 100 % (the normal size), 125 %, 150 %, 200 %; the saved numbers 1..5 are the same as before
-- ReaImGui 0.10: a font is created once (regular + bold) and drawn at any size given to
-- PushFont, rasterised exactly at that size. A text style = font + size in px.
-- faces are created once per family and kept (never detached): switching back to a font
-- reuses it, and no font object is ever freed while ReaImGui may still use it
FACE_CACHE = {}
function makeFaces(family)
  if FACE_CACHE[family] then return FACE_CACHE[family] end
  local reg, bold
  if BUNDLE and family == "Fredoka" then
    local ok1, a = pcall(ImGui.CreateFontFromFile, BUNDLE.reg, 0, ImGui.FontFlags_None)
    local ok2, b = pcall(ImGui.CreateFontFromFile, BUNDLE.bold, 0, ImGui.FontFlags_None)
    if ok1 and ok2 and a and b then reg, bold = a, b end
  end
  reg = reg or ImGui.CreateFont(family, ImGui.FontFlags_None)
  bold = bold or ImGui.CreateFont(family, ImGui.FontFlags_Bold)
  ImGui.Attach(ctx, reg)
  ImGui.Attach(ctx, bold)
  FACE_CACHE[family] = { reg = reg, bold = bold }
  return FACE_CACHE[family]
end
FONT_FACES = makeFaces(FONT)
-- text styles for a zoom factor (sizes rounded to whole pixels: crisp and predictable)
function styles(sc)
  local function st(size, bold) return { font = bold and FONT_FACES.bold or FONT_FACES.reg, size = math.max(8, math.floor(size * sc + 0.5)) } end
  local function sz(n, bold) return st(n, bold ~= false) end   -- exact Lab sizes (13 px base)
  return { normal = st(FS), bold = st(FS, true), title = st(FS + 2, true),
           small = st(FS - 2, true), big = st(FS + 1, true), cta = st(FS + 3, true),
           s9 = sz(9), s10 = sz(10), s11 = sz(11), s12 = sz(12), s13 = sz(13), s14 = sz(14), s15 = sz(15),
           s17 = sz(17), s20 = sz(20), s26 = sz(26) }
end
-- PushFont accepts a style table everywhere in the script
do
  local rawPushFont = ImGui.PushFont
  ImGui.PushFont = function(c, f, size)
    if type(f) == "table" then return rawPushFont(c, f.font, f.size) end
    return rawPushFont(c, f, size or 0)
  end
end

-- custom scrollbars in the script's style: a slim rounded thumb that lights up on hover and drag.
-- Every child window loses the native bar (NoScrollbar) and gets this one just before EndChild.
SB = { drag = nil, has = {}, stack = {} }
-- room to leave on the right of the rows while the list in front of us scrolls (the bar sits there)
function sbRoom()
  local id = SB.stack[#SB.stack]
  return (id and SB.has[id]) and snap(px(15)) or 0          -- only while the bar is there: otherwise the rows reach the same distance from the edge as on the left
end
local function drawScrollbar(id)
  if type(id) == "string" and id:sub(1, 6) == "##body" then SB.has[id] = false; return end   -- the whole body never shows a bar (it still scrolls with the wheel)
  local smax = ImGui.GetScrollMaxY(ctx)
  SB.has[id] = (smax and smax > 0.5) or false
  if not smax or smax <= 0.5 then return end
  local sy = ImGui.GetScrollY(ctx)
  local wx, wy = ImGui.GetWindowPos(ctx)
  local ww, wh = ImGui.GetWindowSize(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  local tw = snap(px(5))
  local padX = ImGui.GetCursorStartPos(ctx)
  local x = wx + ww - snap(px(10))                      -- the bar sits at the right; the rows end well before it (15 px of room)
  local top, bot = wy + snap(px(10)), wy + wh - snap(px(10))
  local trackH = bot - top
  if trackH < px(20) then return end
  local thumbH = math.max(snap(px(28)), trackH * wh / (wh + smax))
  thumbH = math.min(thumbH, trackH)
  local room = trackH - thumbH
  local ty = top + room * (sy / smax)
  local mx, my = ImGui.GetMousePos(ctx)
  -- an invisible item over the bar: the bar owns the click (the window is not dragged along) and the drag
  ImGui.SetCursorScreenPos(ctx, x - px(5), top)
  ImGui.InvisibleButton(ctx, "##sbgrab" .. tostring(id), tw + px(10), trackH)
  local hov, act = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  local onThumb = hov and my >= ty and my <= ty + thumbH
  if ImGui.IsItemActivated(ctx) then
    if not onThumb and room > 0 then              -- a click on the track: the thumb jumps there
      SB.off = thumbH / 2
    else
      SB.off = my - ty
    end
  end
  if act and room > 0 then
    ImGui.SetScrollY(ctx, math.max(0, math.min(smax, (my - SB.off - top) / room * smax)))
    SB.drag = id
  elseif SB.drag == id then
    SB.drag = nil
  end
  local col = (SB.drag == id) and C.line or (onThumb and C.knobH or C.border)
  ImGui.DrawList_AddRectFilled(dl, x, top, x + tw, bot, C.fade, tw / 2)          -- faint track
  ImGui.DrawList_AddRectFilled(dl, x, ty, x + tw, ty + thumbH, col, tw / 2)
end
do
  local rawBegin, rawEnd = ImGui.BeginChild, ImGui.EndChild
  local stack = {}
  ImGui.BeginChild = function(c, id, w, h, cf, wf)
    local vis = rawBegin(c, id, w, h, cf or 0, (wf or 0) | ImGui.WindowFlags_NoScrollbar)
    if vis then stack[#stack + 1] = id; SB.stack[#SB.stack + 1] = id end
    return vis
  end
  ImGui.EndChild = function(c)
    local id = table.remove(stack)
    if id then drawScrollbar(id); table.remove(SB.stack) end
    return rawEnd(c)
  end
end

-- custom logo: a square PNG named GBFR_BeaRender_logo.png next to this script
LOGO = nil
do
  local _, path = r.get_action_context()
  local dir = (path or ""):match("^(.*[/\\])") or ""
  local file = dir .. "GBFR_BeaRender_logo.png"
  if not r.file_exists(file) then file = dir .. "GBFR_AudioSuite_logo.png" end
  if r.file_exists(file) then
    local ok, img = pcall(ImGui.CreateImage, file)
    if ok and img then LOGO = img; ImGui.Attach(ctx, img) end
  end
end

---------------------------------------------------------------------------
-- UI state
---------------------------------------------------------------------------
U = {
  si = 2, S = STEPS[2], F = styles(STEPS[2]),            -- STEPS[2] = 1.0: the size Auto starts with, then follows the window
  tab = 1, wantTab = nil, focusSearch = false,
  search = "", matches = {},
  dockReq = nil, open = true,
  hoverList = false, hoverChains = false,
  contentH = nil,
}

-- fixed zoom: start already at that size, so the saved window size is not multiplied again at every start
if cfg.zoom >= 1 and cfg.zoom <= #STEPS then
  U.si, U.S = cfg.zoom, STEPS[cfg.zoom]
  U.F = styles(U.S)
end

function px(v) return v * U.S end

function snap(v) return math.floor(v + 0.5) end
-- 1 px outline for hand-drawn controls (only when the theme asks for it)
function edge(dl, x1, y1, x2, y2, rr, flags)
  if C.edge and C.edge ~= 0 then
    ImGui.DrawList_AddRect(dl, x1 + 0.5, y1 + 0.5, x2 - 0.5, y2 - 0.5, C.edge, rr, flags or ImGui.DrawFlags_None, 1)
  end
end
-- separator: the 1 px vertical line between groups; same look everywhere, height from Settings
function separator(dl, x, midY)
  local h = snap(px(cfg.sepH))
  local y = snap(midY - h / 2)
  ImGui.DrawList_AddRectFilled(dl, snap(x), y, snap(x) + 1, y + h, C.hover)
end
-- Text placement from the real font metrics (model checked on screenshots: fields centred
-- within half a pixel). Line height = ascender - descender, baseline at top + ceil(ascender).
-- ascPx: baseline offset from the top of the line; capPx: height of the capitals.
-- CALIBRATION (Settings > Calibrate): the script measures on screen, for every text size it
-- uses, where the capitals really are (baseline and height). Measured values replace the
-- computed ones, so the centring is exact on this computer, with this font and zoom.
CAL = {}                                  -- ["lineH"] = { asc = px, cap = px }
HAS_JS = (r.JS_GDI_GetScreenDC and r.JS_LICE_CreateBitmap and r.JS_GDI_Blit and r.JS_LICE_GetPixel) and true or false
startCalibration = nil                   -- defined with the calibration code (main_loop)
function calKey(lineH) return string.format("%.2f", lineH) end
function calSection() return "cal_" .. (FONT or "") end
function loadCal()
  CAL = {}
  local sv = r.GetExtState(SECTION, calSection())
  for k, a, c in sv:gmatch("([%d%.]+)=([%d%.%-]+),([%d%.%-]+)") do
    CAL[k] = { asc = tonumber(a), cap = tonumber(c) }
  end
end
function saveCal()
  local t = {}
  for k, v in pairs(CAL) do t[#t + 1] = string.format("%s=%.3f,%.3f", k, v.asc, v.cap) end
  r.SetExtState(SECTION, calSection(), table.concat(t, ";"), true)
end
loadCal()

function ascPx(lineH)
  local c = CAL[calKey(lineH)]
  if c then return c.asc end
  if FM then return math.ceil(FM.asc * lineH / (FM.asc - FM.desc) - 0.001) end
  return math.floor(lineH * 0.8 + 0.5)
end
function capPx(lineH)
  local c = CAL[calKey(lineH)]
  if c then return c.cap end
  if FM then return math.floor(FM.cap * lineH / (FM.asc - FM.desc) + 0.5) end
  return math.floor(lineH * 0.5 + 0.5)
end

-- alignment guides (Settings > Show alignment guides): magenta line on the centre of every
-- box, cyan lines on the top and bottom of the capitals of its text, like a design tool
GUIDE_BOX, GUIDE_CAP = 0xFF00FFFF, 0x00E5FFFF
-- guides stay inside their box (away from rounded corners) and only span the text
function guideBox(dl, x, y, w, h)
  if cfg.guides ~= 1 then return end
  local m = y + h / 2
  local inset = math.min(h / 2, px(8))
  ImGui.DrawList_AddLine(dl, x + inset, m, x + w - inset, m, GUIDE_BOX, 1)
end
function guideCaps(dl, x, top, w, lineH)
  if cfg.guides ~= 1 then return end
  local base = top + ascPx(lineH)
  local capTop = base - capPx(lineH)
  ImGui.DrawList_AddLine(dl, x, capTop + 0.5, x + w, capTop + 0.5, GUIDE_CAP, 1)
  ImGui.DrawList_AddLine(dl, x, base - 0.5, x + w, base - 0.5, GUIDE_CAP, 1)
end
-- y for a text line so its capitals are centred on "mid" (any font, any size)
function textTop(mid, lineH)
  return math.floor(mid - (ascPx(lineH) - capPx(lineH) / 2) + 0.5)
end
-- y for a text line whose baseline must sit on "base" (small text next to bigger text)
function topForBaseline(base, lineH) return base - ascPx(lineH) end

-- text centred in a box (horizontally by its width, vertically on the capitals)
-- text with a dark outline (comic lettering): 8 copies in ink around the real text
OUT8 = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
function inkText(dl, x, y, col, str)
  local s = math.max(1, snap(px(1)))
  for _, d in ipairs(OUT8) do ImGui.DrawList_AddText(dl, x + d[1] * s, y + d[2] * s, C.ink, str) end
  ImGui.DrawList_AddText(dl, x, y, col, str)
end
-- letter-spaced text (CSS letter-spacing): width of the string and the drawing, current font
function spacedWidth(str, sp)
  local w, n = 0, 0
  for ch in str:gmatch(".") do w = w + ImGui.CalcTextSize(ctx, ch) + sp; n = n + 1 end
  return w - (n > 0 and sp or 0)
end
function spacedText(dl, x, y, col, str, sp, ink)
  local d = (type(ink) == "number" and ink) or (ink == "heavy" and px(2.2)) or (ink == "mid" and math.max(1.6, px(1.9))) or nil
  if d then
    -- thick outline: every outline first, then every fill (a letter never covers its neighbour).
    -- Letters sit on whole pixels and the outline is a solid disc of whole-pixel offsets: crisp and even, no blur / shadow
    local D = math.max(2, snap(d))
    local offs = {}
    for dx = -D, D do
      for dy = -D, D do
        if dx * dx + dy * dy <= D * D + 1 then offs[#offs + 1] = { dx, dy } end
      end
    end
    local y0 = math.floor(y + 0.5)
    local pos, xx = {}, x
    for ch in str:gmatch(".") do
      pos[#pos + 1] = { ch, math.floor(xx + 0.5) }
      xx = xx + ImGui.CalcTextSize(ctx, ch) + sp
    end
    for _, p in ipairs(pos) do
      for _, o in ipairs(offs) do ImGui.DrawList_AddText(dl, p[2] + o[1], y0 + o[2], C.ink, p[1]) end
    end
    for _, p in ipairs(pos) do ImGui.DrawList_AddText(dl, p[2], y0, col, p[1]) end
    return
  end
  for ch in str:gmatch(".") do
    if ink then inkText(dl, x, y, col, ch) else ImGui.DrawList_AddText(dl, x, y, col, ch) end
    x = x + ImGui.CalcTextSize(ctx, ch) + sp
  end
end
-- heavy outline (Lab: text-stroke 5 px on RENDER): 16 directions at distance d
function inkTextHeavy(dl, x, y, col, str, d)
  local n = (d > 1.6) and 24 or 16                       -- more directions on a thick outline: it stays even all around
  for k = 0, n - 1 do
    local a = math.pi * 2 * k / n
    ImGui.DrawList_AddText(dl, x + d * math.cos(a), y + d * math.sin(a), C.ink, str)
  end
  ImGui.DrawList_AddText(dl, x, y, col, str)
end
function boxText(dl, x, y, w, h, col, str, font, stroke)
  if font then ImGui.PushFont(ctx, font) end
  local tw, th = ImGui.CalcTextSize(ctx, str)
  local tx, ty = math.floor(x + (w - tw) / 2 + 0.5), textTop(y + h / 2, th)
  if stroke then inkText(dl, tx, ty, col, str) else ImGui.DrawList_AddText(dl, tx, ty, col, str) end
  guideBox(dl, x, y, w, h)
  guideCaps(dl, tx, ty, tw, th)
  if font then ImGui.PopFont(ctx) end
end
-- label next to a frame (field, dropdown): same centre line as the text inside the frame
function frameText(str, col, font)
  if font then ImGui.PushFont(ctx, font) end
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local h = ImGui.GetFrameHeight(ctx)
  local tw, th = ImGui.CalcTextSize(ctx, str)
  ImGui.DrawList_AddText(ImGui.GetWindowDrawList(ctx), math.floor(x + 0.5), textTop(y + h / 2, th), col, str)
  ImGui.Dummy(ctx, tw, h)
  if font then ImGui.PopFont(ctx) end
end
---------------------------------------------------------------------------
-- Gummy look: every control is a rounded shape with a dark outline and a hard shadow below.
-- state: 0 rest, 1 hover (the shape rises 2 px), 2 pressed (it sinks onto its shadow)
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Motion: springs (hover lift, gear turn, dice pop...) and click sparkles
---------------------------------------------------------------------------
SPR = {}
SPR_FRAME = 0
-- spring toward "target"; returns the current value (a little overshoot = the bouncy feel of the Lab)
function spring(key, target, k, c)
  local now = r.time_precise()
  local s = SPR[key]
  if not s then s = { v = target, vel = 0, t = now, f = SPR_FRAME }; SPR[key] = s; return target end
  if s.f ~= SPR_FRAME then                       -- once per frame, whoever asks
    local dt = math.min(0.05, now - s.t)
    local k_, c_ = k or 520, c or 24
    local n = math.max(1, math.ceil(dt / 0.008))
    for _ = 1, n do
      s.vel = s.vel + (target - s.v) * k_ * (dt / n) - s.vel * c_ * (dt / n)
      s.v = s.v + s.vel * (dt / n)
    end
    s.t, s.f = now, SPR_FRAME
  end
  s.tgt = target
  return s.v
end
function springBusy()                            -- any spring still moving? (keeps nothing else waiting)
  for _, s in pairs(SPR) do if math.abs(s.vel) > 0.01 or math.abs((s.tgt or s.v) - s.v) > 0.002 then return true end end
  return false
end
function springPrune()
  SPR_FRAME = SPR_FRAME + 1
  if SPR_FRAME % 600 == 0 then
    for k, s in pairs(SPR) do if SPR_FRAME - s.f > 300 then SPR[k] = nil end end
  end
end

SPK = {}
-- 4-point star / cross / dot / diamond, flying out and fading
function spawnSparks(x, y, n, big, spread)
  local now = r.time_precise()
  local cols = { C.yellow or 0xFFD966FF, C.pink or 0xFF9EC4FF, C.line, C.lilac, 0xFFFFFFFF }
  for i = 1, n do
    local a = math.random() * math.pi * 2
    local d = (big and 50 or 22) + math.random() * (big and 60 or 20)
    SPK[#SPK + 1] = { x = x, y = y, dx = math.cos(a) * d * U.S, dy = math.sin(a) * d * U.S, t0 = now,
                      life = 0.52 + math.random() * 0.3, kind = (i - 1) % 4, col = cols[(i - 1) % #cols + 1],
                      size = (big and 8 + math.random() * 10 or 6 + math.random() * 5) * U.S, rot = (math.random() - 0.5) * 3.5 }
  end
end
-- bursts spread over a rectangle (the Render button), three waves
function renderBurst(x, y, w, h)
  local now = r.time_precise()
  for k = 0, 2 do U.bursts = U.bursts or {}; U.bursts[#U.bursts + 1] = { t = now + k * 0.14, x = x, y = y, w = w, h = h } end
end
function drawSparks()
  local now = r.time_precise()
  if U.bursts then
    for i = #U.bursts, 1, -1 do
      local b = U.bursts[i]
      if now >= b.t then
        spawnSparks(b.x + math.random() * b.w, b.y + b.h / 2, 8, true)
        table.remove(U.bursts, i)
      end
    end
  end
  if #SPK == 0 then return end
  local dl = ImGui.GetForegroundDrawList(ctx)
  for i = #SPK, 1, -1 do
    local p = SPK[i]
    local k = (now - p.t0) / p.life
    if k >= 1 then table.remove(SPK, i)
    else
      local e = 1 - (1 - k) ^ 3
      local cx, cy = p.x + p.dx * e, p.y + p.dy * e
      local alpha = math.floor(255 * (1 - k * k))
      local col = (p.col & 0xFFFFFF00) | alpha
      local sz = p.size * (0.4 + 0.8 * math.sin(math.min(1, k * 1.6) * math.pi / 2))
      local ang = p.rot * k
      local ca, sa = math.cos(ang), math.sin(ang)
      local function P(u, v) return cx + u * ca - v * sa, cy + u * sa + v * ca end
      if p.kind == 0 or p.kind == 1 then          -- four-point star: two thin crossed diamonds
        local t = sz * 0.22
        local x1, y1 = P(0, -sz); local x2, y2 = P(t, 0); local x3, y3 = P(0, sz); local x4, y4 = P(-t, 0)
        ImGui.DrawList_AddQuadFilled(dl, x1, y1, x2, y2, x3, y3, x4, y4, col)
        x1, y1 = P(-sz, 0); x2, y2 = P(0, -t); x3, y3 = P(sz, 0); x4, y4 = P(0, t)
        ImGui.DrawList_AddQuadFilled(dl, x1, y1, x2, y2, x3, y3, x4, y4, col)
      elseif p.kind == 2 then                      -- dot
        ImGui.DrawList_AddCircleFilled(dl, cx, cy, sz * 0.28, col, 12)
      else                                         -- diamond
        local x1, y1 = P(0, -sz * 0.5); local x2, y2 = P(sz * 0.5, 0); local x3, y3 = P(0, sz * 0.5); local x4, y4 = P(-sz * 0.5, 0)
        ImGui.DrawList_AddQuadFilled(dl, x1, y1, x2, y2, x3, y3, x4, y4, col)
      end
    end
  end
end

function gummy(dl, x, y, w, h, rr, fill, state, o)
  o = o or {}
  local t = o.line or math.max(2, snap(px(2)))
  local sh = (o.sh ~= nil) and o.sh or snap(px(3))
  -- the body glides between rest / lifted / pressed (spring), instead of jumping
  local lift = snap(px(2))
  local v = spring(string.format("g%.0f,%.0f,%.0f,%.0f", x, y, w, h), (state == 1) and 1 or ((state == 2) and 2 or 0), 560, 26)
  local by
  if v <= 1 then by = y - lift * v else by = y - lift + (lift + sh) * (v - 1) end
  by = math.floor(by * 2 + 0.5) / 2
  if sh > 0 then ImGui.DrawList_AddRectFilled(dl, x, y + sh, x + w, y + h + sh, C.ink, rr) end
  ImGui.DrawList_AddRectFilled(dl, x, by, x + w, by + h, fill, rr)
  if o.hi then   -- thin highlight under the top edge
    local hx = rr * 0.7
    ImGui.DrawList_AddRectFilled(dl, x + hx, by + t + snap(px(1.5)), x + w - hx, by + t + snap(px(3)), 0xFFFFFF3C, px(1.5))
  end
  ImGui.DrawList_AddRect(dl, x + t / 2, by + t / 2, x + w - t / 2, by + h - t / 2, o.ink or C.ink, rr, ImGui.DrawFlags_None, t)
  return by
end

-- stadium pill drawn rotated / scaled around its centre (the open tab: Lab "rotate(-2.5deg) scale(1.05)")
function tiltPill(dl, x, y, w, h, ang, scl, fill, lift)
  local cx, cy = x + w / 2, y + h / 2 - (lift or 0)
  local hw, hh = w / 2 * scl, h / 2 * scl
  local rr = hh
  local ca, sa = math.cos(ang), math.sin(ang)
  local base = {}
  local function arc(ax, ay, a0, a1)
    for k = 0, 8 do
      local a = a0 + (a1 - a0) * k / 8
      base[#base + 1] = { ax + rr * math.cos(a), ay + rr * math.sin(a) }
    end
  end
  arc(hw - rr, 0, -math.pi / 2, math.pi / 2)
  arc(-(hw - rr), 0, math.pi / 2, math.pi * 1.5)
  local t = math.max(2, snap(px(2)))
  local sh = snap(px(3))
  local function path(dy)
    for _, q in ipairs(base) do
      ImGui.DrawList_PathLineTo(dl, cx + q[1] * ca - q[2] * sa, cy + dy + q[1] * sa + q[2] * ca)
    end
  end
  path(sh); ImGui.DrawList_PathFillConvex(dl, C.ink)
  path(0);  ImGui.DrawList_PathFillConvex(dl, fill)
  path(0);  ImGui.DrawList_PathStroke(dl, C.ink, ImGui.DrawFlags_Closed, t)
end

-- filled polygon (star-shaped around ox,oy) with an ink outline: triangle fan + closed stroke
function polyShape(dl, pts, fill, stroke, thick, ox, oy)
  local n = #pts
  if fill then
    for i = 1, n do
      local a, b = pts[i], pts[i % n + 1]
      ImGui.DrawList_AddTriangleFilled(dl, ox, oy, a[1], a[2], b[1], b[2], fill)
    end
  end
  if stroke then
    for i = 1, n do ImGui.DrawList_PathLineTo(dl, pts[i][1], pts[i][2]) end
    ImGui.DrawList_PathStroke(dl, stroke, ImGui.DrawFlags_Closed, thick or 2)
  end
end

-- map points given in a 0..100 box to the screen (centre cx,cy, size px, rotation, scale)
function boxPts(list, cx, cy, size, ang, scl)
  local ca, sa, out = math.cos(ang), math.sin(ang), {}
  for i, q in ipairs(list) do
    local x, y = (q[1] - 50) / 100 * size * scl, (q[2] - 50) / 100 * size * scl
    out[i] = { cx + x * ca - y * sa, cy + x * sa + y * ca }
  end
  return out
end

-- dashed outline of a rounded rectangle (rr = half the size gives a circle)
function dashedRRect(dl, x, y, w, h, rr, col, t, dash, gap)
  rr = math.max(1, math.min(rr, w / 2, h / 2))
  local pts = {}
  local function arc(cx, cy, a0, a1)
    for k = 0, 6 do
      local a = a0 + (a1 - a0) * k / 6
      pts[#pts + 1] = { cx + rr * math.cos(a), cy + rr * math.sin(a) }
    end
  end
  arc(x + w - rr, y + rr, -math.pi / 2, 0)
  arc(x + w - rr, y + h - rr, 0, math.pi / 2)
  arc(x + rr, y + h - rr, math.pi / 2, math.pi)
  arc(x + rr, y + rr, math.pi, math.pi * 1.5)
  pts[#pts + 1] = pts[1]
  local on, rem = true, dash
  for k = 1, #pts - 1 do
    local a, b = pts[k], pts[k + 1]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local len = math.sqrt(dx * dx + dy * dy)
    local pos = 0
    while pos < len - 0.001 do
      local step = math.min(rem, len - pos)
      if on then
        ImGui.DrawList_AddLine(dl, a[1] + dx * pos / len, a[2] + dy * pos / len,
                               a[1] + dx * (pos + step) / len, a[2] + dy * (pos + step) / len, col, t)
      end
      pos = pos + step
      rem = rem - step
      if rem <= 0.001 then on = not on; rem = on and dash or gap end
    end
  end
end

-- the symbol of a medal, centred on (cx, cy); R = radius of the medal. `big` enlarges it (the symbols are drawn to
-- fill the disc like the Lab's glyphs)
function medalIcon(dl, cx, cy, R, kind, big)
  local k, ink = R * (big or 1), C.ink
  local OPT = { play = { -0.09, 0 }, note = { -0.05, -0.035 } }     -- optical centre of each symbol (units of k)
  local o = OPT[kind]
  if o then cx, cy = cx + o[1] * k, cy + o[2] * k end
  local lw = math.max(1.6, px(1.9) * (big and big * 0.9 or 1))
  local function line(x1, y1, x2, y2) ImGui.DrawList_AddLine(dl, cx + x1 * k, cy + y1 * k, cx + x2 * k, cy + y2 * k, ink, lw) end
  local function tri(x1, y1, x2, y2, x3, y3)
    ImGui.DrawList_AddTriangleFilled(dl, cx + x1 * k, cy + y1 * k, cx + x2 * k, cy + y2 * k, cx + x3 * k, cy + y3 * k, ink)
  end
  if kind == "play" then
    tri(-0.22, -0.44, -0.22, 0.44, 0.48, 0)                 -- slightly right of its box centre, so it looks centred
  elseif kind == "swap" then
    line(-0.46, -0.24, 0.2, -0.24); tri(0.16, -0.5, 0.16, 0.02, 0.5, -0.24)
    line(0.46, 0.24, -0.2, 0.24);   tri(-0.16, 0.5, -0.16, -0.02, -0.5, 0.24)
  elseif kind == "note" then
    -- beamed eighth note: head, stem and a flag, as bold as the other symbols
    ImGui.DrawList_AddCircleFilled(dl, cx - 0.17 * k, cy + 0.34 * k, 0.27 * k, ink, 16)
    line(0.08, 0.30, 0.08, -0.50)
    ImGui.DrawList_AddTriangleFilled(dl, cx + 0.04 * k, cy - 0.54 * k, cx + 0.54 * k, cy - 0.20 * k, cx + 0.04 * k, cy - 0.12 * k, ink)
  elseif kind == "pen" then
    -- pencil: body, sharpened tip and a cap, drawn on the diagonal
    local nx, ny = 0.106, 0.106
    local function quad(x1, y1, x2, y2, x3, y3, x4, y4)
      ImGui.DrawList_AddQuadFilled(dl, cx + x1 * k, cy + y1 * k, cx + x2 * k, cy + y2 * k, cx + x3 * k, cy + y3 * k, cx + x4 * k, cy + y4 * k, ink)
    end
    quad(0.40 + nx, -0.40 + ny, 0.40 - nx, -0.40 - ny, -0.16 - nx, 0.16 - ny, -0.16 + nx, 0.16 + ny)
    tri(-0.16 + nx * 1.0, 0.16 + ny * 1.0, -0.16 - nx * 1.0, 0.16 - ny * 1.0, -0.50, 0.50)
  elseif kind == "target" then
    ImGui.DrawList_AddCircle(dl, cx, cy, 0.5 * k, ink, 24, lw)
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, 0.2 * k, ink, 16)
  elseif kind == "arrow" then
    line(-0.5, 0, 0.2, 0); tri(0.08, -0.4, 0.08, 0.4, 0.52, 0)
  elseif kind == "half" then
    -- circle with the left half filled: one channel out of two
    ImGui.DrawList_AddCircle(dl, cx, cy, 0.5 * k, ink, 24, lw)
    ImGui.DrawList_PathArcTo(dl, cx, cy, 0.5 * k, math.pi / 2, math.pi * 1.5, 12)
    ImGui.DrawList_PathFillConvex(dl, ink)
  end
end

-- round medal with a small drawn icon (the dropdown tiles)
function medal(dl, cx, cy, R, kind, bg)
  local t = math.max(2, snap(px(2)))
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, R, bg, 32)
  ImGui.DrawList_AddCircle(dl, cx, cy, R - t / 2, C.ink, 32, t)
  medalIcon(dl, cx, cy, R, kind)
end
MEDAL = {
  ["##proc"] = { "play", "mint" }, ["##mode"] = { "swap", "pink" }, ["##use"] = { "note", "yellow" },
  ["##naming"] = { "pen", "lilac" }, ["##norm"] = { "target", "pink" }, ["##outmode"] = { "arrow", "mint" }, ["##chmode"] = { "half", "yellow" },
}

-- gummy button drawn by hand; the label is centred exactly like every other text
-- style: nil (paper sticker), "accent" (aqua), "warn" (orange), "off" (greyed); round: corner radius (nil = pill)
function textButton(id, label, w, h, style, font, round)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y, w, h = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local dl = ImGui.GetWindowDrawList(ctx)
  -- with the pictures on: the same pill as the other buttons of the script (rises on hover, sinks when pressed)
  if style ~= "off" and (round == nil) and sprOn() and SPRITES["dock"] then
    local eh = SPRITES["dock"].eh * px(1)
    if h >= eh * 0.85 and h <= eh * 1.8 then
      local off = 0
      local tint, tintH = nil, 0xFFD64DFF
      if style == "accent" then tint, tintH = C.line, C.light
      elseif style == "warn" then tint, tintH = C.warn, C.warnH
      elseif style == nil then tintH = C.line end
      local pressed = sprButton(id, x, y + off, w, { base = "dock", text = label, font = font or U.F.bold, col = (style == "accent" or style == "warn") and C.inkT or C.paperT,
                                                     keepBase = true, tint = tint, tintHover = tintH })
      return pressed
    end
  end
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local over, held = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  local fill, fg
  if style == "accent" then fill, fg = over and C.light or C.line, C.inkT
  elseif style == "warn" then fill, fg = over and C.warnH or C.warn, C.inkT
  elseif style == "hy" then fill, fg = over and 0xFFD64DFF or C.paper, C.paperT      -- paper, yellow on hover
  elseif style == "off" then fill, fg, pressed = C.ctrl, C.faint, false
  else fill, fg = over and C.paperH or C.paper, C.paperT end
  local st = (style == "off") and 0 or (held and 2 or (over and 1 or 0))
  local by = gummy(dl, x, y, w, h, round or snap(h / 2), fill, st, { hi = (style ~= nil and style ~= "off") })
  if label ~= "" then boxText(dl, x, by, w, h, fg, label, font or U.F.bold) end
  return pressed
end

function tipFor(id)
  if cfg.tips == 0 then return end
  local t = TIPS[id]
  if not t then return end
  if not ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_ForTooltip) then return end
  local main, hint = t:match("^(.-)|(.*)$")
  main = main or t
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(12), px(10))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, 1)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(6), px(3))
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, C.border)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, C.popup)
  if ImGui.BeginTooltip(ctx) then
    ImGui.PushTextWrapPos(ctx, ImGui.GetCursorPosX(ctx) + px(260))
    ImGui.TextColored(ctx, C.text, main)
    ImGui.PopTextWrapPos(ctx)
    if hint and hint ~= "" then
      ImGui.Dummy(ctx, 0, px(3))
      if hint:find("=") then
        -- shortcut list: key on the left, action aligned on the right
        local rows, kw = {}, 0
        for pair in hint:gmatch("[^;]+") do
          local k, v = pair:match("^(.-)=(.*)$")
          rows[#rows + 1] = { k, v }
          kw = math.max(kw, (ImGui.CalcTextSize(ctx, k)))
        end
        local x0 = ImGui.GetCursorPosX(ctx)
        for _, row in ipairs(rows) do
          ImGui.TextColored(ctx, C.line, row[1])
          ImGui.SameLine(ctx, x0 + kw + px(14))
          ImGui.TextColored(ctx, C.dim, row[2])
        end
      else
        ImGui.PushTextWrapPos(ctx, ImGui.GetCursorPosX(ctx) + px(260))
        ImGui.TextColored(ctx, C.dim, hint)
        ImGui.PopTextWrapPos(ctx)
      end
    end
    ImGui.EndTooltip(ctx)
  end
  ImGui.PopStyleColor(ctx, 2)
  ImGui.PopStyleVar(ctx, 3)
end

-- counter tile: same look as a drop-down tile, with - and + in place of the list. 0 = Off.
-- Shift+click moves by 5, right-click goes back to Off
function counterTile(id, value, label, tipId, maxv, enabled)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  local w = snap(U.colW)
  local h = U.tileH or snap(px(48))
  local dl = ImGui.GetWindowDrawList(ctx)
  local res = value
  local bw, bh = snap(px(24)), snap(px(24))
  local bx2 = snap(x + w - px(8) - bw)
  local bx1 = snap(bx2 - bw - px(4))
  local byB = snap(y + (h - bh) / 2 - px(1))     -- room for the shadow under the button

  local function zone(zid, zx, zy, zw, zh)
    ImGui.SetCursorScreenPos(ctx, zx, zy)
    local hit = ImGui.InvisibleButton(ctx, zid, zw, zh)
    local over = ImGui.IsItemHovered(ctx)
    if enabled and ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then res = 0 end
    tipFor(tipId)
    return hit, over
  end

  -- tile and medal (the same ones the drop-down of this slot used)
  local med = MEDAL["##use"]
  if sprOn() and SPRITES["tile"] and SPRITES["medal3"] then
    sprDraw(dl, "tile", x, y, w, { tx = 0, ty = 0, ang = 0, sc = 1 })
    sprDraw(dl, "medal3", x + px(6), y + (h - px(30)) / 2, px(30), { tx = 0, ty = 0, ang = 0, sc = 1 })
  else
    gummy(dl, x, y, w, h, snap(px(24)), C.paper, 0)
    if not sprSymbolAnyAccent(dl, "medal3", x + px(6), y + (h - px(30)) / 2, px(30)) then
      medal(dl, x + px(8) + snap(px(16)), y + h / 2, snap(px(16)), med[1], C[med[2]])
    end
  end

  zone(id .. "_body", x, y, math.max(1, bx1 - x), h)

  local val = (value <= 0) and "Off" or tostring(value)
  local lx = snap(x + px(46))
  do                                                -- too narrow for the whole word: "Var"
    ImGui.PushFont(ctx, U.F.s10)
    local lw_ = ImGui.CalcTextSize(ctx, label:upper())
    ImGui.PopFont(ctx)
    if lw_ > bx1 - lx - snap(px(4)) and #label > 3 then label = label:sub(1, 3) end
  end
  ImGui.PushFont(ctx, U.F.s10)
  local _, lh = ImGui.CalcTextSize(ctx, "A")
  ImGui.PopFont(ctx)
  ImGui.PushFont(ctx, U.F.s15)
  local _, vh = ImGui.CalcTextSize(ctx, val)
  ImGui.PopFont(ctx)
  local top = y + (h - (lh + px(1) + vh)) / 2
  ImGui.DrawList_PushClipRect(dl, lx, y, bx1, y + h, true)
  ImGui.PushFont(ctx, U.F.s10)
  ImGui.DrawList_AddText(dl, lx, textTop(top + lh / 2, lh), C.paperT, label:upper())
  ImGui.PopFont(ctx)
  ImGui.PushFont(ctx, U.F.s15)
  ImGui.DrawList_AddText(dl, lx, textTop(top + lh + px(1) + vh / 2, vh), C.paperT, val)
  ImGui.PopFont(ctx)
  ImGui.DrawList_PopClipRect(dl)

  local function button(zid, bx, plus)
    local usable = enabled and ((plus and value < maxv) or (not plus and value > 0))
    local hit, over = zone(zid, bx, byB, bw, bh)
    -- a round button like the others of the window: ink outline, hard shadow, lifts on hover, sinks on click
    local held = ImGui.IsItemActive(ctx)
    local fill = usable and (over and C.light or C.line) or C.paperH
    local st = usable and (held and 2 or (over and 1 or 0)) or 0
    local by = gummy(dl, bx, byB, bw, bh, snap(bh / 2), fill, st,
                     { hi = usable, sh = snap(px(2)), line = math.max(2, snap(px(2))) })
    -- the symbol follows the face of the button, so it stays in its middle; bars of equal thickness
    local col = usable and C.inkT or ((C.paperT & 0xFFFFFF00) | 0x50)
    local cx, cy = bx + bw / 2, by + bh / 2
    local k, t = px(5), px(1.25)
    ImGui.DrawList_AddRectFilled(dl, cx - k, cy - t, cx + k, cy + t, col, t)
    if plus then ImGui.DrawList_AddRectFilled(dl, cx - t, cy - k, cx + t, cy + k, col, t) end
    if hit and usable then
      local step = ((ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0) and 5 or 1
      res = math.max(0, math.min(maxv, value + (plus and step or -step)))
    end
  end
  button(id .. "_minus", bx1, false)
  button(id .. "_plus", bx2, true)
  guideBox(dl, x, y, w, h)
  return res
end

-- dropdown: flat field; the list opens beside the mouse (to its right), with a
-- border and a description of the hovered option. Fixed size, so it never jumps.
POP = {}
function dropdown(id, items, cur, label)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  x, y = snap(x), snap(y)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local w = snap(ImGui.CalcItemWidth(ctx))
  local med = MEDAL[id]                                   -- tile with a medal (main window) or a small field (settings)
  local h = med and (U.tileH or snap(px(48))) or ImGui.GetFrameHeight(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  local res = cur
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local over, held = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  local popId = id .. "_pop"
  local open = ImGui.IsPopupOpen(ctx, popId)
  local rr = med and snap(px(24)) or snap(px(14))
  local MEDIDX = { ["##proc"] = 1, ["##mode"] = 2, ["##use"] = 3, ["##naming"] = 4, ["##norm"] = 5, ["##outmode"] = 6, ["##chmode"] = 7 }
  local sprT
  local by
  if med and sprOn() and SPRITES["tile"] and SPRITES["medal" .. (MEDIDX[id] or 0)] then
    sprT = sprMove("tile" .. id, over or open, held, { ty = -2, ang = 0 }, { ty = 3, ang = 0 })
    by = y + sprT.ty
    sprDraw(dl, "tile" .. (held and "_d" or ((over or open) and "_h" or "")), x, y, w, { tx = 0, ty = sprT.ty, ang = 0, sc = 1 })
    sprDraw(dl, "medal" .. MEDIDX[id], x + px(6), by + (h - px(30)) / 2, px(30), { tx = 0, ty = 0, ang = 0, sc = 1 })
  elseif (not med) and sprOn() and SPRITES["btn"] then
    -- settings field: the white pill of the script's buttons (rises on hover, sinks when pressed)
    local eh = SPRITES["btn"].eh * px(1)
    local T = sprMove("fld" .. id, over or open, held)
    local off = (h - eh) / 2
    sprDraw(dl, "btn" .. (held and "_d" or ((over or open) and "_h" or "")), x, y + off, w, { tx = T.tx, ty = T.ty, ang = T.ang, sc = T.sc })
    by = y + off + T.ty
    h = eh
  else
    by = gummy(dl, x, y, w, h, rr, (over or open) and C.paperH or C.paper, held and 2 or ((over or open) and 1 or 0))
  end
  local val = items[cur][3] or items[cur][1]
  local cx, cy = math.floor(x + w - px(20)) + 0.5, math.floor(by + h / 2) + 0.5
  local valEnd = x + w - px(32)
  if med then
    local R = snap(px(16))
    if not sprT then
      -- custom accent colour: the tile is drawn, the symbol is the same picture as in the sprite mode
      local ok = MEDIDX[id] and sprSymbolAnyAccent(dl, "medal" .. MEDIDX[id], x + px(6), by + (h - px(30)) / 2, px(30))
      if not ok then medal(dl, x + px(8) + R, by + h / 2, R, med[1], C[med[2]]) end
    end
    local lx = snap(x + px(46))
    -- title (small caps) over the value, the pair centred in the tile
    ImGui.PushFont(ctx, U.F.s10)
    local _, lh = ImGui.CalcTextSize(ctx, "A")
    ImGui.PopFont(ctx)
    ImGui.PushFont(ctx, U.F.s15)
    local _, vh = ImGui.CalcTextSize(ctx, val)
    ImGui.PopFont(ctx)
    local gap = px(1)
    local top = by + (h - ((label and (lh + gap) or 0) + vh)) / 2
    if label then
      ImGui.PushFont(ctx, U.F.s10)
      ImGui.DrawList_AddText(dl, lx, textTop(top + lh / 2, lh), C.paperT, label:upper())
      ImGui.PopFont(ctx)
      top = top + lh + gap
    end
    ImGui.PushFont(ctx, U.F.s15)
    ImGui.DrawList_PushClipRect(dl, lx, by, valEnd, by + h, true)
    ImGui.DrawList_AddText(dl, lx, textTop(top + vh / 2, vh), C.paperT, val)
    ImGui.DrawList_PopClipRect(dl)
    ImGui.PopFont(ctx)
    guideBox(dl, x, by, w, h)
  else
    local lx = snap(x + px(14))
    ImGui.PushFont(ctx, U.F.bold)
    local _, vh = ImGui.CalcTextSize(ctx, val)
    ImGui.DrawList_PushClipRect(dl, lx, by, valEnd, by + h, true)
    ImGui.DrawList_AddText(dl, lx, textTop(by + h / 2, vh), C.paperT, val)
    ImGui.DrawList_PopClipRect(dl)
    ImGui.PopFont(ctx)
    guideBox(dl, x, by, w, h)
  end
  -- chevron pointing right: the list opens to the side
  local k = px(4)                                         -- Lab: 10 x 6 chevron pointing down
  local ccx = math.floor(x + w - px(21)) + 0.5
  local ccy = math.floor(by + h / 2) + 0.5 - (med and px(0.5) or 0)
  ImGui.DrawList_AddLine(dl, ccx - k, ccy - k / 2, ccx, ccy + k / 2, C.paperT, px(2))
  ImGui.DrawList_AddLine(dl, ccx, ccy + k / 2, ccx + k, ccy - k / 2, C.paperT, px(2))

  if pressed then
    local mx = ImGui.GetMousePos(ctx)
    POP[id] = { mx + px(10), y - px(4) }
    ImGui.OpenPopup(ctx, popId)
  end

  local popW = math.max(w, px(200))
  local wrapW = popW - px(10) * 2 - px(12)
  local descH = 0
  for _, it in ipairs(items) do
    local _, hh = ImGui.CalcTextSize(ctx, it[2], nil, nil, false, wrapW)
    descH = math.max(descH, hh)
  end
  -- same look as the History drop-down: thick ink border, round corners, each option a small gummy card
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, px(10), px(10))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, math.max(2, snap(px(2))))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupRounding, snap(px(18)))
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, px(6), px(6))
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, C.ink)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, C.bg)
  ImGui.PushStyleColor(ctx, ImGui.Col_Header, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_HeaderHovered, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_HeaderActive, 0)
  if POP[id] then ImGui.SetNextWindowPos(ctx, POP[id][1], POP[id][2], ImGui.Cond_Appearing) end
  ImGui.SetNextWindowSizeConstraints(ctx, popW, 0, popW, 10000)
  if ImGui.BeginPopup(ctx, popId) then
    local pdl = ImGui.GetWindowDrawList(ctx)
    local hovered
    local rowH = snap(px(34))
    local innerW = ImGui.GetContentRegionAvail(ctx)
    for i, it in ipairs(items) do
      local sx, sy = ImGui.GetCursorScreenPos(ctx)
      sx, sy = snap(sx), snap(sy)
      if ImGui.Selectable(ctx, "##opt" .. i, false, ImGui.SelectableFlags_None, innerW, rowH) then res = i end
      local ov = ImGui.IsItemHovered(ctx)
      if ov then hovered = i end
      if i == cur then
        gummy(pdl, sx, sy, innerW, rowH, snap(px(14)), C.selCard, 0, { sh = snap(px(2)) })
      else
        listCard(pdl, sx, sy, innerW, rowH, ov)
      end
      ImGui.PushFont(ctx, U.F.bold)
      local _, th_ = ImGui.CalcTextSize(ctx, it[1])
      ImGui.DrawList_AddText(pdl, snap(sx + px(14)), textTop(sy + rowH / 2, th_), (i == cur) and C.bright or C.text, it[1])
      ImGui.PopFont(ctx)
    end
    local dx = ImGui.GetCursorPosX(ctx)
    local dy = ImGui.GetCursorPosY(ctx)
    ImGui.SetCursorPosX(ctx, dx + px(6))
    ImGui.PushTextWrapPos(ctx, dx + px(6) + wrapW)
    ImGui.TextColored(ctx, C.dim, items[hovered or cur][2])
    ImGui.PopTextWrapPos(ctx)
    ImGui.SetCursorPos(ctx, dx, dy)
    ImGui.Dummy(ctx, 1, descH + px(4))
    ImGui.EndPopup(ctx)
  end
  ImGui.PopStyleColor(ctx, 5)
  ImGui.PopStyleVar(ctx, 4)
  return res
end

-- segmented control: returns the selected index (labels centered by hand)
function segmented(id, opts, cur, w, h)
  local x0, y0 = ImGui.GetCursorScreenPos(ctx)
  x0, y0 = math.floor(x0 + 0.5), math.floor(y0 + 0.5)
  local dl = ImGui.GetWindowDrawList(ctx)
  local bTop, bH = y0, h                          -- body of the container (the pill without its shadow)
  if sprOn() and SPRITES["btn"] then
    local eh = SPRITES["btn"].eh * px(1)
    bTop, bH = y0 + (h - eh) / 2, eh
    sprDraw(dl, "btn", x0, bTop, w, {})
  else
    gummy(dl, x0, y0, w, h, snap(h / 2), C.paper, 0)
  end
  local sw = w / #opts
  local res = cur
  for i, lab in ipairs(opts) do
    local sx = math.floor(x0 + (i - 1) * sw + 0.5)
    ImGui.SetCursorScreenPos(ctx, sx, y0)
    if ImGui.InvisibleButton(ctx, "##" .. id .. i, sw, h) then res = i end
    local over = ImGui.IsItemHovered(ctx)
    local active = (i == cur)
    local m = snap(px(4))
    if bH ~= h then m = snap(px(4.5)) end
    local ay = snap(bTop + m)
    local ah = snap(bH - m * 2)
    if active then
      gummy(dl, sx + m, ay, sw - m * 2, ah, snap(ah / 2), over and C.light or C.line, 0, { sh = 0, line = math.max(1, snap(px(1.5))) })
    elseif over then
      ImGui.DrawList_AddRectFilled(dl, sx + m, ay, sx + sw - m, ay + ah, C.paperH, snap(ah / 2))
    end
    boxText(dl, sx, bTop + ((bH ~= h) and px(1) or 0), sw, bH, active and C.inkT or C.paperT, lab, U.F.bold)
  end
  ImGui.SetCursorScreenPos(ctx, x0, y0)
  ImGui.Dummy(ctx, w, h)
  return res
end

