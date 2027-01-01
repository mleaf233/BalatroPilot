-- Native UI shared by the in-run overlay and Steamodded's config tab.
local L=require('balatropilot.locale')
local C={}

local function row(nodes,padding,height)
    return {n=G.UIT.R,config={align='cm',padding=padding or 0,minh=height},nodes=nodes}
end

local function text(label,scale,colour)
    return {n=G.UIT.T,config={text=label,scale=scale,colour=colour or G.C.WHITE,shadow=true}}
end

local function line(label,scale,colour,height,width)
    local r=row({text(L(label),scale,colour)},0,height)
    r.config.maxw=width or 9.8
    return r
end

local function button(label,name,width,colour)
    return UIBox_button{label={L(label)},button=name,colour=colour or G.C.BLUE,
        col=true,minw=width,minh=.88,scale=.39,shadow=true,focus_args={nav='wide'}}
end

local function panel(nodes,height)
    return {n=G.UIT.R,config={align='cm',minw=10.2,minh=height,colour=G.C.BLACK,
        padding=.11,r=.17,emboss=.05},nodes=nodes}
end

local function address(endpoint)
    return endpoint:match('^%a+://(.+)$') -- includes the port, never the access key
end

local function status(link,b,now)
    local c=G.C
    local remote=link.kind=='remote'
    if b.replay then
        return c.GOLD,L('正在回放'),L('回放期间不连接 AI'),L('结束回放后使用已选设置')
    end
    if link.kind=='off' then
        return c.JOKER_GREY,L('AI 已关闭'),L(link.mobile and '连接电脑上的 AI' or '仍可正常游戏和回放'),
            L(link.mobile and '获取出牌建议，或开启自动托管' or '选择下方的 AI 即可开启建议')
    end
    local mode=link:status(now)
    if mode then
        local source=L(link:isLAN() and '局域网 AI' or remote and '远程 AI' or '本机 AI')
        local model=mode=='JimboMind-v2' and 'JimboMind v2' or mode=='V4' and 'U33550' or mode
        local restored=link.restored and now-link.restored<5
        local heading=L(restored and '已重新连接' or '已连接')..'  /  '..source
        local timing=L('上次响应')..'  '..(b.replyMs and ('%.0f ms'):format(b.replyMs) or '--')
        if remote then
            local ping=link.pingMs and (link.pingMs..' ms') or '--'
            timing=L('网络延迟')..'  '..ping..'      '..timing
        end
        if restored then timing=L('点「托管」继续游戏') end
        return c.GREEN,heading,model,timing,model..'  /  '..source
    end
    if link.error=='无法启用安全连接' then
        return c.RED,L(link.error),L('请检查游戏运行环境'),L('仍可正常游戏和回放')
    elseif link.error=='连接码无效' then
        return c.RED,L(link.error),L('请重新复制连接码'),L('选择「更换服务器」后重新粘贴')
    elseif link.error=='AI 正在使用中' then
        return c.GOLD,L(link.error),L('请先断开另一台设备'),L('空闲后将自动连接')
    elseif link.disconnected then
        return c.GOLD,L('连接已断开'),L('正在重新连接'),L('托管暂停，恢复后可手动开启')
    elseif not remote then
        return c.GOLD,L('等待本机 AI'),L('请用脚本或启动器启动 AI'),L('选择模型并启动，游戏会自动连接')
    elseif link.error then
        return c.RED,L('无法连接服务器'),L(link:isLAN() and '请检查是否在同一局域网' or '请检查网络和电脑上的 AI'),L('正在自动重试')
    end
    return c.GOLD,L('正在连接'),L('正在验证连接码'),L('请稍候')
end

local function live(values,key,scale,colour,width,height)
    local t=text(values[key],scale,colour)
    t.config.ref_table,t.config.ref_value=values,key
    if key=='heading' or key=='short' then t.config.func='bp_link_tint' end
    local r=row({t},0,height)
    r.config.maxw=width
    return r
end

local function choice(title,subtitle,action,name,selected)
    local c=G.C
    return {n=G.UIT.C,config={align='cm',minw=5,minh=1.92,r=.15,padding=.08,
        colour=selected and c.BLACK or c.BLUE,button=name,hover=name~=nil,shadow=name~=nil,
        focus_args=name and {nav='wide'} or nil},nodes={
        line(title,.46,c.WHITE,.52,4.7),
        line(subtitle,.31,selected and name and c.GREEN or c.WHITE,.38,4.7),
        line(action,.34,selected and (name and c.GOLD or c.GREEN) or c.WHITE,.43,4.7)
    }}
end

function C.entry(link,b,back,switched,preview,openLibrary)
    local c,f=G.C,G.FUNCS
    local state={}
    local function refresh()
        preview()
        local now=love.timer.getTime()
        if state.next and now<state.next then return end
        state.next=now+.15
        local colour,heading,main,detail,short=status(link,b,now)
        state.heading,state.main,state.detail,state.short=heading,main,detail,short or heading
        state.colour=colour
    end
    f.bp_link_tint=function(e)
        e.config.colour=state.colour
    end
    f.bp_link_status=refresh
    refresh()

    local function show(contents,returnTo)
        G.SETTINGS.paused=true
        f.overlay_menu{definition=create_UIBox_generic_options{
            contents=contents,padding=.12,back_func=returnTo or back,
            back_label=L(returnTo and '返回' or '返回设置')
        },config={offset={x=0,y=0}}}
    end

    -- A pending code exists only in these callbacks. Back discards it.
    local pending
    local function home(message)
        pending=nil
        state.next=nil
        refresh()
        local heading=live(state,'heading',.38,state.colour,9.75,.43)
        local main=live(state,'main',.51,c.WHITE,9.75,.64)
        local detail=live(state,'detail',.32,c.UI.TEXT_LIGHT,9.75,.42)
        local info={heading,main}
        local remote=link.kind=='remote'
        if remote then
            local host=address(link.endpoint)
            if #host>44 then host=host:sub(1,18)..'...'..host:sub(-23) end
            info[#info+1]=line(host,.32,c.GOLD,.38)
        end
        info[#info+1]=detail
        local card=panel(info,remote and 2.5 or 2.25)
        card.config.func='bp_link_status'
        local contents={line('AI 连接',.55,c.WHITE,.72),card}
        local function add(r) contents[#contents+1]=r end
        if message then add(line(message,.34,c.RED,.44)) end
        if link.mobile then
            if remote then
                add(row({button('更换服务器','bp_remote',5),button('断开连接','bp_off',5,c.GREY)},.08))
            else
                add(row({button('连接远程 AI','bp_remote',10.2)},.07))
            end
            add(row({button('打开回放库','bp_link_library',10.2,c.GREY)},.07))
            add(line('回放无需联网',.31,c.WHITE,.4))
        else
            local localAI=link.kind=='localAI'
            local localChoice=choice('本机 AI','在这台电脑上运行',localAI and '已选择' or '切换到本机',
                not localAI and 'bp_local' or nil,localAI)
            local remoteChoice=choice('远程 AI',remote and '已选择' or '在另一台电脑上运行',
                remote and '更换服务器' or '设置连接',
                'bp_remote',remote)
            add(row({localChoice,remoteChoice},.08))
            if link.kind~='off' then
                add(row({button(remote and '断开连接' or '关闭 AI','bp_off',5.4,c.GREY)},.06))
            end
        end
        show(contents)
    end

    local function setup(message)
        pending=nil
        show({
            line('远程 AI',.55,c.WHITE,.74),
            panel({
                line('在电脑上启动局域网或公网服务',.42,c.GOLD,.6),
                line('复制电脑提供的整行连接码',.36,c.WHITE,.48),
                line('在这里粘贴，核对服务器后再连接',.36,c.WHITE,.48)
            },2.26),
            line(message or '仅连接你信任的服务器',.34,message and c.RED or c.WHITE,.5),
            row({button('粘贴连接码','bp_paste',7.3)},.09),
            line('连接后会发送公开牌局信息',.3,c.UI.TEXT_LIGHT,.4)
        },'bp_connection')
    end

    local function selectLink(value)
        local err=link:configure(value)
        if not err then switched() end
        home(err)
    end

    f.bp_connection=function() home() end
    f.bp_link_library=function() openLibrary('bp_connection') end
    f.bp_local=function() selectLink('localAI') end
    f.bp_off=function() selectLink('off') end
    f.bp_remote=function() setup() end
    f.bp_paste=function()
        local ok,value=pcall(function() return love.system.getClipboardText() end)
        if not ok or not value or value=='' then return setup('请先复制连接码') end
        local url,key=link.remoteCode(value)
        if not url then return setup('格式不正确，请复制完整连接码') end
        pending=url..' '..key
        local host=address(url)
        local rows={line('请核对服务器',.4,c.WHITE,.52)}
        -- Show the entire destination, including the end of long domains.
        for i=1,#host,40 do
            rows[#rows+1]=line(host:sub(i,i+39),#host>40 and .33 or .48,c.GOLD,.4)
        end
        show({
            line(url:sub(1,6)=='lan://' and '局域网 AI' or '远程 AI',.55,c.WHITE,.7),
            panel(rows,1.8),
            line('连接后会发送公开牌局信息',.35,c.WHITE,.48),
            line('连接码将保存在本机，断开后清除',.31,c.UI.TEXT_LIGHT,.44),
            row({button('重新粘贴','bp_paste',4.4,c.GREY),button('确认连接','bp_confirm',5.6)},.09)
        },'bp_remote')
    end
    f.bp_confirm=function()
        if pending then selectLink(pending) end
    end

    local summary=live(state,'short',.34,state.colour,6.45,.5)
    local entry={n=G.UIT.R,config={align='cm',minw=10.1,minh=.91,r=.13,padding=.09,
        colour=c.BLACK,button='bp_connection',func='bp_link_status',hover=true,shadow=true,
        focus_args={nav='wide'}},nodes={
            {n=G.UIT.C,config={align='cm',minw=2.48},nodes={line('AI 连接',.37,c.WHITE,nil,2.4)}},
            {n=G.UIT.C,config={align='cm',minw=6.5},nodes={summary}},
            text('>',.44,c.BLUE)
    }}
    return row({line('顾问设置',.46,c.WHITE,.54),entry},.06)
end

return C
