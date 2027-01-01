-- Measure channel + socket + server round trips without frame pacing or game files.
local clock=love.timer.getTime
package.loaded['balatropilot.network']=require('network')
package.loaded['balatropilot.lan']=require('lan')
package.loaded['balatropilot.aead']=require('aead')
local link=require('transport').new()

local function measure()
    local args=love.arg.parseGameArguments(arg)
    local code=love.filesystem.read('pair.txt')
    if code then
        link.kind='remote'
        link.endpoint,link.key=link.remoteCode(code)
        assert(link:isLAN())
    else
        link.kind,link.endpoint,link.key='localAI',assert(tonumber(args[1])),nil
    end
    local count=assert(tonumber(args[2]))
    local board=assert(love.filesystem.read('board.json'))
    local times={}
    local start=clock()
    repeat
        link:poll(clock())
        assert(clock()-start<5,link.error or 'No handshake')
    until link.mode
    for i=1,count+10 do
        -- Vary the episode to avoid U33550's repeated-position cache.
        local token='123-'..i..'-1'
        local data='{"token":"'..token..'","board":'..board..'}'
        start=clock()
        link:send(data,start,token)
        repeat
            local _,lost=link:poll(clock(),token)
            assert(not lost and clock()-start<45,'Lost connection')
        until link.answer
        local elapsed=(clock()-start)*1000
        assert(not link.answer:find('|Error|',1,true),link.answer)
        if i>10 then times[i-10]=elapsed end
        link.ack=token
    end
    table.sort(times)
    print(('%s / %d board bytes / n=%d : p50 %.3f ms, p95 %.3f ms, p99 %.3f ms'):format(
        link.mode,#board,count,times[math.ceil(count*.5)],times[math.ceil(count*.95)],
        times[math.ceil(count*.99)]))
end

function love.run()
    local ok,err=pcall(measure)
    link:stop()
    if not ok then print(err) end
    return function() return ok and 0 or 1 end
end
