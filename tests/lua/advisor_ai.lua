-- Exercise the real dispatcher, callback recorder, route parser and playback together.
local dir,root='mod/BalatroPilot/','BalatroPilot/'
local files,now,b,plays={},0,nil,0
local function noop() end
local function yes() return true end
local restarts=0
local fs={
    getSaveDirectory=function() return '.' end,createDirectory=yes,
    read=function(path,size) return files[path] and files[path]:sub(1,size) end,
    getInfo=function(path) return files[path] end,
    getDirectoryItems=function(path)
        local names={}
        for file in pairs(files) do
            if file:sub(1,#path)==path then names[#names+1]=file:sub(#path+1) end
        end
        return names
    end,
    write=function(path,data)
        if path:find('/routes/') then assert(not files[path]) end
        files[path]=data
        return true
    end,append=yes
}
love={update=noop,draw=noop,keypressed=noop,window={hasFocus=yes},keyboard={isDown=noop},
    graphics={push=noop,pop=noop},timer={getTime=function() return now end},filesystem=fs}
G={STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},STATE=2,SETTINGS={},CONTROLLER={},
    jokers={cards={},align_cards=noop},consumeables={cards={},align_cards=noop},
    FUNCS={select_blind=noop,
        exit_overlay_menu=function() G.OVERLAY_MENU=nil G.SETTINGS.paused=false end,
        start_run=function(_,opts)
            assert(opts.stake==1 and opts.deck_choice.name=='Blue')
            restarts=restarts+1
        end,
        can_play=function(e) e.config.button='play_cards_from_highlighted' end,
        play_cards_from_highlighted=function()
            assert(#G.hand.highlighted==1)
            plays=plays+1
        end}}
local S=dofile(dir..'snapshot.lua')
S.phase=function() return 'selecting_hand' end
S.inputPhase=S.phase
S.snapshot=function()
    local cards={}
    for i,card in ipairs(G.hand.cards) do
        cards[i]={key=card.key,ability={}}
    end
    return {phase=S.phase(),hand=cards,jokers={},consumables={},
        game={ante=8,dollars=4,round=20,chips=0},blind={key='bl_final_leaf'}}
end
package.loaded['balatropilot.locale']=dofile(dir..'locale.lua')
package.loaded['balatropilot.snapshot']=S
package.loaded['balatropilot.hud']={describe=function(a) return a.kind,'' end,draw=function(state) b=state end}
for _,name in ipairs({'actions','route','recorder','jimbo'}) do
    package.loaded['balatropilot.'..name]=dofile(dir..name..'.lua')
end
local R=require('balatropilot.route')
local M=require('balatropilot.recorder')
files[root..'alive.txt']=tostring(os.time())
files[root..'continuous.txt']='1'
package.loaded['balatropilot.transport']=dofile(dir..'transport.lua')
dofile(dir..'advisor.lua')
local function tick(dt)
    now=now+(dt or .5)
    love.update(dt or .5)
    love.draw()
    assert(not M.model)
end
local function fresh(mode,seed)
    files[root..'mode.txt']=mode
    files[root..'alive.txt']=mode and tostring(os.time()) or nil
    G.STATE=2
    G.GAME={bp_manual={},seeded=true,pseudorandom={seed=seed},stake=1,
        round_resets={},current_round={},blind={},selected_back={name='Blue',effect={center={key='b_blue'}}}}
    G.hand={cards={{key='m_glass',ability={},base={},sort_id=1},{key='c_base',ability={},base={},sort_id=2}},
        align_cards=noop,highlighted={},
        unhighlight_all=function(self)
            self.highlighted={}
            for _,c in ipairs(self.cards) do c.highlighted=false end
        end,
        add_to_highlighted=function(self,c) c.highlighted=true table.insert(self.highlighted,c) end}
    tick()
end
local function win()
    G.GAME.won,G.GAME.win_notified=true,true
    tick()
    tick()
    assert(not G.GAME.bp_manual and not G.GAME.bp_ai)
end
local function decide(mode,single)
    if not single then love.keypressed('f10') end
    tick()
    local suffix=mode=='U33550' and '|V4|650' or mode=='JimboMind-v2' and '|L|2,1/-' or ''
    files[root..'reply.txt']=assert(b.token)..'|PlayHand|0|1|-|42'..suffix
    tick()
    if b.speed~=5 or single then assert(b.move,b.hint or b.status) end
    if single then love.keypressed('f9') end
    tick(2)
    assert(not b.error and b.sent and G.GAME.bp_ai==mode and #G.GAME.bp_manual==1)
end
for i,mode in ipairs({'JimboMind-v2','U33550'}) do
    local seed='TEST'..i
    fresh(mode,seed)
    local before=plays
    decide(mode,i==2)
    assert(plays==before+1)
    local chosen=G.hand.highlighted[1].key
    assert(chosen==(i==1 and 'c_base' or 'm_glass'))
    win()
    assert(#R.list()==i)
    local route=assert(R.load(G.GAME))
    assert(route.recorded and not route.manual and route.model==mode and route.count==1)
    assert(not R.read(seed,'../'..route.file))
    -- Replay with no heartbeat, starting from the original hand order.
    fresh(nil,seed)
    love.keypressed('f7')
    assert(b.replay and b.route and not G.GAME.bp_manual)
    tick() tick()
    assert(b.move and b.move.layout)
    love.keypressed('f9')
    tick()
    assert(plays==before+2 and G.hand.highlighted[1].key==chosen)
    win()
    assert(#R.list()==i)
end
fresh('U33550','MIXED')
decide('U33550',true)
local rows,origin=G.GAME.bp_manual,G.GAME.bp_ai
fresh(nil,'MIXED')
G.GAME.bp_manual,G.GAME.bp_ai=rows,origin
G.hand:add_to_highlighted(G.hand.cards[2])
G.FUNCS.play_cards_from_highlighted()
win()
local mixed=assert(R.load(G.GAME))
assert(mixed.model=='U33550' and mixed.count==2 and mixed.rows[2].targets=='2')
local winsBeforeLoss=#R.list()
fresh('U33550','LOSS')
decide('U33550',false)
G.STATE=9
win()
-- A lost final boss can set both flags. Never add it to the win library.
assert(#R.list()==winsBeforeLoss and not R.load(G.GAME))
-- A model may have only rearranged cards before the player takes over.
fresh('U33550','ORDER')
tick()
files[root..'reply.txt']=assert(b.token)..'|SwapHandRight|1|-|-|-|V4|640'
tick()
love.keypressed('f9')
tick()
assert(G.GAME.bp_ai=='U33550' and #G.GAME.bp_manual==0)
assert(G.hand.cards[1].key=='c_base')
G.hand:add_to_highlighted(G.hand.cards[1])
G.FUNCS.play_cards_from_highlighted()
win()
local ordered=assert(R.load(G.GAME))
assert(ordered.model=='U33550' and ordered.count==1 and ordered.rows[1].layout:find('^c_base'))
-- Save before the loop restarts. A new run must get its own file and fresh rows.
fresh('U33550','FIRST')
decide('U33550',false)
win()
G.SETTINGS.paused=true
G.OVERLAY_MENU={get_UIE_by_ID=function(_,key) return key=='from_game_won' end}
tick()
tick(2.2)
assert(restarts==1 and #R.list()==winsBeforeLoss+2)
fresh('U33550','SECOND')
assert(b.auto and b.loop and not G.GAME.bp_ai and #G.GAME.bp_manual==0)
tick()
files[root..'reply.txt']=assert(b.token)..'|PlayHand|0|2|-|10|V4|800'
tick()
tick(2)
win()
assert(#R.list()==winsBeforeLoss+3)
local last=assert(R.load(G.GAME))
assert(last.model=='U33550' and last.count==1 and last.rows[1].targets=='2')
-- A failed write must keep the old seed and rows even across a new run.
local originalWrite=fs.write
local attempts,count=0,#R.list()
fs.write=function(path,data)
    if path:find('/routes/') then
        attempts=attempts+1
        files[path]='partial'
        return false,'disk full'
    end
    return originalWrite(path,data)
end
fs.remove=function(path) files[path]=nil end
fresh('U33550','SAVEFAIL')
decide('U33550',false)
win()
assert(M.unsaved and #R.list()==count and attempts==1)
G.SETTINGS.paused=true
G.OVERLAY_MENU={get_UIE_by_ID=function(_,key) return key=='from_game_won' end}
tick(1) tick(2) tick(4) tick(30)
assert(attempts==4 and M.unsaved and not b.auto and restarts==1)
G.SETTINGS.paused,G.OVERLAY_MENU=false,nil
fresh('U33550','NEW')
fs.write=originalWrite
M.flush(true)
M.flush(true)
assert(not M.unsaved and #R.list()==count+1 and #G.GAME.bp_manual==0)
fresh(nil,'SAVEFAIL')
assert(R.load(G.GAME).model=='U33550')
-- Fast lets the player see the action. Turbo just rechecks on a separate tick.
assert(b.speed==2 and b.delay==1.8)
for index,timing in ipairs({{.05,.15,.55},{.025,.05,0}}) do
    fresh('U33550','SPEED'..index)
    love.keypressed('f11')
    love.keypressed('f10')
    local poll,settle=timing[1],timing[2]
    local previous=plays
    assert(b.speed==index+2 and b.delay==timing[3])
    G.hand.cards[2].key='m_steel'
    tick(.13)
    assert(not b.token)
    tick(settle-.002)
    assert(not b.token)
    tick(poll+.001)
    assert(b.token and not files[root..'request.json']:find('max_speed',1,true))
    files[root..'reply.txt']=b.token..'|PlayHand|0|1|-|10|V4|500'
    tick(poll-.001)
    assert(not b.move)
    tick(.002)
    assert(b.move and plays==previous)
    if index==1 then
        tick(.51)
        assert(b.move and plays==previous)
    end
    tick(poll+.001)
    assert(plays==previous+1 and b.sent)
end
-- Do not automatically repeat a delayed action, even in Max mode.
fresh('U33550','STALL')
love.keypressed('f11')
assert(b.speed==5 and b.delay==0 and files[root..'speed.txt']=='5')
local before=plays
love.keypressed('f10')
local dt=1/60
tick(dt)
assert(b.token and files[root..'request.json']:find('"max_speed":true',1,true))
files[root..'reply.txt']=b.token..'|PlayHand|0|1|-|10|V4|500'
tick(dt)
assert(plays==before+1 and b.sent and not b.move and b.replyMs<17)
tick(9) tick(10)
assert(b.error and not b.auto and plays==before+1)
-- Reject a stale reply in the very frame in which it arrives.
fresh('U33550','CHANGED')
love.keypressed('f10')
tick(.16)
files[root..'reply.txt']=assert(b.token)..'|PlayHand|0|1|-|10|V4|500'
G.hand.cards[1].key='c_base'
tick(dt)
assert(not b.move and not b.token and plays==before+1)
-- Only one automatic worker restart for the same U33550 position.
for i=1,2 do
    tick(.2) tick(.2)
    files[root..'reply.txt']=assert(b.token)..'|Error|0|-|推理进程中断，重试将重新加载|-'
    tick(.06)
    if i==1 then assert(b.auto and not b.token) end
end
assert(not b.auto and b.error and plays==before+1)
-- Exercise two matching frames from a new position and immediate loop restart.
fresh('U33550','MAXWIN')
love.keypressed('f10')
G.hand.cards[2].key='m_steel'
tick(dt)
assert(not b.token)
tick(dt)
assert(b.token)
files[root..'reply.txt']=b.token..'|PlayHand|0|1|-|10|V4|500'
tick(dt)
assert(plays==before+2 and b.sent)
G.GAME.won=true
G.SETTINGS.paused=true
G.OVERLAY_MENU={get_UIE_by_ID=function(_,key) return key=='from_game_won' end}
tick(dt)
assert(restarts==1 and G.GAME.bp_manual)
G.GAME.win_notified=true
tick(dt)
assert(restarts==2 and not G.GAME.bp_manual and not M.unsaved)
print('AI wins, single step, takeover, offline playback, order, exclusions and consecutive wins OK')
