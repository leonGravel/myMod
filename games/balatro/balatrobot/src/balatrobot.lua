-- Based on coder/balatrobot (MIT License), extended for JokerWeights & 100% Achievements progression.
assert(SMODS.load_file("settings.lua"))() -- define BB_SETTINGS

-- Configure Balatro without clobbering persistent player settings
BB_SETTINGS.setup()

-- Core BalatroBot endpoints (fair-play mode disables cheat endpoints unless explicitly allowed)
BB_ENDPOINTS = {
  "endpoints/health.lua",
  "endpoints/gamestate.lua",
  "endpoints/save.lua",
  "endpoints/load.lua",
  "endpoints/screenshot.lua",
  "endpoints/menu.lua",
  "endpoints/start.lua",
  "endpoints/skip.lua",
  "endpoints/select.lua",
  "endpoints/play.lua",
  "endpoints/discard.lua",
  "endpoints/cash_out.lua",
  "endpoints/next_round.lua",
  "endpoints/reroll.lua",
  "endpoints/buy.lua",
  "endpoints/pack.lua",
  "endpoints/rearrange.lua",
  "endpoints/sell.lua",
  "endpoints/use.lua",
  -- Achievement Agent & JokerWeights extensions
  "endpoints/achievements.lua",
  "endpoints/weights.lua",
  "endpoints/speed.lua",
  "endpoints/step.lua",
}

if BB_SETTINGS.allow_cheats then
  table.insert(BB_ENDPOINTS, "endpoints/set.lua")
  table.insert(BB_ENDPOINTS, "endpoints/add.lua")
end

if BB_SETTINGS.debug then
  assert(SMODS.load_file("utils/debugger.lua"))()
  BB_DEBUG.setup()
end

-- Load core modules & achievement utilities
assert(SMODS.load_file("core/server.lua"))()
assert(SMODS.load_file("core/dispatcher.lua"))()
BB_GAMESTATE = assert(SMODS.load_file("utils/gamestate.lua"))()
BB_WEIGHTS = assert(SMODS.load_file("utils/joker_weights.lua"))()
BB_ACHIEVEMENTS = assert(SMODS.load_file("utils/achievements.lua"))()
BB_SOLVER = assert(SMODS.load_file("utils/solver.lua"))()
assert(SMODS.load_file("utils/errors.lua"))()

local server_success = BB_SERVER.init()
if not server_success then
  return
end

local dispatcher_ok = BB_DISPATCHER.init(BB_SERVER, BB_ENDPOINTS)
if not dispatcher_ok then
  return
end

-- Hook into love.update to run server update loop, accelerate event draining in fast mode, and detect GAME_OVER
local love_update = love.update
love.update = function(dt) ---@diagnostic disable-line: duplicate-set-field
  BB_GAMESTATE.check_game_over()
  love_update(dt)
  if BB_SETTINGS.fast and G and G.E_MANAGER and not G.SETTINGS.paused then
    for _ = 1, (BB_SETTINGS.extra_event_ticks or 4) do
      G.E_MANAGER:update(0, true)
    end
  end
  BB_SERVER.update(BB_DISPATCHER)
end

sendInfoMessage(
  string.format(
    "BalatroBot Achievement Edition %s listening on http://%s:%d",
    SMODS.current_mod.version,
    BB_SETTINGS.host,
    BB_SETTINGS.port
  ),
  "BB.BALATROBOT"
)
