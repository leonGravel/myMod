-- In-engine high-speed tactical solver for Hybrid Agent mode.
-- Evaluates all legal hands via Balatro's native get_poker_hand_info & blind:debuff_hand(..., true),
-- and detects immediate achievement/unlock triggers while delegating execution to standard BalatroBot endpoints.

local SOLVER = {}

local XMULT_JOKERS = {
  j_photograph = true, j_baron = true, j_triboulet = true, j_ancient = true,
  j_bloodstone = true, j_idol = true, j_cavendish = true, j_card_sharp = true,
  j_hologram = true, j_constellation = true, j_steel_joker = true, j_glass = true,
  j_lucky_cat = true, j_vampire = true, j_obelisk = true, j_madness = true,
  j_campfire = true, j_throwback = true, j_ramen = true, j_acrobat = true,
  j_blackboard = true, j_flower_pot = true, j_seeing_double = true,
  j_duo = true, j_trio = true, j_family = true, j_order = true, j_tribe = true,
  j_drivers_license = true, j_hit_the_road = true, j_canio = true, j_caino = true,
  j_yorick = true,
}

local HIGH_VALUE_JOKERS = {
  j_blueprint = 100, j_brainstorm = 98, j_triboulet = 96, j_perkeo = 95,
  j_yorick = 94, j_caino = 92, j_chicot = 88,
  j_hanging_chad = 92, j_photograph = 92, j_cavendish = 92,
  j_baron = 86, j_mime = 86, j_dna = 85, j_card_sharp = 86, j_hologram = 85,
  j_constellation = 83, j_sock_and_buskin = 80, j_trading = 79,
  j_gros_michel = 82, j_half = 80, j_abstract = 78, j_riff_raff = 80,
  j_mystic_summit = 74, j_swashbuckler = 74, j_raised_fist = 73, j_misprint = 72,
  j_even_steven = 72, j_smiley = 71, j_scholar = 71, j_fibonacci = 76,
  j_cartomancer = 75, j_golden = 74, j_mail = 74, j_rocket = 76, j_to_the_moon = 73,
  j_supernova = 74, j_green_joker = 72, j_ride_the_bus = 70, j_burglar = 74,
  j_hack = 72, j_seltzer = 70,
}

local function center_key(card)
  return (card and card.config and card.config.center_key) or ""
end

local function is_enhancement(card, name)
  return card and card.ability and (card.ability.name == name or card.ability.effect == name)
end

local function card_id(card)
  return (card and card.base and card.base.id) or 0
end

local function card_nominal(card)
  if is_enhancement(card, "Stone Card") then
    return 50
  end
  return (card and card.base and card.base.nominal) or 0
end

local function is_face(card)
  if card and card.is_face then
    local ok, res = pcall(card.is_face, card, true)
    if ok then return not not res end
  end
  local id = card_id(card)
  return id == 11 or id == 12 or id == 13
end

local function has_joker(key)
  if not (G and G.jokers and G.jokers.cards) then return false end
  for _, j in ipairs(G.jokers.cards) do
    if center_key(j) == key and not j.debuff then
      return true
    end
  end
  return false
end

local function is_earned(ach_key)
  return not not (
    (G and G.SETTINGS and G.SETTINGS.ACHIEVEMENTS_EARNED and G.SETTINGS.ACHIEVEMENTS_EARNED[ach_key])
    or (G and G.ACHIEVEMENTS and G.ACHIEVEMENTS[ach_key] and G.ACHIEVEMENTS[ach_key].earned)
  )
end

local function is_unlocked(c_key)
  local c = G and G.P_CENTERS and G.P_CENTERS[c_key]
  return c and c.unlocked ~= false
end

-- Check if jokers can benefit from rearranging (+Mult/+Chips left, xMult right, Blueprint next to best joker)
local function check_joker_rearrange()
  if not (G and G.jokers and G.jokers.cards and #G.jokers.cards >= 2) then
    return nil
  end
  local cards = G.jokers.cards
  local n = #cards
  local scored = {}
  local best_copy_idx, best_copy_val = nil, -1

  for i = 1, n do
    local k = center_key(cards[i])
    local bucket = 2 -- neutral/utility
    if k == "j_blueprint" then
      bucket = 0 -- placed dynamically before best target
    elseif k == "j_brainstorm" then
      bucket = 4 -- rightmost since it copies leftmost
    elseif XMULT_JOKERS[k] or (cards[i].edition and cards[i].edition.polychrome) then
      bucket = 3 -- xMult on right
    else
      bucket = 1 -- +Chips / +Mult on left
    end
    local copy_score = HIGH_VALUE_JOKERS[k] or (XMULT_JOKERS[k] and 75 or 40)
    if k ~= "j_blueprint" and k ~= "j_brainstorm" and copy_score > best_copy_val then
      best_copy_val = copy_score
      best_copy_idx = i
    end
    scored[i] = { orig_0 = i - 1, orig_1 = i, key = k, bucket = bucket, copy_score = copy_score }
  end

  local ordered = {}
  -- Put best copy target leftmost if Brainstorm is owned!
  local has_bs = has_joker("j_brainstorm")
  if has_bs and best_copy_idx then
    for _, item in ipairs(scored) do
      if item.key == "j_blueprint" then
        ordered[#ordered + 1] = item
      end
    end
    ordered[#ordered + 1] = scored[best_copy_idx]
    for i, item in ipairs(scored) do
      if i ~= best_copy_idx and item.key ~= "j_blueprint" and item.bucket < 4 then
        ordered[#ordered + 1] = item
      end
    end
    for _, item in ipairs(scored) do
      if item.bucket == 4 then
        ordered[#ordered + 1] = item
      end
    end
  else
    local non_bp = {}
    local bps = {}
    for _, item in ipairs(scored) do
      if item.key == "j_blueprint" then
        bps[#bps + 1] = item
      else
        non_bp[#non_bp + 1] = item
      end
    end
    table.sort(non_bp, function(a, b)
      if a.bucket ~= b.bucket then return a.bucket < b.bucket end
      return a.orig_1 < b.orig_1
    end)
    local inserted_bp = false
    for _, item in ipairs(non_bp) do
      if not inserted_bp and item.orig_1 == best_copy_idx and #bps > 0 then
        for _, bp in ipairs(bps) do ordered[#ordered + 1] = bp end
        inserted_bp = true
      end
      ordered[#ordered + 1] = item
    end
    if not inserted_bp then
      for _, bp in ipairs(bps) do ordered[#ordered + 1] = bp end
    end
  end

  if #ordered ~= n then return nil end
  local perm = {}
  local changed = false
  for i = 1, n do
    perm[i] = ordered[i].orig_0
    if ordered[i].orig_1 ~= i then
      changed = true
    end
  end
  if not changed then return nil end
  return perm
end

-- Estimate score of a candidate subset (1-based indices into G.hand.cards)
local function evaluate_subset(hand_cards, idx_list)
  local subset = {}
  for i = 1, #idx_list do
    subset[i] = hand_cards[idx_list[i]]
  end

  local text, _, poker_hands, scoring_hand = "High Card", nil, {}, subset
  if G and G.FUNCS and G.FUNCS.get_poker_hand_info then
    local ok, t, _, ph, sh = pcall(G.FUNCS.get_poker_hand_info, subset)
    if ok and t and t ~= "NULL" then
      text, poker_hands, scoring_hand = t, ph or {}, sh or subset
    end
  end

  local debuffed_by_boss = false
  if G and G.GAME and G.GAME.blind and G.GAME.blind.debuff_hand then
    local ok, res = pcall(G.GAME.blind.debuff_hand, G.GAME.blind, subset, poker_hands, text, true)
    if ok and res then
      debuffed_by_boss = true
    end
  end
  if debuffed_by_boss then
    return -1, text, idx_list
  end

  local h_info = (G and G.GAME and G.GAME.hands and G.GAME.hands[text]) or { chips = 5, mult = 1, level = 1 }
  local chips = tonumber(h_info.chips) or 5
  local mult = tonumber(h_info.mult) or 1

  local scoring_set = {}
  for _, c in ipairs(scoring_hand or subset) do
    scoring_set[c] = true
  end
  local splash = has_joker("j_splash")

  -- Order subset so first face card is leftmost when Photograph is owned, and Glass/Polychrome cards are rightmost!
  local photo = has_joker("j_photograph")
  local chad = has_joker("j_hanging_chad")
  local ordered_idx = {}
  for i = 1, #idx_list do ordered_idx[i] = idx_list[i] end
  table.sort(ordered_idx, function(a, b)
    local ca, cb = hand_cards[a], hand_cards[b]
    local sa = (splash or scoring_set[ca]) and 1 or 0
    local sb = (splash or scoring_set[cb]) and 1 or 0
    if sa ~= sb then return sa > sb end
    if photo then
      local fa = (not ca.debuff and is_face(ca)) and 1 or 0
      local fb = (not cb.debuff and is_face(cb)) and 1 or 0
      if fa ~= fb then return fa > fb end
    end
    local xa = (is_enhancement(ca, "Glass Card") or (ca.edition and ca.edition.polychrome)) and 1 or 0
    local xb = (is_enhancement(cb, "Glass Card") or (cb.edition and cb.edition.polychrome)) and 1 or 0
    if xa ~= xb then return xa < xb end
    return card_nominal(ca) > card_nominal(cb)
  end)

  local first_face_done = false
  local pos_in_play = 0
  for _, idx in ipairs(ordered_idx) do
    local c = hand_cards[idx]
    if (splash or scoring_set[c] or is_enhancement(c, "Stone Card")) and not c.debuff then
      pos_in_play = pos_in_play + 1
      local triggers = 1
      if c.seal == "Red" then triggers = triggers + 1 end
      if chad and pos_in_play == 1 then triggers = triggers + 2 end
      if has_joker("j_sock_and_buskin") and is_face(c) then triggers = triggers + 1 end
      if has_joker("j_hack") and (card_id(c) >= 2 and card_id(c) <= 5) then triggers = triggers + 1 end

      local is_first_face = false
      if photo and is_face(c) and not first_face_done then
        is_first_face = true
        first_face_done = true
      end

      for _ = 1, triggers do
        chips = chips + card_nominal(c) + ((c.ability and c.ability.perma_bonus) or 0)
        if is_enhancement(c, "Bonus Card") then chips = chips + 30 end
        if is_enhancement(c, "Mult Card") then mult = mult + 4 end
        if is_enhancement(c, "Lucky Card") then mult = mult + 4 end
        if c.edition then
          if c.edition.foil then chips = chips + 50 end
          if c.edition.holo then mult = mult + 10 end
          if c.edition.polychrome then mult = mult * 1.5 end
        end
        if is_first_face then
          mult = mult * 2
          if has_joker("j_blueprint") then mult = mult * 2 end
        end
        if has_joker("j_triboulet") and (card_id(c) == 12 or card_id(c) == 13) then
          mult = mult * 2
        end
        if is_enhancement(c, "Glass Card") then
          mult = mult * 2
        end
      end
    end
  end

  -- Held-in-hand effects (Steel cards & Baron Kings)
  local selected_map = {}
  for _, idx in ipairs(ordered_idx) do selected_map[idx] = true end
  local baron = has_joker("j_baron")
  local mime = has_joker("j_mime")
  for i, c in ipairs(hand_cards) do
    if not selected_map[i] and not c.debuff then
      local h_trig = 1 + (c.seal == "Red" and 1 or 0) + (mime and 1 or 0)
      if is_enhancement(c, "Steel Card") then
        for _ = 1, h_trig do mult = mult * 1.5 end
      end
      if baron and card_id(c) == 13 then
        for _ = 1, h_trig do mult = mult * 1.5 end
      end
    end
  end

  -- Joker flat & xMult approximations
  if G and G.jokers and G.jokers.cards then
    for _, j in ipairs(G.jokers.cards) do
      if not j.debuff and j.ability then
        if type(j.ability.t_chips) == "number" and j.ability.t_chips > 0 then chips = chips + j.ability.t_chips end
        if type(j.ability.chips) == "number" and j.ability.chips > 0 then chips = chips + j.ability.chips end
        if type(j.ability.t_mult) == "number" and j.ability.t_mult > 0 then mult = mult + j.ability.t_mult end
        if type(j.ability.mult) == "number" and j.ability.mult > 0 then mult = mult + j.ability.mult end
        if center_key(j) == "j_supernova" then mult = mult + ((h_info.played or 0) + 1) end
        if center_key(j) == "j_half" and #ordered_idx <= 3 then mult = mult + 20 end
        if type(j.ability.x_mult) == "number" and j.ability.x_mult > 1 then mult = mult * j.ability.x_mult end
        if center_key(j) == "j_card_sharp" and (h_info.played_this_round or 0) > 0 then mult = mult * 3 end
        if j.edition then
          if j.edition.foil then chips = chips + 50 end
          if j.edition.holo then mult = mult + 10 end
          if j.edition.polychrome then mult = mult * 1.5 end
        end
      end
    end
  end

  local is_plasma = (
    G and G.GAME and G.GAME.selected_back and G.GAME.selected_back.effect
    and G.GAME.selected_back.effect.center and G.GAME.selected_back.effect.center.key == "b_plasma"
  )
  local total
  if is_plasma then
    local avg = (chips + mult) * 0.5
    total = avg * avg
  else
    total = chips * mult
  end
  return total, text, ordered_idx
end

local function to_zero_based(indices_1)
  local out = {}
  for i = 1, #indices_1 do
    out[i] = indices_1[i] - 1
  end
  return out
end

local function choose_selecting_hand(goal)
  local hand_cards = (G and G.hand and G.hand.cards) or {}
  local n = #hand_cards
  if n == 0 then
    return nil, "Hand is empty"
  end

  -- 0. Check if we have a safe zero-target consumable (Planet / Hermit / Temperance) to use before playing
  if G.consumeables and G.consumeables.cards then
    for idx, c in ipairs(G.consumeables.cards) do
      local ck = center_key(c)
      local cset = c.ability and c.ability.set
      if (cset == "Planet" or ck == "c_hermit" or ck == "c_temperance" or ck == "c_high_priestess" or ck == "c_emperor")
        and c.can_use_consumeable and c:can_use_consumeable() then
        return { method = "use", params = { consumable = idx - 1 }, reason = "Use free consumable " .. ck }
      end
      -- Tactical Tarot crafting in hand!
      if c.can_use_consumeable then
        if ck == "c_hanged_man" and n >= 2 and (goal == "tiny_hands" or not is_earned("tiny_hands")) then
          return { method = "use", params = { consumable = idx - 1, cards = { 0, 1 } }, reason = "Thin deck with Hanged Man" }
        elseif ck == "c_lovers" and n >= 1 and (goal == "flushed" or not is_earned("flushed")) then
          for hi = 1, n do
            if not is_enhancement(hand_cards[hi], "Wild Card") then
              return { method = "use", params = { consumable = idx - 1, cards = { hi - 1 } }, reason = "Create Wild Card with Lovers" }
            end
          end
        elseif ck == "c_justice" and n >= 1 and (goal == "shattered" or not is_earned("shattered")) then
          for hi = 1, n do
            if not is_enhancement(hand_cards[hi], "Glass Card") then
              return { method = "use", params = { consumable = idx - 1, cards = { hi - 1 } }, reason = "Create Glass Card with Justice" }
            end
          end
        end
      end
    end
  end

  -- 1. Check optimal Joker ordering before playing
  if not SOLVER._rearranged_round or SOLVER._rearranged_round ~= (G.GAME and G.GAME.round) or SOLVER._rearranged_jcount ~= #(G.jokers and G.jokers.cards or {}) then
    local perm = check_joker_rearrange()
    SOLVER._rearranged_round = G.GAME and G.GAME.round
    SOLVER._rearranged_jcount = #(G.jokers and G.jokers.cards or {})
    if perm then
      return { method = "rearrange", params = { jokers = perm }, reason = "Optimize Joker left-to-right scoring order" }
    end
  end

  local unseeded_fair = G.GAME and not G.GAME.seeded and not G.GAME.challenge
  local discards_left = (G.GAME and G.GAME.current_round and G.GAME.current_round.discards_left) or 0
  local hands_left = (G.GAME and G.GAME.current_round and G.GAME.current_round.hands_left) or 1
  local max_play = math.min(5, (G.hand.config and G.hand.config.highlighted_limit) or 5, n)

  -- Check forced selection (Cerulean Bell)
  local forced_idx = nil
  for i = 1, n do
    if hand_cards[i].ability and hand_cards[i].ability.forced_selection then
      forced_idx = i
      break
    end
  end

  -- 2. Immediate Achievement / Joker-Unlock Tactical Triggers!
  if unseeded_fair and not forced_idx then
    -- Unlock Hit the Road: discard 5 Jacks simultaneously
    if not is_unlocked("j_hit_the_road") and discards_left > 0 then
      local jacks = {}
      for i = 1, n do
        if card_id(hand_cards[i]) == 11 then jacks[#jacks + 1] = i end
      end
      if #jacks >= 5 then
        return { method = "discard", params = { cards = { jacks[1]-1, jacks[2]-1, jacks[3]-1, jacks[4]-1, jacks[5]-1 } }, reason = "Unlock Hit the Road (discard 5 Jacks)" }
      end
    end

    -- Achievement Flushed: play 5 Wild Cards
    if not is_earned("flushed") then
      local wilds = {}
      for i = 1, n do
        if is_enhancement(hand_cards[i], "Wild Card") then wilds[#wilds + 1] = i end
      end
      if #wilds >= 5 then
        return { method = "play", params = { cards = { wilds[1]-1, wilds[2]-1, wilds[3]-1, wilds[4]-1, wilds[5]-1 } }, reason = "Unlock Flushed achievement (5 Wild Cards)" }
      end
    end

    -- Unlock Golden Ticket: play 5 Gold Cards
    if not is_unlocked("j_ticket") then
      local golds = {}
      for i = 1, n do
        if is_enhancement(hand_cards[i], "Gold Card") then golds[#golds + 1] = i end
      end
      if #golds >= 5 then
        return { method = "play", params = { cards = { golds[1]-1, golds[2]-1, golds[3]-1, golds[4]-1, golds[5]-1 } }, reason = "Unlock Golden Ticket (5 Gold Cards)" }
      end
    end

    -- Trading Card joker: first discard with 1 card destroys it + gives $3 (huge for tiny_hands!)
    if has_joker("j_trading") and discards_left > 0 and ((G.GAME.current_round.discards_used or 0) == 0) then
      local worst_i, worst_v = 1, 9999
      for i = 1, n do
        local v = card_nominal(hand_cards[i])
        if is_enhancement(hand_cards[i], "Wild Card") or is_enhancement(hand_cards[i], "Glass Card") then v = v + 500 end
        if v < worst_v then worst_v, worst_i = v, i end
      end
      return { method = "discard", params = { cards = { worst_i - 1 } }, reason = "Destroy 1 card via Trading Card (+$3 & deck thin)" }
    end

    -- DNA joker: first hand with 1 card clones Wild/Glass/SteelKing/FlushFive target!
    if has_joker("j_dna") and ((G.GAME.current_round.hands_played or 0) == 0) and hands_left > 1 then
      for i = 1, n do
        local c = hand_cards[i]
        if (goal == "flushed" and is_enhancement(c, "Wild Card"))
          or (goal == "shattered" and is_enhancement(c, "Glass Card"))
          or (goal == "_100000k" and (is_enhancement(c, "Glass Card") or (is_enhancement(c, "Steel Card") and card_id(c) == 13)))
        then
          return { method = "play", params = { cards = { i - 1 } }, reason = "Clone target card with DNA" }
        end
      end
    end

    -- Achievement Shattered: play >= 2 Glass Cards together (with Hanging Chad / retrigger card first!)
    if (goal == "shattered" or not is_earned("shattered")) then
      local glasses = {}
      for i = 1, n do
        if is_enhancement(hand_cards[i], "Glass Card") then glasses[#glasses + 1] = i end
      end
      if #glasses >= 2 then
        local pick = {}
        for i = 1, math.min(5, #glasses) do pick[i] = glasses[i] end
        return { method = "play", params = { cards = to_zero_based(pick) }, reason = "Attempt Shattered (" .. #pick .. " Glass Cards)" }
      end
    end
  end

  -- 3. Enumerate all 1..max_play subsets of hand (up to C(8,1..5)=218 or C(11,1..5)=1023; cap search cleanly for giant hands)
  local pool_indices = {}
  if n <= 10 then
    for i = 1, n do pool_indices[i] = i end
  else
    for i = 1, n do pool_indices[i] = i end
    table.sort(pool_indices, function(a, b)
      if a == forced_idx then return true end
      if b == forced_idx then return false end
      return card_nominal(hand_cards[a]) > card_nominal(hand_cards[b])
    end)
    while #pool_indices > 10 do pool_indices[#pool_indices] = nil end
    table.sort(pool_indices)
  end

  local best_score, best_text, best_idx = -2, "High Card", { pool_indices[1] }
  local eris_undisc = G.P_CENTERS and G.P_CENTERS.c_eris and not G.P_CENTERS.c_eris.discovered
  local cur = {}

  local function dfs(start_pos, depth, target_len)
    if depth > target_len then
      if forced_idx then
        local has_f = false
        for i = 1, target_len do
          if cur[i] == forced_idx then has_f = true; break end
        end
        if not has_f then return end
      end
      local sc, txt, ordered = evaluate_subset(hand_cards, cur)
      -- Massive bonus if unseeded Flush Five unlocks c_eris for Astronomy!
      if unseeded_fair and eris_undisc and txt == "Flush Five" and sc >= 0 then
        sc = sc + 1e18
      end
      if sc > best_score then
        best_score, best_text, best_idx = sc, txt, ordered
      end
      return
    end
    for p = start_pos, #pool_indices - (target_len - depth) do
      cur[depth] = pool_indices[p]
      dfs(p + 1, depth + 1, target_len)
    end
  end

  for k = 1, math.min(max_play, #pool_indices) do
    cur = {}
    dfs(1, 1, k)
  end

  -- Fallback if Boss Blind (e.g. Psychic requires 5 cards, or Eye/Mouth) debuffed every subset
  if best_score < 0 then
    local fallback = {}
    for i = 1, math.min(max_play, n) do fallback[i] = i end
    best_idx = fallback
  end

  local needed = ((G.GAME and G.GAME.blind and G.GAME.blind.chips) or 300) - ((G.GAME and G.GAME.chips) or 0)

  -- Decide whether to discard weak hands to dig for stronger hands or goal cards
  if discards_left > 0 and best_score < needed and best_score >= 0 and not forced_idx then
    -- Keep cards belonging to the most promising suit or rank group and discard up to 5 others
    local suit_counts, rank_counts = {}, {}
    local best_suit, best_suit_n = nil, 0
    local best_rank, best_rank_n = nil, 0
    for i = 1, n do
      local c = hand_cards[i]
      local s = c.base and c.base.suit
      local r = card_id(c)
      if s then
        suit_counts[s] = (suit_counts[s] or 0) + 1
        if suit_counts[s] > best_suit_n then best_suit_n, best_suit = suit_counts[s], s end
      end
      if r > 0 then
        rank_counts[r] = (rank_counts[r] or 0) + 1
        if rank_counts[r] > best_rank_n or (rank_counts[r] == best_rank_n and r > (best_rank or 0)) then
          best_rank_n, best_rank = rank_counts[r], r
        end
      end
    end

    local discard_cands = {}
    local chase_flush = (best_suit_n >= 4 or (best_suit_n == 3 and best_rank_n < 2))
    for i = 1, n do
      local c = hand_cards[i]
      local r = card_id(c)
      local keep = false
      if is_enhancement(c, "Steel Card") or is_enhancement(c, "Wild Card") or is_enhancement(c, "Glass Card") then
        keep = true
      elseif chase_flush and c.base and c.base.suit == best_suit then
        keep = true
      elseif not chase_flush and (rank_counts[r] or 0) >= 2 then
        keep = true
      end
      if not keep then
        discard_cands[#discard_cands + 1] = i
      end
    end

    table.sort(discard_cands, function(a, b)
      return card_nominal(hand_cards[a]) < card_nominal(hand_cards[b])
    end)

    local max_disc = math.min(5, #discard_cands)
    if max_disc > 0 and (best_score < needed * 0.55 or hands_left >= 2) then
      local pick = {}
      for i = 1, max_disc do pick[i] = discard_cands[i] - 1 end
      return { method = "discard", params = { cards = pick }, reason = string.format("Dig for stronger hand (cur %s ~%.0f < %.0f)", best_text, best_score, needed) }
    end
  end

  return {
    method = "play",
    params = { cards = to_zero_based(best_idx) },
    reason = string.format("Play %s (est %.0f vs rem %.0f)", best_text, math.max(0, best_score), math.max(0, needed)),
  }
end

local function choose_blind_select(goal)
  local on_deck = (G and G.GAME and G.GAME.blind_on_deck) or "Small"
  if on_deck == "Small" or on_deck == "Big" then
    local tag_key = G.GAME and G.GAME.round_resets and G.GAME.round_resets.blind_tags and G.GAME.round_resets.blind_tags[on_deck]
    local ante = (G.GAME and G.GAME.round_resets and G.GAME.round_resets.ante) or 1
    if goal == "roi" and tag_key == "tag_voucher" then
      return { method = "skip", params = {}, reason = "Skip blind for Voucher Tag (ROI goal)" }
    end
    if (goal == "roi" or goal == "extreme_couponer") and ante == 1 and (tag_key == "tag_investment" or tag_key == "tag_economy") then
      return { method = "skip", params = {}, reason = "Skip Ante 1 blind for economy tag (" .. tostring(tag_key) .. ")" }
    end
    if not is_earned("speedrunner") and ante >= 2 and (tag_key == "tag_investment" or tag_key == "tag_coupon" or tag_key == "tag_negative") then
      return { method = "skip", params = {}, reason = "Skip blind for high-value tag" }
    end
  end
  return { method = "select", params = {}, reason = "Select " .. tostring(on_deck) .. " Blind" }
end

local function choose_shop(goal)
  local avail = ((G.GAME and G.GAME.dollars) or 0) - ((G.GAME and G.GAME.bankrupt_at) or 0)
  local ante = (G.GAME and G.GAME.round_resets and G.GAME.round_resets.ante) or 1
  local j_count = (G.jokers and G.jokers.cards and #G.jokers.cards) or 0
  local j_limit = (G.jokers and G.jokers.config and G.jokers.config.card_limit) or 5
  local c_count = (G.consumeables and G.consumeables.cards and #G.consumeables.cards) or 0
  local c_limit = (G.consumeables and G.consumeables.config and G.consumeables.config.card_limit) or 2
  local unseeded_fair = G.GAME and not G.GAME.seeded and not G.GAME.challenge
  local prof = G.PROFILES and G.SETTINGS and G.PROFILES[G.SETTINGS.profile]
  local pc_bought = (prof and prof.career_stats and prof.career_stats.c_playing_cards_bought) or 0

  -- 0. Use free consumables sitting in inventory during shop to clear slots (Planets, Hermit, Temperance)
  if G.consumeables and G.consumeables.cards then
    for idx, c in ipairs(G.consumeables.cards) do
      local ck = center_key(c)
      local cset = c.ability and c.ability.set
      if (cset == "Planet" or ck == "c_hermit" or ck == "c_temperance" or ck == "c_high_priestess" or ck == "c_emperor")
        and c.can_use_consumeable and c:can_use_consumeable() then
        return { method = "use", params = { consumable = idx - 1 }, reason = "Use consumable in shop (" .. ck .. ")" }
      end
    end
  end

  -- 1. Check Vouchers (undiscovered vouchers FIRST, ROI goal <= Ante 4, Magic Trick if pc_bought < 20, strong vouchers)
  if G.shop_vouchers and G.shop_vouchers.cards then
    for idx, v in ipairs(G.shop_vouchers.cards) do
      local vk = center_key(v)
      local cost = v.cost or 10
      local undisc = unseeded_fair and v.config and v.config.center and not v.config.center.discovered
      local want_v = false
      local why = ""
      if undisc then
        want_v, why = true, "Discover new Voucher " .. vk
      elseif goal == "roi" and ante <= 4 then
        want_v, why = true, "Redeem Voucher for ROI (<= Ante 4)"
      elseif vk == "v_magic_trick" and pc_bought < 20 and goal ~= "tiny_hands" then
        want_v, why = true, "Redeem Magic Trick to unlock Illusion (playing cards bought)"
      elseif (vk == "v_clearance_sale" or vk == "v_liquidation" or vk == "v_grabber" or vk == "v_nacho_tong"
        or vk == "v_overstock_norm" or vk == "v_paint_brush" or vk == "v_antimatter" or vk == "v_seed_money"
        or (goal == "astronomy" and (vk == "v_planet_merchant" or vk == "v_planet_tycoon" or vk == "v_telescope")))
        and avail >= cost + 5 then
        want_v, why = true, "Redeem strong Voucher " .. vk
      end
      if want_v and cost <= avail and v.children and v.children.buy_button then
        return { method = "buy", params = { voucher = idx - 1 }, reason = why }
      end
    end
  end

  -- 2. Check Shop Cards (Jokers, Planets/Tarots, Playing Cards)
  if G.shop_jokers and G.shop_jokers.cards then
    for idx, c in ipairs(G.shop_jokers.cards) do
      local ck = center_key(c)
      local cost = c.cost or 0
      local cset = c.ability and c.ability.set
      local undisc = unseeded_fair and c.config and c.config.center and not c.config.center.discovered
      if cost <= avail and c.children and c.children.buy_button then
        -- Immediate buy for c_eris or any undiscovered card!
        if undisc then
          if cset == "Joker" and j_count < j_limit then
            return { method = "buy", params = { card = idx - 1 }, reason = "Discover new Joker " .. ck }
          elseif (cset == "Planet" or cset == "Tarot" or cset == "Spectral") and c_count < c_limit then
            return { method = "buy", params = { card = idx - 1 }, reason = "Discover new consumable " .. ck }
          end
        end
        -- Buy playing cards from shop if v_illusion not yet unlocked (< 20 bought) and not chasing tiny_hands!
        if (cset == "Default" or cset == "Enhanced") and pc_bought < 20 and goal ~= "tiny_hands" then
          return { method = "buy", params = { card = idx - 1 }, reason = string.format("Buy playing card for Illusion unlock (%d/20)", pc_bought + 1) }
        end
        -- Goal consumables
        if (cset == "Tarot" or cset == "Planet" or cset == "Spectral") and c_count < c_limit then
          if ck == "c_eris"
            or (goal == "tiny_hands" and ck == "c_hanged_man")
            or (goal == "flushed" and (ck == "c_lovers" or ck == "c_death"))
            or (goal == "shattered" and (ck == "c_justice" or ck == "c_death"))
            or ((ck == "c_hermit" or ck == "c_temperance") and avail >= cost)
          then
            return { method = "buy", params = { card = idx - 1 }, reason = "Buy tactical consumable " .. ck }
          end
        end
        -- Jokers: buy strong / goal-weighted jokers!
        if cset == "Joker" then
          local val = HIGH_VALUE_JOKERS[ck] or 45
          local weights_state = BB_WEIGHTS and BB_WEIGHTS.read()
          if weights_state and weights_state.weights and (weights_state.weights[ck] or 1) >= 20 then
            val = math.max(val, 88)
          end
          if goal == "roi" and ante <= 4 and avail - cost < 10 and val < 85 then
            -- Save money for Ante <= 4 vouchers during ROI!
          elseif j_count < j_limit and (val >= 65 or (j_count < 2 and ante <= 2)) then
            return { method = "buy", params = { card = idx - 1 }, reason = string.format("Buy Joker %s (score %d)", ck, val) }
          elseif j_count >= j_limit and val >= 85 then
            -- Replace weakest non-eternal joker if significantly weaker
            local worst_j, worst_val = nil, 999
            for ji, owned in ipairs(G.jokers.cards) do
              local ok_sell = not (owned.ability and owned.ability.eternal)
              local ok_key = center_key(owned)
              local oval = HIGH_VALUE_JOKERS[ok_key] or 40
              if weights_state and weights_state.weights and (weights_state.weights[ok_key] or 1) >= 20 then
                oval = math.max(oval, 82)
              end
              if ok_sell and oval < worst_val then
                worst_val, worst_j = oval, ji
              end
            end
            if worst_j and val >= worst_val + 20 then
              return { method = "sell", params = { joker = worst_j - 1 }, reason = "Sell weaker Joker to make room for " .. ck }
            end
          end
        end
      end
    end
  end

  -- 3. Check Booster Packs
  if G.shop_booster and G.shop_booster.cards then
    for idx, p in ipairs(G.shop_booster.cards) do
      local pk = center_key(p)
      local cost = p.cost or 4
      local reserve = (goal == "roi" and ante <= 4) and 10 or 4
      if cost <= (avail - reserve) or cost == 0 then
        local want_p = false
        if pk:find("arcana") or pk:find("spectral") then
          want_p = true
        elseif pk:find("buffoon") and (j_count < j_limit or goal == "completionist") then
          want_p = true
        elseif pk:find("celestial") and (goal == "astronomy" or avail >= 18) then
          want_p = true
        end
        if want_p and p.children and p.children.buy_button then
          return { method = "buy", params = { pack = idx - 1 }, reason = "Open Booster Pack " .. pk }
        end
      end
    end
  end

  -- 4. Reroll if flush with cash (except when preserving money or chasing no-reroll achievement)
  local reroll_cost = (G.GAME and G.GAME.current_round and G.GAME.current_round.reroll_cost) or 5
  local reserve_floor = (goal == "roi" and ante <= 4) and 15 or 25
  if reroll_cost == 0 or (avail - reroll_cost >= reserve_floor and goal ~= "roi") then
    return { method = "reroll", params = {}, reason = "Reroll shop with surplus cash" }
  end

  return { method = "next_round", params = {}, reason = "Finish shop and proceed to Blind Select" }
end

local function choose_pack(goal)
  if not (G.pack_cards and G.pack_cards.cards and #G.pack_cards.cards > 0) then
    return { method = "pack", params = { skip = true }, reason = "Empty pack -> skip" }
  end
  local hand_cards = (G.hand and G.hand.cards) or {}
  local hn = #hand_cards
  local j_count = (G.jokers and G.jokers.cards and #G.jokers.cards) or 0
  local j_limit = (G.jokers and G.jokers.config and G.jokers.config.card_limit) or 5
  local unseeded_fair = G.GAME and not G.GAME.seeded and not G.GAME.challenge

  local best_i, best_score, best_targets, best_reason = nil, -1, nil, ""

  for idx, c in ipairs(G.pack_cards.cards) do
    local ck = center_key(c)
    local cset = c.ability and c.ability.set
    local undisc = unseeded_fair and c.config and c.config.center and not c.config.center.discovered
    local score = 10
    local targets = nil
    local ok_pick = true

    if cset == "Joker" then
      if j_count >= j_limit and not (c.edition and c.edition.negative) then
        ok_pick = false
      else
        score = HIGH_VALUE_JOKERS[ck] or 50
        if undisc then score = 500 end
      end
    elseif cset == "Planet" then
      score = (ck == "c_eris" or undisc) and 1000 or 55
    elseif cset == "Default" or cset == "Enhanced" then
      if goal == "tiny_hands" then
        ok_pick = false
      else
        score = is_enhancement(c, "Glass Card") and 75 or is_enhancement(c, "Wild Card") and 75 or is_enhancement(c, "Steel Card") and 70 or 35
      end
    elseif cset == "Tarot" or cset == "Spectral" then
      local center = G.P_CENTERS and G.P_CENTERS[ck]
      local max_h = (ck == "c_aura" and 1) or (center and center.config and center.config.max_highlighted) or nil
      local min_h = (ck == "c_aura" and 1) or (center and center.config and (center.config.min_highlighted or (max_h and 1))) or nil
      if ck == "c_ankh" and j_count == 0 then
        ok_pick = false
      elseif ck == "c_ectoplasm" and j_count == 0 then
        ok_pick = false
      elseif ck == "c_hex" and j_count == 0 then
        ok_pick = false
      elseif ck == "c_wraith" and j_count >= j_limit then
        ok_pick = false
      elseif ck == "c_judgement" and j_count >= j_limit then
        ok_pick = false
      elseif ck == "c_wheel_of_fortune" and j_count == 0 then
        ok_pick = false
      elseif min_h then
        if hn < min_h then
          ok_pick = false
        else
          -- Pick smart target indices in G.hand (0-based!)
          if ck == "c_hanged_man" then
            local pick_n = math.min(max_h, hn)
            targets = {}
            for ti = 1, pick_n do targets[ti] = ti - 1 end
            score = (goal == "tiny_hands" or not is_earned("tiny_hands")) and 300 or 80
          elseif ck == "c_lovers" then
            targets = { 0 }
            for hi = 1, hn do
              if not is_enhancement(hand_cards[hi], "Wild Card") then targets = { hi - 1 }; break end
            end
            score = (goal == "flushed" or not is_earned("flushed")) and 320 or 55
          elseif ck == "c_justice" then
            targets = { 0 }
            for hi = 1, hn do
              if not is_enhancement(hand_cards[hi], "Glass Card") then targets = { hi - 1 }; break end
            end
            score = (goal == "shattered" or not is_earned("shattered")) and 320 or 70
          elseif ck == "c_death" and hn >= 2 then
            -- Death converts LEFT selected card into RIGHT selected card! Put target template at higher index!
            local best_hi = hn
            for hi = 2, hn do
              if is_enhancement(hand_cards[hi], "Wild Card") or is_enhancement(hand_cards[hi], "Glass Card") or is_enhancement(hand_cards[hi], "Steel Card") then
                best_hi = hi; break
              end
            end
            targets = { 0, best_hi - 1 }
            score = 180
          elseif ck == "c_cryptid" then
            local best_hi = 1
            for hi = 1, hn do
              if is_enhancement(hand_cards[hi], "Wild Card") or is_enhancement(hand_cards[hi], "Glass Card") or is_enhancement(hand_cards[hi], "Steel Card") then
                best_hi = hi; break
              end
            end
            targets = (goal == "tiny_hands") and nil or { best_hi - 1 }
            ok_pick = (goal ~= "tiny_hands")
            score = 220
          elseif ck == "c_devil" then
            targets = { 0 }
            score = (not is_unlocked("j_ticket") or not is_unlocked("j_certificate")) and 160 or 65
          elseif ck == "c_deja_vu" or ck == "c_talisman" or ck == "c_trance" or ck == "c_medium" or ck == "c_aura" then
            targets = { 0 }
            score = (ck == "c_talisman" and not is_unlocked("j_certificate")) and 200 or 85
          else
            local pick_n = math.min(min_h, hn)
            targets = {}
            for ti = 1, pick_n do targets[ti] = ti - 1 end
            score = 50
          end
        end
      else
        if ck == "c_soul" then
          score = (j_count < j_limit) and 1000 or -1
          ok_pick = (j_count < j_limit)
        elseif ck == "c_black_hole" then
          score = 400
        elseif ck == "c_immolate" then
          ok_pick = (hn >= 5)
          score = (goal == "tiny_hands" or not is_earned("tiny_hands")) and 450 or 180
        elseif ck == "c_hermit" or ck == "c_temperance" then
          score = 130
        elseif ck == "c_ouija" or ck == "c_ectoplasm" then
          score = (not is_unlocked("v_palette")) and 200 or 75
        else
          score = 55
        end
      end
      if undisc and ok_pick then score = math.max(score, 500) end
    end

    -- Verify card:can_use_consumeable() if it's an immediate-use consumable in pack
    if ok_pick and (cset == "Tarot" or cset == "Spectral" or cset == "Planet") and c.can_use_consumeable then
      if targets then
        G.hand:unhighlight_all()
        for _, t0 in ipairs(targets) do
          if G.hand.cards[t0 + 1] then G.hand.cards[t0 + 1]:click() end
        end
        local can = c:can_use_consumeable()
        G.hand:unhighlight_all()
        if not can then ok_pick = false end
      else
        if not c:can_use_consumeable() then ok_pick = false end
      end
    end

    if ok_pick and score > best_score then
      best_score = score
      best_i = idx - 1
      best_targets = targets
      best_reason = string.format("Pick %s from pack (score %d)", ck, score)
    end
  end

  if best_i ~= nil and best_score > 0 then
    local p = { card = best_i }
    if best_targets then p.targets = best_targets end
    return { method = "pack", params = p, reason = best_reason }
  end

  return { method = "pack", params = { skip = true }, reason = "Skip remaining pack choices" }
end

function SOLVER.choose_action(goal)
  local report = BB_ACHIEVEMENTS.get_report()
  local active_goal = (not goal or goal == "auto") and BB_ACHIEVEMENTS.pick_next_goal(report) or goal
  local st = G and G.STATE

  if st == G.STATES.MENU then
    local plan = BB_ACHIEVEMENTS.build_plan(active_goal, report)
    if plan.challenge then
      return { method = "start", params = { challenge = plan.challenge }, reason = "Start planned Challenge " .. plan.challenge, goal = active_goal }
    end
    return { method = "start", params = { deck = plan.deck, stake = plan.stake }, reason = "Start planned run " .. plan.deck .. "/" .. plan.stake, goal = active_goal }
  elseif st == G.STATES.GAME_OVER then
    return { method = "menu", params = {}, reason = "Game over -> return to menu", goal = active_goal }
  elseif st == G.STATES.ROUND_EVAL then
    if G.GAME and G.GAME.won then
      -- Continue Endless Mode up to Ante 11 ONLY if actively chasing single-run scaling goals (_100000k, tiny_hands, astronomy)
      local ante = (G.GAME.round_resets and G.GAME.round_resets.ante) or 8
      if (active_goal == "_100000k" or active_goal == "tiny_hands" or active_goal == "astronomy") and not report.earned_set[active_goal] and ante <= 11 then
        return { method = "cash_out", params = {}, reason = "Run won -> enter Endless Mode for " .. active_goal, goal = active_goal }
      end
      return { method = "menu", params = {}, reason = "Run won -> bank victory and return to menu", goal = active_goal }
    end
    return { method = "cash_out", params = {}, reason = "Cash out round rewards", goal = active_goal }
  elseif st == G.STATES.BLIND_SELECT then
    local act = choose_blind_select(active_goal)
    act.goal = active_goal
    return act
  elseif st == G.STATES.SELECTING_HAND then
    local act, err = choose_selecting_hand(active_goal)
    if act then act.goal = active_goal end
    return act, err
  elseif st == G.STATES.SHOP then
    local act = choose_shop(active_goal)
    act.goal = active_goal
    return act
  elseif st == G.STATES.SMODS_BOOSTER_OPENED then
    local act = choose_pack(active_goal)
    act.goal = active_goal
    return act
  end

  return nil, "No automatic action available in current state: " .. tostring(st)
end

return SOLVER
