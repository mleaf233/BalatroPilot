-- Data only. Never run Lua from a route or send a seed to a model.
local A = require('balatropilot.actions')
local R = {}
-- Vanilla boosters have several covers for the same pack. Jackdaw and
-- the client can choose different art for the guaranteed first Buffoon pack.
local variants = {
    buffoon={normal=2}, spectral={normal=2},
    arcana={normal=4,jumbo=2,mega=2}, celestial={normal=4,jumbo=2,mega=2},
    standard={normal=4,jumbo=2,mega=2}
}
local function normalize(key)
    return (key:gsub('p_([a-z]+)_([a-z]+)_([1-4]):',function(kind,size,number)
        local count=variants[kind] and variants[kind][size]
        if count and tonumber(number)<=count then return 'p_'..kind..'_'..size..'_1:' end
    end))
end
local function face(c)
    if c.face_down then return '?' end
    local rank = c.key ~= 'm_stone' and c.rank or ''
    return table.concat({c.key,rank ~= '' and c.suit or '',rank,c.seal or '',c.edition or ''},':')
        ..(c.forced and '!' or '')
end
local function group(cards,sort)
    local result = {}
    for i,c in ipairs(cards or {}) do result[i]=face(c) end
    if sort then table.sort(result) end
    return table.concat(result,',')
end
local function signature(v)
    local p,g = v.phase,v.game
    local shop = p=='shop' and v.shop or {}
    local target = p=='blind_select' and g.blind_on_deck or p=='selecting_hand' and v.blind.key or '-'
    return table.concat({p,g.ante,target,p~='round_eval' and g.dollars or '-',
        p=='selecting_hand' and g.chips or '-',group(v.hand,true),group(v.jokers),group(v.consumables),
        group(shop.jokers),group(shop.boosters),group(shop.vouchers),group(v.pack and v.pack.cards)},'|')
end

-- BNR2 records the layout at the moment an action is committed. A
-- relative creation order distinguishes copies without relying on global IDs.
local function ordered(cards,area)
    local order={}
    for i,c in ipairs(cards) do
        local token=face(c)
        local id=area.cards[i].sort_id or i
        local n=1
        for j,other in ipairs(cards) do
            if face(other)==token and (area.cards[j].sort_id or j)<id then n=n+1 end
        end
        order[i]=token..'#'..n
    end
    return order
end
local zones={'hand','jokers','consumables'}
local function area(zone) return G[zone=='consumables' and 'consumeables' or zone] end
local function position(v)
    local copy={jokers={},consumables={}}
    for k,x in pairs(v) do if not copy[k] then copy[k]=x end end
    local layout={}
    for i,zone in ipairs(zones) do
        local tokens=ordered(v[zone],area(zone))
        layout[i]=table.concat(tokens,',')
        if zone~='hand' then
            for j,c in ipairs(v[zone]) do copy[zone][j]=c end
            table.sort(copy[zone],function(a,b) return face(a)<face(b) end)
        end
    end
    return normalize(signature(copy)),table.concat(layout,'|')
end
function R.capture(v,kind,index,ids)
    local key,layout=position(v)
    assert(not (key..layout):find('[\t\r\n]'))
    return table.concat({key,kind,index,#ids>0 and table.concat(ids,',') or '-',layout},'\t')
end
local function restoreLayout(v,layout)
    local result={}
    local fields=(layout..'|'):gmatch('([^|]*)|')
    for _,zone in ipairs(zones) do
        local dest,byName={},{}
        local src=area(zone)
        for i,token in ipairs(ordered(v[zone],src)) do byName[token]=i end
        for token in (fields() or ''):gmatch('[^,]+') do
            local i=byName[token]
            if not i or (src.cards[i].pinned and i~=#dest+1) then return end
            dest[#dest+1],byName[token]=src.cards[i],nil
        end
        if next(byName) then return end
        if #dest>0 then result[zone]={area=src,cards=dest} end
    end
    return result
end
R.restoreLayout = restoreLayout

function R.seed(g,finished)
    if not g.seeded and not finished then return nil,'请勾选预设局并输入路线种子' end
    local seed = tostring(g.pseudorandom and g.pseudorandom.seed or '')
    -- Ankh stores a different representation. Use its own display helper only
    -- on seeded runs or after victory, without modifying the game's RNG state.
    if type(unhash_seed)=='function' then
        local ok,display=pcall(unhash_seed,seed)
        if ok and type(display)=='string' and display:match('^[a-zA-Z0-9]+$') and #display<=8 then
            seed=display
        end
    end
    if not seed:match('^[a-zA-Z0-9]+$') or #seed>8 then return nil,'无法识别本局种子' end
    return (seed:upper():gsub('0','O'))
end

local folder='BalatroPilot/routes/'
local function filename(seed)
    return (seed:find('[A-Z]') and 'seed-' or '')..seed..'.tsv'
end

-- Keep BNR2 data identical for manual and AI wins. Accept only local filenames.
local function recordingInfo(seed,file)
    local suffix='%-'..seed..'%-(%d+)%-%d+%.tsv$'
    local model,stamp=file:match('^ai%-([%w_%-]+)'..suffix)
    if model then return stamp,model end
    return file:match('^manual'..suffix)
end
local function header(data,file)
    local line=(data or ''):match('^([^\r\n]+)[\r\n]')
    local version,seed,back,stake,n=(line or ''):match('^BNR([12])\t([A-Z1-9]+)\t(b_[%w_]+)\t([1-8])\t(%d+)$')
    local stamp,model
    if seed then stamp,model=recordingInfo(seed,file) end
    if not seed or #seed>8 or (version=='2' and not stamp) or (version=='1' and filename(seed)~=file)
        or tonumber(n)<1 or tonumber(n)>2000 then
        return nil,'路线头部无效'
    end
    return {seed=seed,back=back,stake=tonumber(stake),count=tonumber(n),file=file,
        recorded=version=='2',manual=version=='2' and not model,model=model,stamp=stamp}
end

function R.matches(r,g)
    if not g then return false end
    local center=g.selected_back and g.selected_back.effect and g.selected_back.effect.center
    return not g.challenge and center and center.key==r.back and g.stake==r.stake and R.seed(g)==r.seed
end

function R.list(g)
    local list,invalid={},0
    local fs=love.filesystem
    for _,file in ipairs(fs.getDirectoryItems(folder) or {}) do
        if file:match('%.tsv$') then
            local r=header(fs.read(folder..file,128),file)
            if r then
                r.current=R.matches(r,g) or false
                list[#list+1]=r
            else
                invalid=invalid+1
            end
        end
    end
    table.sort(list,function(a,b)
        if a.current~=b.current then return a.current end
        if a.recorded~=b.recorded then return a.recorded end
        if a.recorded and a.stamp~=b.stamp then return a.stamp>b.stamp end
        if a.recorded then return a.file>b.file end
        return a.seed<b.seed
    end)
    return list,invalid
end

function R.read(seed,file)
    if not seed:match('^[A-Z1-9]+$') or #seed>8 then return nil,'路线种子无效' end
    file=file or filename(seed)
    if file~=filename(seed) and not recordingInfo(seed,file) then return nil,'路线文件名无效' end
    local data = love.filesystem.read(folder..file)
    if not data then return nil,'没有种子 '..seed..' 的路线' end
    local r,err=header(data,file)
    if not r or r.seed~=seed then return nil,err or '路线种子不符' end
    local lines = data:gmatch('[^\r\n]+')
    lines()
    r.rows,r.lookup={},{}
    for line in lines do
        local key,kind,index,targets,layout
        if r.recorded then
            key,kind,index,targets,layout=line:match('^([^\t]+)\t(%a+)\t(%d+)\t([%d,%-]+)\t([^\t]+)$')
        else
            key,kind,index,targets=line:match('^([^\t]+)\t(%a+)\t(%d+)\t([^\t]+)$')
        end
        if not key then return nil,'路线格式有误' end
        key=normalize(key)
        local i = #r.rows+1
        r.rows[i]={key=key,kind=kind,index=index,targets=targets,layout=layout}
        if r.lookup[key]==nil then r.lookup[key]=i else r.lookup[key]=false end
    end
    if #r.rows~=r.count then return nil,'路线长度有误' end
    return r
end

function R.load(g)
    local seed,err=R.seed(g)
    if not seed then return nil,err end
    local r,problem=R.read(seed)
    if (not r or not R.matches(r,g)) and love.filesystem.getDirectoryItems then
        for _,item in ipairs(R.list(g)) do
            if item.recorded and item.current then return R.read(seed,item.file) end
        end
    end
    if not r then return nil,problem end
    if not R.matches(r,g) then
        return nil,'请核对牌组和注级 '..r.back..' / '..r.stake
    end
    return r
end

local labels={'阶段','底注','盲注','金额','分数','手牌','小丑','消耗牌','商店','补充包','优惠券','包内卡牌'}
local function difference(expected,actual)
    local fields=(actual..'|'):gmatch('([^|]*)|')
    local i=0
    for value in (expected..'|'):gmatch('([^|]*)|') do
        i=i+1
        if value~=fields() then return labels[i] or '局面' end
    end
    return '局面'
end

function R.match(r,v)
    local key=r.recorded and position(v) or normalize(signature(v))
    local i=r.index or r.lookup[key]
    if r.recorded and not r.index and r.rows[1].key==key and v.game.round==0 then i=1 end
    if not i then return nil,'无法唯一定位，请从开局回放' end
    local row=r.rows[i]
    if row.key~=key or (r.recorded and i==r.dispatched) then
        local following=r.rows[i+1]
        if not following then return nil,'路线已结束' end
        if following.key~=key then
            return nil,('第 %d 步 · %s不符'):format(i+1,difference(following.key,key))
        end
        i,row=i+1,following
    end
    if i==r.dispatched then return nil,'上一步尚未推进，请检查牌桌' end
    local ids,used={},{}
    local layout
    if r.recorded then
        layout=restoreLayout(v,row.layout)
        if not layout then return nil,'无法还原记录的牌序' end
        for id in row.targets:gmatch('%d+') do ids[#ids+1]=tonumber(id) end
    elseif row.targets~='-' then
        for token in row.targets:gmatch('[^,]+') do
            local found
            for j,c in ipairs(v.hand) do
                if not used[j] and face(c)==token then found=j break end
            end
            if not found then return nil,'目标手牌不匹配' end
            used[found]=true
            ids[#ids+1]=found
        end
    end
    table.sort(ids)
    local message=table.concat({'1',row.kind,row.index,#ids>0 and table.concat(ids,',') or '-','-','-'},'|')
    local action=A.parse(message,'1',v.phase)
    if not action then return nil,'路线动作无效' end
    action.layout=layout
    r.index=i
    return action
end
return R
