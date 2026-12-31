-- Lovely appends this block to main.lua, after the game's own LÖVE handlers.
do
    local function attach()
        local S = require('balatropilot.snapshot')
        local A = require('balatropilot.actions')
        local H = require('balatropilot.hud')
        local J = require('balatropilot.jimbo')
        local fs, clock = love.filesystem, love.timer.getTime
        local dir = 'BalatroPilot/'
        local speeds = {3.5,1.8,.55}
        -- Let brief Windows scheduling or inference stalls recover without
        -- cancelling an otherwise safe, still-pending decision.
        local heartbeatGrace, decisionTimeout = 15,45
        local stalledActionTimeout, maxStalledActionRetries = 8,2
        local b = {auto=false, speed=2, delay=speeds[2], elapsed=0, status='等待牌桌'}
        local configFile = dir..'continuous.txt'
        local config = {continuous=fs.read(configFile)=='1'}
        config.showWin=fs.read(dir..'showWin.txt')=='1'
        config.showBlind=fs.read(dir..'showBlind.txt')=='1'
        b.config=config
        config.jmMouse=fs.read(dir..'jm_mouse.txt')~='0'
        local winsFile=dir..'manual-wins.txt'
        local loaded,recorder=pcall(require,'balatropilot.recorder')
        if loaded then
            config.saveWins=fs.read(winsFile)~='0'
            recorder.enabled=config.saveWins
        else
            print('[BalatroPilot] Recorder unavailable: '..tostring(recorder))
            recorder=nil
        end
        -- Older services and saved history rows use the architecture name.
        local function modelId(id)
            if id=='V4' or id=='v4' or id=='u33550' then return 'U33550' end
            return id
        end
        local historyFile = dir..'history.tsv'
        local historyError
        local function recordResult()
            if b.replay or b.usedRoute or b.recorded or not b.auto or not b.played then return end
            -- A lost final boss can set both flags in the same frame.
            local lost = G.STATE == G.STATES.GAME_OVER
            if not lost and not G.GAME.won then return end
            b.recorded = true
            local g = G.GAME
            local row = table.concat({os.time(),b.mode,g.selected_back.effect.center.key,
                g.stake,lost and 'L' or 'W'},'\t')..'\n'
            if not fs.createDirectory('BalatroPilot') or not fs.append(historyFile,row) then
                historyError = '有对局未能保存，请检查存档目录'
                print('[BalatroPilot] Failed to append '..historyFile)
            end
        end
        local function historyRows()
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
                    if modelId(mode)==b.mode and center and deck==center.key and tonumber(stake)==g.stake then
                        matched,matchedWins = matched+1,matchedWins+win
                    end
                end
            end
            local recentWins = 0
            for _,win in ipairs(recent) do recentWins = recentWins+win end
            local function row(label,n,w)
                local rate = n>0 and ('%.1f%%'):format(100*w/n) or '--'
                local text = ('%s    %d 胜  %d 负    %s'):format(label,w,n-w,rate)
                return {n=G.UIT.R,config={align='cm',padding=0.06},nodes={
                    {n=G.UIT.T,config={text=text,scale=0.32,colour=G.C.UI.TEXT_LIGHT}}
                }}
            end
            local warning = historyError
            if not data and fs.getInfo and fs.getInfo(historyFile) then warning='历史记录读取失败' end
            return {n=G.UIT.R,config={align='cm',padding=0.12},nodes={
                {n=G.UIT.R,config={align='cm'},nodes={
                    {n=G.UIT.T,config={text=warning or '托管历史胜率',scale=0.4,colour=G.C.UI.TEXT_LIGHT}}
                }},
                row('全部对局',total,wins),
                row('最近 '..#recent..' 局',#recent,recentWins),
                row('同模型、牌组和注级',matched,matchedWins)
            }}
        end
        local session = os.time()..'-'..math.floor(clock()*1000000)..'-'
        local serial, nextPoll, runNumber = 0,0,0
        local function clear(status,hint)
            b.status,b.hint = status,hint
            b.move,b.token,b.position,b.step,b.elapsed = nil,nil,nil,false,0
        end
        local function stop(reason)
            if b.auto then
                local detail = tostring(reason or 'unspecified stop')
                    :gsub('[\r\n|]+',' ')
                local row = os.date('%Y-%m-%d %H:%M:%S')..' | '..detail
                    ..' | phase='..tostring(b.phase)..' | status='..tostring(b.status)..'\n'
                local ok,saved = pcall(fs.write,dir..'last_stop.txt',row)
                if J.active(b) then J.log(b,'stop',detail) end
                print('[BalatroPilot] Auto play stopped: '..detail
                    ..(ok and saved and '' or ' (could not save last_stop.txt)'))
            end
            J.reset(b)
            b.played = false
            b.stalledActionRetries = 0
            b.menuAt = nil
            b.auto,b.loop,b.step,b.restart,b.resultAt = false,false,false,nil,nil
        end
        local function pause(status,hint,reason)
            stop(reason or status)
            clear(status,hint)
        end
        local function failed(err)
            if J.active(b) and b.auto and not b.restart then
                J.retry(b,clear,err)
                return
            end
            print('[BalatroPilot] '..tostring(err))
            b.error = true
            pause('已暂停','点「重试」重新分析，或手动操作','error: '..tostring(err))
        end
        local function active()
            return G and G.STAGES and G.STAGE == G.STAGES.RUN and G.GAME and G.GAME.round_resets
        end
        local function blocked()
            return G.SETTINGS.paused or G.OVERLAY_MENU or G.GAME.won
                or G.STATE == G.STATES.GAME_OVER
        end
        local function activateRoute(route,err)
            if recorder and route then recorder.cancel() end
            pause('加载回放')
            b.error,b.last,b.forecast,b.delta,b.blindRate,b.forecastPos=nil,nil,nil,nil,nil,nil
            b.mode,b.replay,b.route,b.routeError='route',true,route,err
        end
        local function playRoute(route,fresh)
            G.FUNCS.exit_overlay_menu()
            if fresh then
                pause('正在开局')
                b.restart={deadline=clock()+15,route=route}
                G.FUNCS.start_run(nil,{seed=route.seed,stake=route.stake,
                    deck_choice=G.P_CENTERS[route.back]})
            elseif require('balatropilot.route').matches(route,G.GAME) then
                activateRoute(route)
            end
        end
        local function openLibrary(back)
            if b.restart or (not back and blocked()) then return end
            pause('选择回放')
            local ok,err=pcall(function() require('balatropilot.library').open(playRoute,back) end)
            if not ok then failed(err) end
        end
        local function update()
            local now = clock()
            -- start_run deletes and creates the run in separate queued events.
            local restart = b.restart
            if restart then
                if now > restart.deadline then
                    if J.active(b) and b.loop and now < restart.deadline+45 then
                        b.status='等待开局'
                    else pause('开局超时') return end
                end
                if not active() or G.GAME == b.run or G.SETTINGS.paused then return end
                if J.active(b) and b.loop and not G.GAME.selected_back then return end
                b.restart = nil
            end
            if not active() or b.run ~= G.GAME then
                J.reset(b)
                b.jmEffect,b.jmWarned=nil,nil
                if active() or b.run then runNumber=runNumber+1 end
                b.recorded,b.played,b.previewAt = false,false,nil
                b.replay,b.route,b.routeError,b.usedRoute = nil,nil,nil,nil
                b.run,b.last,b.sent,b.error,b.phase = active() and G.GAME or nil,nil,nil,nil,nil
                b.forecast,b.delta,b.blindRate,b.forecastPos = nil,nil,nil,nil
                if restart and restart.route then
                    if require('balatropilot.route').matches(restart.route,G.GAME) then
                        activateRoute(restart.route)
                        b.auto,b.usedRoute=true,true
                    else
                        activateRoute(nil,'新局种子、牌组或注级不符')
                    end
                elseif restart and G.GAME.selected_back and G.GAME.selected_back.name == restart.deck
                    and G.GAME.stake == restart.stake then
                    clear('等待牌桌')
                else
                    pause('等待牌桌')
                end
                if not active() then return end
            end
            recordResult()
            local ending = b.loop and (G.GAME.won or G.STATE == G.STATES.GAME_OVER)
            if not ending and (G.GAME.won or G.STATE == G.STATES.GAME_OVER) then
                pause('已暂停','返回牌局后点「托管」',G.STATE==G.STATES.GAME_OVER and '本局失败' or '本局通关')
                return
            end
            if not ending and (G.SETTINGS.paused or G.OVERLAY_MENU) then
                b.menuAt = b.menuAt or now
                b.status,b.hint = '游戏菜单中','返回牌局后继续托管'
                return
            end
            if b.menuAt then
                local pausedFor = now-b.menuAt
                if b.sentAt then b.sentAt = b.sentAt+pausedFor end
                if b.requested then b.requested = b.requested+pausedFor end
                b.menuAt = nil
            end
            if b.error then return end
            if not ending and b.jmNext and now<b.jmNext then return end
            -- Hover hides the hand buttons. Drop pending decisions, but keep
            -- the dispatched action guard and exclude preview time from its timeout.
            if not ending and G.deck_preview then
                b.previewAt = b.previewAt or now
                clear('牌堆预览中', b.auto and '移开鼠标后自动继续' or '移开鼠标后重新分析')
                return
            end
            if b.previewAt then
                if b.sent then b.sentAt = b.sentAt + (now - b.previewAt) end
                b.previewAt = nil
            end
            if now < nextPoll then return end
            nextPoll = now + .12
            local g = G.GAME
            local center = g.selected_back and g.selected_back.effect and g.selected_back.effect.center
            if b.replay and not b.route then pause('路线未加载',b.routeError) return end
            local heartbeat = not b.replay and tonumber((fs.read(dir..'alive.txt') or ''))
            local mode = b.replay and 'route' or (fs.read(dir..'mode.txt') or ''):match('^%s*(%S+)%s*$')
            mode = modelId(mode)
            -- The service publishes its model ID only after the policy has loaded.
            if not b.replay and (not heartbeat or math.abs(os.time()-heartbeat) > heartbeatGrace
                or not mode or mode=='route' or not mode:match('^[%w_%-]+$')) then
                if b.auto and J.active(b) then
                    J.offline(b,now,clear)
                    return
                end
                b.mode,b.forecast,b.delta,b.blindRate,b.forecastPos = nil,nil,nil,nil,nil
                pause('本地回放','点「回放」浏览，或启动模型服务') return
            end
            if b.mode ~= mode then
                if b.mode then
                    pause('顾问已切换')
                    b.sent,b.jmEffect,b.jmWarned=nil,nil,nil
                end
                b.mode,b.forecast,b.delta,b.blindRate,b.forecastPos = mode,nil,nil,nil,nil
            end
            if not center and b.auto and J.active(b) then clear('等待牌组') return end
            if not center or g.challenge then pause('仅支持普通局') return end
            if J.active(b) then J.online(b,now) end
            if ending then
                clear('等待结算','F10 停止持续托管')
                local menu = G.OVERLAY_MENU
                if not menu then return end
                if not (menu:get_UIE_by_ID('from_game_over') or menu:get_UIE_by_ID('from_game_won')
                    or menu:get_UIE_by_ID('win_cta')) then
                    if J.active(b) then
                        b.resultAt=nil
                        clear('等待结算界面','关闭弹窗后继续，F10 停止')
                    else pause('已暂停') end
                    return
                end
                b.resultAt = b.resultAt or now
                if now - b.resultAt < 2 then return end
                b.resultAt = nil
                b.restart = {deadline=now+15,deck=g.selected_back.name,stake=g.stake}
                G.FUNCS.exit_overlay_menu()
                G.FUNCS.start_run(nil,{deck_choice=g.selected_back,stake=g.stake})
                return
            end
            local phase = S.phase()
            b.phase = phase
            if not phase or (J.active(b) and phase=='selecting_hand' and g.blind and g.blind.block_play) then
                clear('等待动画')
                return
            end
            local board = S.snapshot(phase)
            if J.active(b) then
                J.capture(board)
                if J.waitForEffect(b,board,S.json,now,clear) then return end
            end
            local pos = S.json(board)
            if J.active(b) then J.observe(b,pos) end
            if b.route and b.route.blocked then
                if b.route.blocked==pos then
                    b.status,b.hint='路线暂停',b.route.warning
                    return
                end
                b.route.blocked=nil
            end
            if pos == b.sent then
                if now - b.sentAt > stalledActionTimeout then
                    b.stalledActionRetries = b.stalledActionRetries or 0
                    if b.auto and b.stalledActionRetries < maxStalledActionRetries then
                        b.stalledActionRetries = b.stalledActionRetries + 1
                        b.sent,b.sentAt = nil,nil
                        b.status = '牌局未推进，重新分析 '
                            ..b.stalledActionRetries..'/'..maxStalledActionRetries
                        b.hint = '正在检查当前局面并恢复托管'
                        print('[BalatroPilot] action did not advance; reanalyzing '
                            ..b.stalledActionRetries..'/'..maxStalledActionRetries)
                    else
                        failed('action did not advance')
                    end
                end
                return
            end
            if b.sent then b.stalledActionRetries = 0 end
            b.sent = nil
            if b.position ~= pos then
                clear('观察中')
                b.position,b.since = pos,now
                return
            end
            if now-b.since < .32 then return end
            if not b.replay and not b.token then
                serial = serial+1
                b.token = session..runNumber..'-'..serial
                b.status,b.requested = '正在思考',now
                if b.jmRecheck and now>=b.jmRecheck then
                    b.jmRecheck,b.jmRejected=nil,{}
                end
                local extra=J.active(b) and ',"rejected":'..S.json(b.jmRejected) or ''
                assert(fs.write(dir..'request.json','{"token":"'..b.token..'","board":'..pos..extra..'}'))
                return
            end
            if not b.move then
                local a,err
                if b.replay then
                    a,err=require('balatropilot.route').match(b.route,board)
                    if not a then
                        if b.route.warning~=err then
                            b.route.warning=err
                            fs.write(dir..'route-mismatch.json',S.json({
                                seed=b.route.seed,previous=b.route.index or 0,reason=err,board=board}))
                        end
                        -- Keep the stable position. Clearing it here would send
                        -- the same board straight back into the observation loop.
                        stop('route mismatch')
                        b.route.blocked=pos
                        b.status,b.hint='路线暂停',err
                        return
                    end
                    b.usedRoute,b.route.warning=true,nil
                else
                    local reply=fs.read(dir..'reply.txt') or ''
                    a,err=A.parse(reply,b.token,phase)
                    if a and J.active(b) then
                        b.jmToken,b.jmAction,b.jmReply=b.token,a.kind,(reply:sub(#b.token+2):gsub('|JM|%d+|%d+$',''))
                        a.jimbo=J
                        if a.recordedLayout then a.layout=J.layout(a.recordedLayout) end
                        a.targetCard=A.entity(a)
                    elseif a and a.recordedLayout then
                        assert(b.mode=='human-imitation','stale human advisor mode')
                        local restored = require('balatropilot.route').restoreLayout(board,a.recordedLayout)
                        assert(restored,'无法还原顾问牌序')
                        a.layout = restored
                    end
                end
                if err then
                    if J.active(b) and b.auto then J.retry(b,clear,err)
                    else b.error=true pause('分析已暂停',err) end
                    return
                end
                if not a then
                    if now-b.requested > decisionTimeout then failed('decision timeout') end
                    return
                end
                if a.blindRate then
                    assert(J.active(b),'stale JimboMind forecast')
                else
                    assert((b.mode=='U33550') == (a.win~=nil),'stale advisor mode')
                end
                if a.kind=='SelectBlind' then a.target=board.blinds[g.blind_on_deck].chips end
                local described,title,detail=pcall(H.describe,a)
                if not described then
                    if not J.active(b) then error(title) end
                    J.log(b,'describe',title)
                    title,detail=a.kind,''
                end
                a.title,a.detail=title,detail
                if b.replay and (a.kind=='PlayHand' or a.kind=='Discard') then
                    a.detail=(a.layout and '复原牌序后第 ' or '从左数第 ')..table.concat(a.ids,'、')..' 张'
                end
                -- Retain the forecast across animations, never the executable move.
                if a.win and b.forecastPos ~= pos then
                    b.delta = b.forecast and a.win-b.forecast or nil
                    b.forecast,b.forecastPos,b.blindRate = a.win,pos,a.blindRate
                end
                b.move,b.shown = a,now
                return
            end
            b.elapsed = now-b.shown
            if not b.step and not (b.auto and b.elapsed >= b.delay) then return end
            local a = b.move
            -- Latch before dispatch: a delayed event or exception must never replay a buy/play.
            b.sent,b.sentAt = pos,now
            clear('执行中')
            -- These callbacks run synchronously. Only mark accepted game actions as AI.
            if recorder and not b.replay then recorder.model=b.mode end
            if J.active(b) then
                if not J.execute(b,a,A,clear,board,S.json) then return end
            else A.execute(a) end
            if recorder and recorder.model and a.kind:match('^Swap') then recorder.markModel() end
            if b.route then b.route.dispatched=b.route.index end
            if b.auto then b.played = true end
            b.last = a.title..'  '..a.detail
        end
        -- Windows may deliver the modifiers before the focus-loss event.
        local modifiers = {lalt=true,ralt=true,lgui=true,rgui=true,
            lctrl=true,rctrl=true,lshift=true,rshift=true}
        local function command(key,repeatKey,source)
            if b.auto and key=='f10' then
                if not repeatKey then
                    if J.active(b) then pause('已暂停',nil,source) else stop(source) end
                end
                return true
            end
            if key~='f6' and key~='f7' and key~='f8' and key~='f9' and key~='f10' and key~='f11' then
                return false
            end
            if not active() or G.SETTINGS.paused or G.OVERLAY_MENU then return false end
            if repeatKey then return true end
            if key=='f6' then openLibrary()
            elseif key=='f7' and not blocked() then
                pause('切换顾问')
                b.error,b.last,b.mode,b.forecast,b.delta,b.blindRate,b.forecastPos=nil,nil,nil,nil,nil,nil,nil
                b.replay,b.route,b.routeError=not b.replay,nil,nil
                if b.replay then
                    local ok,route,err=pcall(function() return require('balatropilot.route').load(G.GAME) end)
                    if ok then
                        activateRoute(route,err)
                    else
                        activateRoute(nil,'无法读取路线文件')
                        print('[BalatroPilot] route error: '..tostring(route))
                    end
                    print('[BalatroPilot] F7 '..(b.route and ('route '..b.route.seed..' / '..#b.route.rows)
                        or tostring(b.routeError)))
                end
            elseif key=='f8' then b.small=not b.small
            elseif key=='f11' then
                b.speed = b.speed%#speeds+1
                b.delay,b.shown = speeds[b.speed],clock()
            elseif not blocked() and not G.deck_preview then
                if b.route and b.route.blocked then
                    if key=='f9' then
                        b.route.blocked=nil
                        pause('重新观察')
                    end
                elseif b.jmEffect and key=='f9' then
                    b.sent,b.jmEffect,b.jmWarned=nil,nil,nil
                    pause('重新观察')
                elseif b.error then
                    b.error,b.sent = nil,nil
                    pause('重新观察')
                    if key=='f10' and J.active(b) then
                        b.auto,b.loop=true,config.continuous
                    end
                elseif key=='f9' then
                    stop(source..' single step')
                    b.step = b.move~=nil
                else
                    b.played = false
                    b.auto,b.step,b.shown = not b.auto,false,clock()
                    b.loop = b.auto and not b.replay and config.continuous
                end
            end
            return true
        end
        local oldUpdate,oldDraw,oldKey = love.update,love.draw,love.keypressed
        local function resultBar()
            return b.auto and b.loop and (G.GAME.won or G.STATE==G.STATES.GAME_OVER)
        end
        local function visible()
            return not b.noHud and active() and (resultBar() or (not G.SETTINGS.paused and not G.OVERLAY_MENU))
        end
        function love.update(dt)
            oldUpdate(dt)
            if recorder then recorder.update() end
            if not visible() or not love.window.hasFocus() then
                b.drag,b.panel,b.controls,b.pressed=nil,nil,nil,nil
            end
            local ok,err = pcall(update)
            -- Clear the origin even after a rejected move or a callback exception.
            if recorder then recorder.model=nil end
            if not ok then failed(err) end
        end
        function love.draw()
            oldDraw()
            if not visible() or (b.hudRetry and clock()<b.hudRetry) then return end
            love.graphics.push('all')
            local ok,err = pcall(H.draw,b,resultBar())
            love.graphics.pop()
            if not ok then
                if J.active(b) then
                    b.hudRetry,b.panel,b.controls,b.drag=clock()+2,nil,nil,nil
                    J.log(b,'hud',err)
                else b.noHud=true failed(err) end
            else b.hudRetry=nil end
        end
        function love.keypressed(key,scan,rep,...)
            if (not b.noHud or key=='f10') and love.window.hasFocus() and not modifiers[key]
                and not love.keyboard.isDown('lgui','rgui')
                and not (key=='tab' and love.keyboard.isDown('lalt','ralt'))
                and command(key,rep,key:upper()) then return end
            return oldKey(key,scan,rep,...)
        end
        local function mouseButtonTarget()
            local controller = G and G.CONTROLLER
            local target = controller and (controller.hovering and controller.hovering.target
                or controller.focused and controller.focused.target)
            local click = target and target.states and target.states.click
            return click and click.can and target or nil
        end
        local function predictionToggle(key,label)
            local path=dir..key..'.txt'
            return {n=G.UIT.C,config={align='cm'},nodes={create_toggle{
                label=label,ref_table=config,ref_value=key,
                callback=function(enabled)
                    if not fs.createDirectory('BalatroPilot') or not fs.write(path,enabled and '1' or '0') then
                        config[key]=not enabled
                        print('[BalatroPilot] Failed to save '..path)
                    end
                end
            }}}
        end
        local function settingsRows(back)
            G.FUNCS.bp_manage_replays=function() openLibrary(back) end
            local rows={
                {n=G.UIT.R,config={align='cm',padding=0.2},nodes={
                    {n=G.UIT.T,config={text='顾问设置',scale=0.55,colour=G.C.UI.TEXT_LIGHT}}
                }},
                create_toggle{
                    label='持续托管',ref_table=config,ref_value='continuous',
                    info={'通关或失败后自动开始下一局','沿用牌组和注级，随机生成种子','返回牌局后点「托管」或按 F10'},
                    callback=function(enabled)
                        if not fs.createDirectory('BalatroPilot')
                            or not fs.write(configFile,enabled and '1' or '0') then
                            config.continuous = not enabled
                            print('[BalatroPilot] Failed to save '..configFile)
                        end
                    end
                },
            }
            rows[#rows+1]={n=G.UIT.R,config={align='cm',padding=.1},nodes={
                predictionToggle('showWin','胜率'),predictionToggle('showBlind','过盲率')
            }}
            if active() then rows[#rows+1]=historyRows() end
            if J.active(b) then rows[#rows+1]=J.mouseToggle(config) end
            if recorder then
                rows[#rows+1]=create_toggle{
                    label='自动保存胜局',ref_table=config,ref_value='saveWins',
                    info={'从新局开始记录手动、托管和单步操作','通关后加入回放库，播放回放不会重复保存'},
                    callback=function(enabled)
                        if fs.createDirectory('BalatroPilot')
                            and fs.write(winsFile,enabled and '1' or '0') then
                            recorder.enabled=enabled
                            if not enabled then recorder.cancel() end
                        else
                            config.saveWins=not enabled
                            print('[BalatroPilot] Failed to save '..winsFile)
                        end
                    end
                }
            end
            rows[#rows+1]=UIBox_button{
                label={'管理回放'},button='bp_manage_replays',colour=G.C.BLUE,
                minw=5.2,minh=.84,scale=.42,shadow=true,focus_args={nav='wide'}
            }
            return rows
        end
        local function openSettings()
            pause('已暂停','点「托管」或按 F10 继续','打开顾问设置')
            G.SETTINGS.paused = true
            G.FUNCS.bp_advisor_settings=openSettings
            G.FUNCS.overlay_menu{definition=create_UIBox_generic_options{
                contents=settingsRows('bp_advisor_settings')
            }}
        end
        -- Lovely attaches before the optional Steamodded configuration tab is opened.
        package.loaded['balatropilot.settings']={rows=settingsRows}
        -- Balatro routes the primary touch through mousepressed. Capture the whole
        -- gesture before checking for manual takeover, even over a clickable card.
        local oldDown,oldMove,oldUp=love.mousepressed,love.mousemoved,love.mousereleased
        local function contains(r,x,y)
            return r and x>=r.x and x<r.x+r.w and y>=r.y and y<r.y+r.h
        end
        function love.mousepressed(x,y,button,...)
            -- A release can be lost when switching windows mid-gesture.
            if button==1 then b.hudClick,b.drag,b.pressed,b.jmBlockedClick=nil,nil,nil,nil end
            if button==1 and visible() and love.window.hasFocus() and contains(b.panel,x,y) then
                b.hudClick=true
                for key,r in pairs(b.controls) do
                    if contains(r,x,y) then
                        b.pressed=key
                        if key=='drag' then b.drag={x=x-r.x,y=y-r.y}
                        elseif key=='settings' then openSettings()
                        elseif not r.disabled then command(key,false,'HUD '..key:upper()) end
                        break
                    end
                end
                return
            end
            if button==1 and b.auto and love.window.hasFocus() and mouseButtonTarget() then
                if J.active(b) and not G.SETTINGS.paused and not G.OVERLAY_MENU then
                    if not config.jmMouse then b.jmBlockedClick=true return end
                    clear('手动接管')
                elseif J.active(b) and (G.SETTINGS.paused or G.OVERLAY_MENU) then
                    return oldDown(x,y,button,...)
                end
                stop('mouse clicked an active game button')
                if b.error then b.error,b.sent=nil,nil end
            end
            return oldDown(x,y,button,...)
        end
        function love.mousemoved(x,y,...)
            if b.drag then
                local w,h=love.graphics.getDimensions()
                if visible() and love.window.hasFocus() and w>0 and h>0 then
                    b.x,b.y=(x-b.drag.x)/w,(y-b.drag.y)/h
                end
                return
            end
            if not b.pressed and oldMove then return oldMove(x,y,...) end
        end
        function love.mousereleased(x,y,button,...)
            if button==1 and b.jmBlockedClick then b.jmBlockedClick=nil return end
            if button==1 and b.hudClick then b.hudClick,b.drag,b.pressed=nil,nil,nil return end
            if oldUp then return oldUp(x,y,button,...) end
        end
        -- Keyboard and gamepad input remain available without ending autoplay.
        print('[BalatroPilot] Advisor ready: '..fs.getSaveDirectory()..'/'..dir)
    end
    local ok,err = pcall(attach)
    if not ok then print('[BalatroPilot] Failed to attach: '..tostring(err)) end
end
