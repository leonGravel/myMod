-- endpoints/speed.lua: Runtime speed/turbo toggle without clobbering persistent player settings.

---@type Endpoint
return {
  name = "speed",
  description = "Query or update runtime Turbo speed, animation rate, and mute state",
  schema = {
    fast = {
      type = "boolean",
      required = false,
      description = "Enable or disable fast turbo mode",
    },
    gamespeed = {
      type = "integer",
      required = false,
      description = "In-memory G.SETTINGS.GAMESPEED multiplier (1..128)",
    },
    extra_event_ticks = {
      type = "integer",
      required = false,
      description = "Extra G.E_MANAGER forced update ticks per frame in fast mode (0..32)",
    },
    mute = {
      type = "boolean",
      required = false,
      description = "Mute audio in memory during bot runs (restored cleanly on save)",
    },
  },
  requires_state = nil,

  execute = function(args, send_response)
    if next(args) ~= nil then
      BB_SETTINGS.apply_runtime(args)
    end
    send_response({
      fast = BB_SETTINGS.fast,
      headless = BB_SETTINGS.headless,
      gamespeed = (G and G.SETTINGS and G.SETTINGS.GAMESPEED) or BB_SETTINGS.gamespeed,
      extra_event_ticks = BB_SETTINGS.extra_event_ticks,
      muted = not not (G and G.F_MUTE),
    })
  end,
}
