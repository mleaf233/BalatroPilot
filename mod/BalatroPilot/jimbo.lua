-- Only JimboMind requests carry these additional public fields.
local J = {}
function J.capture(board)
    local g = G.GAME
    local rr = g.round_resets
    board.jm = {
        bridge=2,
        rr_hands=rr.hands, rr_discards=rr.discards, rr_reroll_cost=rr.reroll_cost,
        temp_handsize=rr.temp_handsize, ecto_minus=g.ecto_minus,
        shop_joker_max=g.shop and g.shop.joker_max, reroll_cost_increase=g.current_round.reroll_cost_increase,
        gros_michel_extinct=not not (g.pool_flags and g.pool_flags.gros_michel_extinct),
        tarot_rate=g.tarot_rate, planet_rate=g.planet_rate, edition_rate=g.edition_rate,
        playing_card_rate=g.playing_card_rate, spectral_rate=g.spectral_rate,
        round_bonus={next_hands=g.round_bonus and g.round_bonus.next_hands or 0,
            discards=g.round_bonus and g.round_bonus.discards or 0}
    }
    if board.blind then
        local b = g.blind
        board.blind.hands_sub,board.blind.discards_sub = b.hands_sub,b.discards_sub
        board.blind.triggered,board.blind.prepped = not not b.triggered,not not b.prepped
    end
    local function enrich(cards, area)
        for i,row in ipairs(cards) do
            if not row.face_down then
                local c = area.cards[i]
                for k in ('invis_rounds yorick_discards caino_xmult loyalty_remaining steel_tally stone_tally driver_tally nine_tally couponed played_this_ante'):gmatch('%S+') do
                    row.ability[k] = c.ability[k]
                end
                row.ability.to_do_poker_hand = c.ability.to_do_poker_hand or
                    (type(c.ability.extra)=='table' and c.ability.extra.poker_hand or nil)
                row.times_played = c.base and c.base.times_played
            end
        end
    end
    enrich(board.hand,G.hand)
    enrich(board.jokers,G.jokers)
    if board.shop then enrich(board.shop.jokers,G.shop_jokers) end
    if board.pack then enrich(board.pack.cards,G.pack_cards) end
end

function J.layout(raw)
    local hand,jokers = raw:match('^([%d,%-]+)/([%d,%-]+)$')
    local function zone(area, order)
        local cards, seen = {}, {}
        for id in order:gmatch('%d+') do
            local c = area.cards[tonumber(id)]
            assert(c and not seen[c], 'invalid JimboMind position')
            cards[#cards+1], seen[c] = c, true
        end
        assert(#cards==#area.cards, 'stale JimboMind layout')
        return {area=area,cards=cards}
    end
    return {hand=zone(G.hand,hand),jokers=zone(G.jokers,jokers)}
end

-- Only actions which actually target hand cards should change the selection.
function J.selectTargets(a,c,highlight)
    local ability = c.ability
    local spec = ability.consumeable
    local targeted = ability.name=='Aura' or
        (type(spec)=='table' and (spec.max_highlighted or 0)>0)
    if #a.ids>0 then highlight(a.ids)
    elseif targeted then
        assert(type(spec)=='table' and spec.min_highlighted==0,'missing consumable targets')
        highlight(a.ids)
    end
end

function J.active(b)
    return b.mode=='JimboMind-v2' and not b.replay
end

local dir = 'BalatroPilot/'
local fs = love.filesystem
function J.log(b,event,reason,save)
    local detail = tostring(reason):gsub('[\r\n|]+',' ')
    local line = table.concat({os.date('%Y-%m-%d %H:%M:%S'),event,detail,
        b.phase or '-',b.token or b.jmToken or '-',b.jmAction or '-'},' | ')
    print('[JimboMind] '..line)
    pcall(fs.append,dir..'jm_events.log',line..'\n')
    local snapshot = b.position or b.sent or b.jmPos
    if save and snapshot then
        pcall(fs.write,dir..'jm_last_failure.json',snapshot)
    end
end

function J.reset(b)
    b.jmRecheck=nil
    b.jmTries,b.jmNext,b.jmOffline,b.jmRejected,b.jmPos = 0,nil,nil,nil,nil
    b.jmAction,b.jmToken,b.jmPending,b.jmReply = nil,nil,nil,nil
end

function J.offline(b,now,clear)
    if not b.jmOffline then
        J.log(b,'offline','waiting for heartbeat')
        b.jmOffline=now
    end
    clear('等待顾问重连','重连后重新分析，可点「暂停」')
end

function J.online(b,now)
    if b.jmOffline then
        J.log(b,'online','refresh board')
        if b.sentAt then b.sentAt=b.sentAt+now-b.jmOffline end
        b.jmOffline=nil
    end
end

function J.observe(b,pos)
    if b.jmPos~=pos then
        b.jmRecheck=nil
        b.jmPos,b.jmRejected,b.jmTries,b.jmNext=pos,{},0,nil
        b.jmAction,b.jmReply,b.jmPending,b.jmToken=nil,nil,nil,nil
    end
end

function J.retry(b,clear,reason,reject)
    J.log(b,'retry',reason,true)
    if reject and b.jmReply and b.jmRejected then
        -- Retry once after a transient button lock before excluding this candidate.
        if b.jmPending==b.jmReply then
            table.insert(b.jmRejected,b.jmReply)
            b.jmRecheck=love.timer.getTime()+15
            b.jmPending=nil
        else
            b.jmPending=b.jmReply
        end
    end
    b.jmTries=(b.jmTries or 0)+1
    local delay=math.min(15,2^math.min(4,b.jmTries-1))
    b.jmNext=love.timer.getTime()+delay
    clear('重新分析 · '..delay..' 秒','等待有效建议，可点「暂停」')
end

-- The game can update layout before accepting a button press. Keep an
-- independent fingerprint for the effects of an already dispatched command.
function J.effect(board,json)
    local copy={}
    for k,v in pairs(board) do copy[k]=v end
    for _,area in ipairs({'hand','jokers'}) do
        local cards={}
        for i,c in ipairs(board[area]) do
            local row={}
            for k,v in pairs(c) do
                if k~='shaking' and k~='sellable' then row[k]=v end
            end
            cards[i]=json(row)
        end
        table.sort(cards)
        copy[area]=cards
    end
    return json(copy)
end

function J.execute(b,a,A,clear,board,json)
    local effect=J.effect(board,json)
    local ok,err=pcall(function()
        assert(A.entity(a)==a.targetCard,'target changed')
        A.execute(a)
    end)
    if not ok and not a.dispatched then
        J.retry(b,clear,err,true)
        b.sent,b.sentAt=nil,nil
        return false
    end
    b.jmEffect=effect
    if not ok then
        J.log(b,'callback',err,true)
        clear('确认执行结果','等待牌局变化')
    end
    return true
end

function J.waitForEffect(b,board,json,now,clear)
    if not b.jmEffect then return false end
    if J.effect(board,json)~=b.jmEffect then
        b.jmEffect,b.sent,b.sentAt,b.jmWarned=nil,nil,nil,nil
        return false
    end
    if now-b.sentAt>8 then
        if not b.jmWarned then J.log(b,'pending','action did not advance',true) end
        b.jmWarned=true
        clear('等待操作生效','确认未生效后点「重试」')
    else
        clear('确认执行结果','等待牌局变化')
    end
    return true
end

function J.mouseToggle(config)
    return create_toggle{
        label='点击游戏按钮接管 JimboMind',ref_table=config,ref_value='jmMouse',
        info={'关闭后，托管时拦截游戏按钮点按','点「暂停」或按 F10 后可手动操作'},
        callback=function(enabled)
            if not fs.createDirectory('BalatroPilot') or
                not fs.write(dir..'jm_mouse.txt',enabled and '1' or '0') then
                config.jmMouse=not enabled
            end
        end
    }
end
return J
