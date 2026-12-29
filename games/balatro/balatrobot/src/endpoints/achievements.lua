-- endpoints/achievements.lua: Inspect full achievement, unlock, discovery, challenge, stake, sticker & plan status.

---@type Endpoint
return {
  name = "achievements",
  description = "Get complete achievement, collection discovery, unlock, challenge, stake, sticker progress, and recommended plan",
  schema = {
    goal = {
      type = "string",
      required = false,
      description = "Optional target achievement id (or 'auto') to build a run & JokerWeights plan for",
    },
  },
  requires_state = nil,

  execute = function(args, send_response)
    local report = BB_ACHIEVEMENTS.get_report()
    report.earned_set = nil -- keep JSON payload clean
    local plan = BB_ACHIEVEMENTS.build_plan(args.goal or "auto", BB_ACHIEVEMENTS.get_report())
    report.recommended_plan = plan
    report.joker_weights = BB_WEIGHTS.read()
    send_response(report)
  end,
}
