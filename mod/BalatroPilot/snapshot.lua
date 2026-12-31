-- Only the public board crosses the bridge. Sorted JSON is also the position fingerprint.
local S = {}
local function quote(s)
    return '"' .. s:gsub('[%z\1-\31"\\]', function(x)
        return ('\\u%04x'):format(x:byte())
    end) .. '"'
end
local function json(t)
    if type(t) == 'string' then return quote(t) end
    if type(t) == 'boolean' or type(t) == 'number' then return tostring(t) end
    assert(type(t) == 'table', 'invalid public field')
    local out = {}
    if t[1] ~= nil or not next(t) then
        for i,v in ipairs(t) do out[i] = json(v) end
        return '[' .. table.concat(out, ',') .. ']'
    end
    for k,v in pairs(t) do out[#out+1] = quote(k) .. ':' .. json(v) end
    table.sort(out)
    return '{' .. table.concat(out, ',') .. '}'
end
S.json = json
local function fields(src, names)
    local out = {}
    for k in names:gmatch('%S+') do out[k] = src[k] end
    return out
end
local function flags(src)
    local out = {}
    for k,v in pairs(src or {}) do if v then out[#out+1] = k end end
    table.sort(out)
    return out
end
local function face(c)
    local k = c.config.center.key
    local f = {key=k, seal=c.seal or nil, edition=c.edition and c.edition.type or nil}
    if c.base and c.base.suit and k ~= 'm_stone' then
        f.suit, f.rank, f.front = c.base.suit, c.base.value, c.config.card_key
    end
    return f
end
local function cards(area, own)
    local out = {}
    for i,c in ipairs(area and area.cards or {}) do
        local a, down = c.ability, c.facing == 'back'
        local r = down and {} or face(c)
        r.face_down, r.forced = down, not not a.forced_selection
        r.sellable = not not (own and c:can_sell_card())
        r.shaking = not not (c.juice and c.juice.until_stop)
        if not down then
            r.debuff, r.cost, r.sell_cost = not not c.debuff, c.cost or 0, c.sell_cost or 0
            r.stickers = {eternal=not not a.eternal, perishable=not not a.perishable,
                perish_tally=a.perish_tally, pinned=not not c.pinned, rental=not not a.rental}
            r.ability = {x_mult=a.x_mult or a.Xmult or 1, forced_selection=a.forced_selection or nil}
            for k in ('bonus d_size extra_value h_dollars h_mult h_size h_x_mult hands_played_at_create mult p_dollars perma_bonus t_chips t_mult'):gmatch('%S+') do
                r.ability[k] = a[k] or 0
            end
            local defaults = c.config.center.config and c.config.center.config.extra
            if type(a.extra) == 'number' or (type(a.extra) == 'string' and type(defaults) == 'string') then
                r.ability.extra = a.extra
            elseif type(a.extra) == 'table' then
                local extra = {}
                for k,v in pairs(a.extra) do
                    -- Read the live value, not the default: To Do List changes every round.
                    -- Only forward public card attributes, never arbitrary mod strings.
                    local publicText = k == 'suit' or k == 'poker_hand' or
                        (type(defaults) == 'table' and type(defaults[k]) == 'string')
                    if type(k) == 'string' and (type(v) == 'number' or
                            (type(v) == 'string' and publicText)) then
                        extra[k] = v
                    end
                end
                if next(extra) then r.ability.extra = extra end
            end
        end
        out[i] = r
    end
    return out
end
local function deck()
    -- Aggregate the collection, never the ordered draw pile. Unseen face-down
    -- cards are indistinguishable from the remaining copies in the deck viewer.
    local rows = {}
    for i,c in ipairs(G.playing_cards) do
        local r = face(c)
        r.perma_bonus = c.ability.perma_bonus or 0
        r.remaining = not not (c.area == G.deck or c.ability.wheel_flipped or
            (c.area == G.hand and c.facing == 'back'))
        rows[i] = {key=json(r), card=r}
    end
    table.sort(rows, function(a,b) return a.key < b.key end)
    for i,v in ipairs(rows) do rows[i] = v.card end
    return rows
end
local packs = {TAROT_PACK='Arcana', PLANET_PACK='Celestial', STANDARD_PACK='Standard',
    BUFFOON_PACK='Buffoon', SPECTRAL_PACK='Spectral'}
local function pack_kind()
    for state,kind in pairs(packs) do if G.STATE == G.STATES[state] then return kind end end
    if G.STATE == G.STATES.SMODS_BOOSTER_OPENED and booster_obj then return booster_obj.kind end
end
function S.pane()
    local slot = G.GAME.blind_on_deck
    return slot and G.blind_select_opts and G.blind_select_opts[slot:lower()]
end
-- A button can fire while the controller lock is still changing.
function S.inputPhase()
    local state,st=G.STATE,G.STATES
    if state==st.BLIND_SELECT then return 'blind_select'
    elseif state==st.SELECTING_HAND then return 'selecting_hand'
    elseif state==st.ROUND_EVAL then return 'round_eval'
    elseif state==st.SHOP then return 'shop'
    elseif pack_kind() then return 'pack_opening' end
end
function S.phase()
    if not G.STATE_COMPLETE or G.CONTROLLER.locked or G.screenwipe or G.TAROT_INTERRUPT
        or (G.GAME.STOP_USE or 0) > 0 or not G.hand or not G.deck or not G.discard
        or not G.jokers or not G.consumeables or not G.playing_cards
        or #G.play.cards > 0 or #G.playing_cards ~= #G.hand.cards + #G.deck.cards + #G.discard.cards then return end
    local state, st = G.STATE, G.STATES
    if state == st.BLIND_SELECT and S.pane() and S.pane():get_UIE_by_ID('select_blind_button') then
        return 'blind_select'
    elseif state == st.SELECTING_HAND and #G.hand.cards > 0 and G.buttons then
        return 'selecting_hand'
    elseif state == st.ROUND_EVAL and G.round_eval then
        for _,b in ipairs(G.I.UIBOX) do
            if b:get_UIE_by_ID('cash_out_button') then return 'round_eval' end
        end
    elseif state == st.SHOP and G.shop and G.shop_jokers and G.shop_vouchers and G.shop_booster then
        return 'shop'
    elseif pack_kind() and G.pack_cards and #G.pack_cards.cards > 0 and (G.GAME.pack_choices or 0) > 0 then
        return 'pack_opening'
    end
end
function S.snapshot(phase)
    local g = G.GAME
    local rr,cr = g.round_resets, g.current_round
    local data = {phase=phase, run={back=g.selected_back.effect.center.key, stake=g.stake,
        win_ante=g.win_ante or 8, won=not not g.won, challenge=g.challenge or nil},
        deck=deck(), deck_size=#G.deck.cards, discard_size=#G.discard.cards,
        jokers=cards(G.jokers,true), hand=cards(G.hand), consumables=cards(G.consumeables,true),
        vouchers=flags(g.used_vouchers), tags={}, hands={}, blinds={},
        consumable_usage=fields(g.consumeable_usage_total or {}, 'all tarot planet spectral tarot_planet')}
    local game = {ante=rr.ante, blind_on_deck=g.blind_on_deck, boss_rerolled=not not rr.boss_rerolled,
        hand_size=G.hand.config.card_limit, consumable_slots=G.consumeables.config.card_limit,
        joker_slots=G.jokers.config.card_limit, last_hand_played=g.last_hand_played or nil,
        last_tarot_planet=g.last_tarot_planet or nil, most_played_hand=cr.most_played_poker_hand or 'High Card',
        probabilities_normal=g.probabilities.normal or 1, rental_rate=g.rental_rate or 3,
        interest_amount=g.interest_amount or 1, interest_cap=g.interest_cap or 25}
    for k in ('bankrupt_at chips discount_percent dollars hands_played inflation round skips unused_discards'):gmatch('%S+') do
        game[k] = g[k] or 0
    end
    data.game = game
    data.current_round = {cash_out=phase == 'round_eval' and cr.dollars or 0}
    for k in ('discards_left discards_used free_rerolls hands_left hands_played reroll_cost'):gmatch('%S+') do
        data.current_round[k] = cr[k] or 0
    end
    local targets = {j_idol='idol_card', j_mail='mail_card', j_ancient='ancient_card', j_castle='castle_card'}
    for _,c in ipairs(data.jokers) do
        local key = targets[c.key]
        if key and cr[key] then data.current_round[key] = fields(cr[key], 'suit rank') end
    end
    for i,tag in ipairs(g.tags or {}) do data.tags[i] = tag.key end
    for k,h in pairs(g.hands) do
        local hand = fields(h, 'chips mult level played played_this_round')
        hand.visible = not not h.visible
        data.hands[k] = hand
    end
    for _,slot in ipairs({'Small','Big','Boss'}) do
        local key = rr.blind_choices[slot]
        local b = G.P_BLINDS[key]
        local tag = rr.blind_tags and rr.blind_tags[slot] or nil
        local orbital = g.orbital_choices and g.orbital_choices[rr.ante]
        data.blinds[slot] = {key=key, state=rr.blind_states[slot], tag=tag,
            chips=math.floor(get_blind_amount(rr.ante) * (b and b.mult or 1)
                * (g.starting_params and g.starting_params.ante_scaling or 1)),
            orbital_hand=tag == 'tag_orbital' and orbital and orbital[slot] or nil}
    end
    if phase == 'selecting_hand' then
        local b = g.blind
        data.blind = {key=b.config.blind.key, name=b.name, chips=b.chips, dollars=b.dollars or 0,
            mult=b.mult or 1, boss=not not b.boss, disabled=not not b.disabled,
            eye_hands=flags(b.hands), mouth_hand=b.only_hand or nil}
    end
    if phase == 'shop' or (phase == 'pack_opening' and G.shop) then
        data.shop = {jokers=cards(G.shop_jokers), vouchers=cards(G.shop_vouchers), boosters=cards(G.shop_booster)}
    end
    if phase == 'pack_opening' then
        data.pack = {kind=pack_kind(), cards=cards(G.pack_cards), choices_remaining=g.pack_choices}
    end
    return data
end
return S
