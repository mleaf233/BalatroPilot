local A = require('balatropilot.actions')
local L = require('balatropilot.locale')
local utf8 = require('utf8')
local H = {}
local labels = {SelectBlind='挑战盲注', SkipBlind='跳过盲注', RerollBoss='重掷首领',
    CashOut='兑现奖励', NextRound='离开商店', Reroll='刷新商店', SkipPack='跳过卡包',
    BuyCard='购买', BuyAndUse='购买并使用', SellJoker='卖出', SellConsumable='卖出',
    UseConsumable='使用', OpenBooster='打开卡包', RedeemVoucher='兑换优惠券',
    PickPackCard='选择', SwapJokersLeft='向左移位', SwapJokersRight='向右移位',
    SwapHandLeft='手牌左移', SwapHandRight='手牌右移',
    PlayHand='出牌', Discard='弃牌'}
local slot = {Small='小盲注', Big='大盲注', Boss='首领盲注'}
local speeds = {'慢速','标准','快速','极速','极限'}
local phases = {shop='商店', blind_select='选盲注', round_eval='结算', pack_opening='开包', selecting_hand='牌桌'}
local suits = {Spades='黑桃', Diamonds='方片', Clubs='梅花', Hearts='红桃'}
local english_suits = {Spades='Spades', Diamonds='Diamonds', Clubs='Clubs', Hearts='Hearts'}
local function name(c)
    if c.facing=='back' then return L.is_chinese() and '背面牌' or 'Face-down card' end
    if c.base and c.base.suit and c.config.center.key ~= 'm_stone' then
        local suit = L.is_chinese() and suits[c.base.suit] or english_suits[c.base.suit]
        return suit .. ' ' .. (({Ace='Ace', King='King', Queen='Queen', Jack='Jack'})[c.base.value] or c.base.value)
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
        else detail = '有背面牌，不估分' end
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
local platform = love.system and love.system.getOS()

-- Keep metrics in units of one UI line, independent of the font's render resolution.
local function layout(s,font)
    local line={value=s,font=font,face=font.FONT,width=0}
    local function append(part,style)
        local face,offset=style.FONT,style.TEXT_OFFSET
        local sy=1/(face:getHeight()*(style.TEXT_HEIGHT_SCALE or 1))
        local sx=sy*(style.squish or 1)
        line[#line+1]={value=part,face=face,sx=sx,sy=sy,
            x=line.width+(offset and offset.x or 0)*sy,y=(offset and offset.y or 0)*sy-.5}
        line.width=line.width+face:getWidth(part)*sx
    end
    if font.FONT:hasGlyphs(s) or not G.FONTS then
        append(s,font)
        return line
    end
    -- Split only at missing glyphs. Never change the game's shared Font objects.
    local start,active=1,font
    for i,code in utf8.codes(s) do
        local style=font
        if not font.FONT:hasGlyphs(code) then
            for _,other in ipairs(G.FONTS) do
                if other.FONT and other.FONT:hasGlyphs(code) then style=other break end
            end
        end
        if style~=active then
            if i>start then append(s:sub(start,i-1),active) end
            start,active=i,style
        end
    end
    append(s:sub(start),active)
    return line
end

-- Cache by draw position so changing scores and card names can't grow the cache.
local lines={}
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
    unit = unit * (b.config.hudScale or 100) / 100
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
        if b.config.highlightHand then
            local hand=a.layout and a.layout.hand or G.hand
            for _,i in ipairs(a.ids) do marker(hand.cards[i],tint,pulse) end
        end
        -- Hand swaps use an entity index instead of the usual target list.
        if b.config.highlightHand or (a.kind~='SwapHandLeft' and a.kind~='SwapHandRight') then
            marker(A.entity(a),tint,pulse)
        end
    end
    local font=G.LANG and G.LANG.font
    if not (font and font.FONT) then font={FONT=g.getFont()} end
    local u33550 = b.mode=='U33550'
    local jimbo = b.mode=='JimboMind-v2'
    local showWin = not b.replay and (u33550 or jimbo) and b.config.showWin
    local showBlind = not b.replay and jimbo and b.config.showBlind
    local predictions = showWin or showBlind
    local height = resultBar and 64 or small and (predictions and 112 or 64) or (predictions and 297 or 270)
    local x = math.floor(math.max(0,math.min(w-unit*284,b.x and b.x*w or w-unit*302)))
    local y = math.floor(math.max(0,math.min(h-unit*(height+5),(b.y or .32)*h)))
    b.panel = {x=x,y=y,w=284*unit,h=height*unit}
    b.controls = {}
    local function control(key,left,top,bw,bh,disabled)
        b.controls[key]={x=x+left*unit,y=y+top*unit,w=bw*unit,h=bh*unit,disabled=disabled}
    end
    g.translate(x,y)
    g.scale(unit,unit)
    local index=0
    local function text(value,x,y,size,col,max,centered,raised)
        local s = tostring(L(value))
        if s=='' then return end
        index=index+1
        local line=lines[index]
        if not line or line.value~=s or line.font~=font or line.face~=font.FONT then
            line=layout(s,font)
            lines[index]=line
        end
        if line.width>0 then size=math.min(size,(max or 252)/line.width) end
        if centered then x=x-line.width*size/2 end
        for _,run in ipairs(line) do
            local left,top=x+run.x*size,y+run.y*size
            local sx,sy=run.sx*size,run.sy*size
            g.setFont(run.face)
            if raised then
                g.setColor(shadow)
                g.print(run.value,left,top+2,0,sx,sy)
            end
            g.setColor(col)
            g.print(run.value,left,top,0,sx,sy)
        end
    end
    local function box(col,x,y,bw,bh,r)
        g.setColor(col)
        g.rectangle('fill',x,y,bw,bh,r or 0)
    end
    local mx,my
    if not mobile and love.mouse and love.window.hasFocus() then mx,my=love.mouse.getPosition() end
    local function button(key,left,top,bw,colour,label,disabled,shortcut)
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
        if label then
            local hotkey=shortcut and not mobile
            text(label,left+bw/2,cy-(hotkey and 7 or 0),17,disabled and dim or white,bw-10,true,true)
            if hotkey then text(shortcut,left+bw/2,cy+11,15,dim,bw-12,true) end
        end
        return cy
    end
    box(shadow,0,5,284,height,12)
    box(edge,0,0,284,height,12)
    box(base,3,3,278,height-6,10)
    control('drag',0,0,122,64)
    local title = b.replay and ('回放 '..(b.route and b.route.seed or ''))
        or b.mode=='JimboMind-v2' and 'JimboMind v2'
        or b.mode=='human-imitation' and (a and (a.layout and '人类 · 复现' or '人类 · 推断') or '人类模仿')
        or b.mode=='nucleus-02' and '星核 02'
        or b.mode=='nucleus-01-finish' and '星核 01 末手'
        or b.mode=='nucleus-01' and '星核 01'
        or u33550 and 'U33550' or 'BalatroPilot'
    text(title,12,20,L.is_chinese() and 17 or 23,white,101,false,true)
    local status=b.replay and (b.auto and '播放中' or '已暂停') or b.loop and '持续托管'
        or b.auto and (love.window.hasFocus() and '托管中' or '后台托管') or (not b.mode and '离线' or '顾问')
    if not L.is_chinese() then
        if status=='持续托管' then status='循环'
        elseif status=='后台托管' then status='后台' end
    end
    local light=b.auto and mint or gold
    box(light,13,40,9,9,2)
    text(status,28,44,15,light,mobile and 85 or 59)
    if not mobile then text(not b.mode and not b.auto and 'F6' or 'F10',93,44,17,dim,25) end
    local retry = b.error or (b.route and b.route.blocked) or b.jmWarned
    local library = not b.mode and not b.auto and not b.replay
    local locked = not b.auto and (b.jmWarned or G.deck_preview or G.GAME.won or G.STATE==G.STATES.GAME_OVER
        or (b.replay and not b.route) or (b.route and b.route.blocked))
    local cy=button(library and 'f6' or 'f10',122,8,104,b.auto and red or palette.BLUE,nil,locked)
    local fg=locked and dim or white
    if b.auto then
        box(fg,132,cy-8,5,16,1)
        box(fg,141,cy-8,5,16,1)
    else
        g.setColor(fg)
        g.polygon('fill',132,cy-9,146,cy,132,cy+9)
    end
    text(b.auto and '暂停' or library and '回放' or b.replay and '播放' or '托管',182,cy,22,fg,62,true,true)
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
            local english=not L.is_chinese()
            local offset=english and not both and 106 or 54
            if english and both then label=label=='胜率' and '通关' or '过盲' end
            text(label,x,y+15,16,dim,offset-4)
            text(value and ('%.1f%%'):format(value/10) or '--',x+offset,y+15,both and 18 or 22,col,width-offset)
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
    local stats
    if L.is_chinese() then
        stats = '底注 '..gme.round_resets.ante..' / 8    '..(phases[b.phase] or '等待')..'    $'..gme.dollars
        if b.phase=='selecting_hand' and gme.blind then
            stats = '底注 '..gme.round_resets.ante..'    '..gme.chips..' / '..gme.blind.chips..' 分'
        end
    else
        stats = 'Ante '..gme.round_resets.ante..' / 8    '..L(phases[b.phase] or '等待')..'    $'..gme.dollars
        if b.phase=='selecting_hand' and gme.blind then
            stats = 'Ante '..gme.round_resets.ante..'    '..gme.chips..' / '..gme.blind.chips..' pts'
        end
    end
    if G.SETTINGS.GAMESPEED > 4 then stats = stats..'    '..G.SETTINGS.GAMESPEED..'×' end
    -- Fit the preview in the existing suggestion area so the Step button stays put.
    local preview = jimbo and b.config.orderSuggestions and not b.auto and not b.replay and a and a.layout
    local hand = preview and preview.hand.order
    local jokers = preview and preview.jokers.order
    local both = hand and jokers
    local statsHeight = both and 26 or 35
    local top = 64+statsHeight+5
    box(edge,8,64,268,statsHeight,6)
    text(b.unsaved and '回放未保存，打开回放库重试' or stats,142,both and 77 or 81,17,b.unsaved and red or white,250,true)
    box(ink,8,top,268,183-top,7)
    if hand or jokers then
        text(a.title,142,both and 108 or 119,21,tint,248,true,true)
        text(a.detail,142,both and 130 or 143,16,dim,248,true)
        local ranks={Ace='A',King='K',Queen='Q',Jack='J'}
        local suits={Spades='♠',Hearts='♥',Clubs='♣',Diamonds='♦'}
        local function orderRow(label,order,y,targets)
            text(label,16,y,15,dim,68)
            local step=math.min(24,180/#order)
            local width=step-math.min(2,step*.2)
            for i,from in ipairs(order) do
                local x=88+(i-1)*step
                local selected=targets[i]
                box(selected and tint or edge,x,y-9,width,18,3)
                local value=from
                if label=='手牌顺序' then
                    local card=preview.hand.cards[i]
                    if not card or card.facing=='back' or not card.base or not card.base.value then
                        value='?'
                    else
                        local base=card.base
                        value=(ranks[base.value] or tostring(base.value))..(suits[base.suit] or '')
                    end
                end
                text(value,x+width/2,y,16,selected and ink or white,width*.95,true)
            end
        end
        if hand then
            local targets={}
            for _,i in ipairs(a.ids) do targets[i]=true end
            orderRow('手牌顺序',hand,both and 151 or 168,targets)
        end
        if jokers then
            local targets={}
            if a.kind=='SellJoker' then targets[a.index]=true end
            orderRow('小丑顺序',jokers,both and 171 or 168,targets)
        end
    else
        text(a and a.title or b.status,142,126,24,a and tint or white,248,true,true)
        text(a and a.detail or b.hint or '等待牌桌稳定',142,155,17,dim,248,true)
        local ratio = a and b.auto and (b.delay==0 and 1 or math.min(1,b.elapsed/b.delay)) or 0
        box(base,16,173,252,4,2)
        if ratio>0 then box(tint,16,173,252*ratio,4,2) end
    end
    if not predictions then
        local progress=b.route and (('第 %d / %d 步'):format(b.route.index or 0,#b.route.rows)) or ''
        local last=b.last and (L(b.last.title)..'  '..L(b.last.detail))
        text(b.replay and (progress..(mobile and '' or '    F7 返回顾问')) or last and '上步  '..last
            or (mobile and '拖动标题可移动面板' or 'F7 自定义路线   ·   F8 收起'),142,198,15,dim,252,true)
    end
    local footer=height-56
    button('settings',8,footer,84,palette.GREY,'设置')
    button('f9',98,footer,86,palette.BLUE,retry and '重试' or '单步',
        G.deck_preview or (not retry and not a),'F9')
    button('f11',190,footer,86,palette.ORANGE,speeds[b.speed],false,'F11')
end
return H
