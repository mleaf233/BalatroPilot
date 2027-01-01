-- Navigate the native settings and live status from the main menu and the table.
local dir='mod/BalatroPilot/'
local now,clip,saved,writeFail,started=0,'',nil,false,0
local input,output
local key=string.rep('k',43)
local code='https://ai.example.com:8443 '..key
local lan='lan://192.168.10.31:27842 '..key
local function noop() end
local function yes() return true end
local function queue()
    return {push=function(q,x) q[#q+1]=x end,pop=function(q) return table.remove(q,1) end,
        clear=function(q) while #q>0 do table.remove(q) end end}
end
local platform='Windows'
love={update=noop,draw=noop,keypressed=noop,window={hasFocus=yes},timer={getTime=function() return now end},
    system={getOS=function() return platform end,getClipboardText=function() return clip end},
    filesystem={createDirectory=yes,getSaveDirectory=function() return '.' end,
        read=function(path) if path=='BalatroPilot/connection.txt' then return saved end end,
        write=function(path,data)
            assert(path=='BalatroPilot/connection.txt')
            if writeFail then return false end
            saved=data
            return true
        end},
    thread={newChannel=queue,newThread=function()
        return {start=function(_,q,r)
            started=started+1
            input,output=q,r
        end,isRunning=function() return input[1]~=false end}
    end}}
local f={}
G={STAGE=0,STAGES={RUN=1},SETTINGS={language='en'},FUNCS=f,UIT={R='R',C='C',T='T'},
    C={GREEN='green',RED='red',JOKER_GREY='grey',GOLD='gold',UI={}}}
function f.overlay_menu(a) G.OVERLAY_MENU=a.definition end
function create_toggle(a) return {config=a} end
function create_slider(a) return {config=a} end
function UIBox_button(a) return {config=a} end
function create_UIBox_generic_options(a) return {nodes=a.contents,config=a} end
local function loadMod(name)
    local mod=dofile(dir..name..'.lua')
    package.loaded['balatropilot.'..name]=mod
    return mod
end
loadMod('locale')
loadMod('connection')
loadMod('network')
loadMod('aead')
loadMod('lan')
loadMod('jimbo')
local T=loadMod('transport')

for _,name in ipairs({'snapshot','actions','hud'}) do package.loaded['balatropilot.'..name]={} end
package.loaded['balatropilot.recorder']={update=noop}
dofile(dir..'advisor.lua')
local settings=require('balatropilot.settings')
f.back=function() G.OVERLAY_MENU={nodes=settings.rows('back')} end
local function ui()
    local labels,buttons={},{}
    local function walk(node)
        local c=node.config or {}
        if c.button then buttons[c.button]=true end
        local label=c.text or (c.label and c.label[1])
        if c.text and c.ref_value then
            label=c.ref_table[c.ref_value]
            if c.func then
                f[c.func](node)
                assert(c.colour==c.ref_table.colour)
            end
        end
        if type(label)=='string' then labels[#labels+1]=label end
        for _,child in ipairs(node.nodes or {}) do walk(child) end
    end
    walk(G.OVERLAY_MENU)
    local s=table.concat(labels,' ')
    assert(not s:find(key,1,true) and not s:find('://',1,true))
    assert(not buttons.bp_files and not s:find('文件兼容') and not s:find('Legacy files'))
    if G.SETTINGS.language=='en' then assert(not s:find('[\228-\233]'),s) end
    return s,buttons
end
local function see(s) local labels=ui() assert(labels:find(s,1,true),labels) end
local function click(name)
    local _,buttons=ui()
    assert(buttons[name],name)
    f[name]()
end
local function back() f[G.OVERLAY_MENU.config.back_func]() end
local function update(event)
    if event then output:push(event) end
    now=now+.2
    f.bp_link_status()
    love.update(.2)
    now=now+.2
    f.bp_link_status()
end
f.back()
see('Waiting for local AI')
see('Panel size')
see('Reset')
update()
assert(started==1)
update('online JimboMind-v2')
see('JimboMind v2  /  Local AI')
click('bp_connection')
see('Connected')
see('Selected')
click('bp_remote')
click('bp_paste')
see('Copy a connection code first')
for _,invalid in ipairs({'off','files','localAI','http://host '..key,'https://host:0 '..key,
    'lan://127.0.0.1:1234 '..key,'lan://example.com:234 '..key,'lan://0.0.0.0:123 '..key,
    'lan://10.2.3.4 '..key,'lan://172.32.1.1:22 '..key,'lan://172.15.1.1:22 '..key,
    'lan://192.168.0.256:44 '..key,'lan://10.01.1.1:44 '..key,'lan://8.8.8.8:44 '..key,
    'lan://192.168.0.1:0 '..key,'lan://192.168.0.1:65536 '..key,'lan://10.0.0.1:44 short',
    'https://host:65536 '..key,'https://a..b '..key,'https://user@host '..key,'https://host key'}) do
    clip=invalid
    click('bp_paste')
    see('Invalid format')
    assert(not saved and started==1)
end
clip=code
click('bp_paste')
see('ai.example.com:8443')
assert(not saved)
back()
back()
see('JimboMind v2')
assert(not saved)
click('bp_remote')
clip='https://'..string.rep('a',50)..'.example.com '..key
click('bp_paste')
see('.example.com')
clip=code
click('bp_paste')
see('ai.example.com:8443')
clip='https://other.test '..key
click('bp_confirm')
assert(saved==code and input:pop()==false)
see('Checking connection code')
update()
assert(started==2)
update('auth')
see('Invalid code')
update('busy')
see('AI is busy')
see('Server is at capacity')
update('offline')
see('Server unreachable')
update('online U33550')
see('Connected  /  Remote AI')
update('pong 32')
see('Network delay  32 ms')
update('offline')
see('Reconnecting')
update('online U33550')
see('Reconnected')
click('bp_remote')
click('bp_paste')
see('other.test')
back()
back()
assert(saved==code)
writeFail=true
click('bp_local')
see('Could not save connection')
assert(saved==code)
writeFail=false
click('bp_off')
assert(saved=='off')
see('AI is off')
click('bp_local')
update()
assert(saved=='localAI' and started==3)
back()
see('AI connection')
G.OVERLAY_MENU=nil
love.update(.1)
assert(input:pop()==false)

-- Legacy settings remain readable and the player can switch back to the default.
saved='files\r\n'
local legacy=T.new()
assert(legacy.kind=='files')
require('balatropilot.connection').entry(legacy,{},'back',noop,noop,noop)
f.bp_connection()
click('bp_local')
assert(legacy.kind=='localAI' and saved=='localAI')

for _,ip in ipairs({'10.0.0.1','172.16.0.2','172.31.1.255','192.168.0.1'}) do
    assert(T.remoteCode('lan://'..ip..':27842 '..key))
end
click('bp_remote')
clip=lan
click('bp_paste')
see('LAN AI')
see('192.168.10.31:27842')
assert(saved=='localAI')
click('bp_confirm')
assert(saved==lan and T.new():isLAN())
legacy:poll(now)
output:push('online U33550')
legacy:poll(now)
now=now+.3
f.bp_link_status()
see('Connected  /  LAN AI')
click('bp_off')
assert(saved=='off' and not legacy.key)

-- A mobile install starts offline, including when a desktop config was copied.
for _,os in ipairs({'iOS','Android'}) do
    platform=os
    local Mobile=loadMod('transport')
    for _,v in ipairs({'localAI','files','tcp://127.0.0.1:2000'}) do
        saved=v
        assert(Mobile.new().kind=='off')
    end
    saved=code
    assert(Mobile.new().kind=='remote')
    saved=nil
    local mobile=Mobile.new()
    G.SETTINGS.language='zh_CN'
    local libraryBack
    require('balatropilot.connection').entry(mobile,{},'back',noop,noop,function(to) libraryBack=to end)
    f.bp_connection()
    see('连接远程 AI')
    see('回放无需联网')
    local labels,buttons=ui()
    assert(not buttons.bp_local and not labels:find('本机 AI',1,true))
    click('bp_link_library')
    assert(libraryBack=='bp_connection')
    click('bp_remote')
    clip=code
    click('bp_paste')
    see('请核对服务器')
    assert(not saved)
    click('bp_confirm')
    see('更换服务器')
    see('断开连接')
    click('bp_off')
    assert(mobile.kind=='off' and not mobile.key)
    click('bp_remote')
    clip=lan
    click('bp_paste')
    see('局域网 AI')
    see('192.168.10.31:27842')
    click('bp_confirm')
    assert(Mobile.new():isLAN())
    click('bp_off')
    assert(saved=='off')
end
