-- Completed autoplay runs and the three win rates shown in settings.
local L = require('balatropilot.locale')
local history = {}
local historyFile = 'BalatroPilot/history.tsv'
local fs = love.filesystem

-- Older services and saved history rows use the architecture name.
function history.modelId(id)
    if id=='V4' or id=='v4' or id=='u33550' then return 'U33550' end
    return id
end

function history.record(b)
    if b.replay or b.usedRoute or b.recorded or not b.auto or not b.played then return end
    -- A lost final boss can set both flags in the same frame.
    local lost = G.STATE == G.STATES.GAME_OVER
    if not lost and not G.GAME.won then return end
    b.recorded = true
    local g = G.GAME
    local row = table.concat({os.time(),b.mode,g.selected_back.effect.center.key,
        g.stake,lost and 'L' or 'W'},'\t')..'\n'
    if not fs.createDirectory('BalatroPilot') or not fs.append(historyFile,row) then
        b.historyError = '有对局未能保存，请检查存档目录'
        print('[BalatroPilot] Failed to append '..historyFile)
    end
end

local function metric(label,n,w)
    local rate=n>0 and ('%.1f%%'):format(100*w/n) or '--'
    local record=(L.is_chinese() and '%d 胜  %d 负' or '%d W  %d L'):format(w,n-w)
    local function line(text,scale,colour)
        return {n=G.UIT.R,config={align='cm',padding=.01},nodes={
            {n=G.UIT.T,config={text=text,scale=scale,colour=colour or G.C.UI.TEXT_LIGHT}}
        }}
    end
    return {n=G.UIT.C,config={align='cm',minw=3.2,padding=.04,r=.12,colour=G.C.BLACK},nodes={
        line(L(label),.26),line(rate,.39,G.C.GOLD),line(record,.25)
    }}
end

function history.rows(b)
    local total,wins,recent,matched,matchedWins = 0,0,{},0,0
    local g = G.GAME
    local center = g.selected_back and g.selected_back.effect and g.selected_back.effect.center
    local data = fs.read(historyFile)
    for line in (data or ''):gmatch('[^\r\n]+') do
        local mode,deck,stake,result = line:match('^%d+\t([^\t]+)\t([^\t]+)\t(%d+)\t([WL])$')
        if result then
            local win = result=='W' and 1 or 0
            recent[total%20+1] = win
            total,wins = total+1,wins+win
            if history.modelId(mode)==b.mode and center and deck==center.key and tonumber(stake)==g.stake then
                matched,matchedWins = matched+1,matchedWins+win
            end
        end
    end
    local recentWins = 0
    for _,win in ipairs(recent) do recentWins = recentWins+win end
    local warning=b.historyError
    if not data and fs.getInfo and fs.getInfo(historyFile) then warning='历史记录读取失败' end
    return {n=G.UIT.R,config={align='cm',padding=.035},nodes={
        {n=G.UIT.R,config={align='cm'},nodes={
            {n=G.UIT.T,config={text=L(warning or '托管历史胜率'),scale=.32,
                colour=warning and G.C.RED or G.C.UI.TEXT_LIGHT}}
        }},
        {n=G.UIT.R,config={align='cm',padding=.08},nodes={
            metric('全部对局',total,wins),
            metric('最近 '..#recent..' 局',#recent,recentWins),
            metric('同模型、牌组和注级',matched,matchedWins)
        }}
    }}
end

return history
