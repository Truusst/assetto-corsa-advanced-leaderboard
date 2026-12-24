-- Draws the board. Returns the size it needs, so the window can follow the settings.
local config = require('src.config')
local M = {}

local cfg, colours = config.values, config.colours
local L, C, R = ui.Alignment.Start, ui.Alignment.Center, ui.Alignment.End
local p1, p2, shadowColour = vec2(), vec2(), rgbm(0, 0, 0, 0.7)
local scroll, scrollUntil, clock = 0, 0, 0
local anim = {}

---------------------------------------------------------------- text

local fontCache = {}
local function font(weight)
  local key = cfg.font .. weight
  if not fontCache[key] then
    local where = cfg.font == 'Archivo' and 'Archivo SemiExpanded:/fonts' or cfg.font .. ':@System'
    fontCache[key] = where .. ';Weight=' .. weight
  end
  return fontCache[key]
end

-- Look of the column being drawn: its own alignment (nil for the usual one) and size.
local ownAlign, ownSize, pad = nil, 1, 0
local ALIGN = { L = L, C = C, R = R }

local function text(value, size, x1, y1, x2, y2, align, colour)
  if value == nil or value == '' then return end
  if ownAlign and ownAlign ~= align then
    if ownAlign == L then x1 = x1 + pad elseif ownAlign == R then x2 = x2 - pad end
    align = ownAlign
  end
  if cfg.textShadow then
    p1:set(x1 + 1, y1 + 1); p2:set(x2 + 1, y2 + 1)
    ui.dwriteDrawTextClipped(value, size, p1, p2, align, C, false, shadowColour)
  end
  p1:set(x1, y1); p2:set(x2, y2)
  ui.dwriteDrawTextClipped(value, size, p1, p2, align, C, false, colour)
end

local function rect(x1, y1, x2, y2, colour, rounding, corners)
  p1:set(x1, y1); p2:set(x2, y2)
  ui.drawRectFilled(p1, p2, colour, rounding or 0, corners or ui.CornerFlags.All)
end

-- Times are cut, not rounded, as on real timing screens: 1:31.999 with one decimal is 1:31.9, never 1:32.0.
local DIVIDE, DIGITS = { 100, 10, 1 }, { '.%01d', '.%02d', '.%03d' }
local function fraction(ms, decimals)
  if decimals <= 0 then return '' end
  return string.format(DIGITS[decimals], math.floor(ms % 1000 / DIVIDE[decimals]))
end
local EMPTY = { [0] = '', '.-', '.--', '.---' }

function M.lapTime(ms, decimals)
  decimals = decimals or 3
  if not ms then return '-:--' .. EMPTY[decimals] end
  ms = math.floor(ms + 0.5)
  return string.format('%d:%02d', math.floor(ms / 60000), math.floor(ms / 1000) % 60) .. fraction(ms, decimals)
end

-- Past a minute, sectors and gaps show at most one decimal so they fit their column.
function M.sectorTime(ms, decimals)
  decimals = decimals or 3
  if not ms then return '--' .. EMPTY[decimals] end
  ms = math.floor(ms + 0.5)
  if ms < 60000 then return math.floor(ms / 1000) .. fraction(ms, decimals) end
  return M.lapTime(ms, math.min(decimals, 1))
end

function M.gap(seconds, laps, signed, decimals)
  if laps then return string.format(signed and '%+dL' or '+%dL', laps) end
  if not seconds then return '-' end
  return (seconds < 0 and '-' or '+') .. M.sectorTime(math.abs(seconds) * 1000, decimals)
end

local function number(value, key)
  local one = config.decimals(key) > 0
  local m = one and 10 or 1
  -- Adding 0 turns -0 into 0.
  return string.format(one and '%.1f' or '%.0f', math.floor(value * m + 0.5) / m + 0)
end

local function shortName(name)
  local first, rest = name:match('^(%S+)%s+(.+)$')
  if not first then return name end
  -- First character may take several bytes (accents, other alphabets).
  return (first:match('^[%z\1-\127\194-\244][\128-\191]*') or first) .. '. ' .. rest
end

---------------------------------------------------------------- cells

local cells = {}

function cells.pos(row, x1, y1, x2, y2, s, colour, size)
  local fill = row.isMe and colours.accent or colours.badge
  local label = tostring(row.pos)
  if cfg.badgeStyle == 'plain' then
    text(label, size, x1, y1, x2, y2, C, row.isMe and colours.accent or colour)
    return
  end
  local pad = 1.5 * s
  if cfg.badgeStyle == 'filled' then
    rect(x1, y1 + pad, x2, y2 - pad, fill, 4 * s, ui.CornerFlags.Right)
    text(label, size, x1, y1, x2, y2, C, row.isMe and colours.badgeMeText or colours.badgeText)
  else
    p1:set(x1 + pad, y1 + pad * 2); p2:set(x2 - pad, y2 - pad * 2)
    ui.drawRect(p1, p2, fill, 4 * s, ui.CornerFlags.All, 1.5 * s)
    text(label, size, x1, y1, x2, y2, C, row.isMe and colours.accent or colour)
  end
end

function cells.gain(row, x1, y1, x2, y2, s, colour, size)
  if row.gain == 0 then return text('-', size, x1, y1, x2, y2, C, colours.dim) end
  local up = row.gain > 0
  local c = up and colours.gain or colours.loss
  local x, y, h = x1 + 8 * s, (y1 + y2) / 2, 3.5 * s
  if up then ui.drawTriangleFilled(vec2(x - h, y + h * 0.8), vec2(x, y - h * 0.8), vec2(x + h, y + h * 0.8), c)
  else ui.drawTriangleFilled(vec2(x - h, y - h * 0.8), vec2(x + h, y - h * 0.8), vec2(x, y + h * 0.8), c) end
  text(tostring(math.abs(row.gain)), size * 0.85, x + h, y1, x2, y2, C, c)
end

local function image(path, x1, y1, x2, y2, s, aspect)
  if not path or not ui.isImageReady(path) then return end
  local h = math.min(20 * s * ownSize, y2 - y1 - 4 * s)
  local w = math.min(h * aspect, x2 - x1 - 2 * s)
  local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
  p1:set(cx - w / 2, cy - h / 2); p2:set(cx + w / 2, cy + h / 2)
  ui.drawImage(path, p1, p2, ui.ImageFit.Fit)
end
function cells.flag(row, x1, y1, x2, y2, s) image(row.flag, x1, y1, x2, y2, s, 1.4) end
function cells.icon(row, x1, y1, x2, y2, s) image(row.icon, x1, y1, x2, y2, s, 1) end

function cells.number(row, x1, y1, x2, y2, s, colour, size) text(tostring(row.number), size, x1, y1, x2, y2, C, colour) end
function cells.name(row, x1, y1, x2, y2, s, colour, size)
  local name = row.name
  if cfg.shortNames then name = shortName(name) end
  if cfg.upperNames then name = name:upper() end
  text(name, size, x1 + 8 * s, y1, x2 - 2 * s, y2, L, colour)
end
function cells.car(row, x1, y1, x2, y2, s, colour, size) text(row.carName, size * 0.85, x1 + 4 * s, y1, x2 - 4 * s, y2, L, colour) end
function cells.team(row, x1, y1, x2, y2, s, colour, size) text(row.team, size * 0.85, x1 + 4 * s, y1, x2 - 4 * s, y2, L, colour) end

local darkText, lightText = rgbm(0.05, 0.05, 0.06, 1), rgbm(1, 1, 1, 1)
function cells.tyre(row, x1, y1, x2, y2, s, colour, size)
  if row.tyre == '' then return text('-', size, x1, y1, x2, y2, C, colours.dim) end
  local paint = colours[row.tyreClass] or colours.tyreOther
  local textColour = cfg.tyreColoured and paint or colour
  local letter = row.tyre:sub(1, 3)
  local cx, cy, r = (x1 + x2) / 2, (y1 + y2) / 2, math.min(10.5 * s, (y2 - y1) / 2 - 2 * s, (x2 - x1) / 2 - 1)
  local inner = size * (#letter > 1 and 0.62 or 0.8)
  if cfg.tyreStyle == 'ring' then
    ui.drawCircle(vec2(cx, cy), r, paint, 24, 2.5 * s)
    text(letter, inner, x1, y1, x2, y2, C, colour)
  elseif cfg.tyreStyle == 'disc' then
    ui.drawCircleFilled(vec2(cx, cy), r, paint, 24)
    local bright = paint.r * 0.3 + paint.g * 0.59 + paint.b * 0.11
    text(letter, inner, x1, y1, x2, y2, C, bright > 0.45 and darkText or lightText)
  elseif cfg.tyreStyle == 'bar' then
    rect(x1 + 3 * s, y1 + 7 * s, x1 + 6 * s, y2 - 7 * s, paint, 1.5 * s)
    text(letter, size, x1 + 6 * s, y1, x2, y2, C, colour)
  elseif cfg.tyreStyle == 'full' then
    text(row.tyreLong ~= '' and row.tyreLong or row.tyre, size * 0.85, x1 + 2 * s, y1, x2 - 2 * s, y2, L, textColour)
  else
    text(letter, size, x1, y1, x2, y2, C, textColour)
  end
end
function cells.tyreAge(row, x1, y1, x2, y2, s, colour, size) text(tostring(row.tyreAge), size, x1, y1, x2, y2, C, colour) end
function cells.tyreWear(row, x1, y1, x2, y2, s, colour, size)
  text(row.wear and number(row.wear * 100, 'decWear') .. '%' or '-', size, x1, y1, x2, y2, C, row.wear and colour or colours.dim)
end
function cells.laps(row, x1, y1, x2, y2, s, colour, size) text('L' .. row.lap, size, x1, y1, x2, y2, C, colour) end
function cells.stops(row, x1, y1, x2, y2, s, colour, size) text(tostring(row.stops), size, x1, y1, x2, y2, C, colour) end

local function leaderLabel(row, style)
  if style == 'word' then return 'Leader' end
  if style == 'lap' then return 'Lap ' .. row.lap end
  return '-'
end
cells['int'] = function(row, x1, y1, x2, y2, s, colour, size, header)
  if cfg.pitText and row.status then
    return text(row.status, size, x1, y1, x2, y2, C, row.status == 'PIT' and colours.pit or row.status == 'FIN' and colours.finish or colours.dim)
  end
  if row.pos == 1 then return text(leaderLabel(row, cfg.intLeader), size, x1, y1, x2, y2, C, colour) end
  local c = cfg.gapTrend and header.race and row.trend and colours[row.trend] or colour
  text(M.gap(row.int, row.intLaps, false, config.decimals('decInt')), size, x1, y1, x2, y2, C, c)
end
function cells.gap(row, x1, y1, x2, y2, s, colour, size)
  text(row.pos == 1 and leaderLabel(row, cfg.gapLeader) or M.gap(row.gap, row.gapLaps, false, config.decimals('decGap')), size, x1, y1, x2, y2, C, colour)
end
function cells.me(row, x1, y1, x2, y2, s, colour, size)
  text(row.isMe and '-' or M.gap(row.me, row.meLaps, true, config.decimals('decMe')), size, x1, y1, x2, y2, C, colour)
end

local function lapCell(ms, key, kind, coloured, x1, y1, x2, y2, s, colour, size)
  text(M.lapTime(ms, config.decimals(key)), size, x1, y1, x2 - 6 * s, y2, R, not ms and colours.dim or coloured and kind and colours[kind] or colour)
end
function cells.last(row, x1, y1, x2, y2, s, colour, size) lapCell(row.last, 'decLast', row.lastKind, cfg.lastColours, x1, y1, x2, y2, s, colour, size) end
function cells.best(row, x1, y1, x2, y2, s, colour, size) lapCell(row.best, 'decBest', row.bestKind, cfg.bestColours, x1, y1, x2, y2, s, colour, size) end
function cells.current(row, x1, y1, x2, y2, s, colour, size) lapCell(row.current, 'decCurrent', nil, false, x1, y1, x2, y2, s, colour, size) end
function cells.diff(row, x1, y1, x2, y2, s, colour, size)
  text(row.diff == 0 and '-' or M.gap(row.diff, nil, false, config.decimals('decDiff')), size, x1, y1, x2, y2, C, colour)
end

local faded = rgbm()
function cells.sectors(row, x1, y1, x2, y2, s, colour, size, header)
  local n = math.min(header.sectors, math.floor(cfg.maxSectors))
  local w = (x2 - x1) / n
  for i = 0, n - 1 do
    local cell = row.sectors[i]
    local c = colours.dim
    if cell and cell.time then
      c = cfg.sectorColours and cell.kind and colours[cell.kind] or colour
      if cell.stale then
        faded:set(c); faded.mult = c.mult * 0.45
        c = faded
      end
    end
    text(M.sectorTime(cell and cell.time, config.decimals('decSectors')), size * 0.92, x1 + w * i, y1, x1 + w * (i + 1) - 5 * s, y2, R, c)
  end
end
function cells.speed(row, x1, y1, x2, y2, s, colour, size) text(number(row.speed or 0, 'decSpeed'), size, x1, y1, x2, y2, C, colour) end
function cells.ballast(row, x1, y1, x2, y2, s, colour, size) text(string.format('%d', row.ballast or 0), size, x1, y1, x2, y2, C, colour) end
function cells.ping(row, x1, y1, x2, y2, s, colour, size)
  text(row.ping and row.ping >= 0 and tostring(row.ping) or '-', size, x1, y1, x2, y2, C, colour)
end

---------------------------------------------------------------- layout

-- Fewer decimals need less room. Never wider than the width set for the column, and never too narrow for its title.
local LEADER = { ['int'] = 'intLeader', gap = 'gapLeader' }
local function fitted(c)
  -- Larger text widens its column.
  local id, w = c.id, c.w * math.max(1, c.size)
  local key = config.decimalKey[id]
  if not key or not c.fit or id == 'speed' or id == 'tyreWear' then return w end
  local decimals = config.decimals(key)
  local isGap = id == 'int' or id == 'gap' or id == 'me' or id == 'diff'
  local least = id == 'current' and 74 or 48
  if isGap and (decimals > 0 or LEADER[id] and cfg[LEADER[id]] ~= 'dash') then least = 66 elseif isGap then least = 54 end
  local grow = cfg.fontSize / 16 * c.size
  local less = ((3 - decimals) * 10 + (decimals == 0 and 5 or 0)) * grow
  return math.min(w, math.max(least * math.max(grow, cfg.fontSize / 16), w - less))
end

-- Visible columns with their positions. Returns the list, main panel width and full width.
function M.layout(header, s)
  local list, x, split = {}, 0, nil
  for _, c in ipairs(config.layout) do
    if c.id == 'split' then
      split = x
      x = x + cfg.panelGap * s
    elseif c.on then
      local w = fitted(c)
      if c.id == 'sectors' then w = w * math.min(header.sectors, math.floor(cfg.maxSectors)) end
      if c.id == 'tyre' and cfg.tyreStyle == 'full' then w = math.max(w, 110) end
      list[#list + 1] = { id = c.id, x1 = x, x2 = x + w * s, timing = split ~= nil, look = c }
      x = x + w * s
    end
  end
  split = split or x
  return list, split, math.max(x, 60 * s)
end

-- Which rows to show: indices into `rows`, and how many of them are pinned.
function M.pick(rows, meIndex)
  local total, room = #rows, math.floor(cfg.rows)
  local out = {}
  if total <= room then
    for i = 1, total do out[i] = i end
    return out, 0
  end
  local pinned = cfg.rowMode == 'top' and 0 or math.min(math.floor(cfg.pinned), room - 1)
  local window = room - pinned
  local first, last = pinned + 1, total - window + 1
  local start = first
  if cfg.rowMode == 'around' then
    local me = first
    for i, row in ipairs(rows) do if row.index == meIndex then me = i end end
    start = me - math.floor(window / 2)
  elseif cfg.rowMode == 'pages' then
    local pages = math.ceil((total - pinned) / window)
    start = first + window * (math.floor(clock / cfg.pageSeconds) % pages)
  end
  start = math.max(first, math.min(last, start))
  if scroll ~= 0 then
    local scrolled = math.max(first, math.min(last, start + scroll))
    scroll = scrolled - start
    start = scrolled
  end
  for i = 1, pinned do out[i] = i end
  for i = 0, window - 1 do out[#out + 1] = start + i end
  return out, start > pinned + 1 and pinned or 0
end

---------------------------------------------------------------- header

local SESSIONS = { [0] = 'SESSION', 'PRACTICE', 'QUALIFY', 'RACE', 'HOTLAP', 'TIME ATTACK', 'DRIFT', 'DRAG' }

local function degrees(v)
  if cfg.fahrenheit then return number(v * 1.8 + 32, 'decTemp') .. '° F' end
  return number(v, 'decTemp') .. '° C'
end

local function drawHeader(header, split, width, s, size, columns)
  local h = 0
  local gapX = cfg.panelGap * s
  local lines = (cfg.headerSession and 1 or 0) + ((cfg.headerWeather or cfg.headerGrip or cfg.headerWind or cfg.headerClock) and 1 or 0)
  local lineH = 33 * s
  if cfg.showHeader and lines > 0 then
    h = lines * lineH + 8 * s
  elseif cfg.titleRow == 'inline' then
    h = 28 * s
  end
  local titleTop = h
  if cfg.titleRow == 'row' then h = h + 26 * s end
  if h == 0 then return 0 end

  local r = cfg.rounding * s
  local both = split > 0 and split < width
  if split > 0 then rect(0, 0, split, h, M.bg.header, r, both and gapX == 0 and ui.CornerFlags.TopLeft or ui.CornerFlags.Top) end
  if split < width then rect(split + (split > 0 and gapX or 0), 0, width, h, M.bg.headerTiming, r, both and gapX == 0 and ui.CornerFlags.TopRight or ui.CornerFlags.Top) end

  if cfg.showHeader and lines > 0 then
    if cfg.headerDots then
      local dot = rgbm(colours.headerText.r, colours.headerText.g, colours.headerText.b, 1)
      for ix = 0, 17 do
        for iy = 0, 7 do
          dot.mult = 0.13 * (1 - ix / 18) * (1 - iy / 9)
          local x, y = (4 + ix * 6) * s, (4 + iy * 6) * s
          if x < (split > 0 and split or width) and y < h - 2 * s then rect(x, y, x + 1.6 * s, y + 1.6 * s, dot) end
        end
      end
    end
    -- The header text stays on the main panel, or uses the full width if there is no main panel.
    local right = split > 0 and split or width
    local y = 4 * s
    if cfg.headerSession then
      ui.pushDWriteFont(font('Bold'))
      local name = SESSIONS[header.type or 0] or 'SESSION'
      local w = ui.measureDWriteText(name, size).x
      text(name, size, 9 * s, y, math.min(right, 17 * s + w), y + lineH, L, colours.headerText)
      local x = 9 * s + w + 10 * s
      if x < right then
        rect(x, y + 4 * s, x + 2 * s, y + lineH - 4 * s, colours.headerText)
        local info = header.laps and header.laps > 0 and string.format('Lap: %d / %d', header.lap, header.laps) or nil
        local left = header.timeLeft
        if left and left > 0 then
          local sec = math.floor(left / 1000)
          local time = sec >= 3600 and string.format('%d:%02d:%02d', math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60)
            or string.format('%d:%02d', math.floor(sec / 60), sec % 60)
          info = info and info .. '   ' .. time or time .. ' left'
        end
        text(info or 'Lap: ' .. (header.lap or 1), size, x + 11 * s, y, right, y + lineH, L, colours.headerText)
      end
      ui.popDWriteFont()
      y = y + lineH
    end
    local parts = {}
    if cfg.headerWeather and header.air then
      parts[#parts + 1] = 'Air: ' .. degrees(header.air)
      parts[#parts + 1] = 'Tarmac: ' .. degrees(header.road)
    end
    if cfg.headerGrip and header.grip then parts[#parts + 1] = 'Grip: ' .. number(header.grip * 100, 'decGrip') .. '%' end
    if cfg.headerWind and header.wind then parts[#parts + 1] = 'Wind: ' .. number(header.wind, 'decWind') .. ' km/h' end
    if cfg.headerClock and header.hours then parts[#parts + 1] = string.format('%02d:%02d', header.hours, header.minutes) end
    if #parts > 0 then text(table.concat(parts, '    '), size * 0.95, 9 * s, y, right, y + lineH, L, colours.headerText) end
  end

  if cfg.titleRow ~= 'off' then
    local top, bottom = titleTop, h
    if cfg.titleRow == 'inline' then top, bottom = math.max(0, h - 4 * s - lineH), h - 4 * s end
    ui.pushDWriteFont(font('Bold'))
    for _, c in ipairs(columns) do
      if c.timing or cfg.titleRow == 'row' then
        ownAlign, pad = ALIGN[c.look.align], 5 * s
        local titleSize = size * 0.95
        if c.id == 'sectors' then
          local n = math.min(header.sectors, math.floor(cfg.maxSectors))
          local w = (c.x2 - c.x1) / n
          for i = 1, n do text('S' .. i, titleSize, c.x1 + w * (i - 1), top, c.x1 + w * i - 5 * s, bottom, R, colours.titles) end
        elseif c.id == 'last' or c.id == 'best' or c.id == 'current' then
          text(config.byID[c.id].title, titleSize, c.x1, top, c.x2 - 6 * s, bottom, R, colours.titles)
        elseif c.id == 'name' or c.id == 'car' or c.id == 'team' then
          text(config.byID[c.id].title, titleSize, c.x1 + (c.id == 'name' and 8 or 4) * s, top, c.x2, bottom, L, colours.titles)
        else
          text(config.byID[c.id].title, titleSize, c.x1, top, c.x2, bottom, C, colours.titles)
        end
      end
    end
    ownAlign = nil
    ui.popDWriteFont()
  end
  return h
end

---------------------------------------------------------------- board

M.bg = {}
local PANELS = { 'header', 'headerTiming', 'panel', 'panelAlt', 'timing', 'timingAlt' }

function M.draw(tracker, dt)
  clock = clock + (dt or 0)
  local s = cfg.scale
  local header, rows = tracker.header, tracker.rows
  for _, k in ipairs(PANELS) do
    M.bg[k] = M.bg[k] or rgbm()
    M.bg[k]:set(colours[k])
    M.bg[k].mult = colours[k].mult * cfg.opacity
  end

  local columns, split, width = M.layout(header, s)
  local size, rowH = cfg.fontSize * s, cfg.rowHeight * s
  local gapX = cfg.panelGap * s
  local top = drawHeader(header, split, width, s, size, columns)

  if clock > scrollUntil then scroll = 0 end
  local picked, pinned = M.pick(rows, header.meIndex)
  local count = #picked
  local height = top + count * rowH
  local both, r = split > 0 and split < width, cfg.rounding * s

  for slot = 1, count do
    local y = top + (slot - 1) * rowH
    local alt = cfg.stripes and slot % 2 == 0
    local corners, round = ui.CornerFlags.None, 0
    if slot == count and r > 0 then corners, round = ui.CornerFlags.Bottom, r end
    local join = round > 0 and both and gapX == 0
    if split > 0 then rect(0, y, split, y + rowH, alt and M.bg.panelAlt or M.bg.panel, round, join and ui.CornerFlags.BottomLeft or corners) end
    if split < width then
      rect(split + (split > 0 and gapX or 0), y, width, y + rowH, alt and M.bg.timingAlt or M.bg.timing, round, join and ui.CornerFlags.BottomRight or corners)
    end
  end

  local seen = {}
  ui.pushDWriteFont(font('Bold'))
  ui.pushClipRect(vec2(0, top), vec2(width, height))
  for slot = 1, count do
    local row = rows[picked[slot]]
    local target = (slot - 1) * rowH
    local y = anim[row.index]
    if not cfg.animate or not y or math.abs(y - target) > rowH * 4 then y = target
    else
      y = y + (target - y) * math.min(1, (dt or 0) * 10)
      if math.abs(y - target) < 0.5 then y = target end
    end
    seen[row.index] = y
    local y1, y2 = top + y, top + y + rowH
    local colour, plain = colours.text, false
    if row.offline and cfg.dimOffline then colour = colours.dim
    elseif row.isMe then colour = colours.meText
    else plain = true end
    if row.isMe then
      rect(0, y1, width, y2, colours.meRow)
      if cfg.leftAccent then rect(width - 3 * s, y1, width, y2, colours.accent) end
    end
    for _, c in ipairs(columns) do
      local draw = cells[c.id]
      if draw then
        local look = c.look
        ownAlign, ownSize, pad = ALIGN[look.align], look.size, 5 * s
        -- Your row and drivers who left keep their own colours.
        local own = plain and look.colour or colour
        draw(row, c.x1, y1, c.x2, y2, s, own, size * look.size, header)
      end
    end
    ownAlign, ownSize = nil, 1
  end
  ui.popClipRect()
  ui.popDWriteFont()
  anim = seen

  -- Line between the pinned cars and the rest, when positions are skipped.
  if pinned > 0 and pinned < count then
    local y = top + pinned * rowH
    rect(0, y - s, width, y + s, colours.accent)
  end

  if ui.windowHovered() then
    if cfg.wheelScroll and count < #rows then
      local wheel = ui.mouseWheel()
      if wheel ~= 0 then
        scroll = scroll - (wheel > 0 and 1 or -1) * 2
        scrollUntil = clock + 6
      end
    end
    if ui.mouseClicked(ui.MouseButton.Right) then ac.setWindowOpen('settings', true) end
    if cfg.clickFocus and not cfg.demo and ui.mouseClicked(ui.MouseButton.Left) then
      local slot = math.floor((ui.mouseLocalPos().y - top) / rowH) + 1
      if slot >= 1 and slot <= count then ac.focusCar(rows[picked[slot]].index) end
    end
  end
  return vec2(math.ceil(width), math.ceil(math.max(height, 20 * s)))
end

return M
