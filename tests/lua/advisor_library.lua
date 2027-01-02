-- Exercise the real library, click handlers, and queued run transition without starting Balatro.
local loadMod=dofile('tests/lua/load_mod.lua')
local files,now,b,started,full={},0,nil,nil,0
local function noop() end
local function run(seed,back,stake)
    return {round_resets={},stake=stake,seeded=true,pseudorandom={seed=seed},
        selected_back={effect={center={key=back}}}}
end
local blue={key='b_blue',set='Back',name='Blue Deck'}
G={STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},STATE=2,SETTINGS={},CONTROLLER={},
    GAME=run('HUYTREE','b_blue',8),P_CENTERS={b_blue=blue},
    P_CENTER_POOLS={Stake={[8]={key='stake_gold'}}},UIT={R='R',C='C',T='T'},C={UI={}},
    FUNCS={overlay_menu=function(args) G.OVERLAY_MENU=args.definition end,
        exit_overlay_menu=function() G.OVERLAY_MENU=nil G.SETTINGS.paused=false end,
        start_run=function(_,args) assert(not started) started=args G.SETTINGS.paused=true end}}
function create_UIBox_generic_options(args) return {nodes=args.contents,config=args} end
function create_toggle(args) return {config=args} end
function create_slider(args) return {config=args} end
function UIBox_button(args) return {config=args} end
function create_text_input(args) return {config=args} end
function localize(args) return args.key end
function get_stake_col() return {} end
love={update=noop,draw=noop,keypressed=noop,graphics={push=noop,pop=noop},
    window={hasFocus=function() return true end},keyboard={isDown=noop},
    timer={getTime=function() return now end},filesystem={
    getSaveDirectory=function() return '.' end,
    getDirectoryItems=function()
        local names={}
        for name in pairs(files) do names[#names+1]=name end
        return names
    end,
    read=function(path,size)
        local name=path:match('routes/(.*)')
        if not name then return end
        if not size then full=full+1 end
        return files[name] and files[name]:sub(1,size)
    end}}
local function add(seed)
    local file=(seed:find('[A-Z]') and 'seed-' or '')..seed..'.tsv'
    files[file]='BNR1\t'..seed..'\tb_blue\t8\t1\r\nposition\tSelectBlind\t0\t-\r\n'
end
loadMod('locale')
loadMod('history')
package.loaded['balatropilot.snapshot']={phase=function() return nil end}
package.loaded['balatropilot.actions']={}
loadMod('jimbo')
loadMod('route')
loadMod('library')
package.loaded['balatropilot.hud']={draw=function(state)
    b=state
    b.panel={x=20,y=20,w=90,h=30}
    b.controls={settings=b.panel}
end}
loadMod('connection')
loadMod('transport')
loadMod('advisor')
local function tick(dt)
    dt=dt or .2
    now=now+dt
    love.update(dt)
    love.draw()
end
local function items(key)
    local found={}
    local function walk(e)
        if e.config and (e.config.button==key or e.config.id==key) then found[#found+1]=e end
        for _,node in ipairs(e.nodes or {}) do walk(node) end
    end
    walk(G.OVERLAY_MENU)
    return found
end
local function click(key,i)
    local e=assert(items(key)[i or 1],key)
    G.FUNCS[key](e)
end
tick()
love.keypressed('f10')
assert(b.auto)
love.mousepressed(28,24,1)
love.mousereleased(28,24,1)
assert(G.SETTINGS.paused and not b.auto and #items('bp_choose')==0)
click('bp_manage_replays')
assert(#items('bp_refresh')==1)
G.FUNCS[G.OVERLAY_MENU.config.back_func]()
assert(#items('bp_manage_replays')==1)
click('bp_manage_replays')
for i=1,106 do add(('Q%03d'):format(i):gsub('0','O')) end
add('HUYTREE')
add('12345678')
files['seed-BAD.tsv']='malformed'
files['seed-OTHER.tsv']=files['seed-HUYTREE.tsv']
click('bp_refresh')
assert(#items('bp_choose')==8 and items('bp_choose')[1].config.ref_table.current)
assert(#items('bp_page')==2)
click('bp_page',2)
assert(#items('bp_choose')==4 and full==0)
local last=items('bp_choose')[4].config.ref_table.seed
click('bp_choose',4)
assert(full==1 and not started and #items('bp_resume')==0)
G.FUNCS.bp_list()
assert(items('bp_choose')[4].config.ref_table.seed==last)
click('bp_page',1)
items('bp_seed')[1].config.ref_table.query='uytr'
click('bp_search')
assert(#items('bp_choose')==1 and #items('bp_page')==0)
click('bp_choose')
click('bp_resume')
tick()
assert(b.replay and not b.auto and not started and b.route.seed=='HUYTREE')
love.keypressed('f6')
click('bp_choose',2)
click('bp_begin')
assert(started.seed=='12345678' and started.stake==8 and started.deck_choice==blue)
tick()
G.GAME=nil
tick()
G.GAME=run('12345678','b_blue',8)
G.SETTINGS.paused=false
tick()
assert(b.route.seed=='12345678' and b.replay and b.auto and not b.loop)
love.keypressed('f6')
click('bp_choose')
started=nil
click('bp_begin')
G.GAME=run('12345678','b_blue',1)
G.SETTINGS.paused=false
tick()
assert(not b.auto and not b.route and b.routeError)
files['ai-JimboMind-v2-TESJ-20261230112345-1.tsv']='BNR2\tTESJ\tb_blue\t8\t1\nposition\tSelectBlind\t0\t-\t||\n'
love.keypressed('f6')
items('bp_seed')[1].config.ref_table.query='TESJ'
click('bp_search')
local ai=items('bp_choose')[1]
assert(ai.config.ref_table.model=='JimboMind-v2')
assert(ai.nodes[1].nodes[2].nodes[1].config.text:find('AI · ',1,true))
click('bp_choose')
assert(G.OVERLAY_MENU.nodes[1].nodes[1].config.text:find('JimboMind v2',1,true))
files['ai-JimboMind-v2-TESJ-20261230112345-1.tsv']=nil
print('Advisor library: 108 routes, empty state, pagination, filter, resume, restart and mismatch OK')

-- The Steamodded tab is reachable before the first game exists.
G.STAGE,G.GAME=0,nil
SMODS={current_mod={id='BalatroPilot'}}
loadMod('smods')
G.FUNCS.openModUI_BalatroPilot=function(e)
    assert(e.config.page=='config')
    G.OVERLAY_MENU=SMODS.current_mod.config_tab()
end
G.OVERLAY_MENU=SMODS.current_mod.config_tab()
local scale=assert(items('bp_hud_scale')[1]).config
assert(scale.ref_value=='hudScale' and scale.ref_table.hudScale==100)
assert(scale.min==50 and scale.max==150 and #items('bp_reset_scale')==1)
local panels=G.OVERLAY_MENU.nodes[3].nodes
assert(#panels==2 and panels[1].config.minw==panels[2].config.minw)
assert(panels[1].nodes[1].nodes[1].config.text=='Autoplay')
assert(panels[2].nodes[1].nodes[1].config.text=='Predictions')
local options=panels[2].nodes
love.filesystem.createDirectory=function() return true end
local writes=0
love.filesystem.write=function(path,data)
    if path=='BalatroPilot/hud_scale.txt' then writes=writes+1 end
    files[path]=data
    return true
end
local path='BalatroPilot/hud_scale.txt'
for _,value in ipairs({120,111,87.8,69.3}) do
    scale.ref_table.hudScale=value
    tick(.05)
end
assert(not files[path] and writes==0)
tick(.4)
assert(files[path]=='69' and writes==1)
local bar={}
G.FUNCS.slider_descreet=function(target,delta)
    assert(target==bar)
    scale.ref_table.hudScale=scale.ref_table.hudScale+delta*(scale.max-scale.min)
end
G.FUNCS.bp_reset_scale({UIBox={get_UIE_by_ID=function(_,id)
    assert(id=='bp_hud_scale')
    return {children={bar}}
end}})
assert(scale.ref_table.hudScale==100)
tick()
tick(.4)
assert(files[path]=='100' and writes==2)
local mouse=panels[1].nodes[3].config
assert(mouse.label=='Click to take over' and mouse.ref_value=='jmMouse')
mouse.callback(false)
assert(files['BalatroPilot/jm_mouse.txt']=='0')
local highlight=G.OVERLAY_MENU.nodes[4].nodes[1].config
assert(highlight.label=='Highlight hand' and highlight.ref_value=='highlightHand')
assert(highlight.ref_table.highlightHand==true)
for _,enabled in ipairs({false,true}) do
    highlight.ref_table.highlightHand=enabled
    highlight.callback(enabled)
    assert(files['BalatroPilot/highlightHand.txt']==(enabled and '1' or '0'))
end
for i,key in ipairs({'showWin','showBlind'}) do
    local opt=options[i+1].config
    assert(opt.ref_value==key and opt.ref_table[key]==false)
    opt.ref_table[key]=true
    opt.callback(true)
    assert(files['BalatroPilot/'..key..'.txt']=='1')
end
click('bp_manage_replays')
click('bp_choose')
assert(#items('bp_resume')==0 and #items('bp_begin')==1)
G.FUNCS[G.OVERLAY_MENU.config.back_func]()
G.FUNCS[G.OVERLAY_MENU.config.back_func]()
assert(#items('bp_manage_replays')==1)
scale.ref_table.hudScale=72
G.OVERLAY_MENU=nil
tick(.01)
assert(files[path]=='72' and writes==3)
scale.ref_table.hudScale=80
love.quit()
assert(files[path]=='80' and writes==4)
