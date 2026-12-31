-- Actions are a fixed vocabulary, never code from the decision process.
local S = require('balatropilot.snapshot')
local A = {}
local areas = {BuyCard='shop_jokers', BuyAndUse='shop_jokers', SellJoker='jokers',
    SellConsumable='consumeables', UseConsumable='consumeables', OpenBooster='shop_booster',
    RedeemVoucher='shop_vouchers', PickPackCard='pack_cards', SwapJokersLeft='jokers', SwapJokersRight='jokers',
    SwapHandLeft='hand', SwapHandRight='hand'}
local legal = {
    blind_select='SelectBlind SkipBlind RerollBoss',
    selecting_hand='PlayHand Discard SwapHandLeft SwapHandRight',
    round_eval='CashOut', shop='BuyCard BuyAndUse OpenBooster RedeemVoucher Reroll NextRound',
    pack_opening='PickPackCard SkipPack'
}
local shared = 'SellJoker SellConsumable UseConsumable SwapJokersLeft SwapJokersRight'
function A.entity(a)
    local area = G[areas[a.kind]]
    if a.layout and area then
        for _,zone in pairs(a.layout) do
            if zone.area==area then return zone.cards[a.index] end
        end
    end
    return area and area.cards[a.index]
end
function A.parse(text, token, phase)
    local action,jmWin,blind = text:match('^(.-)|JM|(%d+)|(%d+)$')
    if action then text=action end
    local prefix,raw = text:match('^(.-)|L|([^|]*)$')
    if prefix then text=prefix end
    local base,win = text:match('^(.-)|V4|(%d+)$')
    if base then text=base end
    local reply,key,n,goal,old,new,p,q = text:match('^(.-)|G26|(j_[%w_]+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)$')
    if reply then text=reply end
    local id,kind,index,ids,label,estimate = text:match('^([%d%-]+)|(%a+)|(%d+)|([%d,%-]+)|([^|]+)|([%d%-]+)$')
    if not token or id ~= token then return end
    if kind == 'Error' then return nil,label end
    -- Vanilla keeps the joker and consumable trays active before payout.
    local allowed = ' ' .. legal[phase] .. ' ' .. shared .. ' '
    assert(allowed:find(' '..kind..' ',1,true), 'unexpected action '..kind)
    local a = {kind=kind,index=tonumber(index),ids={},label=label,estimate=tonumber(estimate)}
    if raw then a.recordedLayout=raw:gsub('~','|') end
    if action then
        a.win,a.blindRate=tonumber(jmWin),tonumber(blind)
        assert(not win and a.win<=a.blindRate and a.blindRate<=1000,'invalid JimboMind forecast')
    end
    if win then a.win=tonumber(win) assert(a.win<=1000) end
    if reply then
        assert((phase=='shop' or phase=='pack_opening') and tonumber(p)<=1000 and tonumber(q)<=1000)
        a.growth={key=key,remaining=tonumber(n),goal=tonumber(goal),before=tonumber(old),
            after=tonumber(new),p=tonumber(p)/10,q=tonumber(q)/10}
    end
    if kind=='SwapHandLeft' then assert(a.index>1 and a.index<=#G.hand.cards,'invalid hand swap')
    elseif kind=='SwapHandRight' then assert(a.index>0 and a.index<#G.hand.cards,'invalid hand swap')
    elseif areas[kind] then assert(A.entity(a),'missing entity')
    else assert(a.index == 0) end
    local seen = {}
    if ids ~= '-' then
        assert(kind=='PlayHand' or kind=='Discard' or kind=='UseConsumable' or kind=='PickPackCard' or kind=='BuyAndUse')
        for str in ids:gmatch('[^,]+') do
            local i = tonumber(str)
            assert(i and G.hand.cards[i] and not seen[i] and #a.ids < 5, 'invalid hand target')
            seen[i], a.ids[#a.ids+1] = true, i
        end
    end
    if kind=='PlayHand' or kind=='Discard' then assert(#a.ids>0) end
    return a
end
local function highlight(ids)
    local hand = G.hand
    local chosen = {}
    for _,i in ipairs(ids) do chosen[hand.cards[i]] = true end
    for _,c in ipairs(hand.cards) do
        assert(not c.ability.forced_selection or chosen[c], 'mandatory card missing')
    end
    hand:unhighlight_all()
    for _,i in ipairs(ids) do
        local c = hand.cards[i]
        if not c.highlighted then hand:add_to_highlighted(c,true) end
    end
    assert(#hand.highlighted == #ids, 'selection unavailable')
    for _,c in ipairs(hand.highlighted) do assert(chosen[c]) end
end
function A.execute(a)
    local function dispatch(callback,event)
        a.dispatched=true
        local result=G.FUNCS[callback](event)
        if result==false and callback=='buy_from_shop' then
            a.dispatched=false
            error('purchase refused')
        end
    end
    local function checked(check, callback, event)
        G.FUNCS[check](event)
        assert(event.config.button == callback, 'button disabled: '..callback)
        dispatch(callback,event)
    end
    if a.layout then
        for _,zone in pairs(a.layout) do
            local area=zone.area
            assert(#area.cards==#zone.cards,'card count changed')
            local present={}
            for _,c in ipairs(area.cards) do present[c]=true end
            for _,c in ipairs(zone.cards) do assert(present[c],'cards changed') end
        end
        for _,zone in pairs(a.layout) do
            for i,c in ipairs(zone.cards) do zone.area.cards[i]=c end
            zone.area:align_cards()
            for i,c in ipairs(zone.cards) do assert(zone.area.cards[i]==c,'card order changed') end
        end
    end
    local k, c, f = a.kind, A.entity(a), G.FUNCS
    local e = {config={ref_table=c}}
    if k == 'SelectBlind' then
        local btn = S.pane():get_UIE_by_ID('select_blind_button')
        assert(btn.config.button == 'select_blind')
        dispatch('select_blind',btn)
    elseif k == 'SkipBlind' then
        local slot = G.GAME.blind_on_deck
        assert(slot ~= 'Boss')
        local btn = S.pane():get_UIE_by_ID('tag_'..slot).children[2]
        assert(btn.config.button == 'skip_blind')
        dispatch('skip_blind',btn)
    elseif k == 'RerollBoss' then
        local g = G.GAME
        assert(g.dollars-g.bankrupt_at >= 10 and (g.used_vouchers.v_retcon or
            (g.used_vouchers.v_directors_cut and not g.round_resets.boss_rerolled)))
        dispatch('reroll_boss',e)
    elseif k == 'PlayHand' or k == 'Discard' then
        highlight(a.ids)
        if k == 'PlayHand' then checked('can_play','play_cards_from_highlighted',e)
        else checked('can_discard','discard_cards_from_highlighted',e) end
    elseif k == 'SwapHandLeft' or k == 'SwapHandRight' then
        local cards,i=G.hand.cards,a.index
        local j=i+(k=='SwapHandLeft' and -1 or 1)
        assert(cards[j],'hand swap out of range')
        cards[i],cards[j]=cards[j],cards[i]
        G.hand:align_cards()
    elseif k == 'CashOut' then dispatch('cash_out',e)
    elseif k == 'NextRound' then dispatch('toggle_shop',e)
    elseif k == 'Reroll' then checked('can_reroll','reroll_shop',e)
    elseif k == 'SkipPack' then checked('can_skip_booster','skip_booster',e)
    elseif k == 'SellJoker' or k == 'SellConsumable' then checked('can_sell_card','sell_card',e)
    elseif k == 'RedeemVoucher' then checked('can_redeem','use_card',e)
    elseif k == 'OpenBooster' then checked('can_open','use_card',e)
    elseif k == 'BuyCard' or k == 'BuyAndUse' then
        if k == 'BuyAndUse' then
            if a.jimbo then a.jimbo.selectTargets(a,c,highlight) else highlight(a.ids) end
            assert(c.ability.consumeable and c:can_use_consumeable())
            e.config.id = 'buy_and_use'
        else assert(f.check_for_buy_space(c)) end
        checked('can_buy','buy_from_shop',e)
    elseif k == 'UseConsumable' or k == 'PickPackCard' then
        if c.ability.consumeable then
            if a.jimbo then
                a.jimbo.selectTargets(a,c,highlight)
                assert(c.ability.name~='Ankh' or #G.jokers.cards<G.jokers.config.card_limit,'Ankh needs space')
            else highlight(a.ids) end
            assert(c:can_use_consumeable(), 'cannot use consumable')
        elseif c.ability.set == 'Joker' then
            assert(f.check_for_buy_space(c))
        else assert(c.ability.set == 'Default' or c.ability.set == 'Enhanced') end
        dispatch('use_card',e)
    elseif k == 'SwapJokersLeft' or k == 'SwapJokersRight' then
        local cards, i = G.jokers.cards, a.index
        local j = i + (k == 'SwapJokersLeft' and -1 or 1)
        assert(cards[j] and not c.pinned and not cards[j].pinned)
        cards[i], cards[j] = cards[j], c
        G.jokers:align_cards()
    else error('unsupported action') end
end
return A
