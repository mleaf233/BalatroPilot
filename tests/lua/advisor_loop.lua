local dir='mod/BalatroPilot/'
local now,starts,online,b=0,0,true
local mode='U33550'
local function noop() end
local saved,toggle
local history='invalid\n1\tother\tb_blue\t8\tW\n'
local actions=0
function create_toggle(args) if args.ref_value=='continuous' then toggle=args end return args end
function create_slider(args) return {config=args} end
function UIBox_button(args) return {config=args} end
function create_UIBox_generic_options(args) return args end
G={UIT={},C={UI={}},STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},SETTINGS={language="zh_CN"},FUNCS={
    overlay_menu=function(args) G.OVERLAY_MENU=args.definition end,
    exit_overlay_menu=function() G.OVERLAY_MENU=nil end,
    start_run=function(_,args)
        assert(args.deck_choice.name=='Blue Deck' and args.stake==8 and not args.seed)
        starts=starts+1
    end}}
love={update=noop,draw=noop,keypressed=noop,mousepressed=noop,window={hasFocus=function() return true end},
    graphics={push=noop,pop=noop},keyboard={isDown=noop},timer={getTime=function() return now end},
    filesystem={getSaveDirectory=function() return '.' end,
        createDirectory=function() return true end,
        append=function(path,row)
            assert(path=='BalatroPilot/history.tsv')
            history=history..row
            return true
        end,
        write=function(path,value)
            if path:find('request.json') then return true end
            assert(path=='BalatroPilot/continuous.txt')
            saved=value
            return true
        end,
        read=function(path)
            if path:find('connection.txt') then return 'files' end
        if path:find('history.tsv') then return history end
        if path:find('reply.txt') and b and b.token then return b.token..'|PlayHand|0|1|-|10|V4|500' end
        if path:find('continuous') then return saved end
        if path:find('alive') then return online and tostring(os.time()) or nil end
        return mode
    end}}
package.loaded['balatropilot.locale']=dofile(dir..'locale.lua')
package.loaded['balatropilot.snapshot']={phase=function() return 'selecting_hand' end,
    snapshot=function() return {} end,json=function() return '{}' end}
package.loaded['balatropilot.actions']={parse=function() return {kind='PlayHand',win=(mode=='V4' or mode=='U33550') and 500 or nil} end,
    execute=function() actions=actions+1 end}
package.loaded['balatropilot.hud']={describe=function() return 'play','hand' end,draw=function(state)
    b=state
    b.panel={x=10,y=10,w=50,h=25}
    b.controls={settings=b.panel}
end}
package.loaded['balatropilot.jimbo']=dofile('mod/BalatroPilot/jimbo.lua')
package.loaded['balatropilot.connection']=dofile(dir..'connection.lua')
package.loaded['balatropilot.transport']=dofile(dir..'transport.lua')
dofile('mod/BalatroPilot/advisor.lua')
local function tick(dt)
    now=now+(dt or .2)
    love.update(dt or .2)
    love.draw()
end
local function fresh()
    G.STATE,G.SETTINGS.paused,G.OVERLAY_MENU=2,false,nil
    G.GAME={round_resets={},stake=8,selected_back={name='Blue Deck',effect={center={key='b_blue'}}}}
    tick()
end
local function play()
    local before=actions
    tick(.4)
    tick(.4)
    tick(.4)
    tick(2)
    assert(actions==before+1 and b.auto)
end
local function finish(win)
    if win then G.GAME.won=true else G.STATE=9 end
    tick()
    G.SETTINGS.paused=true
    G.OVERLAY_MENU={get_UIE_by_ID=function(_,id)
        return id==(win and 'from_game_won' or 'from_game_over')
    end}
    tick()
end
local function configure(enabled)
    love.mousepressed(15,15,1)
    love.mousereleased(15,15,1)
    assert(G.SETTINGS.paused and G.OVERLAY_MENU and not b.auto)
    toggle.ref_table[toggle.ref_value]=enabled
    toggle.callback(enabled)
    assert(saved==(enabled and '1' or '0'))
    G.SETTINGS.paused,G.OVERLAY_MENU=false,nil
    tick()
    assert(not b.auto)
end
fresh()
love.keypressed('f10')
assert(b.auto and not b.loop)
tick(.4)
tick(.4)
local oldToken=b.token
assert(oldToken and b.move and b.mode=='U33550' and b.forecast==500)
mode='V4'
tick()
assert(b.auto and b.mode=='U33550' and b.token==oldToken)
mode='U33550'
G.deck_preview={}
tick()
tick(15)
assert(b.auto and not b.move and not b.token and actions==0)
G.deck_preview=nil
tick()
tick(.4)
assert(b.token and b.token~=oldToken and actions==0)
tick()
tick(2)
assert(actions==1 and b.sent and b.played)
G.deck_preview={}
tick()
tick(15)
G.deck_preview=nil
tick()
assert(b.auto and b.sent and b.played and not b.error and actions==1)
G.deck_preview={}
tick()
love.keypressed('f10')
G.deck_preview=nil
tick()
assert(not b.auto)
fresh()
configure(true)
love.keypressed('f10')
assert(b.auto and b.loop)
for i=1,2 do
    play()
    G.deck_preview={}
    tick()
    G.deck_preview=nil
    tick()
    assert(b.auto and b.loop and b.played)
    finish(i==2)
    assert(starts==i-1)
    tick(2.1)
    tick()
    assert(starts==i)
    G.GAME=nil
    tick()
    fresh()
    assert(b.auto and b.loop)
end
play()
finish(false)
love.keypressed('f10')
tick(3)
assert(starts==2 and not b.auto)
fresh()
configure(false)
love.keypressed('f10')
play()
finish(true)
tick(3)
assert(starts==2 and not b.auto)
fresh()
configure(true)
love.keypressed('f10')
play()
finish(false)
online=false
tick(3)
assert(starts==2 and not b.auto)
online=true
fresh()
love.keypressed('f10')
play()
G.CONTROLLER={hovering={target={states={click={can=true}}}}}
love.mousepressed(0,0,1)
assert(not b.auto)
finish(true)
fresh()
finish(false)
fresh()
love.keypressed('f10')
finish(true) -- no action executed
fresh()
love.keypressed('f10')
play()
G.GAME.won=true
finish(false) -- lost final boss
fresh()
love.mousepressed(15,15,1)
local rows=G.OVERLAY_MENU.contents[#G.OVERLAY_MENU.contents].nodes
local function label(i)
    local metric=rows[2].nodes[i-1].nodes
    return metric[3].nodes[1].config.text..'    '..metric[2].nodes[1].config.text
end
assert(label(2):find('3 胜  4 负    42.9%',1,true),label(2))
assert(label(4):find('2 胜  4 负    33.3%',1,true),label(4))
assert(history:find('\tU33550\tb_blue\t8\tW\n',1,true))
-- Replay an old history row without rewriting the player's file.
history=history:gsub('\tU33550\t','\tV4\t',1)
history=history..('2\tV4\tb_red\t1\tW\n'):rep(20)
fresh()
love.mousepressed(15,15,1)
rows=G.OVERLAY_MENU.contents[#G.OVERLAY_MENU.contents].nodes
assert(label(3):find('20 胜  0 负    100.0%',1,true))
assert(label(4):find('2 胜  4 负    33.3%',1,true))
mode='stellar-26-grpo-r169'
fresh()
assert(b.mode==mode)
G.GAME.stake=1
G.GAME.selected_back.effect.center.key='b_red'
tick()
love.keypressed('f10')
play()
finish(true)
assert(history:find('\tstellar-26-grpo-r169\tb_red\t1\tW\n',1,true))
fresh()
love.keypressed('f10')
play()
finish(true)
assert(history:find('\tstellar-26-grpo-r169\tb_blue\t8\tW\n',1,true))
print('Advisor continuous play and win history OK')
