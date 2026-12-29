-- Unit & simulation test suite for BalatroBot Achievement Edition + JokerWeights interop.
local src_root = MOD_SRC_ROOT or (arg and arg[1]) or 'src/'
local jw_path = JOKER_WEIGHTS_SRC or (arg and arg[2]) or '../joker-weights/src/JokerWeights.lua'

local fs_store = {}
love = {
  filesystem = {
    read = function(name) return fs_store[name] end,
    write = function(name, content) fs_store[name] = content; return true end,
  },
  update = function() end,
  draw = function() end,
  graphics = {
    push = function() end, pop = function() end, setShader = function() end,
    setColor = function() end, rectangle = function() end, print = function() end,
    present = function() end, isActive = function() return true end,
  },
  window = {
    setVSync = function() end, isOpen = function() return true end,
    minimize = function() end, setMode = function() return true end, setPosition = function() end,
  },
}

function sendDebugMessage() end
function sendInfoMessage() end
function sendWarnMessage() end
function sendErrorMessage() end
function play_sound() end
function prep_draw() end

local saved_snapshots = {}
G = {
  STATES = {
    SELECTING_HAND = 1, HAND_PLAYED = 2, DRAW_TO_HAND = 3, GAME_OVER = 4,
    SHOP = 5, PLAY_TAROT = 6, BLIND_SELECT = 7, ROUND_EVAL = 8,
    MENU = 11, SMODS_BOOSTER_OPENED = 999,
  },
  STAGES = { RUN = 2 },
  STATE = 11,
  STAGE = 2,
  STATE_COMPLETE = true,
  FUNCS = {},
  C = { GOLD = 'gold', GREY = 'grey', BLACK = 'black', BLUE = 'blue', WHITE = 'white' },
  UIT = { C = 1, T = 2, R = 3, ROOT = 4 },
  LANG = { font = { FONT = { getHeight = function() return 10 end, getWidth = function() return 15 end } } },
  SETTINGS = {
    language = 'zh_CN',
    profile = 1,
    GAMESPEED = 4,
    screenshake = 50,
    SOUND = { volume = 60, music_volume = 100, game_sounds_volume = 100 },
    GRAPHICS = { crt = 70, bloom = 1, shadows = 'On' },
    WINDOW = { vsync = 1 },
    ACHIEVEMENTS_EARNED = {
      ante_up = true, ante_upper = true, heads_up = true, card_player = true,
    },
  },
  PROFILES = {
    [1] = {
      career_stats = { c_playing_cards_bought = 12, c_cards_played = 3000, c_wins = 5 },
      challenge_progress = { completed = { c_omelette_1 = true } },
      challenges_unlocked = 5,
      deck_usage = { b_yellow = { wins = { [1] = 1, [2] = 1 } } },
      joker_usage = { j_blueprint = { wins = { [8] = 1 } } },
    },
  },
  CHALLENGES = {
    { id = 'c_omelette_1', name = 'The Omelette' },
    { id = 'c_city_1', name = '15 Minute City' },
  },
  P_CENTERS = {
    b_red = { key = 'b_red', name = 'Red Deck', set = 'Back', unlocked = true, discovered = true },
    b_yellow = { key = 'b_yellow', name = 'Yellow Deck', set = 'Back', unlocked = true, discovered = true },
    b_abandoned = { key = 'b_abandoned', name = 'Abandoned Deck', set = 'Back', unlocked = true, discovered = true },
    b_erratic = { key = 'b_erratic', name = 'Erratic Deck', set = 'Back', unlocked = true, discovered = true },
    b_plasma = { key = 'b_plasma', name = 'Plasma Deck', set = 'Back', unlocked = true, discovered = true },
    j_blueprint = { key = 'j_blueprint', set = 'Joker', rarity = 3, unlocked = true, discovered = true },
    j_dna = { key = 'j_dna', set = 'Joker', rarity = 3, unlocked = true, discovered = true },
    j_hanging_chad = { key = 'j_hanging_chad', set = 'Joker', rarity = 1, unlocked = true, discovered = true },
    j_photograph = { key = 'j_photograph', set = 'Joker', rarity = 1, unlocked = true, discovered = true },
    j_trading = { key = 'j_trading', set = 'Joker', rarity = 2, unlocked = true, discovered = true },
    j_stone = { key = 'j_stone', set = 'Joker', rarity = 2, unlocked = true, discovered = false },
    j_stuntman = { key = 'j_stuntman', set = 'Joker', rarity = 3, unlocked = false, discovered = false },
    j_perkeo = { key = 'j_perkeo', set = 'Joker', rarity = 4, unlocked = false, discovered = false },
    c_eris = { key = 'c_eris', set = 'Planet', unlocked = true, discovered = false },
    c_mercury = { key = 'c_mercury', set = 'Planet', unlocked = true, discovered = true },
    v_overstock_norm = { key = 'v_overstock_norm', set = 'Voucher', unlocked = true, discovered = true },
    v_antimatter = { key = 'v_antimatter', set = 'Voucher', unlocked = true, discovered = false },
    v_illusion = { key = 'v_illusion', set = 'Voucher', unlocked = false, discovered = false },
  },
  P_CENTER_POOLS = {
    Joker = { { key = 'j_blueprint' }, { key = 'j_dna' } },
  },
  save_settings = function(self)
    saved_snapshots[#saved_snapshots + 1] = {
      speed = self.SETTINGS.GAMESPEED,
      vol = self.SETTINGS.SOUND.volume,
      crt = self.SETTINGS.GRAPHICS.crt,
    }
  end,
  save_progress = function(self)
    saved_snapshots[#saved_snapshots + 1] = {
      speed = self.SETTINGS.GAMESPEED,
      vol = self.SETTINGS.SOUND.volume,
      crt = self.SETTINGS.GRAPHICS.crt,
    }
  end,
}

Card = {
  click = function(self)
    self.highlighted = not self.highlighted
  end,
  draw = function() end,
}

local base_pool = { 'j_blueprint', 'j_dna', 'j_hanging_chad', 'j_photograph', 'j_stone' }
function get_current_pool()
  return base_pool, 'seed-1'
end
function create_option_cycle()
  return { nodes = {} }
end

SMODS = {
  current_mod = { version = '1.0.0', path = src_root },
  load_file = function(rel)
    local chunk, err = loadfile(src_root .. rel)
    if not chunk then error('Failed loading ' .. rel .. ': ' .. tostring(err)) end
    return chunk
  end,
}

-- 1. Load user's actual JokerWeights.lua and verify live hot-update bridge!
fs_store['JokerWeights.txt'] = 'enabled=1\nj_photograph=50\n'
assert(loadfile(jw_path))()

assert(SMODS.load_file('settings.lua'))()
BB_SETTINGS.setup()
-- Verify normal launch did NOT clobber player volume/graphics/speed
assert(G.SETTINGS.GAMESPEED == 4, 'Default launch must keep player GAMESPEED=4')
assert(G.SETTINGS.SOUND.volume == 60, 'Default launch must keep player audio volume')
assert(G.SETTINGS.GRAPHICS.crt == 70, 'Default launch must keep player CRT setting')

-- Enable runtime fast mode & verify G:save_settings preserves original settings!
BB_SETTINGS.apply_runtime({ fast = true, gamespeed = 32, mute = true })
assert(G.SETTINGS.GAMESPEED == 32 and G.SETTINGS.SOUND.volume == 0)
G:save_settings()
G:save_progress()
assert(#saved_snapshots == 2)
assert(saved_snapshots[1].speed == 4 and saved_snapshots[1].vol == 60 and saved_snapshots[1].crt == 70,
  'G:save_settings must persist original player preferences, not bot overrides!')
assert(saved_snapshots[2].speed == 4 and saved_snapshots[2].vol == 60 and saved_snapshots[2].crt == 70,
  'G:save_progress must also persist original player preferences!')
assert(G.SETTINGS.GAMESPEED == 32, 'Fast mode remains active in memory after save')
BB_SETTINGS.apply_runtime({ fast = false, mute = false })
assert(G.SETTINGS.GAMESPEED == 4 and G.SETTINGS.SOUND.volume == 60, 'Disabling fast mode restores player settings')

-- 2. Test JokerWeights live bridge (utils/joker_weights.lua)
BB_WEIGHTS = assert(SMODS.load_file('utils/joker_weights.lua'))()
assert(BB_WEIGHTS.is_installed() == true)
local init_jw = BB_WEIGHTS.read()
assert(init_jw.weights.j_photograph == 50)

local after_jw, sync_stats = BB_WEIGHTS.apply(
  { j_blueprint = 50, j_dna = 20, j_stuntman = 50, j_perkeo = 50 },
  true,
  true
)
assert(after_jw.weights.j_blueprint == 50 and after_jw.weights.j_dna == 20)
assert(after_jw.weights.j_photograph == nil, 'replace_all=true must reset unlisted j_photograph back to 1x')
assert(after_jw.weights.j_stuntman == nil and after_jw.weights.j_perkeo == nil, 'Locked and Legendary jokers must be skipped cleanly')
assert(sync_stats.skipped == 2)

-- Verify actual get_current_pool reflects hot-updated weights inside JokerWeights closure!
local weighted_pool = get_current_pool('Joker', 3, false, 'sho')
local bp_count, dna_count, photo_count = 0, 0, 0
for _, k in ipairs(weighted_pool) do
  if k == 'j_blueprint' then bp_count = bp_count + 1
  elseif k == 'j_dna' then dna_count = dna_count + 1
  elseif k == 'j_photograph' then photo_count = photo_count + 1
  end
end
assert(bp_count == 50 and dna_count == 20 and photo_count == 1,
  string.format('Pool counts mismatch: bp=%d dna=%d photo=%d', bp_count, dna_count, photo_count))

-- 3. Test Achievements & Plan builder (utils/achievements.lua)
BB_ACHIEVEMENTS = assert(SMODS.load_file('utils/achievements.lua'))()
local rep = BB_ACHIEVEMENTS.get_report()
assert(rep.earned_count == 4 and rep.total_count == 31)
assert(#rep.undiscovered.planets == 1 and rep.undiscovered.planets[1] == 'c_eris')
assert(#rep.undiscovered.jokers == 1 and rep.undiscovered.jokers[1] == 'j_stone')
assert(#rep.locked.vouchers == 1 and rep.locked.vouchers[1] == 'v_illusion')
assert(BB_ACHIEVEMENTS.pick_next_goal(rep) == 'astronomy')

local astro_plan = BB_ACHIEVEMENTS.build_plan('astronomy', rep)
assert(astro_plan.deck == 'ERRATIC' and astro_plan.weights.j_dna == 50 and astro_plan.weights.j_stone == 50)
local ch_plan = BB_ACHIEVEMENTS.build_plan('rule_breaker', rep)
assert(ch_plan.challenge == 'c_city_1', 'Expected next uncompleted challenge c_city_1')

-- 4. Test Validator & Tactical Solver (core/validator.lua, utils/solver.lua)
assert(SMODS.load_file('utils/errors.lua'))()
local Validator = assert(SMODS.load_file('core/validator.lua'))()
local ok_v = Validator.validate({ preset = 'roi', replace = true }, {
  preset = { type = 'string', required = false },
  replace = { type = 'boolean', required = false },
})
assert(ok_v == true)

BB_SOLVER = assert(SMODS.load_file('utils/solver.lua'))()
G.FUNCS.get_poker_hand_info = function(cards)
  if #cards == 5 then
    return 'Flush', 'Flush', {}, cards
  end
  return 'High Card', 'High Card', {}, { cards[1] }
end

-- Test Flushed 5-Wild-Card trigger in SELECTING_HAND!
G.STATE = G.STATES.SELECTING_HAND
G.GAME = {
  round = 1, chips = 0, dollars = 10, bankrupt_at = 0,
  blind = { chips = 300, debuff_hand = function() return false end },
  current_round = { hands_left = 4, discards_left = 3, hands_played = 0, discards_used = 0 },
  hands = {
    ['Flush'] = { chips = 35, mult = 4, level = 1, played = 0 },
    ['High Card'] = { chips = 5, mult = 1, level = 1, played = 0 },
  },
}
G.jokers = { cards = {}, config = { card_limit = 5 } }
G.consumeables = { cards = {}, config = { card_limit = 2 } }
local function make_card(id, suit, enh)
  return {
    base = { id = id, nominal = id, suit = suit },
    ability = { name = enh or 'Base', effect = enh or 'Base' },
    config = { center_key = 'c_base' },
  }
end
G.hand = {
  config = { highlighted_limit = 5 },
  unhighlight_all = function() end,
  cards = {
    make_card(14, 'Spades', 'Wild Card'),
    make_card(2, 'Clubs', 'Base'),
    make_card(13, 'Hearts', 'Wild Card'),
    make_card(12, 'Diamonds', 'Wild Card'),
    make_card(11, 'Spades', 'Wild Card'),
    make_card(10, 'Hearts', 'Wild Card'),
  },
}
local act = BB_SOLVER.choose_action('flushed')
assert(act and act.method == 'play' and #act.params.cards == 5, 'Solver must immediately play 5 Wild Cards for Flushed!')
assert(act.params.cards[1] == 0 and act.params.cards[2] == 2, 'Expected exact 0-based Wild Card indices')

-- TestJoker Rearrange (+Mult left of xMult, Blueprint next to Photograph)
G.SETTINGS.ACHIEVEMENTS_EARNED.flushed = true
G.jokers.cards = {
  { config = { center_key = 'j_photograph' }, ability = {} },
  { config = { center_key = 'j_supernova' }, ability = {} },
  { config = { center_key = 'j_blueprint' }, ability = {} },
}
G.GAME.round = 2
local r_act = BB_SOLVER.choose_action('roi')
assert(r_act and r_act.method == 'rearrange', 'Expected solver to rearrange Blueprint & +Mult before xMult')
assert(r_act.params.jokers[1] == 1 and r_act.params.jokers[2] == 2 and r_act.params.jokers[3] == 0,
  'Expected [j_supernova(1), j_blueprint(2), j_photograph(0)] order')

-- Test ROI Blind Select skip on tag_voucher
G.STATE = G.STATES.BLIND_SELECT
G.GAME.blind_on_deck = 'Small'
G.GAME.round_resets = { ante = 2, blind_tags = { Small = 'tag_voucher' } }
local b_act = BB_SOLVER.choose_action('roi')
assert(b_act and b_act.method == 'skip', 'Expected ROI solver to skip Small Blind for Voucher Tag')

print('BalatroBot Achievement Edition tests passed')
