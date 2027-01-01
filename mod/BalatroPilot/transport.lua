-- All network I/O lives in network.lua. The game only polls its private event queue.
local T={}
T.__index=T
local fs=love.filesystem
local dir='BalatroPilot/'
local path=dir..'connection.txt'
local errors={auth='连接码无效',busy='AI 正在使用中',offline='无法连接服务器',unsupported='无法启用安全连接'}
local platform=love.system and love.system.getOS and love.system.getOS()
T.mobile=platform=='Android' or platform=='iOS'

local function private(host)
    local a,b,c,d=host:match('^(%d+)%.(%d+)%.(%d+)%.(%d+)$')
    if not a then return false end
    for _,part in ipairs({a,b,c,d}) do
        if #part>3 or tonumber(part)>255 or part:match('^0%d') then return false end
    end
    return a=='10' or (a=='192' and b=='168') or
        (a=='172' and tonumber(b)>=16 and tonumber(b)<=31)
end

function T:isLAN()
    return self.kind=='remote' and self.endpoint:sub(1,6)=='lan://'
end

-- A pasted code must be a remote destination. Never accept local commands here.
function T.remoteCode(text)
    if type(text)~='string' or #text>512 then return end
    local scheme,host,port,key=text:match('^%s*(%a+)://([%w%.%-]+)(:?%d*)/?%s+([%w_%-]+)%s*$')
    if scheme~='https' and scheme~='lan' then return end
    if not host or #host>253 or #key~=43 or host:find('..',1,true) then return end
    if scheme=='lan' and (not private(host) or port=='') then return end
    if not host:match('^%w') or not host:match('%w$') then return end
    for label in host:gmatch('[^.]+') do
        if #label>63 or label:match('^%-') or label:match('%-$') then return end
    end
    if port~='' then
        local n=tonumber(port:match('^:(%d+)$') or '')
        if not n or n<1 or n>65535 then return end
        port=':'..n
    end
    return scheme..'://'..host:lower()..port,key
end

local function parse(text)
    if text=='off' or text=='files' then return text end
    if text=='localAI' then return 'localAI',27841 end
    local port=text:match('^tcp://127%.0%.0%.1:(%d+)$')
    if port and tonumber(port)>0 and tonumber(port)<=65535 then return 'localAI',tonumber(port) end
    local url,key=T.remoteCode(text)
    if url then return 'remote',url,key end
end

function T.new()
    local self=setmetatable({retiring={}},T)
    local saved=(fs.read(path,512) or 'localAI'):match('^%s*(.-)%s*$')
    self.kind,self.endpoint,self.key=parse(saved)
    if not self.kind or (self.mobile and self.kind~='remote') then
        self.kind,self.endpoint='off',nil
    end
    if not love.thread and self.kind=='localAI' then self.kind='files' end
    return self
end

function T:configure(text)
    local kind,endpoint,key=parse(text)
    if not kind or ((key or endpoint) and not love.thread) then return '连接码无效' end
    if not fs.createDirectory('BalatroPilot') or not fs.write(path,text) then
        return '无法保存连接设置'
    end
    self:stop()
    self.kind,self.endpoint,self.key=kind,endpoint,key
end

function T:stop()
    if self.thread then
        self.outgoing:clear()
        self.outgoing:push(false)
        self.retiring[self:isLAN() and 'lan' or self.kind]=self.thread
        self.thread,self.outgoing,self.incoming=nil,nil,nil
    end
    self.mode,self.answer,self.ack,self.checked,self.error=nil,nil,nil,nil,nil
    self.pending,self.retry,self.pingMs,self.disconnected,self.restored=nil,nil,nil,nil,nil
end

function T:start(now)
    -- Android HTTPS calls can outlive a timeout. Bound them to one worker and
    -- let the player switch to localhost or replays while the OS unwinds them.
    local lan=self:isLAN()
    local slot=lan and 'lan' or self.kind
    local previous=self.retiring[slot]
    if previous and previous:isRunning() then return end
    self.retiring[slot]=nil
    self.outgoing,self.incoming=love.thread.newChannel(),love.thread.newChannel()
    local source=require('balatropilot.network')
    if lan then source=require('balatropilot.aead')..require('balatropilot.lan')..source end
    self.thread=love.thread.newThread(source)
    self.thread:start(self.outgoing,self.incoming,self.endpoint,self.key)
    self.deadline=now+15
end

function T:poll(now,token)
    if self.kind=='off' or self.kind=='files' then return end
    if not self.thread then
        if not self.retry or now>=self.retry then
            if not pcall(self.start,self,now) then self:stop() self.error=errors.offline end
            self.retry=now+1
        end
        return
    end
    if now>self.deadline or not self.thread:isRunning() then
        local lost=self.mode~=nil
        local disconnected=lost or self.disconnected
        self:stop()
        self.disconnected,self.error=disconnected,errors.offline
        return false,lost
    end
    local changed,lost=false,false
    while true do
        local event=self.incoming:pop()
        if not event then break end
        if errors[event] then
            self.pending,self.pingMs,self.restored=nil,nil,nil
            lost=lost or self.mode~=nil
            self.disconnected=lost or self.disconnected
            self.mode,self.answer,self.ack,self.error=nil,nil,nil,errors[event]
        elseif event:sub(1,7)=='online ' then
            self.mode,self.error,changed=event:sub(8),nil,true
            self.restored,self.disconnected=self.disconnected and now or nil,nil
        elseif event:sub(1,5)=='pong ' then
            self.pingMs=tonumber(event:sub(6))
        elseif self.pending and event:sub(1,#self.pending+1)==self.pending..'|' then
            if token==self.pending then self.answer,changed=event,true end
            self.pending=nil
        end
        if not self.pending then self.deadline=now+15 end
    end
    return changed,lost
end

function T:status(now,dispatch)
    if self.kind=='files' and (dispatch or not self.checked or now-self.checked>=.35) then
        local beat=tonumber((fs.read(dir..'alive.txt') or ''))
        self.mode=beat and math.abs(os.time()-beat)<=15 and
            (fs.read(dir..'mode.txt') or ''):match('^%s*([%w_%-]+)%s*$') or nil
        self.checked=now
    end
    return self.mode
end

function T:send(data,now,token)
    assert(#data<=2000000,'snapshot too large')
    if self.kind=='files' then
        assert(fs.write(dir..'request.json',data))
        return
    end
    self.answer,self.deadline,self.pending=nil,now+45,token
    self.outgoing:clear()
    self.outgoing:push((self.ack or '-')..' '..data)
end

function T:read()
    if self.kind=='files' then return fs.read(dir..'reply.txt') or '' end
    return self.answer or ''
end

return T
