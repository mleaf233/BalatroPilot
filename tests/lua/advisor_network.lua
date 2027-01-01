-- Drive the real advisor with controllable worker queues. No file mailbox is available.
local dir='mod/BalatroPilot/'
local now,b,actions,board=0,nil,0,1
local outgoing,incoming,saved
local function noop() end
local function yes() return true end
local function channel()
    return {
        push=function(q,x) q[#q+1]=x end,
        pop=function(q) return table.remove(q,1) end,
        clear=function(q) while #q>0 do table.remove(q) end end
    }
end
local worker=dofile(dir..'network.lua')
local key=string.rep('k',43)
local url='https://example.test:8443'
love={update=noop,draw=noop,keypressed=noop,window={hasFocus=yes},keyboard={isDown=noop},
    graphics={push=noop,pop=noop},timer={getTime=function() return now end},
    thread={newChannel=channel,newThread=function(source)
        assert(source==worker)
        return {start=function(_,q,r,endpoint,secret)
            outgoing,incoming=q,r
            assert(endpoint==27841 or (endpoint==url and secret==key))
        end,isRunning=yes}
    end},
    filesystem={createDirectory=yes,getSaveDirectory=function() return '.' end,
        read=function(p)
            assert(not (p:find('alive') or p:find('mode.txt') or p:find('reply')))
            if p:find('connection.txt') then return saved end
        end,
        write=function(p,data)
            assert(not p:find('request.json'))
            if p:find('connection.txt') then saved=data end
            return true
        end}}
G={STAGES={RUN=1},STAGE=1,STATES={GAME_OVER=9},STATE=2,SETTINGS={},FUNCS={},
   GAME={round_resets={},stake=1,selected_back={effect={center={key='b_blue'}}}}}
package.loaded['balatropilot.locale']=dofile(dir..'locale.lua')
package.loaded['balatropilot.network']=worker
local T=dofile(dir..'transport.lua')
package.loaded['balatropilot.transport']=T
package.loaded['balatropilot.jimbo']=dofile(dir..'jimbo.lua')
package.loaded['balatropilot.snapshot']={phase=function() return 'shop' end,
    snapshot=function() return {} end,json=function() return '{"id":'..board..'}' end}
package.loaded['balatropilot.hud']={draw=function(state) b=state end,describe=function() return 'play','' end}
package.loaded['balatropilot.actions']={
    parse=function(reply,token)
        if reply==token..'|NextRound' then return {kind='NextRound',win=500} end
    end,execute=function() actions=actions+1 end}
package.loaded['balatropilot.recorder']={update=noop}
dofile(dir..'advisor.lua')
local function tick(dt)
    now=now+(dt or .4)
    love.update(dt or .4)
    love.draw()
    assert(not b.error)
end
tick()
incoming:push('online U33550')
tick(.001)
tick()
local first=assert(b.token)
assert(outgoing:pop():find(first,1,true))
incoming:push('1-1|NextRound')
tick(.001)
assert(not b.move)
incoming:push(first..'|NextRound')
tick(.001)
assert(b.move and b.replyMs<3) -- incoming event wakes the normal 120 ms cadence
love.keypressed('f10')
incoming:push('offline')
tick(.001)
assert(not b.auto and not b.move and not b.token and actions==0)
incoming:push('online U33550')
tick()
tick()
assert(not b.auto and b.token~=first)
local second=assert(b.token)
incoming:push(second..'|NextRound')
board=2
tick(.001)
assert(not b.move and not b.token)
tick()
assert(outgoing:pop():match('^%- ')) -- never acknowledge a superseded board
love.keypressed('f10')
incoming:push(b.token..'|NextRound') -- queued across a long suspend
tick(46)
assert(not b.auto and not b.token and outgoing:pop()==false)

local link=T.new()
assert(link:configure('http://example.test '..key))
assert(link:configure(url..' short'))
assert(link:configure('https://user@example.test '..key))
assert(link:configure('tcp://10.0.0.1:2000'))
assert(not saved)
assert(not link:configure(url..'/ '..key))
assert(T.new().kind=='remote')
link:poll(1)
incoming:push('auth')
link:poll(2)
assert(link.error=='连接码无效' and not link.mode)
assert(not link:configure('off') and saved=='off')
assert(outgoing:pop()==false and not link:poll(3))

-- Exercise the worker's HTTPS request format against a fake platform module.
local id=string.rep('a',32)
local payload='- {"token":"123-1","board":{}}'
local sent={}
package.loaded['love.timer']=love.timer
package.loaded.https={request=function(target,options)
    assert(target==url..'/v1/advisor' and options.method=='POST')
    assert(options.headers.Authorization=='Bearer '..key)
    now=now+.032
    sent[#sent+1]=options.data
    return 200,({'BP1|U33550|'..id,'123-1|NextRound','pong','bye'})[#sent]
end}
local n=0
local events=channel()
local q={demand=function()
    n=n+1
    if n==1 then return payload elseif n==3 then return false end
    assert(n==2)
end}
assert((loadstring or load)(worker))(q,events,url,key)
assert(events:pop()=='online U33550' and events:pop()=='123-1|NextRound' and events:pop()=='pong 32')
assert(sent[1]=='BP1' and sent[2]==id..' '..payload and sent[3]==id..' ping' and sent[4]==id..' bye')
