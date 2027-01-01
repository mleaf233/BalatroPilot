-- Drive the real advisor loop with snapshots prepared by test_advisor_route.py.
local dir='mod/BalatroPilot/'
local rows=dofile(arg[1])
local file=assert(io.open(arg[2],'rb'))
local data=file:read('*a')
file:close()
local seed=assert(data:match('^BNR1\t([A-Z0-9]+)\t'))
local filename=(seed:find('[A-Z]') and 'seed-' or '')..seed..'.tsv'
local n,now,b=1,0,nil
local function noop() end
G={STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},STATE=2,SETTINGS={},
   GAME={stake=8,round_resets={},seeded=true,pseudorandom={seed='12345678'},
         selected_back={effect={center={key='b_blue'}}}}}
love={update=noop,draw=noop,keypressed=noop,graphics={push=noop,pop=noop},
      window={hasFocus=function() return true end},keyboard={isDown=noop},
      timer={getTime=function() return now end},filesystem={
      getSaveDirectory=function() return '.' end,
      read=function(path)
          if path=='BalatroPilot/routes/'..filename then return data end
          if path:find('continuous') then return '1' end
      end,
      append=function() error('replay entered history') end,
      write=function(path) assert(path=='BalatroPilot/route-mismatch.json') return true end}}
local S={phase=function() return rows[n].v.phase end,
         snapshot=function() return rows[n].v end,
         json=function() return n..'/'..rows[n].v.game.dollars end}
package.loaded['balatropilot.locale']=dofile(dir..'locale.lua')
package.loaded['balatropilot.snapshot']=S
package.loaded['balatropilot.jimbo']=dofile('mod/BalatroPilot/jimbo.lua')
local A=dofile(dir..'actions.lua')
package.loaded['balatropilot.actions']=A
local R=dofile(dir..'route.lua')
package.loaded['balatropilot.route']=R
G.GAME.pseudorandom.seed=seed:lower()
assert(R.load(G.GAME).seed==seed)
if seed=='12345678' then
    local v=rows[8].v
    local pack=v.shop.boosters[1]
    assert(pack.key=='p_buffoon_normal_1')
    G.shop_booster={cards=v.shop.boosters}
    pack.key='p_buffoon_jumbo_1'
    assert(not R.match(R.load(G.GAME),v))
    pack.key='p_arcana_normal_2'
    assert(not R.match(R.load(G.GAME),v))
    pack.key='p_buffoon_normal_2'
    local r=R.load(G.GAME)
    local nextAction=assert(R.match(r,v))
    assert(r.index==8 and nextAction.kind=='OpenBooster' and nextAction.index==1)
end
function unhash_seed(value)
    assert(value=='encoded==')
    return seed
end
assert(R.load(G.GAME).seed==seed)
G.GAME.pseudorandom.seed='encoded=='
assert(R.load(G.GAME).seed==seed)
package.loaded['balatropilot.hud']={describe=function(a) return a.kind,'detail' end,draw=function(state) b=state end}
local function board()
    local v=rows[n].v
    G.GAME.blind_on_deck=v.game.blind_on_deck
    G.hand,G.jokers,G.consumeables={cards=v.hand},{cards=v.jokers},{cards=v.consumables}
    local shop=v.shop or {}
    G.shop_jokers,G.shop_booster,G.shop_vouchers={cards=shop.jokers},{cards=shop.boosters},{cards=shop.vouchers}
    G.pack_cards={cards=v.pack and v.pack.cards}
end
A.execute=function(a)
    local expected=rows[n]
    assert(a.kind==expected.kind and a.index==expected.index)
    assert(table.concat(a.ids,',')==table.concat(expected.ids,','))
    n=n+1
    if n<=#rows then board() else G.GAME.won=true end
end
package.loaded['balatropilot.transport']=dofile(dir..'transport.lua')
dofile(dir..'advisor.lua')
local function tick()
    now=now+2
    love.update(2)
    love.draw()
    assert(not b.error,'failure on '..n)
end
board()
tick()
G.GAME.stake=1
love.keypressed('f7')
tick()
assert(b.replay and not b.route and not b.move)
love.keypressed('f7')
G.GAME.stake=8
love.keypressed('f7')
tick() tick()
assert(b.move and b.route.index==1 and not b.auto)
love.keypressed('f9')
tick()
assert(n==2)
local dollars=rows[n].v.game.dollars
rows[n].v.game.dollars=123
tick() tick()
assert(not b.auto and not b.move and b.status=='路线暂停')
local hint=b.hint
love.keypressed('f10')
for i=1,20 do
    tick()
    assert(not b.auto and not b.move and b.status=='路线暂停' and b.hint==hint and n==2)
end
love.keypressed('f9')
tick() tick()
assert(b.status=='路线暂停' and n==2)
rows[n].v.game.dollars=dollars
tick() tick()
assert(b.route.index==2)
love.keypressed('f10')
assert(b.auto and not b.loop)
for i=1,#rows*4 do
    tick()
    if G.GAME.won then break end
end
assert(G.GAME.won and n==#rows+1,'stopped at '..n..' '..tostring(b.hint))
tick()
assert(not b.auto)
print('Verified advisor replay actions: '..#rows)
