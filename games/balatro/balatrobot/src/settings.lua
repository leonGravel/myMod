--[[
  BalatroBot settings manager (adapted from coder/balatrobot, MIT License).
  Preserves persistent player settings in settings.jkr across normal & fast runs.
]]

---@diagnostic disable: duplicate-set-field

local function copy_shallow(tbl)
  if type(tbl) ~= "table" then
    return tbl
  end
  local out = {}
  for k, v in pairs(tbl) do
    if type(v) == "table" then
      local sub = {}
      for kk, vv in pairs(v) do
        sub[kk] = vv
      end
      out[k] = sub
    else
      out[k] = v
    end
  end
  return out
end

local bot_env_active = (
  os.getenv("BALATROBOT_ACTIVE") == "1"
  or os.getenv("BALATROBOT_FAST") == "1"
  or os.getenv("BALATROBOT_HEADLESS") == "1"
  or os.getenv("BALATROBOT_RENDER_ON_API") == "1"
)

BB_SETTINGS = {
  host = os.getenv("BALATROBOT_HOST") or "127.0.0.1",
  port = tonumber(os.getenv("BALATROBOT_PORT")) or 12346,
  active = bot_env_active,
  headless = os.getenv("BALATROBOT_HEADLESS") == "1" or false,
  fast = os.getenv("BALATROBOT_FAST") == "1" or false,
  render_on_api = os.getenv("BALATROBOT_RENDER_ON_API") == "1" or false,
  audio = os.getenv("BALATROBOT_AUDIO") == "1" or false,
  debug = os.getenv("BALATROBOT_DEBUG") == "1" or false,
  no_shaders = os.getenv("BALATROBOT_NO_SHADERS") == "1" or false,
  allow_cheats = os.getenv("BALATROBOT_ALLOW_CHEATS") == "1" or false,
  fps_cap = tonumber(os.getenv("BALATROBOT_FPS_CAP")) or 60,
  gamespeed = tonumber(os.getenv("BALATROBOT_GAMESPEED")) or 32,
  animation_fps = tonumber(os.getenv("BALATROBOT_ANIMATION_FPS")) or 60,
  extra_event_ticks = tonumber(os.getenv("BALATROBOT_EVENT_TICKS")) or 4,
  no_reduced_motion = os.getenv("BALATROBOT_NO_REDUCED_MOTION") == "1" or false,
  pixel_art_smoothing = os.getenv("BALATROBOT_PIXEL_ART_SMOOTHING") == "1" or false,
  saved_user_settings = nil,
}

BB_RENDER = nil

local function capture_user_settings()
  if BB_SETTINGS.saved_user_settings or not (G and G.SETTINGS) then
    return
  end
  BB_SETTINGS.saved_user_settings = {
    GAMESPEED = G.SETTINGS.GAMESPEED,
    SOUND = copy_shallow(G.SETTINGS.SOUND),
    GRAPHICS = copy_shallow(G.SETTINGS.GRAPHICS),
    WINDOW = copy_shallow(G.SETTINGS.WINDOW),
    screenshake = G.SETTINGS.screenshake,
    reduced_motion = G.SETTINGS.reduced_motion,
    skip_splash = G.SETTINGS.skip_splash,
    FPS_CAP = G.FPS_CAP,
    ANIMATION_FPS = G.ANIMATION_FPS,
    F_MUTE = G.F_MUTE,
    F_SOUND_THREAD = G.F_SOUND_THREAD,
  }

  -- Guard BOTH G:save_settings and G:save_progress so achievements save to settings.jkr WITHOUT clobbering user's audio/graphics/speed!
  local function wrap_saver(method_name)
    if not G[method_name] or BB_SETTINGS["_wrapped_" .. method_name] then
      return
    end
    BB_SETTINGS["_wrapped_" .. method_name] = true
    local orig_fn = G[method_name]
    G[method_name] = function(self, ...)
      local snap = BB_SETTINGS.saved_user_settings
      if not (snap and BB_SETTINGS.active) then
        return orig_fn(self, ...)
      end
      local cur_speed = self.SETTINGS.GAMESPEED
      local cur_sound = self.SETTINGS.SOUND
      local cur_gfx = self.SETTINGS.GRAPHICS
      local cur_win = self.SETTINGS.WINDOW
      local cur_shake = self.SETTINGS.screenshake
      local cur_rm = self.SETTINGS.reduced_motion
      local cur_splash = self.SETTINGS.skip_splash

      self.SETTINGS.GAMESPEED = snap.GAMESPEED or 4
      if snap.SOUND then self.SETTINGS.SOUND = copy_shallow(snap.SOUND) end
      if snap.GRAPHICS then self.SETTINGS.GRAPHICS = copy_shallow(snap.GRAPHICS) end
      if snap.WINDOW then self.SETTINGS.WINDOW = copy_shallow(snap.WINDOW) end
      self.SETTINGS.screenshake = snap.screenshake
      self.SETTINGS.reduced_motion = snap.reduced_motion
      self.SETTINGS.skip_splash = snap.skip_splash

      local ok, res = pcall(orig_fn, self, ...)

      self.SETTINGS.GAMESPEED = cur_speed
      self.SETTINGS.SOUND = cur_sound
      self.SETTINGS.GRAPHICS = cur_gfx
      self.SETTINGS.WINDOW = cur_win
      self.SETTINGS.screenshake = cur_shake
      self.SETTINGS.reduced_motion = cur_rm
      self.SETTINGS.skip_splash = cur_splash

      if not ok then error(res) end
      return res
    end
  end

  wrap_saver("save_settings")
  wrap_saver("save_progress")
end

local function configure_love_update()
  if BB_SETTINGS._patched_dt then return end
  BB_SETTINGS._patched_dt = true
  local orig_update = love.update
  love.update = function(real_dt)
    if BB_SETTINGS.headless then
      orig_update(4.99 / 60.0)
    elseif BB_SETTINGS.fast then
      orig_update(2.0 / 60.0)
    else
      orig_update(real_dt)
    end
  end
end

function BB_SETTINGS.apply_runtime(opts)
  opts = opts or {}
  capture_user_settings()
  if opts.fast ~= nil then
    BB_SETTINGS.fast = not not opts.fast
  end
  if opts.gamespeed ~= nil then
    local gs = tonumber(opts.gamespeed)
    if gs and gs >= 1 and gs <= 128 then
      BB_SETTINGS.gamespeed = gs
    end
  end
  if opts.extra_event_ticks ~= nil then
    local ticks = tonumber(opts.extra_event_ticks)
    if ticks and ticks >= 0 and ticks <= 32 then
      BB_SETTINGS.extra_event_ticks = math.floor(ticks)
    end
  end
  if opts.mute ~= nil then
    BB_SETTINGS.audio = not opts.mute
  end

  if BB_SETTINGS.fast then
    BB_SETTINGS.active = true
    G.FPS_CAP = nil
    G.SETTINGS.GAMESPEED = BB_SETTINGS.gamespeed or 32
    G.ANIMATION_FPS = BB_SETTINGS.animation_fps or 60
    G.SETTINGS.skip_splash = "Yes"
    G.SETTINGS.reduced_motion = true
    G.SETTINGS.screenshake = 0
    if love and love.window and love.window.setVSync then
      pcall(love.window.setVSync, 0)
    end
    if not BB_SETTINGS.audio then
      G.SETTINGS.SOUND = G.SETTINGS.SOUND or {}
      G.SETTINGS.SOUND.volume = 0
      G.F_MUTE = true
    end
  else
    local snap = BB_SETTINGS.saved_user_settings
    if snap then
      G.FPS_CAP = snap.FPS_CAP
      G.SETTINGS.GAMESPEED = opts.gamespeed or snap.GAMESPEED or 4
      G.ANIMATION_FPS = snap.ANIMATION_FPS or 10
      if snap.SOUND and BB_SETTINGS.audio then
        G.SETTINGS.SOUND = copy_shallow(snap.SOUND)
        G.F_MUTE = snap.F_MUTE
      end
      G.SETTINGS.screenshake = snap.screenshake
      G.SETTINGS.reduced_motion = snap.reduced_motion
    end
    BB_SETTINGS.active = BB_SETTINGS.headless or BB_SETTINGS.render_on_api
  end
end

local function configure_headless()
  if love.window and love.window.isOpen and love.window.isOpen() then
    if love.window.minimize then love.window.minimize() end
    pcall(love.window.setMode, 1, 1)
    pcall(love.window.setPosition, -1000, -1000)
  end
  love.graphics.isActive = function() return false end
  love.draw = function() end
  love.graphics.present = function() end
  if love.window then
    love.window.setMode = function() return false end
    love.window.isOpen = function() return false end
    love.window.setPosition = function() end
    love.window.minimize = function() end
    love.window.maximize = function() end
    love.window.restore = function() end
    love.window.requestAttention = function() end
    love.window.setFullscreen = function() return false end
    love.graphics.isCreated = function() return false end
  end
end

local function configure_render_on_api()
  BB_RENDER = false
  local love_draw = love.draw
  local love_graphics_present = love.graphics.present
  local did_render_this_frame = false

  love.draw = function()
    if BB_RENDER then
      love_draw()
      did_render_this_frame = true
      BB_RENDER = false
    else
      did_render_this_frame = false
    end
  end

  love.graphics.present = function()
    if did_render_this_frame then
      love_graphics_present()
      did_render_this_frame = false
    end
  end
end

local function configure_no_shaders()
  local love_graphics_setShader = love.graphics.setShader
  love.graphics.setShader = function()
    return love_graphics_setShader()
  end
end

BB_SETTINGS.setup = function()
  capture_user_settings()
  configure_love_update()

  if not BB_SETTINGS.active then
    -- Normal Steam launch: do not touch player's audio, graphics, or speed!
    return
  end

  if BB_SETTINGS.headless and BB_SETTINGS.render_on_api then
    BB_SETTINGS.headless = false
  end

  if BB_SETTINGS.headless then
    configure_headless()
  end

  if BB_SETTINGS.render_on_api then
    configure_render_on_api()
  end

  if BB_SETTINGS.no_shaders then
    configure_no_shaders()
  end

  BB_SETTINGS.apply_runtime({
    fast = BB_SETTINGS.fast,
    gamespeed = BB_SETTINGS.gamespeed,
    mute = not BB_SETTINGS.audio,
  })
end
