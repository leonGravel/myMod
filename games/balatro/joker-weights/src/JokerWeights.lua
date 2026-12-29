-- Lovely appends this block after Balatro loads the card and UI definitions.
do
    local filename = 'JokerWeights.txt'
    local steps = {[1] = 2, [2] = 5, [5] = 10, [10] = 20, [20] = 50, [50] = 1}
    local weights, enabled, loaded = {}, true, false
    local labels = {}
    local languages = {
        zh_CN = {'点击小丑调权重', '加权已开', '加权已关', '保存失败'},
        zh_TW = {'點擊小丑調權重', '加權已開', '加權已關', '儲存失敗'},
        en = {'Click to weight', 'Weights ON', 'Weights OFF', 'Save failed'}
    }

    local function strings()
        return languages[G.SETTINGS.language] or languages.en
    end

    local function load_settings()
        if loaded then return end
        loaded = true
        local contents = love.filesystem.read(filename) or ''
        for line in contents:gmatch('[^\r\n]+') do
            local key, value = line:match('^%s*([%w_]+)%s*=%s*(%d+)%s*$')
            local weight = tonumber(value)
            if key == 'enabled' then
                enabled = value ~= '0'
            elseif key and key:match('^j_') and steps[weight] and weight > 1 then
                weights[key] = weight
            end
        end
    end

    local function save_settings()
        local lines = {enabled and 'enabled=1' or 'enabled=0'}
        for key, weight in pairs(weights) do
            lines[#lines + 1] = key .. '=' .. weight
        end
        table.sort(lines)
        local ok, err = love.filesystem.write(filename, table.concat(lines, '\n') .. '\n')
        labels.status = strings()[enabled and 2 or 3]
        if not ok then
            labels.status = strings()[4]
            print('[JokerWeights] ' .. tostring(err))
        end
    end

    -- Keep the game's rarity roll, exclusion markers, seed and resampling.
    -- Copy on the first match only. Balatro reuses the original scratch pool.
    local original_pool = get_current_pool
    function get_current_pool(kind, rarity, legendary, source, ...)
        local pool, seed = original_pool(kind, rarity, legendary, source, ...)
        if kind ~= 'Joker' or legendary or (source ~= 'sho' and source ~= 'buf') then
            return pool, seed
        end
        load_settings()
        if not enabled or not next(weights) then return pool, seed end
        local expanded
        for i = 1, #pool do
            local key = pool[i]
            local weight = weights[key]
            if weight then
                if not expanded then
                    expanded = {}
                    for j = 1, #pool do expanded[j] = pool[j] end
                end
                for j = 2, weight do expanded[#expanded + 1] = key end
            end
        end
        return expanded or pool, seed
    end

    G.FUNCS.joker_weights_toggle = function()
        enabled = not enabled
        save_settings()
    end

    -- Steamodded uses a shared callback for several different collections.
    local function joker_page(callback)
        if callback == 'your_collection_joker_page' then return true end
        if callback ~= 'SMODS_card_collection_page' then return false end
        local first = G.your_collection and G.your_collection[1]
        local card = first and first.cards and first.cards[1]
        return card and card.config and card.config.center and card.config.center.set == 'Joker'
    end

    -- Steamodded replaces Card.draw during startup. Capture the active renderer
    -- on first opening the collection, once even if the player reopens it.
    local original_draw, draw_badge
    local original_cycle = create_option_cycle
    function create_option_cycle(args)
        local row = original_cycle(args)
        if not args or not G.your_collection or not joker_page(args.opt_callback) then return row end
        load_settings()
        if not original_draw then
            original_draw = Card.draw
            function Card:draw(layer, ...)
                original_draw(self, layer, ...)
                if layer ~= 'shadow' and self.states.visible and self.area and self.area.joker_weights then
                    draw_badge(self)
                end
            end
        end
        for _, area in ipairs(G.your_collection) do area.joker_weights = true end
        labels.status = strings()[enabled and 2 or 3]
        table.insert(row.nodes, 1, {
            n = G.UIT.C, config = {align = 'cm', minw = 2.35}, nodes = {
                {n = G.UIT.T, config = {text = strings()[1], scale = 0.32, colour = G.C.GOLD}}
            }
        })
        row.nodes[#row.nodes + 1] = {
            n = G.UIT.C, config = {align = 'cm', minw = 2.35, minh = 0.72, r = 0.1,
                hover = true, shadow = true, colour = G.C.BLUE, button = 'joker_weights_toggle'},
            nodes = {
                {n = G.UIT.T, config = {ref_table = labels, ref_value = 'status',
                    scale = 0.34, colour = G.C.WHITE, shadow = true}}
            }
        }
        return row
    end

    local function collection_key(card)
        if not (card.area and card.area.joker_weights) then return end
        local center = card.config.center
        if center and center.set == 'Joker' and center.unlocked ~= false
            and center.rarity ~= 4 and center.rarity ~= 'Legendary' then
            return center.key
        end
    end

    local original_click = Card.click
    function Card:click(...)
        local key = collection_key(self)
        if not key then return original_click(self, ...) end
        local weight = steps[weights[key] or 1]
        weights[key] = weight > 1 and weight or nil
        save_settings()
        self:juice_up(0.25, 0.2)
        play_sound('cardSlide2', 1, 0.3)
    end

    draw_badge = function(self)
        local weight = weights[collection_key(self)]
        if not weight then return end
        local gfx, font = love.graphics, G.LANG.font.FONT
        local text = 'x' .. weight
        local scale = 0.43 / font:getHeight()
        local width = font:getWidth(text) * scale + 0.24
        gfx.push('all')
        prep_draw(self, 1)
        gfx.setShader()
        gfx.setColor(enabled and G.C.GOLD or G.C.GREY)
        gfx.rectangle('fill', 0.04, 0.04, width, 0.5, 0.09)
        gfx.setColor(G.C.BLACK)
        gfx.print(text, font, 0.16, 0.065, 0, scale, scale)
        gfx.pop()
        gfx.pop()
    end
    print('[JokerWeights] 1.0.2 loaded')
end
