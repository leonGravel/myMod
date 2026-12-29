-- cash_out.lua: handles both normal round evaluation and continuing Endless Mode from the Win overlay.

---@type Endpoint
return {
  name = "cash_out",
  description = "Cash out and collect round rewards (dismisses Win overlay if entering Endless Mode)",
  schema = {},
  requires_state = { G.STATES.ROUND_EVAL },

  execute = function(_, send_response)
    sendDebugMessage("Init cash_out()", "BB.ENDPOINTS")

    local num_items = function(area)
      local count = 0
      if area and area.cards then
        for _, v in ipairs(area.cards) do
          if v.children.buy_button and v.children.buy_button.definition then
            count = count + 1
          end
        end
      end
      return count
    end

    local function trigger_cash_out_and_wait()
      G.FUNCS.cash_out({ config = {} })
      G.E_MANAGER:add_event(Event({
        trigger = "condition",
        blocking = false,
        func = function()
          if G.STATE == G.STATES.SHOP and G.STATE_COMPLETE then
            local done = num_items(G.shop_booster) > 0 or num_items(G.shop_jokers) > 0 or num_items(G.shop_vouchers) > 0
            if done then
              send_response(BB_GAMESTATE.get_gamestate())
              return true
            end
          end
          return false
        end,
      }))
    end

    -- If the Ante 8 Win Overlay is open (paused = true), exit overlay into Endless Mode first,
    -- wait for cash_out_button to populate on G.round_eval, then cash out!
    if G.OVERLAY_MENU then
      G.FUNCS.exit_overlay_menu()
      G.SETTINGS.paused = false
      G.E_MANAGER:add_event(Event({
        trigger = "condition",
        blocking = false,
        func = function()
          if not G.round_eval or not G.STATE_COMPLETE then
            return false
          end
          for _, b in ipairs(G.I.UIBOX or {}) do
            if b:get_UIE_by_ID("cash_out_button") then
              trigger_cash_out_and_wait()
              return true
            end
          end
          return false
        end,
      }))
      return
    end

    trigger_cash_out_and_wait()
  end,
}
