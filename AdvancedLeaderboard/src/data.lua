-- Timing engine. Reads car states from a source (the game, or the demo), and produces one row per driver.
--
-- Live gaps: each car's time is stored at POINTS evenly spaced checkpoints per lap. The gap between two cars is
-- how long after the car ahead the car behind reached the same checkpoint, so it is a real time gap that updates
-- about every half second, and does not jump with speed the way distance / speed estimates do.
local config = require('src.config')
local M = {}

local POINTS = 200
local RING = POINTS * 3
local cfg = config.values

---------------------------------------------------------------- sources

local flagCache = {}
local function flagPath(code)
  if not code or code == '' then return nil end
  local path = flagCache[code]
  if path == nil then
    path = 'content/gui/NationFlags/' .. code .. '.png'
    if not io.fileExists(ac.getFolder(ac.FolderID.Root) .. '/' .. path) then path = false end
    flagCache[code] = path
  end
  return path or nil
end

function M.liveSource()
  return {
    sim = function() return ac.getSim() end,
    session = function() return ac.getSession(ac.getSim().currentSessionIndex) end,
    car = function(i) return ac.getCar(i) end,
    driver = function(i) return ac.getDriverName(i) or '' end,
    flag = function(i) return flagPath(ac.getDriverNationCode(i)) end,
    carName = function(i) return ac.getCarName(i) or '' end,
    team = function(i) return ac.getDriverTeam(i) or '' end,
    number = function(i) return ac.getDriverNumber(i) end,
    tyre = function(i) return ac.getTyresName(i) or '' end,
    tyreLong = function(i) return ac.getTyresLongName(i, -1, false) or '' end,
    icon = function(i, mode)
      local id = ac.getCarID(i)
      if not id then return nil end
      local skin = ac.getCarSkinID(i)
      if mode == 'livery' and skin and skin ~= '' then return 'content/cars/' .. id .. '/skins/' .. skin .. '/livery.png' end
      return 'content/cars/' .. id .. '/ui/badge.png'
    end,
    roughGap = function(behind, ahead) return math.abs(ac.getGapBetweenCars(behind, ahead)) end,
  }
end

---------------------------------------------------------------- helpers

function M.tyreClass(short, long)
  long, short = (long or ''):lower(), (short or ''):upper()
  if long:find('inter') then return 'tyreInter' end
  if long:find('wet') or long:find('rain') then return 'tyreWet' end
  if long:find('semi') then return 'tyreOther' end
  if long:find('hyper') or long:find('ultra') or long:find('super%s?%-?soft') or short == 'SS' or short == 'US' then return 'tyreSoftest' end
  if long:find('soft') then return 'tyreSoft' end
  if long:find('medium') then return 'tyreMedium' end
  if long:find('hard') then return 'tyreHard' end
  return ({ S = 'tyreSoft', M = 'tyreMedium', H = 'tyreHard', I = 'tyreInter', W = 'tyreWet' })[short] or 'tyreOther'
end

local function positive(v) return v ~= nil and v > 0 and v or nil end
-- Split lists start with 0 and return nil past the end.
local function item(list, i) return list ~= nil and positive(list[i]) or nil end

---------------------------------------------------------------- tracker

local Tracker = {}
Tracker.__index = Tracker

function M.newTracker(source)
  local t = setmetatable({ source = source }, Tracker)
  t:reset()
  return t
end

function Tracker:reset()
  self.cars, self.rows, self.byCar = {}, {}, {}
  self.header = { sectors = 3 }
  self.nextRefresh, self.lastTime, self.sessionKey = 0, 0, nil
end

local function newState(car, t, race)
  local progress = car.lapCount + car.splinePosition
  -- Cars on the grid wait just before the line: they are behind lap 0, not at the end of it.
  if race and car.lapCount == 0 and car.splinePosition > 0.5 then progress = progress - 1 end
  return {
    progress = progress, spline = car.splinePosition, t = t, k = math.floor(progress * POINTS), at = {}, key = {},
    lapCount = car.lapCount, lapTime = t, startPos = nil, stops = 0, inPit = car.isInPit, compound = car.compoundIndex,
    tyreLap = car.lapCount, km = 0, snap = {}, lastSnap = {}, bestSec = {}, desync = 0,
  }
end

function Tracker:trackCar(car, t, race)
  local s = self.cars[car.index]
  if not s then
    s = newState(car, t, race)
    self.cars[car.index] = s
  end

  -- Unwrap position on track into a continuous distance, in laps.
  local d = car.splinePosition - s.spline
  if d < -0.5 then d = d + 1 elseif d > 0.5 then d = d - 1 end
  if not s.finished then
    if math.abs(d) > 0.1 then
      -- Teleported (back to pits, or a session restart): times before this point no longer apply.
      local fresh = newState(car, t, race)
      s.progress, s.k, s.at, s.key = fresh.progress, fresh.k, {}, {}
    else
      local from, fromTime = s.progress, s.t
      local to = from + d
      s.progress = to
      local k = math.floor(to * POINTS)
      if k > s.k then
        for j = math.max(s.k + 1, k - 25), k do
          local f = to > from and (j / POINTS - from) / (to - from) or 1
          s.at[j % RING] = fromTime + (t - fromTime) * math.max(0, math.min(1, f))
          s.key[j % RING] = j
        end
        s.k = k
      end
      -- The lap counter and the track position can disagree for a moment at the line, but not for long.
      if math.abs(to - (car.lapCount + car.splinePosition)) > 0.5 and not (race and car.lapCount == 0) then
        s.desync = s.desync + (t - fromTime)
        if s.desync > 3000 then
          local fresh = newState(car, t, race)
          s.progress, s.k, s.at, s.key, s.desync = fresh.progress, fresh.k, {}, {}, 0
        end
      else
        s.desync = 0
      end
    end
    if race and car.isRaceFinished then
      s.finished = true
      s.progress = math.floor(s.progress + 0.5)
      s.k = s.progress * POINTS
      if s.key[s.k % RING] ~= s.k then s.at[s.k % RING], s.key[s.k % RING] = t, s.k end
    end
  end
  s.spline, s.t = car.splinePosition, t

  if car.lapCount ~= s.lapCount then
    if car.lapCount > s.lapCount then
      -- Keep the finished lap's sectors in case the game does not provide them (happens online for your own car).
      local sum, n = 0, self.header.sectors
      for i = 0, n - 2 do sum = sum + (s.snap[i] or 0) end
      s.lastSnap = s.snap
      local final = car.previousLapTimeMs - sum
      if n > 1 and s.snap[n - 2] and final > 0 then s.lastSnap[n - 1] = final end
    end
    s.snap, s.lapCount, s.lapTime = {}, car.lapCount, t
  end

  -- Stops and tyre age. A stop counts as fresh tyres, unless the game shows that the set did not change.
  local km = car.physicsAvailable and car.wheels[0].tyreVirtualKM or nil
  if car.compoundIndex ~= s.compound or (km and km < s.km - 0.05) then
    s.compound, s.tyreLap = car.compoundIndex, car.lapCount
  end
  s.km = km or 0
  if car.isInPit and not s.inPit and self.started and car.lapCount > 0 then
    s.stops = s.stops + 1
    if not km then s.tyreLap = car.lapCount end
  end
  s.inPit = car.isInPit
end

-- Gap between two cars: seconds, or whole laps. Nil when there is nothing to compare yet.
function Tracker:gap(aheadIndex, behindIndex)
  local a, b = self.cars[aheadIndex], self.cars[behindIndex]
  if not a or not b or aheadIndex == behindIndex then return nil end
  if a.progress < b.progress then a, b = b, a end
  local laps = math.floor(a.progress - b.progress)
  if laps >= 1 then return nil, laps end
  local slot = b.k % RING
  if a.key[slot] == b.k and b.key[slot] == b.k then return math.max(0, (b.at[slot] - a.at[slot]) / 1000) end
  local rough = self.source.roughGap(behindIndex, aheadIndex)
  if rough and rough == rough and rough < 3600 then return rough end
  return nil
end

function Tracker:update()
  local src = self.source
  local sim, session = src.sim(), src.session()
  if not sim or not session then return end
  local t = sim.time
  local key = sim.currentSessionIndex .. ':' .. tostring(session.type)
  -- New session, or time went backwards (replay rewound): start again.
  if key ~= self.sessionKey or t < self.lastTime - 100 or (self.started and not sim.isSessionStarted) then
    self:reset()
    self.sessionKey, self.started = key, false
  end
  self.lastTime = t
  self.started = sim.isSessionStarted
  local race = session.type == ac.SessionType.Race

  for i = 0, sim.carsCount - 1 do
    local car = src.car(i)
    if car and (car.isConnected or self.cars[i]) then self:trackCar(car, t, race) end
  end

  if t < self.nextRefresh and self.nextRefresh - t < 1100 then return end
  self.nextRefresh = t + 1000 / cfg.refreshHz
  self:refresh(sim, session, race, t)
end

function Tracker:refresh(sim, session, race, t)
  local src, header = self.source, self.header

  local sectors = 0
  while sectors < 12 and sim.lapSplits ~= nil and sim.lapSplits[sectors] ~= nil do sectors = sectors + 1 end
  header.sectors = math.max(1, sectors)

  -- Best laps from the session leaderboard cover cars whose own field is empty.
  local boardBest = {}
  if session.leaderboard ~= nil then
    for i = 0, sim.carsCount - 1 do
      local e = session.leaderboard[i]
      if e == nil then break end
      if e.car ~= nil then boardBest[e.car.index] = positive(e.bestLapTimeMs) end
    end
  end

  local rows = {}
  for i = 0, sim.carsCount - 1 do
    local car, s = src.car(i), self.cars[i]
    if car and s then
      local best = positive(car.bestLapTimeMs) or boardBest[i]
      local show = car.isConnected and (i == 0 or not car.isHidingLabels)
        or not car.isConnected and cfg.showOffline and (best ~= nil or car.lapCount > 0)
      if show then
        local row = self.byCar[i] or { index = i, sectors = {} }
        self.byCar[i] = row
        row.car, row.state, row.best, row.order = car, s, best, car.racePosition
        rows[#rows + 1] = row
      end
    end
  end

  if race then
    table.sort(rows, function(a, b)
      if a.order ~= b.order then return a.order < b.order end
      return a.index < b.index
    end)
  else
    table.sort(rows, function(a, b)
      local x, y = a.best or math.huge, b.best or math.huge
      if x ~= y then return x < y end
      return a.index < b.index
    end)
  end
  self.rows = rows

  local me = cfg.followCamera and sim.focusedCar >= 0 and sim.focusedCar or 0
  local meRow = self.byCar[me]
  local sessionBest, leaderLaps = nil, 0
  local sessionSec = {}
  for _, row in ipairs(rows) do
    local car, s = row.car, row.state
    if row.best and (not sessionBest or row.best < sessionBest) then sessionBest = row.best end
    leaderLaps = math.max(leaderLaps, car.lapCount)
    for i = 0, header.sectors - 1 do
      local now, own = item(car.currentSplits, i), s.bestSec[i]
      if now then s.snap[i] = now end
      for _, v in ipairs({ now or 0, item(car.lastSplits, i) or s.lastSnap[i] or 0, item(car.bestSplits, i) or 0 }) do
        if v > 0 and (not own or v < own) then own = v end
      end
      s.bestSec[i] = own
      if own and (not sessionSec[i] or own < sessionSec[i]) then sessionSec[i] = own end
    end
  end

  local first = rows[1]
  for i, row in ipairs(rows) do
    local car, s = row.car, row.state
    local index = row.index
    row.pos, row.isMe = i, index == me
    if race and not (self.started and s.startPos) then s.startPos = i end
    row.gain = race and s.startPos and s.startPos - i or 0

    row.name, row.carName, row.team, row.number = src.driver(index), src.carName(index), src.team(index), src.number(index)
    row.flag, row.icon = src.flag(index), src.icon(index, cfg.iconMode)
    row.tyre, row.tyreLong = src.tyre(index), src.tyreLong(index)
    row.tyreClass = M.tyreClass(row.tyre, row.tyreLong)
    row.tyreAge, row.stops = math.max(0, car.lapCount - s.tyreLap), s.stops
    row.wear = nil
    if car.physicsAvailable then
      local worst = 0
      for w = 0, 3 do worst = math.max(worst, car.wheels[w].tyreWear) end
      row.wear = worst
    end
    row.lap = car.lapCount + 1
    if race and session.laps > 0 then row.lap = math.min(row.lap, session.laps) end
    row.offline = not car.isConnected
    row.status = row.offline and 'OUT' or race and car.isRaceFinished and 'FIN' or car.isRetired and 'OUT'
      or (car.isInPit or car.isInPitlane) and 'PIT' or nil

    -- Gaps
    local oldInt = row.int
    row.int, row.intLaps, row.gap, row.gapLaps, row.me, row.meLaps = nil, nil, nil, nil, nil, nil
    if race then
      if self.started then
        if i > 1 then
          row.int, row.intLaps = self:gap(rows[i - 1].index, index)
          row.gap, row.gapLaps = self:gap(first.index, index)
        end
        if meRow and index ~= me then
          row.me, row.meLaps = self:gap(index, me)
          -- Signed: minus is ahead of you, plus is behind you.
          local sign = s.progress > meRow.state.progress and -1 or 1
          if row.me then row.me = row.me * sign elseif row.meLaps then row.meLaps = row.meLaps * sign end
        end
      end
    elseif row.best then
      if i > 1 then row.int, row.gap = (row.best - rows[i - 1].best) / 1000, (row.best - first.best) / 1000 end
      if meRow and meRow.best and index ~= me then row.me = (row.best - meRow.best) / 1000 end
    end
    -- Closing or dropping back, judged over two seconds so it does not flicker.
    if not row.trendTime or t - row.trendTime > 2000 or t < row.trendTime then
      local change = row.int and row.trendInt and row.int - row.trendInt or 0
      row.trend = math.abs(change) > 0.05 and (change < 0 and 'gain' or 'loss') or nil
      row.trendInt, row.trendTime = row.int or oldInt, t
    end

    -- Laps
    row.last = positive(car.previousLapTimeMs)
    row.current = positive(car.lapTimeMs)
    row.diff = row.best and sessionBest and (row.best - sessionBest) / 1000 or nil
    row.bestKind = row.best and row.best == sessionBest and 'fastest' or nil
    row.lastKind = row.last and (not car.isLastLapValid and 'invalid' or row.last == sessionBest and 'fastest'
      or row.last == row.best and 'personal') or nil

    -- Sectors
    for n = 0, header.sectors - 1 do
      local cell = row.sectors[n] or {}
      row.sectors[n] = cell
      local now, last = item(car.currentSplits, n), item(car.lastSplits, n) or s.lastSnap[n]
      local v, stale = nil, false
      if cfg.sectorMode == 'best' then v = s.bestSec[n]
      elseif cfg.sectorMode == 'last' then v = last
      elseif now then v = now
      elseif cfg.sectorMode == 'live' then v, stale = last, t - s.lapTime > 5000 end
      cell.time, cell.stale = v, stale
      cell.kind = v and (v <= sessionSec[n] and 'fastest' or v <= s.bestSec[n] and 'personal' or 'slower') or nil
    end

    row.ping, row.ballast, row.speed = car.ping, car.ballast, car.speedKmh
  end

  -- Header
  header.type, header.race = session.type, race
  header.lap = race and session.laps > 0 and math.min(leaderLaps + 1, session.laps) or leaderLaps + 1
  header.laps = race and session.laps or 0
  header.timeLeft = (session.laps == 0 or not race) and sim.sessionTimeLeft or nil
  header.air, header.road, header.grip = sim.ambientTemperature, sim.roadTemperature, sim.roadGrip
  header.wind, header.hours, header.minutes = sim.windSpeedKmh, sim.timeHours, sim.timeMinutes
  header.meIndex = me
end

return M
