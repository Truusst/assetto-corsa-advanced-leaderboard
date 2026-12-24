-- Settings window.
local config = require('src.config')
local board = require('src.board')
local M = {}
local cfg = config.values
local message, confirmReset = '', false

local function check(key, label, hint)
  if ui.checkbox(label .. '##' .. key, cfg[key]) then config.set(key, not cfg[key]) end
  if hint and ui.itemHovered() then ui.setTooltip(hint) end
end

local function slider(key, label, format, whole)
  local limits = config.limits[key]
  ui.setNextItemWidth(260)
  local value, changed = ui.slider('##' .. key, cfg[key], limits[1], limits[2], label .. ': ' .. format)
  if changed then config.set(key, whole and math.floor(value + 0.5) or value) end
end

local function choice(key, label)
  local options, current = config.options[key], cfg[key]
  local preview = current
  for _, o in ipairs(options) do if o[1] == current then preview = o[2] end end
  ui.setNextItemWidth(260)
  ui.combo(label .. '##' .. key, preview, ui.ComboFlags.None, function()
    for _, o in ipairs(options) do
      if ui.selectable(o[2], o[1] == current) then config.set(key, o[1]) end
    end
  end)
end

local flagsCache
local function colourFlags()
  flagsCache = flagsCache or bit.bor(ui.ColorPickerFlags.AlphaBar, ui.ColorPickerFlags.AlphaPreview, ui.ColorPickerFlags.NoLabel)
  return flagsCache
end

local function colour(key, label)
  if ui.colorButton(label .. '##' .. key, config.colours[key], colourFlags(), vec2(28, 20)) then config.saveColour(key) end
  ui.sameLine(0, 8)
  ui.text(label)
end

local function example(key, column)
  local n = config.decimals(key)
  if column == 'sectors' then return board.sectorTime(28104, n) end
  if column == 'last' or column == 'best' or column == 'current' then return board.lapTime(91234, n) end
  if column == 'speed' or column == 'tyreWear' then return string.format('%.' .. n .. 'f', 21.4) end
  return board.gap(1.234, nil, false, n)
end

local LABELS = {
  badgeStyle = 'Badge style', iconMode = 'Picture', shortNames = 'Shorten first names (J. Smith)', upperNames = 'Upper case',
  tyreStyle = 'Style', tyreColoured = 'Colour the letter by compound', intLeader = 'Leader shows', gapLeader = 'Leader shows',
  pitText = 'Show PIT / FIN / OUT here', gapTrend = 'Colour when closing or dropping back',
  lastColours = 'Colour session best, personal best and invalid laps', bestColours = 'Colour the session best',
  sectorMode = 'Show', maxSectors = 'Most sectors shown', sectorColours = 'Colour session best, personal best and slower sectors',
}
local IMAGE = { flag = true, icon = true }
local FIXED = { pos = true, gain = true, flag = true, icon = true, tyre = true }
local ALIGNS = { { 'A', 'Automatic' }, { 'L', 'Left' }, { 'C', 'Centre' }, { 'R', 'Right' } }
-- Columns where times can be coloured by how good they are, which wins over the column's own colour.
local PERFORMANCE = { last = 'lastColours', best = 'bestColours', sectors = 'sectorColours' }
local editing

-- Everything that can be changed about one column.
local function columnPanel(c)
  ui.offsetCursorY(4)
  for _, key in ipairs(config.columnSettings[c.id] or {}) do
    if key:find('^dec') then
      slider(key, 'Decimals', '%.0f', true)
      ui.sameLine(0, 12)
      ui.text(example(key, c.id))
    elseif config.options[key] then choice(key, LABELS[key])
    elseif config.limits[key] then slider(key, LABELS[key], '%.0f', true)
    else check(key, LABELS[key]) end
  end
  ui.setNextItemWidth(260)
  local w, moved = ui.slider('##w', c.w, 24, 320, (c.id == 'sectors' and 'Width per sector' or 'Width') .. ': %.0f px')
  if moved then c.w = math.floor(w + 0.5); config.saveLayout() end
  local key = config.decimalKey[c.id]
  if key and config.limits[key][2] == 3 then
    if ui.checkbox('Narrow the column when it shows fewer decimals', c.fit) then c.fit = not c.fit; config.saveLayout() end
  end
  ui.setNextItemWidth(260)
  local size, resized = ui.slider('##size', c.size * 100, 50, 150, (IMAGE[c.id] and 'Picture size' or 'Text size') .. ': %.0f%%')
  if resized then c.size = math.floor(size + 0.5) / 100; config.saveLayout() end
  if not FIXED[c.id] then
    local now = ALIGNS[1][2]
    for _, a in ipairs(ALIGNS) do if a[1] == c.align then now = a[2] end end
    ui.setNextItemWidth(260)
    ui.combo('Alignment##align', now, ui.ComboFlags.None, function()
      for _, a in ipairs(ALIGNS) do
        if ui.selectable(a[2], a[1] == c.align) then c.align = a[1]; config.saveLayout() end
      end
    end)
  end
  if not IMAGE[c.id] and c.id ~= 'gain' then
    if ui.checkbox('Own text colour', c.colour and true or false) then
      if c.colour then c.colour = nil else c.colour = config.colours.text:clone() end
      config.saveLayout()
    end
    if c.colour then
      ui.sameLine(0, 8)
      if ui.colorButton('Text colour##own', c.colour, colourFlags(), vec2(28, 20)) then config.saveLayout() end
      local rule = PERFORMANCE[c.id]
      if rule and cfg[rule] then ui.textWrapped('Best and personal best colours come first. Untick that option above to use your colour everywhere.') end
    end
  end
  if ui.button('Reset this column') then config.resetColumn(c) end
  ui.offsetCursorY(4)
  ui.separator()
end

local function columnsTab()
  ui.header('Start from a layout')
  for i, preset in ipairs(config.layoutPresets) do
    if i > 1 then ui.sameLine(0, 4) end
    if ui.button(preset[1]) then config.setLayout(preset[2]) end
  end
  ui.offsetCursorY(8)
  ui.header('Columns, left to right')
  ui.textWrapped('Edit changes one column only. The arrows reorder. Columns above the divider go on the main panel, columns below it on the timing panel.')
  ui.offsetCursorY(4)
  local layout, move = config.layout, nil
  for i, c in ipairs(layout) do
    ui.pushID(c.id)
    if ui.arrowButton('up', ui.Direction.Up, vec2(22, 22)) and i > 1 then move = { i, i - 1 } end
    ui.sameLine(0, 2)
    if ui.arrowButton('down', ui.Direction.Down, vec2(22, 22)) and i < #layout then move = { i, i + 1 } end
    ui.sameLine(0, 8)
    if c.id == 'split' then
      ui.text(config.byID[c.id].label)
    else
      if ui.checkbox(config.byID[c.id].label, c.on) then c.on = not c.on; config.saveLayout() end
      ui.sameLine(330)
      if ui.button(editing == c.id and 'Close###edit' or 'Edit###edit', vec2(70, 22)) then editing = editing ~= c.id and c.id or nil end
      if editing == c.id then columnPanel(c) end
    end
    ui.popID()
  end
  if move then
    layout[move[1]], layout[move[2]] = layout[move[2]], layout[move[1]]
    config.saveLayout()
  end
end

local function layoutTab()
  ui.header('Size')
  slider('scale', 'Overall scale', '%.2fx')
  slider('rowHeight', 'Row height', '%.0f px', true)
  slider('fontSize', 'Text size', '%.0f', true)
  slider('panelGap', 'Space between panels', '%.0f px', true)
  slider('rounding', 'Corner rounding', '%.0f px', true)
  slider('opacity', 'Background opacity', '%.2f')
  ui.header('Rows')
  choice('rowMode', 'Which cars')
  slider('rows', 'Rows shown', '%.0f', true)
  if cfg.rowMode ~= 'top' then slider('pinned', 'Pinned at the top', '%.0f', true) end
  if cfg.rowMode == 'pages' then slider('pageSeconds', 'Seconds per page', '%.0f', true) end
  check('stripes', 'Alternate row colours')
  check('animate', 'Slide rows when positions change')
  check('leftAccent', 'Accent stripe on your row')
  check('showOffline', 'Keep drivers who left, if they set a lap')
  check('dimOffline', 'Dim drivers who left')
  ui.header('Text')
  choice('font', 'Font')
  check('textShadow', 'Text shadow')
  ui.header('Header')
  check('showHeader', 'Show header')
  check('headerSession', 'Session and lap')
  check('headerWeather', 'Air and tarmac temperature')
  check('headerGrip', 'Track grip')
  check('headerWind', 'Wind')
  check('headerClock', 'Time of day')
  check('fahrenheit', 'Use Fahrenheit')
  slider('decTemp', 'Temperature decimals', '%.0f', true)
  slider('decGrip', 'Track grip decimals', '%.0f', true)
  slider('decWind', 'Wind decimals', '%.0f', true)
  check('headerDots', 'Dot pattern')
  choice('titleRow', 'Column titles')
  ui.header('Behaviour')
  slider('refreshHz', 'Updates per second', '%.0f', true)
  check('followCamera', 'Highlight the car the camera is on')
  check('wheelScroll', 'Scroll the list with the mouse wheel')
  check('clickFocus', 'Click a driver to watch their car')
end

local function tyresTab()
  ui.header('Compound colours')
  for _, c in ipairs(config.tyreColourList) do colour(c[1], c[2]) end
  ui.offsetCursorY(4)
  ui.textWrapped('Tyre compound, age, wear and pit stops are separate columns. Turn them on and style each one in the Columns tab.')
end

local function coloursTab()
  ui.header('Themes')
  for i, theme in ipairs(config.themes) do
    if i % 4 ~= 1 then ui.sameLine(0, 4) end
    if ui.button(theme[1]) then config.applyTheme(theme) end
  end
  ui.offsetCursorY(4)
  ui.text('A theme replaces every colour below, including tyres.')
  ui.header('Colours')
  for _, c in ipairs(config.colourList) do colour(c[1], c[2]) end
end

local function profileTab()
  ui.header('Share or back up')
  ui.textWrapped('Copies every setting as text. Paste it into a message or a file, then load it again from the clipboard.')
  ui.offsetCursorY(4)
  if ui.button('Copy settings') then
    message = ac.setClipboardText(config.export()) ~= false and 'Settings copied.' or 'Could not reach the clipboard.'
  end
  ui.sameLine(0, 4)
  if ui.button('Load from clipboard') then
    local n = config.import(ui.getClipboardText() or '')
    message = n > 0 and ('Loaded ' .. n .. ' settings.') or 'The clipboard does not hold an Advanced Leaderboard profile.'
  end
  ui.header('Start over')
  if ui.button(confirmReset and 'Click again to reset everything###reset' or 'Reset all settings###reset') then
    if confirmReset then config.reset(); message = 'All settings reset.' end
    confirmReset = not confirmReset
  end
  if message ~= '' then ui.offsetCursorY(8); ui.text(message) end
end

function M.draw()
  check('demo', 'Demo race', 'Fills the board with 23 simulated cars, so you can set it up on your own.')
  ui.offsetCursorY(4)
  ui.tabBar('tabs', function()
    for _, tab in ipairs({ { 'Columns', columnsTab }, { 'Layout', layoutTab }, { 'Tyres', tyresTab },
      { 'Colours', coloursTab }, { 'Profile', profileTab } }) do
      ui.tabItem(tab[1], function() ui.childWindow('content' .. tab[1], ui.availableSpace(), tab[2]) end)
    end
  end)
end

return M
