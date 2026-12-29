-- Live runtime bridge to the user's existing JokerWeights (1.0.2) mod.
-- Steps JokerWeights' private closure weights via its own Card:click & joker_weights_toggle hooks.

local JW = {}

local VALID_WEIGHTS = { [1] = 1, [2] = 2, [5] = 3, [10] = 4, [20] = 5, [50] = 6 }
local WEIGHT_ORDER = { 1, 2, 5, 10, 20, 50 }

function JW.snap_weight(w)
  w = tonumber(w) or 1
  if VALID_WEIGHTS[w] then
    return w
  end
  local best, best_diff = 1, math.huge
  for _, cand in ipairs(WEIGHT_ORDER) do
    local d = math.abs(cand - w)
    if d < best_diff then
      best, best_diff = cand, d
    end
  end
  return best
end

function JW.is_installed()
  return type(G and G.FUNCS and G.FUNCS.joker_weights_toggle) == "function"
end

function JW.read()
  local res = {
    installed = JW.is_installed(),
    enabled = true,
    weights = {},
  }
  if not (love and love.filesystem and love.filesystem.read) then
    return res
  end
  local raw = love.filesystem.read("JokerWeights.txt") or ""
  for line in raw:gmatch("[^\r\n]+") do
    local k, v = line:match("^%s*([%w_]+)%s*=%s*(%d+)%s*$")
    local num = tonumber(v)
    if k == "enabled" then
      res.enabled = (v ~= "0")
    elseif k and k:match("^j_") and num and VALID_WEIGHTS[num] and num > 1 then
      res.weights[k] = num
    end
  end
  return res
end

function JW.apply(target_weights, target_enabled, replace_all)
  if not JW.is_installed() then
    if love and love.filesystem and love.filesystem.write then
      local lines = { (target_enabled == false) and "enabled=0" or "enabled=1" }
      for k, v in pairs(target_weights or {}) do
        local w = JW.snap_weight(v)
        if type(k) == "string" and k:match("^j_") and w > 1 then
          lines[#lines + 1] = k .. "=" .. w
        end
      end
      table.sort(lines)
      love.filesystem.write("JokerWeights.txt", table.concat(lines, "\n") .. "\n")
    end
    return JW.read(), { updated = 0, skipped = 0, note = "JokerWeights mod not active; wrote file only" }
  end

  -- Trigger initial file load inside JokerWeights once before stepping
  if get_current_pool and G and G.P_CENTER_POOLS and G.P_CENTER_POOLS.Joker and G.GAME then
    pcall(get_current_pool, "Joker", 1, false, "sho")
  elseif create_option_cycle and G then
    -- Safe way to trigger load_settings() even on the Main Menu when G.GAME is not yet active!
    local old_yc = G.your_collection
    local old_draw = Card and Card.draw
    G.your_collection = { {} }
    pcall(create_option_cycle, { opt_callback = "your_collection_joker_page", options = { "1/1" }, current_option = 1 })
    G.your_collection = old_yc
    if not old_yc and old_draw then
      -- Keep Card.draw clean if collection wasn't actually open
    end
  end

  local cur = JW.read()
  local desired = {}
  if not replace_all then
    for k, v in pairs(cur.weights) do
      desired[k] = v
    end
  end
  for k, v in pairs(target_weights or {}) do
    if type(k) == "string" and k:match("^j_") then
      desired[k] = JW.snap_weight(v)
    end
  end
  if replace_all then
    for k, _ in pairs(cur.weights) do
      if desired[k] == nil then
        desired[k] = 1
      end
    end
  end

  local area = { joker_weights = true }
  local noop = function() end
  local orig_sound = play_sound
  play_sound = noop

  local updated, skipped = 0, 0
  local skipped_keys = {}
  local ok, err = pcall(function()
    for key, want in pairs(desired) do
      local have = cur.weights[key] or 1
      if have ~= want then
        local center = G and G.P_CENTERS and G.P_CENTERS[key]
        if
          center
          and center.set == "Joker"
          and center.unlocked ~= false
          and center.rarity ~= 4
          and center.rarity ~= "Legendary"
        then
          local from_idx = VALID_WEIGHTS[have] or 1
          local to_idx = VALID_WEIGHTS[want] or 1
          local steps = (to_idx - from_idx) % 6
          local fake_card = { area = area, config = { center = center }, juice_up = noop }
          for _ = 1, steps do
            Card.click(fake_card)
          end
          updated = updated + 1
        else
          skipped = skipped + 1
          skipped_keys[#skipped_keys + 1] = key
        end
      end
    end
    if target_enabled ~= nil then
      local after = JW.read()
      if after.enabled ~= (not not target_enabled) then
        G.FUNCS.joker_weights_toggle()
        updated = updated + 1
      end
    end
  end)

  play_sound = orig_sound
  if not ok then
    error("JokerWeights sync failed: " .. tostring(err))
  end

  table.sort(skipped_keys)
  return JW.read(), { updated = updated, skipped = skipped, skipped_keys = skipped_keys }
end

return JW
