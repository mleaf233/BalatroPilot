-- Lovely registers modules in the game Lua state. A LÖVE thread needs its own source.
return [=[
local outgoing,incoming,endpoint,key = ...
local socket

local function connect()
    local lan=key and endpoint:sub(1,6)=='lan://'
    if key and not lan then
        local https=require('https')
        local headers={Authorization='Bearer '..key,['Content-Type']='text/plain'}
        return function(frame)
            local code,body=https.request(endpoint..'/v1/advisor',
                {method='POST',headers=headers,data=frame})
            if code==401 then error('auth',0) end
            if code==409 and body=='busy' then error('busy',0) end
            assert(code==200 and type(body)=='string' and #body<=65536)
            return body
        end
    end
    socket=assert(require('socket').tcp())
    socket:settimeout(2,'t')
    local host,port='127.0.0.1',endpoint
    if lan then host,port=endpoint:match('^lan://([%d.]+):(%d+)$') end
    assert(socket:connect(host,tonumber(port)))
    assert(socket:setoption('tcp-nodelay',true))
    if lan then return connectLAN(socket,key) end
    return function(frame,timeout)
        socket:settimeout(timeout or 5,'t')
        assert(socket:send(frame..'\n'))
        local reply=assert(socket:receive('*l'))
        if reply=='busy' then error('busy',0) end
        assert(#reply<=65536)
        return reply
    end
end

local function run()
    local exchange=connect()
    local clock=key and require('love.timer').getTime
    local mode,id=exchange('BP1'):match('^BP1|([%w_%-]+)|(%x+)$')
    assert(mode and mode~='route' and #id==32)
    incoming:push('online '..mode)
    while true do
        local frame=outgoing:demand(4)
        if frame==false then
            if key then pcall(exchange,id..' bye') end
            return
        elseif frame then
            local reply=exchange(id..' '..frame,45)
            assert(reply:match('^[%d%-]+|'))
            incoming:push(reply)
        else
            local start=clock and clock()
            assert(exchange(id..' ping')=='pong')
            incoming:push(start and ('pong '..math.floor((clock()-start)*1000+.5)) or 'pong')
        end
    end
end

local function worker()
    while true do
        local ok,err=pcall(run)
        if socket then socket:close() socket=nil end
        if ok then return end
        incoming:push((err=='auth' or err=='busy' or err=='unsupported') and err or 'offline')
        -- Discard queued snapshots from this session. A reconnect requires a fresh board.
        repeat
            local frame=outgoing:demand(key and 3 or 1)
            if frame==false then return end
        until not frame
    end
end
if not pcall(worker) then incoming:push('offline') end
]=]
