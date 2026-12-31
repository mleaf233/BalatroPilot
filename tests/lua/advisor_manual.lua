-- Drive the native callback wrappers, then play the resulting file against a
-- different card order. No Balatro process or save directory is needed.
local dir=arg[1] or 'mod/BalatroPilot/'
local files,phase={},'blind_select'
local function noop() end
love={filesystem={
    createDirectory=function() return true end,
    getInfo=function(path) return files[path] end,
    write=function(path,data) assert(not files[path]) files[path]=data return true end,
    read=function(path,size) return files[path] and files[path]:sub(1,size) end,
    getDirectoryItems=function(folder)
        local names={}
        for path in pairs(files) do names[#names+1]=path:sub(#folder+1) end
        return names
    end}}
local function fresh()
    G.GAME={bp_manual={},stake=8,pseudorandom={seed='encoded=='},selected_back={effect={center={key='b_blue'}}}}
    G.STATE=1
end
function unhash_seed(s) assert(s=='encoded==') return 'HUYTREE' end
local function area()
    return {cards={},align_cards=noop,highlighted={},
        unhighlight_all=function(self)
            for _,c in ipairs(self.cards) do c.highlighted=false end
            self.highlighted={}
        end,
        add_to_highlighted=function(self,c) c.highlighted=true table.insert(self.highlighted,c) end}
end
local function card(zone,key,id)
    local c={key=key,area=zone,sort_id=id,ability={}}
    zone.cards[#zone.cards+1]=c
    return c
end
G={STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},hand=area(),jokers=area(),consumeables=area(),
    shop_jokers=area(),shop_booster=area(),FUNCS={select_blind=noop,reroll_boss=noop,
    use_card=noop,discard_cards_from_highlighted=noop,play_cards_from_highlighted=noop,
    buy_from_shop=function(e) return not e.refused,'second' end,
    can_play=function(e) e.config.button='play_cards_from_highlighted' end}}
local function view()
    return {phase=phase,game={ante=1,dollars=4,round=0,chips=0,blind_on_deck='Small'},
        blind={key='bl_small'},hand=G.hand.cards,jokers=G.jokers.cards,consumables=G.consumeables.cards,
        shop={jokers=G.shop_jokers.cards,boosters=G.shop_booster.cards}}
end
package.loaded['balatropilot.snapshot']={snapshot=view,inputPhase=function() return phase end}
local A=dofile(dir..'actions.lua')
package.loaded['balatropilot.actions']=A
local R=dofile(dir..'route.lua')
package.loaded['balatropilot.route']=R
local M=dofile(dir..'recorder.lua')
M.enabled=true
fresh()
M.update()
local f=G.FUNCS
f.select_blind()
G.from_boss_tag=true
f.reroll_boss()
G.from_boss_tag=nil
f.discard_cards_from_highlighted(nil,true)
assert(#G.GAME.bp_manual==1)
phase='shop'
local buy={config={ref_table=card(G.shop_jokers,'c_mars',10),id='buy_and_use'},refused=true}
M.model='U33550'
local accepted,extra=f.buy_from_shop(buy)
assert(not G.GAME.bp_ai)
M.model=nil
assert(accepted==false and extra=='second' and #G.GAME.bp_manual==1)
buy.refused=false
f.buy_from_shop(buy)
buy.config.ref_table.area=nil
f.use_card(buy,true)
local booster={config={ref_table=card(G.shop_booster,'p_arcana_normal_1',9)}}
f.use_card(booster)
local rows=G.GAME.bp_manual
fresh()
G.GAME.bp_manual=rows
G.GAME.bp_resume_booster=9
f.use_card(booster)
assert(#rows==3 and rows[2]:find('BuyAndUse') and rows[3]:find('OpenBooster'))
phase='selecting_hand'
local first=card(G.hand,'m_glass',2)
local second=card(G.hand,'m_glass',1)
local third=card(G.hand,'c_base',3)
local joker=card(G.jokers,'j_family',6)
local other=card(G.jokers,'j_brainstorm',7)
local tarot=card(G.consumeables,'c_justice',4)
local planet=card(G.consumeables,'c_mars',5)
first.highlighted,third.highlighted=true,true
f.play_cards_from_highlighted()
assert(not next(files) and not R.seed(G.GAME))
G.GAME.won=true
M.update()
assert(not next(files))
G.GAME.win_notified=true
M.update()
M.update()
assert(#R.list()==1)
local item=R.list()[1]
assert(item.manual and item.seed=='HUYTREE' and item.count==4)
G.GAME.seeded=true
local r=assert(R.load(G.GAME))
assert(not R.read('HUYTREE','../fake.tsv'))
G.hand.cards={third,second,first}
G.jokers.cards={other,joker}
G.consumeables.cards={planet,tarot}
-- A live human recommendation carries its original order separately. Resolve
-- the entity only after restoring it, including identical cards in the hand.
local encoded=rows[4]:match('[^\t]+$'):gsub('|','~')
local wire='89-1|UseConsumable|1|1|-|-|L|'..encoded
local advice=assert(A.parse(wire,'89-1',phase))
assert(not advice.layout and not A.parse(wire,'89-2',phase))
advice.layout=assert(R.restoreLayout(view(),advice.recordedLayout))
assert(A.entity(advice)==tarot and advice.layout.hand.cards[1]==first)
assert(G.hand.cards[1]==third and G.consumeables.cards[1]==planet)
local move=assert(R.match(r,view()))
assert(move.kind=='PlayHand' and move.layout.hand.cards[1]==first)
A.execute(move)
assert(G.hand.cards[1]==first and first.highlighted and not second.highlighted and third.highlighted)
assert(G.jokers.cards[1]==joker and G.consumeables.cards[1]==tarot)
local function endRun()
    G.GAME.won,G.GAME.win_notified=true,true
    M.update()
end
fresh()
f.play_cards_from_highlighted()
endRun()
assert(#R.list()==2 and R.read(item.seed,item.file).count==4)
fresh()
f.play_cards_from_highlighted()
G.STATE=9
endRun()
fresh()
DejaVu={replayMode=true}
f.play_cards_from_highlighted()
DejaVu=nil
endRun()
fresh()
f.play_cards_from_highlighted()
M.cancel()
endRun()
fresh()
M.enabled=false
f.play_cards_from_highlighted()
endRun()
assert(#R.list()==2)
M.enabled=true
fresh()
M.model='JimboMind-v2'
f.play_cards_from_highlighted()
M.model='U33550'
f.play_cards_from_highlighted()
M.model=nil
endRun()
assert(#R.list()==3)
local found
for _,item in ipairs(R.list()) do
    if item.model=='mixed' and item.count==2 then found=true end
end
assert(found)
-- HJKNF2A8 has two sales before CashOut on ante 3, and planet uses
-- before payout in later rounds. Exercise matching and actual dispatch.
phase='round_eval'
G.hand=area()
G.jokers=area()
G.consumeables=area()
local bull=card(G.jokers,'j_bull',1)
local crafty=card(G.jokers,'j_crafty',2)
local egg=card(G.jokers,'j_egg',3)
local mercury=card(G.consumeables,'c_mercury',4)
mercury.ability.consumeable=true
mercury.can_use_consumeable=function() return true end
local replay={recorded=true,manual=true,index=1,rows={}}
local function record(kind,index)
    local key,_,_,targets,layout=R.capture(view(),kind,index,{}):match(
        '^([^\t]+)\t(%a+)\t(%d+)\t([^\t]+)\t([^\t]+)$')
    table.insert(replay.rows,{key=key,kind=kind,index=index,targets=targets,layout=layout})
end
record('SellJoker',3)
G.jokers.cards={bull,crafty}
record('SellJoker',2)
G.jokers.cards={bull}
record('UseConsumable',1)
G.consumeables.cards={}
record('CashOut',0)
G.jokers.cards={egg,bull,crafty}
G.consumeables.cards={mercury}
local sold,used,paid=0,false,false
f.can_sell_card=function(e) e.config.button='sell_card' end
f.sell_card=function(e)
    sold=sold+1
    assert(e.config.ref_table==(sold==1 and egg or crafty))
    table.remove(G.jokers.cards)
end
f.use_card=function(e)
    assert(e.config.ref_table==mercury and sold==2)
    used=true
    G.consumeables.cards={}
end
f.cash_out=function() assert(used) paid=true end
assert(A.parse('1|SellJoker|3|-|-|-','1','round_eval'))
assert(A.parse('1|SellConsumable|1|-|-|-','1','round_eval'))
assert(A.parse('1|UseConsumable|1|-|-|-','1','round_eval'))
A.execute(assert(A.parse('1|SwapJokersRight|1|-|-|-','1','round_eval')))
assert(G.jokers.cards[2]==egg)
A.execute(assert(A.parse('1|SwapJokersLeft|2|-|-|-','1','round_eval')))
assert(G.jokers.cards[1]==egg)
assert(not pcall(A.parse,'1|Reroll|0|-|-|-','1','round_eval'))
for i=1,4 do
    local action=assert(R.match(replay,view()))
    assert(replay.index==i)
    A.execute(action)
    replay.dispatched=i
end
assert(paid)
print('Manual win capture, resume, duplicate seeds, card order, exclusions OK')
