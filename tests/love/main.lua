-- Measure channel + socket + server round trips without frame pacing or game files.
local clock=love.timer.getTime
package.loaded['balatropilot.network']=require('network')
package.loaded['balatropilot.lan']=require('lan')
package.loaded['balatropilot.aead']=require('aead')
local transport=require('transport')
local links={}

local function measure()
    local args=love.arg.parseGameArguments(arg)
    local code=love.filesystem.read('pair.txt')
    local count=assert(tonumber(args[2]))
    local clients=tonumber(args[3]) or 1
    local board=assert(love.filesystem.read('board.json'))
    for i=1,clients do
        local link=transport.new()
        links[i]=link
        -- With --lan keep one local player in a multi-client run.
        if code and (clients==1 or i>1) then
            link.kind='remote'
            link.endpoint,link.key=link.remoteCode(code)
            assert(link:isLAN())
        else
            link.kind,link.endpoint,link.key='localAI',assert(tonumber(args[1])),nil
        end
        local start=clock()
        repeat
            link:poll(clock())
            assert(clock()-start<5,link.error or 'No handshake')
        until link.mode
    end

    local offset=0
    local function run(n)
        local times,remaining={},n*clients
        local function send(link,id)
            -- Deliberately collide across sessions and avoid repeated-position caching.
            link.id=id
            link.token='123-'..(id+offset)..'-1'
            local data='{"token":"'..link.token..'","board":'..board..'}'
            link.start=clock()
            link:send(data,link.start,link.token)
        end
        local start=clock()
        for _,link in ipairs(links) do send(link,1) end
        while remaining>0 do
            for _,link in ipairs(links) do
                if link.id then
                    local _,lost=link:poll(clock(),link.token)
                    assert(not lost and clock()-link.start<45,'Lost connection')
                    if link.answer then
                        times[#times+1]=(clock()-link.start)*1000
                        assert(not link.answer:find('|Error|',1,true),link.answer)
                        remaining=remaining-1
                        link.ack=link.token
                        if link.id<n then send(link,link.id+1) else link.id=nil end
                    end
                end
            end
        end
        return times,clock()-start
    end

    run(10)
    offset=10
    local times,elapsed=run(count)
    table.sort(times)
    print(('%s / %d clients / %d board bytes / n=%d : p50 %.3f ms, p95 %.3f ms, p99 %.3f ms, %.1f req/s'):format(
        links[1].mode,clients,#board,#times,times[math.ceil(#times*.5)],times[math.ceil(#times*.95)],
        times[math.ceil(#times*.99)],#times/elapsed))
end

function love.run()
    local ok,err=pcall(measure)
    for _,link in ipairs(links) do link:stop() end
    if not ok then print(err) end
    return function() return ok and 0 or 1 end
end
