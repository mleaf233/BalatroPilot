-- Capture manual and advisor decisions at the game callbacks. The in-progress rows are
-- ordinary save data, so restoring an older save also rolls back its trace.
local S=require('balatropilot.snapshot')
local R=require('balatropilot.route')
local M={}
local folder='BalatroPilot/routes/'
local callbacks={
    select_blind='SelectBlind',skip_blind='SkipBlind',reroll_boss='RerollBoss',
    play_cards_from_highlighted='PlayHand',discard_cards_from_highlighted='Discard',
    cash_out='CashOut',toggle_shop='NextRound',reroll_shop='Reroll',skip_booster='SkipPack',
    sell_card={jokers='SellJoker',consumeables='SellConsumable'},
    buy_from_shop={shop_jokers='BuyCard',pack_cards='PickPackCard'},
    use_card={consumeables='UseConsumable',shop_vouchers='RedeemVoucher',
        shop_booster='OpenBooster',pack_cards='PickPackCard'}
}
local targeted={PlayHand=true,Discard=true,UseConsumable=true,PickPackCard=true,BuyAndUse=true}

function M.cancel()
    if G and G.GAME then G.GAME.bp_manual,G.GAME.bp_ai=nil,nil end
end
local function eligible()
    local g=G and G.GAME
    if not (g and g.bp_manual and G.STAGE==G.STAGES.RUN) then return end
    if not M.enabled or g.challenge or G.STATE==G.STATES.GAME_OVER
        or (DejaVu and (DejaVu.replay or DejaVu.replayMode or DejaVu.replayMode_pre)) then
        M.cancel()
        return
    end
    return g.bp_manual
end
-- Order-only moves have no button callback. The next BNR2 action includes the layout.
function M.markModel()
    local g=G.GAME
    if M.model and g and g.bp_manual then
        g.bp_ai=g.bp_ai and g.bp_ai~=M.model and 'mixed' or M.model
    end
end
local function capture(name,e,hook,nosave)
    local rows=eligible()
    if not rows or G.GAME.won then return end
    if name=='discard_cards_from_highlighted' and hook then return end
    if name=='reroll_boss' and G.from_boss_tag then return end
    -- The saved booster action is invoked again by Game:start_run.
    if name=='use_card' and (nosave or (G.GAME.bp_resume_booster and
            G.GAME.bp_resume_booster==e.config.ref_table.sort_id)) then
        G.GAME.bp_resume_booster=nil
        return
    end
    local kind,index=callbacks[name],0
    if type(kind)=='table' then
        local c=e.config.ref_table
        local area=c.area
        -- Automatic pack tags and the second half of BuyAndUse have no slot.
        if not area then return end
        local found
        for zone,action in pairs(kind) do
            if area==G[zone] then found=action break end
        end
        if not found then return end
        if name=='use_card' and c.ability and c.ability.name=='Ankh'
            and G.jokers.config and #G.jokers.cards>=G.jokers.config.card_limit then return end
        for i,other in ipairs(area.cards) do if other==c then index=i break end end
        assert(index>0,'card missing')
        kind=found=='BuyCard' and e.config.id=='buy_and_use' and 'BuyAndUse' or found
    end
    local ids={}
    if targeted[kind] then
        for i,c in ipairs(G.hand.cards) do
            if c.highlighted then ids[#ids+1]=i end
        end
    end
    if (kind=='PlayHand' or kind=='Discard') and #ids==0 then return end
    local phase=assert(S.inputPhase(),'unsupported phase for '..kind)
    assert(#rows<2000,'too many steps')
    rows[#rows+1]=R.capture(S.snapshot(phase),kind,index,ids)
    -- Store the origin alongside the rows before the callback can save the run.
    local g=G.GAME
    local previous=g.bp_ai
    M.markModel()
    return rows,#rows,g,previous
end
local function report(err)
    M.cancel()
    print('[BalatroPilot] Win recording stopped: '..tostring(err))
end
local function wrap(name,original)
    return function(...)
        local ok,rows,n,g,previous=pcall(capture,name,...)
        if not ok then report(rows) end
        local function finish(...)
            if ok and rows and select(1,...)==false then
                rows[n]=nil
                if g.bp_manual==rows then g.bp_ai=previous end
            end
            return ...
        end
        return finish(original(...))
    end
end
-- Keep an immutable copy across run changes, without holding the game object.
local pending={}
local function freeze(g,rows,model)
    local seed,err=R.seed(g,true)
    assert(seed,err)
    local back=g.selected_back.effect.center.key
    assert(back:match('^b_[%w_]+$') and g.stake>=1 and g.stake<=8,'unsupported deck or stake')
    assert(not model or model:match('^[%w_%-]+$'),'invalid model')
    local source=model and 'ai-'..model or 'manual'
    local prefix=folder..source..'-'..seed..'-'..os.date('%Y%m%d%H%M%S')..'-'
    local header=table.concat({'BNR2',seed,back,g.stake,#rows},'\t')
    return {prefix=prefix,data=header..'\n'..table.concat(rows,'\n')..'\n',tries=0}
end
local function writeWin(item)
    local fs=love.filesystem
    assert(fs.createDirectory('BalatroPilot/routes'))
    local n=1
    while fs.getInfo(item.prefix..n..'.tsv') do n=n+1 end
    local path=item.prefix..n..'.tsv'
    local ok,problem=fs.write(path,item.data)
    if not ok then
        if fs.getInfo(path) then fs.remove(path) end
        error(problem or 'write failed')
    end
    print('[BalatroPilot] Saved win '..path)
end
-- The library button can retry failed writes after the automatic retry limit.
function M.flush(manual)
    if #pending==0 then return end
    local now=love.timer and love.timer.getTime() or os.time()
    for i=#pending,1,-1 do
        local item=pending[i]
        if manual or not item.due or now>=item.due then
            local ok,err=pcall(writeWin,item)
            if ok then
                table.remove(pending,i)
            else
                item.tries=item.tries+1
                item.due=item.tries>=4 and math.huge or now+2^(item.tries-1)
                print('[BalatroPilot] Replay save failed: '..tostring(err))
            end
        end
    end
    M.unsaved=#pending>0
end
function M.update()
    if not G or not G.FUNCS then return end
    if M.bound~=G.FUNCS and G.FUNCS.select_blind then
        for name in pairs(callbacks) do
            local fn=G.FUNCS[name]
            if fn then G.FUNCS[name]=wrap(name,fn) end
        end
        M.bound=G.FUNCS
    end
    M.flush()
    local rows=eligible()
    if not rows or not G.GAME.won or not G.GAME.win_notified then return end
    if #rows>0 then
        local ok,item=pcall(freeze,G.GAME,rows,G.GAME.bp_ai)
        if not ok then report(item) return end
        pending[#pending+1]=item
    end
    M.cancel()
    M.flush()
end
return M
