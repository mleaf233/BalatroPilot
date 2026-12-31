local A = require('balatropilot.actions')
local H = {}
local labels = {SelectBlind='挑战盲注', SkipBlind='跳过盲注', RerollBoss='重掷首领',
    CashOut='兑现奖励', NextRound='离开商店', Reroll='刷新商店', SkipPack='跳过卡包',
    BuyCard='购买', BuyAndUse='购买并使用', SellJoker='卖出', SellConsumable='卖出',
    UseConsumable='使用', OpenBooster='打开卡包', RedeemVoucher='兑换优惠券',
    PickPackCard='选择', SwapJokersLeft='向左移位', SwapJokersRight='向右移位',
    SwapHandLeft='手牌左移', SwapHandRight='手牌右移',
    PlayHand='出牌', Discard='弃牌'}
local slot = {Small='小盲注', Big='大盲注', Boss='首领盲注'}
local speeds = {'慢速','标准','快速'}
local phases = {shop='商店', blind_select='选盲注', round_eval='结算', pack_opening='开包', selecting_hand='牌桌'}
local suits = {Spades='黑桃', Diamonds='方片', Clubs='梅花', Hearts='红桃'}
local function name(c)
    if c.facing=='back' then return '暗牌' end
    if c.base and c.base.suit and c.config.center.key ~= 'm_stone' then
        return suits[c.base.suit] .. (({Ace='A', King='K', Queen='Q', Jack='J'})[c.base.value] or c.base.value)
    end
    local center = c.config.center
    local ok,s = pcall(localize,{type='name_text',set=center.set,key=center.key})
    if ok and type(s)=='string' and s~='' and s~='ERROR' then return s end
    return center.name and center.name~='ERROR' and center.name or center.key
end
function H.describe(a)
    local k,c,g = a.kind,A.entity(a),G.GAME
    local title,detail = labels[k],''
    if k=='PlayHand' or k=='Discard' then
        title = title .. '  /  ' .. (a.label~='-' and a.label or #a.ids..' 张')
        if a.estimate then
            local gap = g.blind.chips - g.chips - a.estimate
            detail = '预估 +'..a.estimate..(gap<=0 and '   可过关' or '   还差 '..gap)
        elseif k=='Discard' then detail = '保留 '..(#G.hand.cards - #a.ids)..' 张，重抽 '..#a.ids..' 张'
        else detail = '有暗牌，不估分' end
    elseif c then
        detail = name(c)
        if k:find('^Sell') then detail=detail..'    +$'..c.sell_cost
        elseif c.area == G.shop_jokers or c.area == G.shop_booster or c.area == G.shop_vouchers then
            detail=detail..'    $'..c.cost
        elseif #a.ids>0 then detail=detail..'    目标 '..#a.ids..' 张' end
    elseif k=='SelectBlind' then detail = slot[g.blind_on_deck]..'    目标 '..a.target
    elseif k=='SkipBlind' then
        detail = localize({type='name_text',set='Tag',key=g.round_resets.blind_tags[g.blind_on_deck]})
    elseif k=='Reroll' then detail='刷新费用   $'..g.current_round.reroll_cost
    elseif k=='CashOut' then detail='本轮收入   +$'..g.current_round.dollars
    elseif k=='NextRound' then detail='带着 $'..g.dollars..' 进入下一轮'
    elseif k=='RerollBoss' then detail='更换首领   $10'
    else detail='放弃剩余选择' end
    return title,detail
end
local ink,shadow,dim = {.125,.16,.17,1},{0,0,0,.35},{.79,.86,.86,1}
local font,pixel
local platform = love.system and love.system.getOS()
local function marker(c,colour,pulse)
    if not (c and c.VT and G.ROOM) then return end
    local t,g = c.VT,love.graphics
    local u = G.TILESIZE*G.TILESCALE
    local x,y = (t.x+t.w/2+G.ROOM.T.x)*u, (t.y+t.h/2+G.ROOM.T.y)*u
    local w,h = t.w*u, t.h*u
    g.push()
    g.translate(x,y)
    g.rotate(t.r or 0)
    g.setLineWidth(math.max(2,u*.065))
    g.setColor(colour)
    g.rectangle('line',-w/2,-h/2,w,h,0.1*u)
    local tip = -h/2-u*(0.09+pulse*.08)
    g.polygon('fill',0,tip,-u*.15,tip-u*.2,u*.15,tip-u*.2)
    g.pop()
end
function H.draw(b,resultBar)
    local g = love.graphics
    local w,h = g.getDimensions()
    local mobile = G.F_MOBILE_UI or platform=='Android' or platform=='iOS'
    local unit = mobile and math.min(w/730,h/490) or math.min(w/1600,h/900)
    local palette = G.C
    local base,edge = palette.BLACK,palette.L_BLACK
    local mint,gold,red,white = palette.GREEN,palette.GOLD,palette.RED,palette.WHITE
    local small = b.small or resultBar
    local a = b.move
    local tint = a and (a.kind=='Discard' or a.kind:find('^Sell')) and red or b.auto and mint or gold
    local pulse = .5+.5*math.sin(love.timer.getTime()*5)
    g.origin()
    g.setShader()
    if a and not small then
        local hand=a.layout and a.layout.hand or G.hand
        for _,i in ipairs(a.ids) do marker(hand.cards[i],tint,pulse) end
        marker(A.entity(a),tint,pulse)
    end
    font = font or g.newFont('resources/fonts/NotoSansSC-Bold.ttf',32)
    pixel = pixel or g.newFont('resources/fonts/m6x11plus.ttf',32)
    local u33550 = b.mode=='U33550'
    local jimbo = b.mode=='JimboMind-v2'
    local showWin = not b.replay and (u33550 or jimbo) and b.config.showWin
    local showBlind = not b.replay and jimbo and b.config.showBlind
    local predictions = showWin or showBlind
    local grpo = (b.mode or ''):match('^stellar%-26%-grpo%-r(%d+)$')
    local trial = (grpo or b.mode=='stellar-26') and a and a.growth
    local height = resultBar and 64 or small and (predictions and 112 or 64) or (predictions and 297 or trial and 321 or 270)
    local x = math.floor(math.max(0,math.min(w-unit*284,b.x and b.x*w or w-unit*302)))
    local y = math.floor(math.max(0,math.min(h-unit*(height+5),(b.y or .32)*h)))
    b.panel = {x=x,y=y,w=284*unit,h=height*unit}
    b.controls = {}
    local function control(key,left,top,bw,bh,disabled)
        b.controls[key]={x=x+left*unit,y=y+top*unit,w=bw*unit,h=bh*unit,disabled=disabled}
    end
    g.translate(x,y)
    g.scale(unit,unit)
    local function text(value,x,y,size,col,max,centered,face,raised)
        local s = tostring(value)
        face = face or font
        local width = face:getWidth(s)
        local z = math.min(size/32,(max or 252)/math.max(1,width))
        if centered then x=x-width*z/2 end
        y=y-face:getHeight()*z/2
        g.setFont(face)
        if raised then
            g.setColor(shadow)
            g.print(s,x,y+2,0,z,z)
        end
        g.setColor(col)
        g.print(s,x,y,0,z,z)
    end
    local function box(col,x,y,bw,bh,r)
        g.setColor(col)
        g.rectangle('fill',x,y,bw,bh,r or 0)
    end
    local mx,my
    if not mobile and love.mouse and love.window.hasFocus() then mx,my=love.mouse.getPosition() end
    local function button(key,left,top,bw,colour,label,disabled)
        control(key,left,top,bw,48,disabled)
        local r=b.controls[key]
        local hover=mx and mx>=r.x and mx<r.x+r.w and my>=r.y and my<r.y+r.h
        local down=b.pressed==key and not disabled
        local offset=down and 4 or hover and not disabled and -1 or 0
        box(disabled and edge or colour,left,top+4,bw,44,7)
        box(shadow,left,top+4,bw,44,7)
        box(disabled and edge or colour,left,top+offset,bw,44,7)
        if hover and not disabled then box({1,1,1,.12},left,top+offset,bw,44,7) end
        local cy=top+22+offset
        if label then text(label,left+bw/2,cy,17,disabled and dim or white,bw-12,true,nil,true) end
        return cy
    end
    box(shadow,0,5,284,height,12)
    box(edge,0,0,284,height,12)
    box(base,3,3,278,height-6,10)
    control('drag',0,0,122,64)
    local title = b.replay and ('回放 '..(b.route and b.route.seed or ''))
        or b.mode=='JimboMind-v2' and 'JimboMind v2'
        or b.mode=='stellar-26-r724-compact' and 'Stellar 26 Compact R724'
        or b.mode=='stellar-26-r805-p01' and 'Stellar 26 R805 P01'
        or b.mode=='stellar-26-search' and 'Stellar 26 R805 Search'
        or b.mode=='human-imitation' and (a and (a.layout and '人类 · 复现' or '人类 · 推断') or '人类模仿')
        or b.mode=='stellar-pivot' and 'Stellar Pivot'
        or b.mode=='stellar-08' and 'Stellar 08'
        or b.mode=='stellar-19' and 'Stellar 19'
        or b.mode=='stellar-23b' and 'Stellar 23B'
        or b.mode=='stellar-23d' and 'Stellar 23D'
        or b.mode=='stellar-25-r9' and 'Stellar 25 R9'
        or grpo and ('Stellar 26 R'..grpo)
        or b.mode=='stellar-26' and 'Stellar 26'
        or b.mode=='stellar-21' and 'Stellar 19 + 21'
        or b.mode=='stellar-07' and 'Stellar 07'
        or b.mode=='stellar-greed' and '成长 02'
        or b.mode=='nucleus-02' and '星核 02'
        or b.mode=='nucleus-01-finish' and '星核 01 末手'
        or b.mode=='nucleus-01' and '星核 01'
        or u33550 and 'U33550' or 'BalatroPilot'
    local ascii=not title:find('[^ -~]')
    text(title,12,20,ascii and 23 or 16,white,106,false,ascii and pixel or font,true)
    local status=b.replay and (b.auto and '播放中' or '已暂停') or b.loop and '持续托管'
        or b.auto and (love.window.hasFocus() and '托管中' or '后台托管') or (not b.mode and '离线' or '顾问')
    local light=b.auto and mint or gold
    box(light,13,40,9,9,2)
    text(status,28,44,15,light,62)
    if not mobile then text(not b.mode and not b.auto and 'F6' or 'F10',93,44,17,dim,25,false,pixel) end
    local retry = b.error or (b.route and b.route.blocked) or b.jmWarned
    local library = not b.mode and not b.auto and not b.replay
    local locked = not b.auto and (G.deck_preview or G.GAME.won or G.STATE==G.STATES.GAME_OVER
        or (b.replay and not b.route) or (b.route and b.route.blocked))
    local cy=button(library and 'f6' or 'f10',122,8,104,b.auto and red or palette.BLUE,nil,locked)
    local fg=locked and dim or white
    if b.auto then
        box(fg,137,cy-8,5,16,1)
        box(fg,146,cy-8,5,16,1)
    else
        g.setColor(fg)
        g.polygon('fill',138,cy-9,152,cy,138,cy+9)
    end
    text(b.auto and '暂停' or library and '回放' or b.replay and '播放' or '托管',183,cy,22,fg,58,true,nil,true)
    if resultBar then
        text('结算',254,31,16,gold,40,true)
        return
    end
    cy=button('f8',232,8,44,palette.GREY)
    local dy=small and 6 or -6
    g.setColor(white)
    g.polygon('fill',244,cy-dy,264,cy-dy,254,cy+dy)
    local gme = G.GAME
    if predictions then
        local y = small and 64 or 186
        local done = gme.won or G.STATE==G.STATES.GAME_OVER
        local both = showWin and showBlind
        local function rate(label,value,x,width)
            local col = a and mint or dim
            text(label,x,y+15,16,dim,50)
            text(value and ('%.1f%%'):format(value/10) or '--',x+54,y+15,both and 18 or 22,col,width-54)
            box(ink,x,y+33,width,5,2)
            if value and value>0 then box(col,x,y+33,width*value/1000,5,2) end
        end
        if done or b.error then
            text(done and (gme.won and '已通关' or '本局结束') or '预测暂停 · 请重试',16,y+16,17,dim)
        else
            if showWin then rate('胜率',b.forecast,16,both and 120 or 252) end
            if showBlind then rate('过盲率',b.blindRate,both and 148 or 16,both and 120 or 252) end
            if showWin and not both and b.delta and a then
                local change = b.delta>0 and mint or b.delta<0 and red or dim
                text(('%+.1f 点'):format(b.delta/10),200,y+15,15,change,68)
            end
        end
    end
    if small then return end
    local stats = '底注 '..gme.round_resets.ante..' / 8    '..(phases[b.phase] or '等待')..'    $'..gme.dollars
    if b.phase=='selecting_hand' and gme.blind then
        stats = '底注 '..gme.round_resets.ante..'    '..gme.chips..' / '..gme.blind.chips..' 分'
    end
    if G.SETTINGS.GAMESPEED > 4 then stats = stats..'    '..G.SETTINGS.GAMESPEED..'×' end
    box(edge,8,64,268,35,6)
    text(stats,142,81,17,white,250,true)
    box(ink,8,104,268,79,7)
    text(a and a.title or b.status,142,126,24,a and tint or white,248,true,nil,true)
    text(a and a.detail or b.hint or '等待牌桌稳定',142,155,17,dim,248,true)
    local ratio = a and b.auto and math.min(1,b.elapsed/b.delay) or 0
    box(base,16,173,252,4,2)
    if ratio>0 then box(tint,16,173,252*ratio,4,2) end
    if trial then
        local gap = trial.goal-trial.after
        local card,score,chance = '当前阵容',('%.1f万'):format(trial.after/10000),('%.1f%%'):format(trial.q)
        if trial.key~='j_held' then
            local ok,s = pcall(localize,{type='name_text',set='Joker',key=trial.key})
            card = '若拿'..(ok and type(s)=='string' and s or trial.key)
            score = ('%.1f万 → '):format(trial.before/10000)..score
            chance = ('%.1f%% → '):format(trial.p)..chance
        end
        text(('%s · 余%d盲 · 目标%.0f万'):format(card,trial.remaining,trial.goal/10000),16,198,15,dim)
        text('终局推演  '..score,16,222,16,gap<=0 and mint or gold)
        text('预计达标率  '..chance,16,246,15,white)
    elseif not predictions then
        local progress=b.route and (('第 %d / %d 步'):format(b.route.index or 0,#b.route.rows)) or ''
        text(b.replay and (progress..(mobile and '' or '    F7 返回顾问')) or b.last and '上步  '..b.last
            or (mobile and '拖动标题可移动面板' or 'F7 自定义路线   ·   F8 收起'),142,198,15,dim,252,true)
    end
    local footer=height-56
    button('settings',8,footer,68,palette.GREY,'设置')
    button('f9',82,footer,90,palette.BLUE,(retry and '重试' or '单步')..(mobile and '' or ' F9'),
        G.deck_preview or (not retry and not a))
    button('f11',178,footer,98,palette.ORANGE,speeds[b.speed]..(mobile and '' or ' F11'))
end
return H
