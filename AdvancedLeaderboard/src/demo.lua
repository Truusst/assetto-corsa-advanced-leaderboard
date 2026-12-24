-- Demo field: 23 simulated cars, so the board can be set up without joining a race.
-- It feeds the same timing engine as the game does.
local M = {}

local NAMES = { 'Marta Kowal', 'J. Lindqvist', 'Theo Marchetti', 'Aiko Tanabe', 'R. Okafor', 'Sam Whitlock', 'Ines Duarte', 'P. Novak',
  'Kai Brandt', 'Luca Ferri', 'Noor Haddad', 'You', 'Elif Kaya', 'D. Moreau', 'Oskar Lehto', 'Bea Santos', 'Callum Reid', 'Yuto Mori',
  'Anya Petrova', 'M. Visser', 'Grace Obi', 'Nico Albrecht', 'Tomas Riel' }
local FLAGS = { 'POL', 'SWE', 'ITA', 'JPN', 'NGA', 'GBR', 'PRT', 'CZE', 'DEU', 'ITA', 'LBN', 'GBR', 'TUR', 'FRA', 'FIN', 'BRA', 'GBR', 'JPN',
  'BGR', 'NLD', 'NGA', 'DEU', 'FRA' }
local TYRES = { { 'S', 'Soft' }, { 'M', 'Medium' }, { 'H', 'Hard' } }
local SHARE = { [0] = 0.31, 0.38, 0.31 }
local LAPS = 12

local function noise(seed)
  local x = math.sin(seed * 12.9898) * 43758.5453
  return (x - math.floor(x)) * 2 - 1
end

local Source = {}
Source.__index = Source

function M.newSource()
  local cars = {}
  for i = 0, #NAMES - 1 do
    cars[i] = {
      index = i, lapCount = 0, splinePosition = 1 - 0.0016 * (i + 1), racePosition = i + 1, isConnected = true, isHidingLabels = false,
      isRaceFinished = false, isRetired = false, isInPit = false, isInPitlane = false, isLastLapValid = true, physicsAvailable = false,
      compoundIndex = i % 3, bestLapTimeMs = 0, previousLapTimeMs = 0, lapTimeMs = 0, currentSplits = {}, lastSplits = {}, bestSplits = {},
      ping = 20 + (i * 37) % 90, ballast = (i % 5) * 10, speedKmh = 0, wheels = {},
      distance = -0.0016 * (i + 1), sector = 0, sectorStart = 0, lapStart = 0, wait = 0, pace = 91000 + i * 95 + noise(i + 3) * 350,
    }
  end
  local s = setmetatable({}, Source)
  s.cars = cars
  s.state = { time = 1000, currentSessionIndex = 0, isSessionStarted = false, carsCount = #NAMES, focusedCar = 11, lapSplits = { [0] = 0, 0.31, 0.69 },
    sessionTimeLeft = 0, ambientTemperature = 5, roadTemperature = 10, roadGrip = 0.98, windSpeedKmh = 11, timeHours = 14, timeMinutes = 5 }
  s.race = { type = ac.SessionType.Race, laps = LAPS }
  s.sim = function() return s.state end
  s.session = function() return s.race end
  s.car = function(i) return cars[i] end
  s.driver = function(i) return NAMES[i + 1] end
  s.flag = function(i) return 'content/gui/NationFlags/' .. FLAGS[i + 1] .. '.png' end
  s.carName = function(i) return ({ 'Abarth 500', 'Alfa Romeo Giulietta QV', 'BMW M3 E30' })[i % 3 + 1] end
  s.team = function(i) return ({ 'North Loop', 'Kerb Riders', 'Apex Club', 'Blue Flag' })[i % 4 + 1] end
  s.number = function(i) return (i * 17 + 4) % 99 + 1 end
  s.tyre = function(i) return TYRES[cars[i].compoundIndex + 1][1] end
  s.tyreLong = function(i) return TYRES[cars[i].compoundIndex + 1][2] end
  s.icon = function(i) return 'content/cars/' .. ({ 'abarth500', 'alfa_romeo_giulietta_qv', 'bmw_m3_e30' })[i % 3 + 1] .. '/ui/badge.png' end
  s.roughGap = function() return nil end
  return s
end

function Source:step(dt)
  if dt <= 0 then return end
  local st = self.state
  local before = st.time
  st.time = before + dt * 1000
  if not st.isSessionStarted then
    if st.time < 4000 then return end
    st.isSessionStarted = true
    for i = 0, st.carsCount - 1 do self.cars[i].lapStart, self.cars[i].sectorStart = st.time, st.time end
  end
  local allDone = true
  for i = 0, st.carsCount - 1 do
    local c = self.cars[i]
    if not c.isRaceFinished then allDone = false end
    if c.wait > 0 then
      c.wait = c.wait - dt
      if c.wait <= 0 then
        c.wait, c.isInPit, c.isInPitlane = 0, false, false
        c.compoundIndex = (c.compoundIndex + 1) % 3
      end
    else
      local lap = math.max(0, math.floor(c.distance))
      local pace = c.pace * (1 + 0.012 * noise(i * 7 + lap * 13 + c.sector * 5 + 1))
      local old = c.distance
      c.distance = old + dt * 1000 / pace
      c.speedKmh = c.isRaceFinished and 80 or 170 + 60 * math.sin(c.distance * 40)
      local boundary = math.max(0, math.floor(old)) + ({ [0] = 0.31, 0.69, 1 })[c.sector]
      if c.distance >= boundary and not c.isRaceFinished then
        local at = before + (st.time - before) * (boundary - old) / (c.distance - old)
        local time = math.floor(at - c.sectorStart + 0.5)
        c.currentSplits[c.sector] = time
        c.bestSplits[c.sector] = math.min(c.bestSplits[c.sector] or math.huge, time)
        c.sectorStart = at
        c.sector = (c.sector + 1) % 3
        if c.sector == 0 then
          local total = c.currentSplits[0] + c.currentSplits[1] + c.currentSplits[2]
          c.previousLapTimeMs, c.lastSplits, c.currentSplits = total, c.currentSplits, {}
          c.isLastLapValid = noise(i * 3 + lap * 11) > -0.93
          if c.isLastLapValid and (c.bestLapTimeMs == 0 or total < c.bestLapTimeMs) then c.bestLapTimeMs = total end
          c.lapCount, c.lapStart = c.lapCount + 1, at
          if c.lapCount >= LAPS then c.isRaceFinished = true end
          if c.lapCount == 4 + i % 3 and i % 4 == 1 then c.wait, c.isInPit, c.isInPitlane = 6 + i % 5, true, true end
        end
      end
      c.splinePosition = c.distance % 1
    end
    c.lapTimeMs = st.time - c.lapStart
  end
  -- Race order by distance; finished cars keep their places.
  local order = {}
  for i = 0, st.carsCount - 1 do order[i + 1] = self.cars[i] end
  table.sort(order, function(a, b)
    if a.isRaceFinished and b.isRaceFinished then return a.racePosition < b.racePosition end
    if a.isRaceFinished ~= b.isRaceFinished then return a.isRaceFinished end
    if a.distance ~= b.distance then return a.distance > b.distance end
    return a.index < b.index
  end)
  for i, c in ipairs(order) do c.racePosition = i end
  if allDone then
    -- Race over: start another one.
    local fresh = M.newSource()
    for i = 0, st.carsCount - 1 do for k, v in pairs(fresh.cars[i]) do self.cars[i][k] = v end end
    st.time, st.isSessionStarted = 1000, false
  end
end

-- Run the first laps at once, so the board opens on a race in progress.
function M.warmUp(source, tracker, seconds)
  for _ = 1, (seconds or 230) * 10 do
    source:step(0.1)
    tracker:update()
  end
end

return M
