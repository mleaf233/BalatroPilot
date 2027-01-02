-- Drive the actual file protocol, action predicates, scheduling and recovery with a mock game.
local loadMod=dofile('tests/lua/load_mod.lua')
local root='BalatroPilot/'
local files,now,clicks,plays,uses,b={},0,0,0,0,nil
local function noop() end
local function yes() return true end
local function save(k,v) files[k]=v return true end
love={update=noop,draw=noop,keypressed=noop,mousepressed=function() clicks=clicks+1 end,
    mousereleased=noop,window={hasFocus=yes},graphics={push=noop,pop=noop},
    keyboard={isDown=noop},timer={getTime=function() return now end},
    filesystem={getSaveDirectory=function() return '.' end,createDirectory=yes,
        read=function(k) return files[k] end,write=save,append=save}}
save(root..'jm_mouse.txt','0')
save(root..'mode.txt','JimboMind-v2')
save(root..'alive.txt',tostring(os.time()))
local forced={ability={forced_selection=true},highlighted=true}
local other={ability={}}
local hand={cards={forced,other},highlighted={forced},align_cards=noop,
    unhighlight_all=function(self) self.highlighted={forced} other.highlighted=false end,
    add_to_highlighted=function(self,c) c.highlighted=true table.insert(self.highlighted,c) end}
local planet={ability={consumeable={hand_type='High Card'}},can_use_consumeable=yes}
local allowed=true
G={STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},STATE=2,SETTINGS={},
    GAME={round_resets={},current_round={},stake=8,selected_back={effect={center={key='b_blue'}}}},
    hand=hand,jokers={cards={},align_cards=noop},consumeables={cards={planet}},
    CONTROLLER={hovering={target={states={click={can=true}}}}},
    FUNCS={use_card=function() uses=uses+1 end,
        can_play=function(e) if allowed then e.config.button='play_cards_from_highlighted' end end,
        play_cards_from_highlighted=function() plays=plays+1 end}}
loadMod('locale')
loadMod('history')
local S=loadMod('snapshot')
local J=loadMod('jimbo')
local A=loadMod('actions')
package.loaded['balatropilot.recorder']={update=noop,cancel=noop}
local crash=false
package.loaded['balatropilot.hud']={describe=function(a) return a.kind,'' end,
    draw=function(state) b=state if crash then error('paint') end end}
local chips=0
S.phase=function() return 'selecting_hand' end
S.snapshot=function()
    local cards={}
    for i,c in ipairs(hand.cards) do cards[i]={forced=c==forced,ability={}} end
    return {hand=cards,jokers={},phase=S.phase(),chips=chips}
end
loadMod('transport')
loadMod('advisor')
local function tick(dt)
    now=now+(dt or .4)
    love.update(dt or .4)
    love.draw()
end
local function reply(raw)
    assert(b.token and b.auto)
    save(root..'reply.txt',b.token..'|'..raw)
    tick()
end
local function play()
    reply('PlayHand|0|1|-|10|L|1,2/-|JM|420|990')
    assert(b.forecast==420 and b.blindRate==990 and b.jmReply=='PlayHand|0|1|-|10|L|1,2/-')
    tick(2)
end
tick()
love.keypressed('f10')
tick()
local stale=assert(b.token)
save(root..'alive.txt','0')
tick()
assert(b.auto and not b.token and b.jmOffline)
save(root..'reply.txt',stale..'|PlayHand|0|1|-|10|L|1,2/-')
save(root..'alive.txt',tostring(os.time()))
tick() tick() tick()
assert(b.token~=stale and not b.move and b.auto)
tick(46)
assert(not b.token and b.auto and b.jmNext)
tick(2) tick()
reply('Error|0|-|failure|-')
assert(b.auto and not b.error)
tick(3) tick()
reply('UseConsumable|1|-|-|-|L|1,2/-')
tick(2)
assert(uses==1 and hand.highlighted[1]==forced and b.auto)
tick(12) tick(12)
assert(uses==1 and b.jmWarned and not b.auto)
love.keypressed('f10')
assert(not b.auto)
chips=1
tick()
love.keypressed('f10')
tick() tick()
allowed=false
play()
assert(plays==0 and b.auto and not b.sent)
tick(2) tick()
play()
assert(#b.jmRejected==1 and plays==0 and b.auto)
tick(3) tick()
assert(files[root..'request.json']:find('"rejected":["PlayHand',1,true))
allowed=true
play()
assert(plays==1 and b.auto)
crash=true
tick()
assert(b.auto and b.hudRetry)
crash=false
tick(3)
love.mousepressed(1,1,1)
love.mousereleased(1,1,1)
assert(b.auto and clicks==0)
save(root..'alive.txt','0')
tick()
love.keypressed('f10')
save(root..'alive.txt',tostring(os.time()))
tick() tick()
assert(not b.auto and plays==1)
-- A targeted use must include the forced card even with reordered hand positions.
planet.ability.consumeable={max_highlighted=1}
local a={kind='UseConsumable',ids={1},index=1,jimbo=J,layout=J.layout('2,1/-')}
assert(not pcall(A.execute,a) and uses==1)
a.ids={2}
A.execute(a)
assert(uses==2 and hand.highlighted[1]==forced)
-- Six failed decisions on an unchanged position exhaust five retries.
chips=2
tick() tick()
love.keypressed('f10')
for i=1,6 do
    reply('Error|0|-|failure|-')
    if i<=5 then
        assert(b.auto and b.jmTries==i)
        tick(16) tick()
    end
end
assert(b.error and not b.auto and not b.token)
love.keypressed('f9')
tick() tick()
assert(b.token and not b.error and not b.auto)
love.keypressed('f10')
reply('Error|0|-|仅支持普通局前八底注|-')
assert(not b.auto and b.error)
love.keypressed('f10')
save(root..'alive.txt','0')
tick() tick(61)
assert(b.error and not b.auto)
-- An asymmetric permutation distinguishes current card numbers from destinations.
local third,left,right={ability={}},{ability={}},{ability={}}
hand.cards={forced,other,third}
G.jokers.cards={left,right}
chips=3
save(root..'alive.txt',tostring(os.time()))
love.keypressed('f9')
tick() tick()
save(root..'reply.txt',assert(b.token)..'|PlayHand|0|1,2|-|20|L|3,1,2/2,1|JM|460|980')
tick()
local preview=assert(b.move).layout
assert(table.concat(preview.hand.order,',')=='3,1,2' and table.concat(preview.jokers.order,',')=='2,1')
assert(not b.auto and plays==1 and hand.cards[1]==forced and hand.cards[3]==third)
assert(G.jokers.cards[1]==left and #hand.highlighted==1 and hand.highlighted[1]==forced)
love.keypressed('f9')
tick()
assert(plays==2 and hand.cards[1]==third and hand.cards[2]==forced and hand.cards[3]==other)
assert(G.jokers.cards[1]==right and G.jokers.cards[2]==left)
assert(#hand.highlighted==2 and forced.highlighted and third.highlighted and not other.highlighted)
print('JimboMind recovery OK')
