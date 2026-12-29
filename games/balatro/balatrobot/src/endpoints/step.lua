-- endpoints/step.lua: Hybrid Agent tactical decision & execution endpoint.
-- With dry_run=true, returns the in-engine solver's exact recommendation without mutating game state.
-- With dry_run=false (default), delegates directly to the chosen BalatroBot endpoint and returns the resulting gamestate + step metadata + any newly earned achievements!

---@type Endpoint
return {
  name = "step",
  description = "Compute (and optionally execute) one tactical step using the in-engine achievement solver",
  schema = {
    goal = {
      type = "string",
      required = false,
      description = "Target achievement id or 'auto'",
    },
    dry_run = {
      type = "boolean",
      required = false,
      description = "When true, only return recommended { method, params, reason, goal } without executing",
    },
  },
  requires_state = nil,

  execute = function(args, send_response)
    local before = BB_ACHIEVEMENTS.get_report()
    local choice, err = BB_SOLVER.choose_action(args.goal or "auto")
    if not choice then
      send_response({
        message = err or "No tactical step available",
        name = BB_ERROR_NAMES.INVALID_STATE,
      })
      return
    end

    if args.dry_run then
      send_response({
        dry_run = true,
        goal = choice.goal,
        action = {
          method = choice.method,
          params = choice.params,
          reason = choice.reason,
        },
        earned_count = before.earned_count,
      })
      return
    end

    local target_ep = BB_DISPATCHER and BB_DISPATCHER.endpoints and BB_DISPATCHER.endpoints[choice.method]
    if not target_ep then
      send_response({
        message = "Chosen endpoint not registered: " .. tostring(choice.method),
        name = BB_ERROR_NAMES.INTERNAL_ERROR,
      })
      return
    end

    target_ep.execute(choice.params or {}, function(resp)
      if type(resp) == "table" and resp.message == nil then
        local after = BB_ACHIEVEMENTS.get_report()
        local newly_earned = {}
        for _, k in ipairs(after.earned) do
          if not before.earned_set[k] then
            newly_earned[#newly_earned + 1] = k
          end
        end
        resp.step_info = {
          goal = choice.goal,
          method = choice.method,
          params = choice.params,
          reason = choice.reason,
          earned_count = after.earned_count,
          newly_earned = newly_earned,
        }
      end
      send_response(resp)
    end)
  end,
}
