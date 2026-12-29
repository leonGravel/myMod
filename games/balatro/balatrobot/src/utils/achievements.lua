-- Achievement & Collection Inspector + JokerWeights Preset Planner.

local ACH = {}

ACH.ALL_ACHIEVEMENTS = {
  "ante_up", "ante_upper", "heads_up", "low_stakes", "mid_stakes", "high_stakes",
  "card_player", "card_discarder", "nest_egg", "flushed", "speedrunner", "roi",
  "shattered", "royale", "retrograde", "_10k", "_1000k", "_100000k",
  "tiny_hands", "big_hands", "you_get_what_you_get", "rule_bender", "rule_breaker",
  "legendary", "astronomy", "cartomancy", "clairvoyance", "extreme_couponer",
  "completionist", "completionist_plus", "completionist_plus_plus",
}

ACH.AUTO_PRIORITY = {
  "astronomy",
  "roi",
  "shattered",
  "flushed",
  "tiny_hands",
  "_100000k",
  "extreme_couponer",
  "completionist",
  "rule_bender",
  "rule_breaker",
  "ante_up", "ante_upper", "heads_up", "speedrunner", "you_get_what_you_get",
  "nest_egg", "royale", "retrograde", "_10k", "_1000k", "big_hands",
  "card_player", "card_discarder", "cartomancy", "clairvoyance", "legendary",
  "low_stakes", "mid_stakes", "high_stakes",
  "completionist_plus",
  "completionist_plus_plus",
}

local DECK_KEY_TO_ENUM = {
  b_red = "RED", b_blue = "BLUE", b_yellow = "YELLOW", b_green = "GREEN", b_black = "BLACK",
  b_magic = "MAGIC", b_nebula = "NEBULA", b_ghost = "GHOST", b_abandoned = "ABANDONED",
  b_checkered = "CHECKERED", b_zodiac = "ZODIAC", b_painted = "PAINTED",
  b_anaglyph = "ANAGLYPH", b_plasma = "PLASMA", b_erratic = "ERRATIC",
}

local STAKE_NUM_TO_ENUM = {
  [1] = "WHITE", [2] = "RED", [3] = "GREEN", [4] = "BLACK",
  [5] = "BLUE", [6] = "PURPLE", [7] = "ORANGE", [8] = "GOLD",
}

local function get_profile()
  if not (G and G.PROFILES and G.SETTINGS and G.SETTINGS.profile) then
    return nil
  end
  return G.PROFILES[G.SETTINGS.profile]
end

local function has_gold_sticker(prof, joker_key)
  if not (prof and prof.joker_usage and prof.joker_usage[joker_key]) then
    return false
  end
  local wins = prof.joker_usage[joker_key].wins
  return (wins and (wins[8] or 0) > 0) or false
end

local function get_max_stake_won(prof, deck_key)
  if get_deck_win_stake then
    local ok, res = pcall(get_deck_win_stake, deck_key)
    if ok and type(res) == "number" then
      return res
    end
  end
  if not (prof and prof.deck_usage and prof.deck_usage[deck_key]) then
    return 0
  end
  local wins = prof.deck_usage[deck_key].wins or {}
  local best = 0
  for s, cnt in pairs(wins) do
    if type(s) == "number" and cnt > 0 and s > best then
      best = s
    end
  end
  return best
end

function ACH.get_report()
  if fetch_achievements and not (G and G.ACHIEVEMENTS) then
    pcall(fetch_achievements)
  end

  local earned_map = (G and G.SETTINGS and G.SETTINGS.ACHIEVEMENTS_EARNED) or {}
  local earned, missing, earned_set = {}, {}, {}
  for _, k in ipairs(ACH.ALL_ACHIEVEMENTS) do
    local ok = not not (earned_map[k] or (G and G.ACHIEVEMENTS and G.ACHIEVEMENTS[k] and G.ACHIEVEMENTS[k].earned))
    if ok then
      earned[#earned + 1] = k
      earned_set[k] = true
    else
      missing[#missing + 1] = k
    end
  end

  local prof = get_profile()
  local undisc = { jokers = {}, planets = {}, vouchers = {}, tarots = {}, spectrals = {} }
  local locked = { jokers = {}, vouchers = {} }
  local unstickered_jokers = {}

  if G and G.P_CENTERS then
    for k, c in pairs(G.P_CENTERS) do
      if type(c) == "table" and not c.omit and not c.mod then
        if c.set == "Joker" and k:match("^j_") then
          if c.unlocked == false then
            locked.jokers[#locked.jokers + 1] = k
          elseif not c.discovered then
            undisc.jokers[#undisc.jokers + 1] = k
          end
          if not has_gold_sticker(prof, k) then
            unstickered_jokers[#unstickered_jokers + 1] = k
          end
        elseif c.set == "Planet" and k:match("^c_") then
          if not c.discovered then
            undisc.planets[#undisc.planets + 1] = k
          end
        elseif c.set == "Voucher" and k:match("^v_") then
          if c.unlocked == false then
            locked.vouchers[#locked.vouchers + 1] = k
          elseif not c.discovered then
            undisc.vouchers[#undisc.vouchers + 1] = k
          end
        elseif c.set == "Tarot" and k:match("^c_") then
          if not c.discovered then
            undisc.tarots[#undisc.tarots + 1] = k
          end
        elseif c.set == "Spectral" and k:match("^c_") then
          if not c.discovered then
            undisc.spectrals[#undisc.spectrals + 1] = k
          end
        end
      end
    end
  end

  for _, list in pairs(undisc) do table.sort(list) end
  for _, list in pairs(locked) do table.sort(list) end
  table.sort(unstickered_jokers)

  local challenges_done, challenges_total, challenges_todo = 0, 0, {}
  if G and G.CHALLENGES then
    local completed = (prof and prof.challenge_progress and prof.challenge_progress.completed) or {}
    local unlocked_n = (prof and prof.challenges_unlocked) or #G.CHALLENGES
    for idx, ch in ipairs(G.CHALLENGES) do
      challenges_total = challenges_total + 1
      if completed[ch.id] then
        challenges_done = challenges_done + 1
      else
        challenges_todo[#challenges_todo + 1] = {
          index = idx,
          id = ch.id,
          name = ch.name or ch.id,
          unlocked = idx <= unlocked_n,
        }
      end
    end
  end

  local decks_todo = {}
  local deck_keys = {
    "b_red", "b_blue", "b_yellow", "b_green", "b_black",
    "b_magic", "b_nebula", "b_ghost", "b_abandoned", "b_checkered",
    "b_zodiac", "b_painted", "b_anaglyph", "b_plasma", "b_erratic",
  }
  for _, dk in ipairs(deck_keys) do
    local c = G and G.P_CENTERS and G.P_CENTERS[dk]
    if not c or c.unlocked ~= false then
      local max_s = get_max_stake_won(prof, dk)
      if max_s < 8 then
        local next_s = math.min(8, max_s + 1)
        decks_todo[#decks_todo + 1] = {
          deck_key = dk,
          deck = DECK_KEY_TO_ENUM[dk],
          max_stake_won = max_s,
          next_stake_num = next_s,
          next_stake = STAKE_NUM_TO_ENUM[next_s],
        }
      end
    end
  end
  table.sort(decks_todo, function(a, b)
    if a.max_stake_won ~= b.max_stake_won then
      return a.max_stake_won > b.max_stake_won
    end
    return a.deck_key < b.deck_key
  end)

  local career = (prof and prof.career_stats) or {}
  local tallies = {}
  if G and G.DISCOVER_TALLIES then
    for k, v in pairs(G.DISCOVER_TALLIES) do
      if type(v) == "table" then
        tallies[k] = { tally = v.tally or 0, of = v.of or 0 }
      end
    end
  end

  return {
    profile = (G and G.SETTINGS and G.SETTINGS.profile) or 1,
    earned = earned,
    earned_set = earned_set,
    earned_count = #earned,
    total_count = #ACH.ALL_ACHIEVEMENTS,
    missing = missing,
    missing_count = #missing,
    undiscovered = undisc,
    locked = locked,
    discover_tallies = tallies,
    career_stats = {
      playing_cards_bought = career.c_playing_cards_bought or 0,
      cards_played = career.c_cards_played or 0,
      cards_discarded = career.c_cards_discarded or 0,
      vouchers_bought = career.c_vouchers_bought or 0,
      wins = career.c_wins or 0,
    },
    challenges = {
      completed_count = challenges_done,
      total_count = challenges_total,
      todo = challenges_todo,
    },
    decks_todo = decks_todo,
    unstickered_jokers_count = #unstickered_jokers,
    unstickered_jokers = unstickered_jokers,
  }
end

function ACH.pick_next_goal(report)
  report = report or ACH.get_report()
  for _, g in ipairs(ACH.AUTO_PRIORITY) do
    if not report.earned_set[g] then
      return g
    end
  end
  return report.missing[1] or "completionist_plus_plus"
end

local function pick_unlocked_deck(candidates)
  for _, dk in ipairs(candidates) do
    local c = G and G.P_CENTERS and G.P_CENTERS[dk]
    if not c or c.unlocked ~= false then
      return DECK_KEY_TO_ENUM[dk] or "RED"
    end
  end
  return "RED"
end

function ACH.build_plan(goal, report)
  report = report or ACH.get_report()
  local target = (not goal or goal == "auto") and ACH.pick_next_goal(report) or goal
  local plan = {
    goal = target,
    deck = "YELLOW",
    stake = "WHITE",
    challenge = nil,
    weights = {},
  }

  local function boost_undiscovered(w)
    for _, jk in ipairs(report.undiscovered.jokers) do
      w[jk] = 50
    end
  end

  if target == "astronomy" then
    plan.deck = pick_unlocked_deck({ "b_erratic", "b_magic", "b_ghost", "b_yellow" })
    plan.weights = {
      j_dna = 50, j_blueprint = 50, j_trading = 50, j_sixth_sense = 50,
      j_cartomancer = 50, j_vagabond = 50, j_hallucination = 50,
      j_constellation = 20, j_golden = 20, j_mail = 20,
    }
    boost_undiscovered(plan.weights)
  elseif target == "roi" then
    plan.deck = pick_unlocked_deck({ "b_anaglyph", "b_yellow", "b_green", "b_red" })
    plan.weights = {
      j_golden = 50, j_mail = 50, j_to_the_moon = 50, j_rocket = 50,
      j_business = 50, j_delayed_grat = 50, j_cloud_9 = 50,
      j_gros_michel = 50, j_half = 50, j_abstract = 50,
      j_photograph = 50, j_hanging_chad = 50, j_riff_raff = 50,
    }
  elseif target == "shattered" then
    plan.deck = pick_unlocked_deck({ "b_magic", "b_abandoned", "b_ghost", "b_yellow" })
    plan.weights = {
      j_hanging_chad = 50, j_hack = 50, j_sock_and_buskin = 50, j_seltzer = 50,
      j_dna = 50, j_cartomancer = 50, j_vagabond = 50, j_hallucination = 50,
      j_blueprint = 50, j_glass = 50, j_dusk = 20,
    }
  elseif target == "flushed" then
    plan.deck = pick_unlocked_deck({ "b_magic", "b_ghost", "b_yellow", "b_abandoned" })
    plan.weights = {
      j_dna = 50, j_cartomancer = 50, j_vagabond = 50, j_hallucination = 50,
      j_blueprint = 50, j_four_fingers = 20, j_smeared = 20, j_golden = 20,
    }
  elseif target == "tiny_hands" then
    plan.deck = pick_unlocked_deck({ "b_abandoned", "b_magic", "b_ghost", "b_yellow" })
    plan.weights = {
      j_trading = 50, j_sixth_sense = 50, j_cartomancer = 50, j_vagabond = 50,
      j_hallucination = 50, j_erosion = 50, j_blueprint = 50, j_hanging_chad = 50,
      j_hack = 20, j_golden = 20,
    }
  elseif target == "_100000k" then
    plan.deck = pick_unlocked_deck({ "b_plasma", "b_ghost", "b_magic", "b_yellow" })
    plan.weights = {
      j_photograph = 50, j_hanging_chad = 50, j_blueprint = 50, j_brainstorm = 50,
      j_sock_and_buskin = 50, j_baron = 50, j_mime = 50, j_dna = 50,
      j_dusk = 20, j_seltzer = 20, j_steel_joker = 20, j_glass = 20,
    }
  elseif target == "extreme_couponer" or target == "completionist" then
    plan.deck = pick_unlocked_deck({ "b_anaglyph", "b_yellow", "b_ghost", "b_magic" })
    plan.weights = {
      j_golden = 50, j_mail = 50, j_to_the_moon = 50, j_rocket = 50,
      j_blueprint = 50, j_cartomancer = 20, j_photograph = 20, j_hanging_chad = 20,
    }
    boost_undiscovered(plan.weights)
  elseif target == "rule_bender" or target == "rule_breaker" then
    local ch = nil
    for _, item in ipairs(report.challenges.todo) do
      if item.unlocked then ch = item; break end
    end
    ch = ch or report.challenges.todo[1]
    if ch then
      plan.challenge = ch.id
    end
    plan.weights = {
      j_blueprint = 50, j_photograph = 50, j_hanging_chad = 50, j_hologram = 50,
      j_card_sharp = 50, j_cavendish = 50, j_constellation = 50, j_supernova = 20,
      j_golden = 20, j_green_joker = 20, j_ride_the_bus = 20,
    }
  elseif target == "completionist_plus" or target == "low_stakes" or target == "mid_stakes" or target == "high_stakes" then
    local todo = report.decks_todo[1]
    plan.deck = (todo and todo.deck) or pick_unlocked_deck({ "b_ghost", "b_yellow", "b_checkered" })
    plan.stake = (todo and todo.next_stake) or "GOLD"
    plan.weights = {
      j_blueprint = 50, j_photograph = 50, j_hanging_chad = 50, j_card_sharp = 50,
      j_hologram = 50, j_constellation = 50, j_cavendish = 50, j_supernova = 20,
      j_green_joker = 20, j_burglar = 20, j_golden = 20, j_mail = 20,
    }
  else
    plan.deck = pick_unlocked_deck({ "b_ghost", "b_yellow", "b_checkered", "b_plasma" })
    plan.stake = (target == "completionist_plus_plus") and "GOLD" or "WHITE"
    plan.weights = {
      j_blueprint = 50, j_photograph = 50, j_hanging_chad = 50,
      j_card_sharp = 20, j_hologram = 20, j_constellation = 20,
    }
    local added = 0
    for _, jk in ipairs(report.unstickered_jokers) do
      if added >= 14 then break end
      local c = G and G.P_CENTERS and G.P_CENTERS[jk]
      if c and c.unlocked ~= false and c.rarity ~= 4 and c.rarity ~= "Legendary" then
        plan.weights[jk] = 50
        added = added + 1
      end
    end
  end

  return plan
end

return ACH
