-- Run with Lua 5.1 or LuaJIT from the mod directory.
local config, pool, area
love = {filesystem = {
    read = function() return config end,
    write = function(_, text) config = text return true end
}}
G = {FUNCS = {}, SETTINGS = {language = 'zh_CN'}, C = {}, UIT = {}}
Card = {click = function() return 'vanilla' end, draw = function() end}
function play_sound() end

local draws, badges, badge_colour = 0, {}, nil
local function noop() end
G.LANG = {font = {FONT = {getHeight = function() return 10 end, getWidth = function() return 15 end}}}
G.C.GOLD, G.C.GREY, G.C.BLACK = 'gold', 'grey', 'black'
prep_draw = noop
love.graphics = {
    push = noop, pop = noop, setShader = noop,
    setColor = function(c) badge_colour = c end,
    rectangle = function() badges[#badges + 1] = {colour = badge_colour} end,
    print = function(s) badges[#badges].text = s end
}

local function boot(steamodded)
    area = {}
    G.your_collection = {area}
    function get_current_pool() return pool, 'original-seed' end
    function create_option_cycle() return {nodes = {}} end
    dofile((arg and arg[1]) or 'src/JokerWeights.lua')
    if steamodded then
        -- Steamodded loads card_draw.lua after the Lovely patch has run.
        function Card:draw(layer) draws = draws + 1 end
    end
    assert(#create_option_cycle({opt_callback = 'other'}).nodes == 0)
    assert(#create_option_cycle({opt_callback = 'your_collection_joker_page'}).nodes == 2)
end

local function click(key, rarity, unlocked, other_area)
    local center = {key = key, set = 'Joker', rarity = rarity or 1, unlocked = unlocked}
    return Card.click({config = {center = center}, area = other_area or area, juice_up = function() end})
end

local function draw(source, kind, legendary)
    local result, seed = get_current_pool(kind or 'Joker', nil, legendary, source)
    assert(seed == 'original-seed')
    return result
end

local function count(key, source)
    local n = 0
    for _, entry in ipairs(draw(source or 'sho')) do
        if entry == key then n = n + 1 end
    end
    return n
end

boot()
pool = {'j_a', 'UNAVAILABLE', 'j_b', 'j_c'}
assert(draw('sho') == pool)
assert(click('j_a', 4) == 'vanilla')
assert(click('j_a', 'Legendary') == 'vanilla')
assert(click('j_a', 1, false) == 'vanilla')
assert(click('j_a', 1, true, {}) == 'vanilla')
assert(not config)
for _, weight in ipairs({2, 5, 10, 20, 50, 1}) do
    click('j_a')
    assert(count('j_a') == weight and count('j_a', 'buf') == weight)
    assert(#pool == 4 and count('UNAVAILABLE') == 1)
end
assert(draw('sho') == pool)
click('j_a')
click('j_b')
click('j_b')
assert(count('j_a') == 2 and count('j_b') == 5 and count('j_c') == 1)
for _, source in ipairs({'jud', 'sou', 'rta', 'uta', 'rif', 'wra'}) do
    assert(draw(source) == pool)
end
assert(draw('sho', 'Planet') == pool and draw('sho', 'Joker', true) == pool)
G.FUNCS.joker_weights_toggle()
assert(draw('sho') == pool)
Card.click = function() return 'vanilla' end
Card.draw = function() end
config = config .. 'j_c=999999\nj_d=-5\ninvalid\n'
boot(true)
assert(draw('sho') == pool)
G.FUNCS.joker_weights_toggle()
assert(count('j_a') == 2 and count('j_b') == 5 and count('j_c') == 1)
pool = {'UNAVAILABLE', 'j_c', 'j_d'}
assert(draw('sho') == pool)
local other = {cards = {{config = {center = {set = 'Planet'}}}}}
G.your_collection = {other}
local shared = {opt_callback = 'SMODS_card_collection_page'}
assert(#create_option_cycle(shared).nodes == 0 and not other.joker_weights)
other.cards[1].config.center.set = 'Joker'
assert(#create_option_cycle(shared).nodes == 2 and other.joker_weights)
click('j_c', 1, true, other)
assert(count('j_c') == 2)
local card = {area = other, states = {visible = true}, config = {center = {set = 'Joker', key = 'j_c'}}}
Card.draw(card, 'card')
assert(draws == 1 and #badges == 1, 'Expected exactly one badge after Steamodded replaced Card.draw')
assert(badges[1].text == 'x2' and badges[1].colour == 'gold')
G.FUNCS.joker_weights_toggle()
Card.draw(card, 'both')
assert(#badges == 2 and badges[2].colour == 'grey')
Card.draw(card, 'shadow')
card.area = {}
Card.draw(card, 'card')
assert(draws == 4 and #badges == 2, 'Shadow passes and non-collection cards must not draw badges')
print('JokerWeights tests passed')
