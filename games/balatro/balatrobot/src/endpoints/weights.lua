-- endpoints/weights.lua: Read or hot-update the user's existing JokerWeights mod live in memory.

---@type Endpoint
return {
  name = "weights",
  description = "Read or hot-update JokerWeights (1/2/5/10/20/50) directly or from an achievement preset",
  schema = {
    preset = {
      type = "string",
      required = false,
      description = "Optional achievement preset name (e.g. 'astronomy', 'roi', 'shattered', 'flushed', 'tiny_hands', '_100000k', 'auto')",
    },
    weights = {
      type = "table",
      required = false,
      description = "Optional table of joker_key -> weight (1, 2, 5, 10, 20, 50)",
    },
    enabled = {
      type = "boolean",
      required = false,
      description = "Enable or pause JokerWeights",
    },
    replace = {
      type = "boolean",
      required = false,
      description = "When true, resets unlisted weighted jokers back to 1x",
    },
  },
  requires_state = nil,

  execute = function(args, send_response)
    if args.preset == nil and args.weights == nil and args.enabled == nil then
      send_response(BB_WEIGHTS.read())
      return
    end

    local target_weights = {}
    local plan = nil
    if args.preset then
      plan = BB_ACHIEVEMENTS.build_plan(args.preset)
      for k, v in pairs(plan.weights or {}) do
        target_weights[k] = v
      end
    end
    if args.weights then
      for k, v in pairs(args.weights) do
        target_weights[k] = v
      end
    end

    local replace_all = args.replace
    if replace_all == nil and args.preset ~= nil then
      replace_all = true
    end
    local target_enabled = args.enabled
    if target_enabled == nil and (args.preset ~= nil or args.weights ~= nil) then
      target_enabled = true
    end

    local state, stats = BB_WEIGHTS.apply(target_weights, target_enabled, replace_all)
    state.sync = stats
    if plan then
      state.plan = {
        goal = plan.goal,
        deck = plan.deck,
        stake = plan.stake,
        challenge = plan.challenge,
      }
    end
    send_response(state)
  end,
}
