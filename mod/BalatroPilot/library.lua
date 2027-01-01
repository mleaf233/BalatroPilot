-- Native pause overlay. Only the selected replay is read in full.
local R=require('balatropilot.route')
local T=require('balatropilot.locale')
local L={}
local pageSize=8

local function text(value,size,colour)
    return {n=G.UIT.T,config={text=T(value),scale=size,colour=colour or G.C.WHITE,shadow=true}}
end
local function row(nodes,padding,height)
    return {n=G.UIT.R,config={align='cm',padding=padding or .06,minh=height},nodes=nodes}
end
local function col(nodes,width)
    return {n=G.UIT.C,config={align='cm',minw=width,maxw=width},nodes=nodes}
end
local function button(label,key,width,colour,ref)
    return UIBox_button{label={T(label)},col=true,button=key,colour=colour,ref_table=ref,
        minw=width,minh=.68,scale=.34,shadow=true,focus_args={nav='wide'}}
end
local function label(set,key)
    local ok,name=pcall(localize,{type='name_text',set=set,key=key})
    return ok and type(name)=='string' and name~='ERROR' and name or key
end
local function stakeName(r)
    local s=G.P_CENTER_POOLS.Stake[r.stake]
    return s and label('Stake',s.key) or ('注级 '..r.stake)
end
local models={['JimboMind-v2']='JimboMind v2',
    U33550='U33550',mixed='多模型'}
local function tile(r)
    if not r then return col({},5.05) end
    local stake=G.P_CENTER_POOLS.Stake[r.stake]
    local chip=stake and get_stake_col(r.stake) or G.C.GREY
    return {n=G.UIT.C,config={align='cm',minw=5.05,minh=1.12,r=.14,padding=.08,
        colour=r.current and G.C.GREEN or G.C.BLUE,shadow=true,hover=true,
        button='bp_choose',ref_table=r,focus_args={nav='wide'}},nodes={
        {n=G.UIT.C,config={align='cm',colour=G.C.BLACK,r=.1,minw=3.02,maxw=3.02,minh=.93},nodes={
            row({text(r.seed,.43,G.C.GOLD)},.01),
            row({text((r.model and 'AI · ' or r.manual and '手动 · ' or '')..label('Back',r.back),.26)},.01)
        }},
        col({
            row({{n=G.UIT.C,config={align='cm',r=.13,minw=.24,minh=.24,emboss=.04,
                colour=chip},nodes={}},text(stakeName(r),.29)},.04),
            row({text(r.current and '当前局' or r.count..' 步',.29)},.02)
        },1.70)
    }}
end

function L.open(play,returnTo)
    local state={query='',page=1}
    local game=G.STAGE==G.STAGES.RUN and G.GAME or nil
    local list,invalid=R.list(game)
    local f=G.FUNCS
    local function show(contents,back)
        local def=create_UIBox_generic_options{contents=contents,padding=.08,
            back_func=back or returnTo,
            back_label=T(back and '返回列表' or returnTo=='bp_connection' and '返回 AI 连接'
                or returnTo and '返回设置' or '返回牌局')}
        local redraw=G.OVERLAY_MENU
        if redraw and G.CONTROLLER.text_input_id=='bp_seed' then
            G.CONTROLLER.text_input_hook,G.CONTROLLER.text_input_id=nil,nil
        end
        G.SETTINGS.paused=true
        f.overlay_menu{definition=def,config=redraw and {offset={x=0,y=0}} or nil}
    end
    local function browse(page,warning)
        local query=state.query:upper():gsub('0','O')
        local matches={}
        for _,r in ipairs(list) do
            if r.seed:find(query,1,true) then matches[#matches+1]=r end
        end
        local pages=math.max(1,math.ceil(#matches/pageSize))
        state.page=math.max(1,math.min(page,pages))
        local first=(state.page-1)*pageSize+1
        local function nav(title,to,w)
            if to<1 or to>pages or to==state.page then
                return col({text(title,.33,G.C.UI.TEXT_INACTIVE or G.C.GREY)},w)
            end
            return button(title,'bp_page',w,G.C.BLUE,{page=to})
        end
        local body={
            row({text('种子回放',.56,G.C.GOLD),text(('  %d / %d 条'):format(#matches,#list),.32)}),
            row({create_text_input{id='bp_seed',ref_table=state,ref_value='query',max_length=8,
                    w=4,all_caps=true,prompt_text=T('输入部分种子'),colour=G.C.BLACK,text_scale=.38,
                    callback=f.bp_search},
                button('搜索','bp_search',1.8,G.C.GREEN),
                button('清空','bp_clear',1.55,G.C.GREY),
                button('刷新','bp_refresh',1.55,G.C.BLUE)},.1)
        }
        if #matches==0 then
            body[#body+1]=row({col({
                row({text(#list==0 and '还没有回放' or '没有匹配的种子',.49,G.C.GOLD)}),
                row({text(#list==0 and '手动或 AI 通关后可自动收录，也可导入路线' or
                    '试试更短的种子片段，或清空搜索',.34)})
            },10)},.05,4.95)
        else
            for i=first,first+pageSize-1,2 do
                if not matches[i] then break end
                body[#body+1]=row({tile(matches[i]),tile(matches[i+1])},.09)
            end
        end
        body[#body+1]=row({nav('首页',1,1.38),nav('上一页',state.page-1,1.86),
            col({text(('%d / %d'):format(state.page,pages),.41,G.C.GOLD)},2.15),
            nav('下一页',state.page+1,1.86),nav('末页',pages,1.38)},.1)
        local note=warning or (invalid>0 and ('已忽略 '..invalid..' 个无效文件'))
        body[#body+1]=row({text(note or '选择种子查看回放详情',.29,note and G.C.RED or G.C.WHITE)})
        show(body)
    end
    f.bp_page=function(e) browse(e.config.ref_table.page) end
    f.bp_search=function() browse(1) end
    f.bp_clear=function() state.query='' browse(1) end
    f.bp_refresh=function() list,invalid=R.list(game) browse(state.page) end
    f.bp_list=function() browse(state.page) end
    f.bp_choose=function(e)
        local item=e.config.ref_table
        local r,err=R.read(item.seed,item.file)
        if not r then return browse(state.page,err) end
        local deck=G.P_CENTERS[r.back]
        if not deck or deck.set~='Back' or not G.P_CENTER_POOLS.Stake[r.stake] then
            return browse(state.page,'找不到对应牌组或注级')
        end
        local options={}
        if R.matches(r,game) then
            options[1]=button('接续本局','bp_resume',3.8,G.C.GREEN,r)
        end
        options[#options+1]=button('从头回放','bp_begin',3.8,G.C.RED,r)
        local title='种子回放'
        if r.recorded then
            local source=r.model and ('AI 参与 · '..(models[r.model] or r.model)) or '手动胜局'
            title=source..'  '..r.stamp:gsub(
                '^(%d%d%d%d)(%d%d)(%d%d)(%d%d)(%d%d)(%d%d)$','%1-%2-%3  %4:%5:%6')
        end
        show({
            row({text(title,r.model and .34 or .43)}),
            row({text(r.seed,.85,G.C.GOLD)},.15),
            row({text(label('Back',r.back)..'    '..stakeName(r)..'    '..r.count..' 步',.4)}),
            row({text(game and '从头回放会结束并替换当前牌局' or
                '从头回放将开启预设局并替换现有进度',.36,G.C.GOLD)},.18),
            row(options,.12)
        },'bp_list')
    end
    f.bp_begin=function(e) play(e.config.ref_table,true) end
    f.bp_resume=function(e) play(e.config.ref_table,false) end
    browse(1)
end
return L
