-- Extended start.lua (100% backward compatible with coder/balatrobot + challenge & continue support).

local DECK_ENUM_TO_NAME = {
  RED = "Red Deck",
  BLUE = "Blue Deck",
  YELLOW = "Yellow Deck",
  GREEN = "Green Deck",
  BLACK = "Black Deck",
  MAGIC = "Magic Deck",
  NEBULA = "Nebula Deck",
  GHOST = "Ghost Deck",
  ABANDONED = "Abandoned Deck",
  CHECKERED = "Checkered Deck",
  ZODIAC = "Zodiac Deck",
  PAINTED = "Painted Deck",
  ANAGLYPH = "Anaglyph Deck",
  PLASMA = "Plasma Deck",
  ERRATIC = "Erratic Deck",
}

local STAKE_ENUM_TO_NUMBER = {
  WHITE = 1,
  RED = 2,
  GREEN = 3,
  BLACK = 4,
  BLUE = 5,
  PURPLE = 6,
  ORANGE = 7,
  GOLD = 8,
}

local socket_ok, socket = pcall(require, "socket")
local start_nonce = 0

local function refresh_hover_entropy()
  start_nonce = start_nonce + 1
  if G and G.CONTROLLER and G.CONTROLLER.cursor_hover then
    local now = (socket_ok and socket and socket.gettime and socket.gettime()) or os.clock()
    G.CONTROLLER.cursor_hover.time = (now * 1000.0) % 900000 + start_nonce * 137.719
    if G.CONTROLLER.cursor_hover.T then
      G.CONTROLLER.cursor_hover.T.x = ((start_nonce * 53) % 97) * 0.37
      G.CONTROLLER.cursor_hover.T.y = ((start_nonce * 29) % 89) * 0.41
    end
  end
end

if generate_starting_seed and not _G.__BB_WRAPPED_SEED then
  _G.__BB_WRAPPED_SEED = true
  local orig_gen_seed = generate_starting_seed
  generate_starting_seed = function(...)
    refresh_hover_entropy()
    return orig_gen_seed(...)
  end
end

local function find_challenge(id_or_index)
  if not (G and G.CHALLENGES) then
    return nil
  end
  if type(id_or_index) == "number" then
    return G.CHALLENGES[id_or_index]
  end
  local as_num = tonumber(id_or_index)
  if as_num and G.CHALLENGES[as_num] then
    return G.CHALLENGES[as_num]
  end
  for _, ch in ipairs(G.CHALLENGES) do
    if ch.id == id_or_index or ch.name == id_or_index then
      return ch
    end
  end
  return nil
end

---@type Endpoint
return {
  name = "start",
  description = "Start a new game run (deck+stake or challenge) or continue a saved run",

  schema = {
    deck = {
      type = "string",
      required = false,
      description = "Deck enum value (e.g., 'RED', 'YELLOW', 'ABANDONED', 'PLASMA')",
    },
    stake = {
      type = "string",
      required = false,
      description = "Stake enum value ('WHITE'..'GOLD')",
    },
    seed = {
      type = "string",
      required = false,
      description = "Optional seed for the run (omit for achievement-eligible unseeded runs)",
    },
    challenge = {
      type = "string",
      required = false,
      description = "Optional challenge id (e.g., 'c_omelette_1') or 1-based index string",
    },
    continue = {
      type = "boolean",
      required = false,
      description = "Set true to resume the current profile's saved run",
    },
  },

  requires_state = { G.STATES.MENU, G.STATES.GAME_OVER, G.STATES.ROUND_EVAL },

  execute = function(args, send_response)
    sendDebugMessage("Init start()", "BB.ENDPOINTS")
    G.SETTINGS.paused = false
    if G.OVERLAY_MENU then
      G.FUNCS.exit_overlay_menu()
    end

    -- Mode 1: Continue saved run
    if args.continue then
      local saved = G.SAVED_GAME
      if not saved and get_compressed then
        local raw = get_compressed(G.SETTINGS.profile .. "/save.jkr")
        if raw ~= nil then
          saved = STR_UNPACK(raw)
        end
      end
      if not saved then
        send_response({
          message = "No saved run available to continue",
          name = BB_ERROR_NAMES.BAD_REQUEST,
        })
        return
      end
      G.FUNCS.start_run(nil, { savetext = saved })
      G.E_MANAGER:add_event(Event({
        no_delete = true,
        trigger = "condition",
        blocking = false,
        func = function()
          local done = G.STAGE == G.STAGES.RUN and G.STATE_COMPLETE
          if done then
            send_response(BB_GAMESTATE.get_gamestate())
          end
          return done
        end,
      }))
      return
    end

    -- Mode 2: Challenge run
    if args.challenge then
      local ch = find_challenge(args.challenge)
      if not ch then
        send_response({
          message = "Unknown challenge: " .. tostring(args.challenge),
          name = BB_ERROR_NAMES.BAD_REQUEST,
        })
        return
      end
      G.FUNCS.setup_run({ config = {} })
      if G.OVERLAY_MENU then
        G.FUNCS.exit_overlay_menu()
      end
      if not args.seed then
        refresh_hover_entropy()
      end
      G.FUNCS.start_run(nil, { stake = 1, challenge = ch })
      G.E_MANAGER:add_event(Event({
        no_delete = true,
        trigger = "condition",
        blocking = false,
        func = function()
          local on_deck = G.GAME and G.GAME.blind_on_deck
          local opt = on_deck and G.blind_select_opts and G.blind_select_opts[string.lower(on_deck)]
          local done = not not (on_deck and opt and G.STATE_COMPLETE)
          if done then
            send_response(BB_GAMESTATE.get_gamestate())
          end
          return done
        end,
      }))
      return
    end

    -- Mode 3: Standard Deck + Stake run (100% coder/balatrobot compatible)
    local stake_key = args.stake or "WHITE"
    local deck_key = args.deck or "RED"

    local stake_number = STAKE_ENUM_TO_NUMBER[stake_key]
    if not stake_number then
      send_response({
        message = "Invalid stake enum. Must be one of: WHITE, RED, GREEN, BLACK, BLUE, PURPLE, ORANGE, GOLD. Got: "
          .. tostring(stake_key),
        name = BB_ERROR_NAMES.BAD_REQUEST,
      })
      return
    end

    local deck_name = DECK_ENUM_TO_NAME[deck_key]
    if not deck_name then
      send_response({
        message = "Invalid deck enum. Must be one of: RED, BLUE, YELLOW, GREEN, BLACK, MAGIC, NEBULA, GHOST, ABANDONED, CHECKERED, ZODIAC, PAINTED, ANAGLYPH, PLASMA, ERRATIC. Got: "
          .. tostring(deck_key),
        name = BB_ERROR_NAMES.BAD_REQUEST,
      })
      return
    end

    local deck_found = nil
    if G.P_CENTER_POOLS and G.P_CENTER_POOLS.Back then
      for _, deck_data in pairs(G.P_CENTER_POOLS.Back) do
        if deck_data.name == deck_name then
          deck_found = deck_data
          if G.GAME and G.GAME.selected_back and G.GAME.selected_back.change_to then
            G.GAME.selected_back:change_to(deck_data)
          end
          if G.GAME and G.GAME.viewed_back and G.GAME.viewed_back.change_to then
            G.GAME.viewed_back:change_to(deck_data)
          end
          break
        end
      end
    end

    if not deck_found then
      send_response({
        message = "Deck not found in game data: " .. deck_name,
        name = BB_ERROR_NAMES.INTERNAL_ERROR,
      })
      return
    end

    if G.PROFILES and G.SETTINGS and G.PROFILES[G.SETTINGS.profile] and G.PROFILES[G.SETTINGS.profile].MEMORY then
      G.PROFILES[G.SETTINGS.profile].MEMORY.deck = deck_name
      G.PROFILES[G.SETTINGS.profile].MEMORY.stake = stake_number
    end

    local run_params = { stake = stake_number, deck_choice = deck_found }
    if args.seed then
      run_params.seed = args.seed
    else
      refresh_hover_entropy()
    end

    G.FUNCS.start_run(nil, run_params)

    G.E_MANAGER:add_event(Event({
      no_delete = true,
      trigger = "condition",
      blocking = false,
      func = function()
        local done = (
          G.GAME.blind_on_deck ~= nil
          and G.blind_select_opts ~= nil
          and (
            (G.blind_select_opts["small"] and G.blind_select_opts["small"]:get_UIE_by_ID("tag_Small") ~= nil)
            or G.STATE_COMPLETE
          )
        )
        if done then
          send_response(BB_GAMESTATE.get_gamestate())
        end
        return done
      end,
    }))
  end,
}
