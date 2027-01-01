-- Concatenated after aead.lua in the LAN worker only.
return [=[
local function random32()
    if jit and jit.os=='Windows' then
        local ffi=require('ffi')
        if not pcall(ffi.typeof,'BPRandom') then
            ffi.cdef[[
                typedef unsigned char BPRandom[32];
                long __stdcall BCryptGenRandom(void *, unsigned char *, unsigned long, unsigned long);
            ]]
        end
        local buf=ffi.new('BPRandom')
        assert(ffi.load('bcrypt').BCryptGenRandom(nil,buf,32,2)==0)
        return ffi.string(buf,32)
    end
    local file=assert(io.open('/dev/urandom','rb'))
    local bytes=file:read(32)
    file:close()
    assert(bytes and #bytes==32)
    return bytes
end

-- HKDF-SHA256. The salt is exactly one SHA-256 block and the PRK is 32 bytes.
local function hmac(key,message)
    local function pad(n)
        local bytes={}
        for i=1,64 do bytes[i]=string.char(bxor(key:byte(i) or 0,n)) end
        return table.concat(bytes)
    end
    local function hash(s) return data.hash('sha256',s) end
    return hash(pad(0x5c)..hash(pad(0x36)..message))
end

local function connectLAN(socket,key)
    local hello=assert(socket:receive(36))
    assert(hello:sub(1,4)=='BPL1')
    local ok,client=pcall(random32)
    if not ok then error('unsupported',0) end
    local prk=hmac(hello:sub(5)..client,key)
    local tx=hmac(prk,'BPL1\1')
    local rx=hmac(prk,tx..'BPL1\2')
    local seq=0
    return function(frame,timeout)
        socket:settimeout(timeout or 5,'t')
        assert(seq<2^32)
        local nonce=('\0'):rep(8)..data.pack('string','>I4',seq)
        local header=data.pack('string','>I4',#frame+16)
        local body,tag=encrypt(tx,nonce,frame,header)
        assert(socket:send((seq==0 and client or '')..header..body..tag))
        local prefix,err=socket:receive(4)
        if not prefix and seq==0 and err=='closed' then error('auth',0) end
        assert(prefix)
        local length=data.unpack('>I4',prefix)
        assert(length>=16 and length<=65536+16)
        local reply=assert(socket:receive(length))
        local plain=decrypt(rx,nonce,reply:sub(-16),reply:sub(1,-17),prefix)
        if not plain then error('auth',0) end
        if plain=='busy' then error('busy',0) end
        seq=seq+1
        return plain
    end
end
]=]
