-- Race Board: customisable leaderboard for Assetto Corsa (CSP Lua app).
local config = require('src.config')
local data = require('src.data')
local demo = require('src.demo')
local board = require('src.board')
local settings = require('src.settings')

ui.setAsynchronousImagesLoading(true)

local live = data.newTracker(data.liveSource())
local demoTracker, demoSource

function script.update(dt)
  live:update()
  if config.values.demo then
    if not demoTracker then
      demoSource = demo.newSource()
      demoTracker = data.newTracker(demoSource)
      demo.warmUp(demoSource, demoTracker)
    end
    demoSource:step(dt)
    demoTracker:update()
  elseif demoTracker then
    demoTracker, demoSource = nil, nil
  end
end

function script.windowMain(dt)
  local size = board.draw(demoTracker or live, dt)
  ac.setWindowSizeConstraints('main', size, size)
end

function script.windowSettings(dt)
  settings.draw()
end
