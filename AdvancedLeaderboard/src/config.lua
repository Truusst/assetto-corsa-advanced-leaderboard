-- Settings: defaults, saving, themes, and import/export as text.
local M = {}

-- Every column the board can show. `w` is the width at 100% scale. Order here is the default order.
-- 'split' is the divider: columns before it sit on the main panel, columns after it on the timing panel.
M.columns = {
  { id = 'pos', label = 'Position', title = 'P', w = 30, on = true },
  { id = 'gain', label = 'Places gained / lost', title = '+/-', w = 34 },
  { id = 'flag', label = 'Nation flag', title = '', w = 32 },
  { id = 'icon', label = 'Car icon (livery or badge)', title = '', w = 32, on = true },
  { id = 'number', label = 'Car number', title = 'No.', w = 40 },
  { id = 'name', label = 'Driver name', title = 'Driver', w = 180, on = true },
  { id = 'car', label = 'Car model', title = 'Car', w = 170 },
  { id = 'team', label = 'Team', title = 'Team', w = 130 },
  { id = 'tyre', label = 'Tyre compound', title = 'Tyre', w = 36, on = true },
  { id = 'tyreAge', label = 'Tyre age (laps)', title = 'Age', w = 38 },
  { id = 'tyreWear', label = 'Tyre wear (own and AI cars only)', title = 'Wear', w = 48 },
  { id = 'laps', label = 'Current lap', title = 'Lap', w = 42, on = true },
  { id = 'stops', label = 'Pit stops', title = 'Pits', w = 40 },
  { id = 'split', label = '--- panel divider ---', title = '', w = 0, on = true },
  { id = 'int', label = 'Interval (car ahead)', title = 'Int', w = 76, on = true },
  { id = 'gap', label = 'Gap to leader', title = 'Gap', w = 80, on = true },
  { id = 'me', label = 'Gap to you', title = 'To me', w = 76 },
  { id = 'last', label = 'Last lap', title = 'Last', w = 92, on = true },
  { id = 'best', label = 'Best lap', title = 'Best', w = 92, on = true },
  { id = 'diff', label = 'Best lap vs session best', title = 'Diff', w = 76 },
  { id = 'current', label = 'Current lap time', title = 'Current', w = 92 },
  { id = 'sectors', label = 'Sector splits', title = 'S', w = 66, on = true },
  { id = 'speed', label = 'Speed', title = 'Speed', w = 52 },
  { id = 'ballast', label = 'Ballast', title = 'kg', w = 44 },
  { id = 'ping', label = 'Ping (online)', title = 'Ping', w = 46 },
}
M.byID = {}
for _, c in ipairs(M.columns) do M.byID[c.id] = c end

-- Plain settings. The type of each default decides how it is stored and imported.
M.defaults = {
  demo = false,
  columns = '',
  -- layout
  scale = 1, rowHeight = 33, fontSize = 16, font = 'Archivo', upperNames = false, shortNames = false,
  rows = 10, pinned = 1, rowMode = 'around', pageSeconds = 8,
  panelGap = 0, rounding = 0, opacity = 1, stripes = true, animate = true, textShadow = false,
  badgeStyle = 'filled', leftAccent = false,
  -- header
  showHeader = true, headerSession = true, headerWeather = true, headerGrip = false, headerWind = false,
  headerClock = false, headerDots = true, titleRow = 'inline', fahrenheit = false,
  -- icons
  iconMode = 'livery',
  -- tyres
  tyreStyle = 'letter', tyreColoured = true,
  -- timing
  refreshHz = 10, intLeader = 'dash', gapLeader = 'dash', sectorMode = 'live', sectorColours = true,
  lastColours = true, bestColours = true, gapTrend = false, maxSectors = 3, showOffline = true, dimOffline = true,
  pitText = true, followCamera = true,
  -- mouse
  clickFocus = false, wheelScroll = true,
}

-- Decimals for every number on the board: setting, label, most decimals, default, column it belongs to (if any).
M.decimalList = {
  { 'decInt', 'Interval', 3, 3, 'int' }, { 'decGap', 'Gap to leader', 3, 3, 'gap' }, { 'decMe', 'Gap to you', 3, 3, 'me' },
  { 'decLast', 'Last lap', 3, 3, 'last' }, { 'decBest', 'Best lap', 3, 3, 'best' }, { 'decCurrent', 'Current lap time', 3, 3, 'current' },
  { 'decDiff', 'Best lap vs session best', 3, 3, 'diff' }, { 'decSectors', 'Sector splits', 3, 3, 'sectors' },
  { 'decTemp', 'Temperatures', 1, 0 }, { 'decGrip', 'Track grip', 1, 0 }, { 'decWind', 'Wind', 1, 0 },
  { 'decSpeed', 'Speed', 1, 0, 'speed' }, { 'decWear', 'Tyre wear', 1, 0, 'tyreWear' },
}
M.decimalKey = {}
for _, d in ipairs(M.decimalList) do
  M.defaults[d[1]] = d[4]
  if d[5] then M.decimalKey[d[5]] = d[1] end
end

M.colourList = {
  { 'accent', 'Accent (your position, stripe)' }, { 'meText', 'Your row text' }, { 'meRow', 'Your row background' },
  { 'text', 'Text' }, { 'dim', 'Dimmed text' }, { 'titles', 'Column titles' },
  { 'header', 'Header background' }, { 'headerTiming', 'Header, timing side' }, { 'headerText', 'Header text' },
  { 'panel', 'Main panel' }, { 'panelAlt', 'Main panel, alternate rows' },
  { 'timing', 'Timing panel' }, { 'timingAlt', 'Timing panel, alternate rows' },
  { 'badge', 'Position badge' }, { 'badgeText', 'Position number' }, { 'badgeMeText', 'Your position number' },
  { 'fastest', 'Session best' }, { 'personal', 'Personal best' }, { 'slower', 'Slower sector' }, { 'invalid', 'Invalid lap' },
  { 'pit', 'Pit' }, { 'finish', 'Finished' }, { 'gain', 'Places gained / closing' }, { 'loss', 'Places lost / dropping back' },
}
M.tyreColourList = {
  { 'tyreSoftest', 'Super / ultra soft' }, { 'tyreSoft', 'Soft' }, { 'tyreMedium', 'Medium' }, { 'tyreHard', 'Hard' },
  { 'tyreInter', 'Intermediate' }, { 'tyreWet', 'Wet' }, { 'tyreOther', 'Other (street, vintage, ...)' },
}

-- Colours are written #RRGGBBAA.
local base = {
  accent = '#FFC933FF', meText = '#FFC933FF', meRow = '#FFC93314', text = '#FFFFFFFF', dim = '#FFFFFF80', titles = '#FFFFFFFF',
  header = '#0B0B0DF2', headerTiming = '#17181BD9', headerText = '#FFFFFFFF',
  panel = '#0B0B0DF2', panelAlt = '#17181BF2', timing = '#17181BD9', timingAlt = '#33363CD9',
  badge = '#FFFFFFFF', badgeText = '#0B0B0DFF', badgeMeText = '#0B0B0DFF',
  fastest = '#C77DFFFF', personal = '#4ADE80FF', slower = '#FFD54AFF', invalid = '#FF6B6BFF',
  pit = '#5CC8FFFF', finish = '#FFFFFFFF', gain = '#4ADE80FF', loss = '#FF6B6BFF',
  tyreSoftest = '#D16BFFFF', tyreSoft = '#FF4B4BFF', tyreMedium = '#FFD12EFF', tyreHard = '#F2F2F2FF',
  tyreInter = '#43C463FF', tyreWet = '#3D9BFFFF', tyreOther = '#A9B0BBFF',
}
M.themes = {
  { 'Midnight gold', {} },
  { 'Classic red', { accent = '#FFF200FF', meText = '#FFF200FF', meRow = '#FFF2000F', header = '#B80000F2', headerTiming = '#B80000F2',
    panel = '#1C1C1CE6', panelAlt = '#333333E6', timing = '#1C1C1CE6', timingAlt = '#333333E6' } },
  { 'Broadcast blue', { accent = '#35C2FFFF', meText = '#8ADDFFFF', meRow = '#35C2FF1F', header = '#071633F5', headerTiming = '#0B2047EB',
    panel = '#0A1730F2', panelAlt = '#10203FF2', timing = '#0F2145E0', timingAlt = '#1A3160E0' } },
  { 'Papaya', { accent = '#FF8000FF', meText = '#FF9A33FF', meRow = '#FF80001F', header = '#141414F5', headerTiming = '#262626E6',
    panel = '#141414F2', panelAlt = '#1F1F1FF2', timing = '#262626E0', timingAlt = '#3A3A3AE0' } },
  { 'Light', { accent = '#D7263DFF', meText = '#B3122AFF', meRow = '#D7263D1A', text = '#14161AFF', dim = '#14161A99', titles = '#14161AFF',
    header = '#FFFFFFF5', headerTiming = '#ECEEF2F0', headerText = '#14161AFF', panel = '#FFFFFFF2', panelAlt = '#F0F2F5F2',
    timing = '#ECEEF2EB', timingAlt = '#DDE1E7EB', badge = '#14161AFF', badgeText = '#FFFFFFFF', badgeMeText = '#FFFFFFFF',
    fastest = '#8A2BE2FF', personal = '#0B7A3BFF', slower = '#8A5A00FF', invalid = '#C62828FF', pit = '#0067A8FF', finish = '#14161AFF',
    gain = '#0B7A3BFF', loss = '#C62828FF', tyreSoftest = '#8A2BE2FF', tyreSoft = '#D32020FF', tyreMedium = '#9A6A00FF',
    tyreHard = '#4A4F57FF', tyreInter = '#0B7A3BFF', tyreWet = '#0B5FC2FF', tyreOther = '#5D6570FF' } },
  { 'High contrast', { accent = '#FFFF00FF', meText = '#FFFF00FF', meRow = '#FFFF0026', dim = '#FFFFFFB3', header = '#000000FF', headerTiming = '#000000FF',
    panel = '#000000FF', panelAlt = '#1A1A1AFF', timing = '#000000FF', timingAlt = '#1A1A1AFF', fastest = '#FF7DFFFF', personal = '#00FF66FF' } },
}

function M.parseHex(s)
  local r, g, b, a = tostring(s):match('^#(%x%x)(%x%x)(%x%x)(%x?%x?)$')
  if not r or #a == 1 then return nil end
  return rgbm(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, a == '' and 1 or tonumber(a, 16) / 255)
end

function M.toHex(c)
  local function b(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
  return string.format('#%02X%02X%02X%02X', b(c.r), b(c.g), b(c.b), b(c.mult))
end

-- Settings are kept in plain tables for speed; `store` writes them to disk.
local stored = { }
for k, v in pairs(M.defaults) do stored[k] = v end
for k, v in pairs(base) do stored['c_' .. k] = v end
local store = ac.storage(stored)

M.values, M.colours = {}, {}
for k, v in pairs(M.defaults) do
  local s = store[k]
  if type(s) == type(v) then M.values[k] = s else M.values[k] = v end
end
for k, v in pairs(base) do M.colours[k] = M.parseHex(store['c_' .. k]) or M.parseHex(v) end

function M.set(key, value)
  if M.values[key] == value then return end
  M.values[key] = value
  store[key] = value
end

function M.saveColour(key) store['c_' .. key] = M.toHex(M.colours[key]) end

function M.setColour(key, hex)
  local c = M.parseHex(hex)
  if not c or not M.colours[key] then return false end
  M.colours[key] = c
  M.saveColour(key)
  return true
end

function M.applyTheme(theme)
  for k, v in pairs(base) do M.setColour(k, theme[2][k] or v) end
end

-- Column layout: ordered list, one entry per column, each with its own look:
-- { id, on, w = width, size = text size multiplier, align = 'A' (automatic) | 'L' | 'C' | 'R', fit = narrow with fewer decimals, colour = own colour or nil }
local function newColumn(id, on)
  return { id = id, on = on or id == 'split', w = M.byID[id].w, size = 1, align = 'A', fit = true }
end

local function within(v, low, high, default) return v and v == v and math.max(low, math.min(high, v)) or default end

-- Entries are id:on:width:size:align:fit:colour. Versions 1.0 and 1.1 stopped after the width.
function M.parseColumns(text)
  local list, seen = {}, {}
  for entry in tostring(text):gmatch('[^,]+') do
    local id, on, w, rest = entry:match('^%s*(%a+):([01]):([%d%.]+)(.*)$')
    if id and M.byID[id] and not seen[id] then
      seen[id] = true
      local c = newColumn(id, on == '1')
      c.w = within(tonumber(w), 0, 500, c.w)
      local size, align, fit, colour = rest:match('^:([%d%.]+):([ALCR]):([01]):([#%x%-]+)%s*$')
      if size then
        c.size, c.align, c.fit = within(tonumber(size), 0.5, 1.5, 1), align, fit == '1'
        c.colour = M.parseHex(colour)
      end
      list[#list + 1] = c
    end
  end
  for _, c in ipairs(M.columns) do
    if not seen[c.id] then list[#list + 1] = newColumn(c.id, c.on == true) end
  end
  return list
end

M.layout = M.parseColumns(M.values.columns)

function M.saveLayout()
  local t = {}
  for i, c in ipairs(M.layout) do
    t[i] = string.format('%s:%d:%g:%g:%s:%d:%s', c.id, c.on and 1 or 0, c.w, c.size, c.align, c.fit and 1 or 0, c.colour and M.toHex(c.colour) or '-')
  end
  M.set('columns', table.concat(t, ','))
end

-- Settings that belong to one column only.
M.columnSettings = {
  pos = { 'badgeStyle' }, icon = { 'iconMode' }, name = { 'shortNames', 'upperNames' }, tyre = { 'tyreStyle', 'tyreColoured' },
  ['int'] = { 'intLeader', 'pitText', 'gapTrend' }, gap = { 'gapLeader' }, last = { 'lastColours' }, best = { 'bestColours' },
  sectors = { 'sectorMode', 'maxSectors', 'sectorColours' },
}
for _, d in ipairs(M.decimalList) do
  if d[5] then
    M.columnSettings[d[5]] = M.columnSettings[d[5]] or {}
    table.insert(M.columnSettings[d[5]], 1, d[1])
  end
end

-- Put one column back to how it came, keeping its place and whether it is shown.
function M.resetColumn(c)
  local fresh = newColumn(c.id, c.on)
  c.w, c.size, c.align, c.fit, c.colour = fresh.w, fresh.size, fresh.align, fresh.fit, nil
  for _, key in ipairs(M.columnSettings[c.id] or {}) do M.set(key, M.defaults[key]) end
  M.saveLayout()
end

-- Choose and order columns. Each column keeps its own look.
function M.setLayout(ids)
  local have, used, list = {}, {}, {}
  for _, c in ipairs(M.layout) do have[c.id] = c end
  for _, id in ipairs(ids) do used[id] = true; have[id].on = true; list[#list + 1] = have[id] end
  for _, c in ipairs(M.columns) do
    if not used[c.id] then have[c.id].on = c.id == 'split'; list[#list + 1] = have[c.id] end
  end
  M.layout = list
  M.saveLayout()
end

M.layoutPresets = {
  { 'Combined', { 'pos', 'icon', 'name', 'tyre', 'laps', 'split', 'int', 'gap', 'last', 'best', 'sectors' } },
  { 'Compact', { 'pos', 'name', 'tyre', 'laps', 'split', 'int', 'last' } },
  { 'Time table', { 'pos', 'flag', 'name', 'icon', 'split', 'last', 'sectors', 'diff', 'best', 'gap' } },
  { 'Race strategy', { 'pos', 'gain', 'name', 'tyre', 'tyreAge', 'stops', 'laps', 'split', 'int', 'gap', 'me', 'last', 'best' } },
}

-- How many decimals a setting asks for, as a whole number.
function M.decimals(key) return math.floor(M.values[key] + 0.5) end

function M.reset()
  for k, v in pairs(M.defaults) do M.set(k, v) end
  M.layout = M.parseColumns('')
  M.applyTheme(M.themes[1])
end

function M.export()
  local lines = {}
  M.saveLayout()
  for k in pairs(M.defaults) do lines[#lines + 1] = k .. '=' .. tostring(M.values[k]) end
  for k in pairs(base) do lines[#lines + 1] = 'colour.' .. k .. '=' .. M.toHex(M.colours[k]) end
  table.sort(lines)
  return 'AdvancedLeaderboard profile\n' .. table.concat(lines, '\n')
end

-- Reads an exported profile. Unknown or malformed lines are skipped. Returns how many settings were applied.
function M.import(text)
  -- The app was called RaceBoard up to version 1.2.
  text = tostring(text)
  if not text:find('^%s*AdvancedLeaderboard profile') and not text:find('^%s*RaceBoard profile') then return 0 end
  local count = 0
  for key, value in text:gmatch('([%w%.]+)=([^\r\n]*)') do
    -- Version 1.0 had one setting for all gaps.
    if key == 'gapDecimals' and tonumber(value) then
      local n = math.max(1, math.min(3, math.floor(tonumber(value) + 0.5)))
      for _, k in ipairs({ 'decInt', 'decGap', 'decMe', 'decDiff' }) do M.set(k, n) end
      count = count + 1
    end
    -- Version 1.1 shared these between two columns.
    if key == 'leaderText' and (value == 'dash' or value == 'word' or value == 'lap') then
      M.set('intLeader', value); M.set('gapLeader', value)
      count = count + 1
    elseif key == 'lapColours' and (value == 'true' or value == 'false') then
      M.set('lastColours', value == 'true'); M.set('bestColours', value == 'true')
      count = count + 1
    end
    local colour = key:match('^colour%.(%w+)$')
    local default = M.defaults[key]
    if colour then
      if M.setColour(colour, value) then count = count + 1 end
    elseif type(default) == 'boolean' then
      if value == 'true' or value == 'false' then M.set(key, value == 'true'); count = count + 1 end
    elseif type(default) == 'number' then
      local limits, n = M.limits[key], tonumber(value)
      if n and n == n then
        if limits then n = math.max(limits[1], math.min(limits[2], n)) end
        M.set(key, n); count = count + 1
      end
    elseif type(default) == 'string' then
      local options = M.options[key]
      local ok = options == nil
      for _, o in ipairs(options or {}) do ok = ok or o[1] == value end
      if ok then M.set(key, value); count = count + 1 end
    end
  end
  M.layout = M.parseColumns(M.values.columns)
  return count
end

M.limits = {
  scale = { 0.5, 2.5 }, rowHeight = { 18, 60 }, fontSize = { 9, 32 }, rows = { 3, 40 }, pinned = { 0, 10 }, pageSeconds = { 3, 30 },
  panelGap = { 0, 20 }, rounding = { 0, 14 }, opacity = { 0.1, 1 }, refreshHz = { 1, 30 }, maxSectors = { 1, 10 },
}
for _, d in ipairs(M.decimalList) do M.limits[d[1]] = { 0, d[3] } end
M.options = {
  font = { { 'Archivo', 'Archivo (wide, modern)' }, { 'Segoe UI', 'Segoe UI' }, { 'Bahnschrift', 'Bahnschrift' }, { 'Consolas', 'Consolas (monospace)' } },
  rowMode = { { 'around', 'Pinned top + cars around you' }, { 'top', 'From the top' }, { 'pages', 'Pinned top + rotating pages' } },
  badgeStyle = { { 'filled', 'Filled box' }, { 'outline', 'Outline' }, { 'plain', 'Number only' } },
  titleRow = { { 'inline', 'Beside the header' }, { 'row', 'Separate row, all columns' }, { 'off', 'Hidden' } },
  iconMode = { { 'livery', 'Livery' }, { 'badge', 'Manufacturer badge' } },
  tyreStyle = { { 'letter', 'Letter' }, { 'ring', 'Coloured ring' }, { 'disc', 'Filled disc' }, { 'bar', 'Letter + colour bar' }, { 'full', 'Full compound name' } },
  sectorMode = { { 'live', 'This lap, last lap dimmed until replaced' }, { 'current', 'This lap only' }, { 'last', 'Last lap' }, { 'best', 'Best sectors' } },
}
M.options.intLeader = { { 'dash', '-' }, { 'word', 'Leader' }, { 'lap', 'Lap number' } }
M.options.gapLeader = M.options.intLeader

return M
