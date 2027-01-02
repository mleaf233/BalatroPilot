local loadMod=dofile('tests/lua/load_mod.lua')
local w,h,x,y=1600,900
local clicks,moves,releases=0,0,0
local seen={}
local sawModel=false
local auto,focused,b=false,true
local function noop() end
local current,colour,drawn=nil,nil,{}
local function style(height,ascii)
    local face={
        getWidth=function(_,s) return utf8.len(s)*height/2 end,
        getHeight=function() return height end,
        hasGlyphs=function(_,s)
            if not ascii then return true end
            if type(s)=='number' then return s<128 end
            return not s:find('[^ -~]')
        end,
    }
    return {FONT=face,squish=1,TEXT_HEIGHT_SCALE=.8,TEXT_OFFSET={x=0,y=-height/10}}
end
local pixel,chinese=style(200,true),style(140)
G={C={WHITE={}},STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},STATE=2,
    LANG={font=chinese},FONTS={pixel,chinese},
    SETTINGS={GAMESPEED=1,language="zh_CN"},GAME={round_resets={ante=1},dollars=4}}
love={
    update=noop,draw=noop,keypressed=noop,
    mousepressed=function() clicks=clicks+1 end,
    mousemoved=function() moves=moves+1 end,
    mousereleased=function() releases=releases+1 end,
    window={hasFocus=function() return focused end},
    timer={getTime=function() return 1 end},
    keyboard={isDown=function() return false end},
    filesystem={createDirectory=function() return true end,write=function() return true end,getSaveDirectory=function() return '.' end,
        read=function(path)
            if path:find('connection.txt') then return 'files' end
            if path:find('jm_mouse') then return '0' end
            if path:find('continuous') then return '1' end
            return path:find('alive') and tostring(os.time()) or 'V4'
        end},
    graphics={
        origin=noop,push=noop,pop=noop,setShader=noop,rectangle=noop,polygon=noop,
        setColor=function(c) colour=c end,
        setFont=function(face) current=face end,getFont=function() return chinese.FONT end,
        scale=noop,getDimensions=function() return w,h end,
        translate=function(a,b) x,y=a,b end,
        print=function(s,left,top,_,sx,sy)
            drawn[s]={face=current,colour=colour,x=left,y=top,sx=sx,sy=sy,w=current:getWidth(s)*sx}
            seen[s]=true
            if s=='U33550' then sawModel=true end
            if s=='顾问' or s=='离线' or s=='持续托管' or s=='托管中' then auto=s~='顾问' and s~='离线' end
        end,
    }
}
loadMod('locale')
loadMod('history')
package.loaded['balatropilot.snapshot']={}
loadMod('actions')
package.loaded['balatropilot.recorder']={update=noop}
local J=loadMod('jimbo')
local H=loadMod('hud')
local draw=H.draw
function H.draw(state,resultBar)
    b=state
    draw(state,resultBar)
end
loadMod('transport')
loadMod('advisor')
love.update(.1)
love.keypressed('f10')
love.draw()
assert(auto and x==1298 and y==288)
assert(sawModel and b.mode=='U33550')
assert(drawn.U33550.face==chinese.FONT and drawn.F9.face==chinese.FONT)
assert(not seen['胜率'] and not seen['过盲率'])
-- Drawing suggestions must never change the player's selection. Track the
-- centres of outlined cards, including a replay with a different hand order.
do
    local function card(left)
        return {VT={x=left,y=0,w=2,h=3}}
    end
    local first,second,item=card(1),card(4),card(8)
    G.ROOM,G.TILESIZE,G.TILESCALE={T={x=0,y=0}},1,1
    G.hand={cards={first,second},highlighted={first}}
    G.consumeables={cards={item}}
    local g=love.graphics
    g.rotate,g.setLineWidth=noop,noop
    local function markers(kind,ids,index,expected)
        local centres={}
        g.rectangle=function(mode)
            if mode=='line' then centres[#centres+1]=x end
        end
        b.move={kind=kind,ids=ids,index=index,title=kind,detail='',
            layout={hand={area=G.hand,cards={second,first}}}}
        love.draw()
        assert(not b.noHud and #centres==#expected,kind)
        for i,centre in ipairs(centres) do assert(centre==expected[i],kind) end
        assert(#G.hand.highlighted==1 and G.hand.highlighted[1]==first)
    end
    assert(b.config.highlightHand)
    markers('PlayHand',{1},0,{5})
    markers('SwapHandRight',{},1,{5})
    markers('UseConsumable',{2},1,{2,9})
    b.config.highlightHand=false
    markers('PlayHand',{1},0,{})
    markers('Discard',{1,2},0,{})
    markers('SwapHandLeft',{},2,{})
    markers('SwapHandRight',{},1,{})
    markers('UseConsumable',{2},1,{9})
    b.replay=true
    markers('PlayHand',{1},0,{})
    b.config.highlightHand=true
    markers('PlayHand',{1},0,{5})
    b.move,b.replay=nil,false
    g.rectangle=noop
    G.hand,G.consumeables,G.ROOM=nil,nil,nil
end
b.forecast,b.blindRate=420,990
local function check(mode,win,blind)
    b.mode,b.config.showWin,b.config.showBlind=mode,win,blind
    seen={}
    love.draw()
    assert((seen['胜率'] or false)==win and (seen['42.0%'] or false)==win)
    local expected=blind and mode=='JimboMind-v2'
    assert((seen['过盲率'] or false)==expected and (seen['99.0%'] or false)==expected)
end
check('JimboMind-v2',false,true)
check('JimboMind-v2',true,true)
check('JimboMind-v2',true,false)
-- Keep the action, odds and controls visible while previewing a manual step.
do
    local stepY=b.controls.f9.y
    local first,second,third=
        {base={value='Ace',suit='Spades'}},
        {base={value='King',suit='Hearts'}},
        {base={value='10',suit='Diamonds'}}
    G.hand,G.jokers={cards={first,second,third}},{cards={{},{}}}
    b.auto,b.config.highlightHand=false,false
    local function preview(raw)
        b.move={kind='PlayHand',ids={1,3},title='出牌',detail='预估 +250   可过关',layout=J.layout(raw)}
        seen={}
        love.draw()
        assert(not b.hudRetry and not b.noHud)
        if not b.small then assert(b.controls.f9.y==stepY) end
    end
    preview('3,1,2/2,1')
    assert(seen['手牌顺序'] and seen['小丑顺序'] and seen['预估 +250   可过关'] and seen['42.0%'])
    assert(G.hand.cards[1]==first and G.hand.cards[2]==second and G.hand.cards[3]==third)
    preview('3,1,2/1,2')
    assert(seen['手牌顺序'] and not seen['小丑顺序'])
    assert(drawn['10♦'].x<drawn['A♠'].x and drawn['A♠'].x<drawn['K♥'].x)
    -- Targets 1 and 3 after reordering refer to the original third and second cards.
    assert(drawn['10♦'].colour~=G.C.WHITE and drawn['A♠'].colour==G.C.WHITE and drawn['K♥'].colour~=G.C.WHITE)
    preview('1,2,3/2,1')
    assert(not seen['手牌顺序'] and seen['小丑顺序'])
    b.move.kind,b.move.index,b.move.ids='SellJoker',1,{}
    love.draw()
    assert(drawn['2'].colour~=G.C.WHITE and drawn['1'].colour==G.C.WHITE)
    preview('1,2,3/1,2')
    assert(not seen['手牌顺序'] and not seen['小丑顺序'])
    G.SETTINGS.language='en-us'
    preview('3,1,2/2,1')
    assert(seen['Hand order'] and seen['Joker order'])
    b.small=true
    preview('3,1,2/2,1')
    assert(not seen['Hand order'] and not seen['Joker order'])
    b.small,b.auto,b.config.highlightHand=false,true,true
    preview('3,1,2/2,1')
    assert(not seen['Hand order'] and not seen['Joker order'])
    G.SETTINGS.language='zh_CN'
    G.hand,G.jokers,b.move=nil,nil,nil
end
check('U33550',true,true)
check('U33550',false,false)
-- Translate button labels independently of their keyboard hints.
G.SETTINGS.language='en-us'
G.LANG.font=pixel
b.mode,b.config.showWin,b.config.showBlind='JimboMind-v2',true,true
b.last={title='出牌  /  同花',detail='预估 +250   可过关'}
b.move={kind='PlayHand',ids={},title='出牌  /  同花',detail='预估 +250   可过关'}
seen={}
love.draw()
assert(seen.Step and seen.F9 and seen.F11 and seen.Settings and seen.Normal)
assert(seen.Win and seen.Blind and seen['Play / Flush'])
assert(not seen['单步 F9'] and not seen['单步'])
for _,s in ipairs({'JimboMind v2','F10','Pause','Play / Flush','Estimated +250   clears',
    'Win','42.0%','Settings','Step','F9','Normal','F11'}) do
    assert(drawn[s].face==pixel.FONT,s)
end
-- Missing glyphs borrow a font only for that run. The whole label still fits and centers.
b.move.detail='Long English card name 扑克 $35'
love.draw()
local left,middle,right=drawn['Long English card name '],drawn['扑克'],drawn[' $35']
assert(left.face==pixel.FONT and middle.face==chinese.FONT and right.face==pixel.FONT)
assert(math.abs(left.x+left.w-middle.x)<.001 and math.abs(middle.x+middle.w-right.x)<.001)
assert(math.abs(left.x-18)<.001 and math.abs(right.x+right.w-266)<.001)
-- Same text and draw order, different game font, then a replacement face in place.
local custom=style(100)
custom.squish=.75
custom.TEXT_OFFSET={x=4,y=-10}
G.LANG.font=custom
love.draw()
local step=drawn.Step
assert(step.face==custom.FONT and math.abs(step.sy-17/80)<.001 and step.sx==step.sy*.75)
assert(math.abs(step.x+step.w/2-(141+4*step.sy))<.001)
assert(math.abs(step.y-(241+22-7-17/2-10*step.sy))<.001)
custom.FONT=chinese.FONT
love.draw()
assert(drawn.Step.face==chinese.FONT)
G.LANG.font=pixel
b.move,b.config.showWin,b.config.showBlind,b.error=nil,false,false,true
seen={}
love.draw()
assert(seen.Retry and seen.F9 and seen['Last  Play / Flush  Estimated +250   clears'])
-- Render the actual payout from the English HUD, including the previous move.
G.GAME.current_round={dollars=12,reroll_cost=5}
G.GAME.dollars=24
b.error,b.last,b.phase=nil,nil,'round_eval'
local function showAction(kind)
    local a={kind=kind,ids={}}
    a.title,a.detail=H.describe(a)
    b.move=a
    seen={}
    love.draw()
    assert(not b.hudRetry and not b.noHud)
    return a
end
local cash=showAction('CashOut')
assert(seen['Cash out'] and seen['Round income +$12'],'English payout still untranslated')
b.move,b.last=nil,cash
seen={}
love.draw()
assert(seen['Last  Cash out  Round income +$12'])
G.GAME.current_round.dollars=0
showAction('CashOut')
assert(seen['Round income +$0'])
showAction('Reroll')
assert(seen['Reroll  $5'])
showAction('NextRound')
assert(seen['Enter the next round with $24'])
G.SETTINGS.language='zh_CN'
G.LANG.font=chinese
G.GAME.current_round.dollars=12
showAction('CashOut')
assert(seen['兑现奖励'] and seen['本轮收入   +$12'])
b.move,b.phase=nil,nil
b.last,b.error,b.mode=nil,nil,'U33550'
G.SETTINGS.language='zh_CN'
seen={}
love.draw()
assert(seen['单步'] and seen.F9 and seen['标准'])
assert(drawn['单步'].face==chinese.FONT and drawn.F9.face==chinese.FONT)
local function drag(tx,ty)
    love.mousepressed(x+10,y+8,1)
    love.mousemoved(tx+10,ty+8)
    love.mousereleased(tx+10,ty+8,1)
    love.draw()
end
drag(320,180)
assert(x==320 and y==180 and auto)
w,h=800,450
love.draw()
assert(x==160 and y==90)
love.keypressed('f8')
love.draw()
drag(900,600)
assert(x==658 and y==415)
love.keypressed('f8')
love.draw()
assert(x==658 and y==312)
drag(-20,-30)
assert(x==0 and y==0 and auto and clicks+moves+releases==0)
love.mousepressed(5,5,1)
focused=false
love.update(.1)
focused=true
love.mousemoved(300,200)
love.draw()
assert(x==0 and y==0 and moves==1)
G.CONTROLLER={hovering={target={states={click={can=true}}}}}
love.mousepressed(50,80,1)
love.mousereleased(50,80,1)
assert(auto and clicks+releases==0)
love.mousepressed(160,80,1)
love.mousereleased(160,80,1)
love.draw()
assert(not auto and clicks==1 and releases==1)
G.SETTINGS.paused=true
love.mousepressed(5,5,1)
assert(clicks==2)
-- Balatro delivers touch taps as mouse presses with the fourth parameter set.
G.SETTINGS.paused=false
G.F_MOBILE_UI=true
b.mode='JimboMind-v2'
w,h=1280,720
love.draw()
local function tap(key)
    local r=assert(b.controls[key],key)
    local px,py=r.x+r.w/2,r.y+r.h/2
    assert(r.h>=44*b.config.hudScale/100 and px<w and py<h)
    love.mousepressed(px,py,1,true)
    love.mousereleased(px,py,1,true)
    love.draw()
    assert(clicks==2 and releases==1 and not b.hudRetry and not b.noHud)
end
local function checkSize(percent,height)
    local unit=math.min(w/730,h/490)*percent/100
    local p=b.panel
    assert(math.abs(p.w-284*unit)<.001 and math.abs(p.h-height*unit)<.001)
    assert(p.x>=0 and p.y>=0 and p.x+p.w<=w and p.y+p.h+5*unit<=h+.001)
    for _,r in pairs(b.controls) do
        assert(r.x>=p.x and r.y>=p.y and r.x+r.w<=p.x+p.w+.001 and r.y+r.h<=p.y+p.h+.001)
    end
end
-- Both drawing and the hit boxes use the same scale, even at the screen edges.
for _,percent in ipairs({50,75,113,150}) do
    b.config.hudScale=percent
    love.draw()
    drag(w,h)
    checkSize(percent,270)
    tap('f8')
    assert(b.small)
    checkSize(percent,64)
    tap('f8')
    b.config.showBlind=true
    love.draw()
    checkSize(percent,297)
    b.config.showBlind=false
    b.replay=true
    love.draw()
    checkSize(percent,270)
    b.replay=false
end
b.config.hudScale=75
love.draw()
tap('f10')
assert(b.auto and b.loop)
tap('f11')
assert(b.auto and b.speed==3)
tap('f9') -- disabled until a suggestion arrives
assert(b.auto and not b.step)
tap('f8')
assert(b.small and not b.controls.settings and not b.controls.f9)
G.deck_preview={}
tap('f10')
assert(not b.auto and not b.loop)
tap('f10')
assert(not b.auto)
G.deck_preview=nil
love.draw()
tap('f10')
assert(b.auto)
tap('f8')
b.move={kind='PlayHand',ids={},title='出牌',detail='同花'}
love.draw()
tap('f9')
assert(b.step and not b.auto)
tap('f10')
assert(b.auto and not b.step)
-- Without the service, the main button must expose the library even on a phone.
love.keypressed('f10')
b.mode=nil
love.draw()
assert(b.controls.f6 and not b.controls.f10)
b.mode='JimboMind-v2'
love.draw()
tap('f10')
-- The continuous-play countdown must still have a reachable stop control.
G.STATE,G.SETTINGS.paused,G.OVERLAY_MENU=9,true,{}
love.draw()
assert(b.controls.f10 and not b.controls.f8 and not b.controls.settings)
checkSize(75,64)
tap('f10')
assert(not b.auto and not b.loop and not b.move)
-- Simulate a fresh mobile launch with and without a previously saved size.
local function reload(saved,expected,highlight)
    G.STATE,G.SETTINGS.paused,G.OVERLAY_MENU=2,false,nil
    G.F_MOBILE_UI=false
    love.system={getOS=function() return 'Android' end}
    love.filesystem.read=function(path)
        if path=='BalatroPilot/hud_scale.txt' then return saved end
        if path=='BalatroPilot/highlightHand.txt' then return highlight end
    end
    love.draw,love.update,love.quit=noop,noop,nil
    b=nil
    local hud=loadMod('hud')
    loadMod('transport')
    local render=hud.draw
    hud.draw=function(state,bar) b=state render(state,bar) end
    loadMod('advisor')
    love.draw()
    assert(b.config.hudScale==expected and not b.noHud)
    assert(b.config.highlightHand==(highlight~='0'))
    checkSize(expected,270)
end
reload(nil,75)
reload('broken',75)
reload('0',75)
reload('151',75,'0')
reload('87',87,'1')
print('Advisor drag, touch controls and result bar OK')
