-- Small localization layer shared by the Lovely-only and Steamodded entry points.
-- Balatro stores the selected language in different fields across releases and
-- translation mods, so accept the common variants and default to English.
local L = {}

local translations = {
    ['AI 连接'] = 'AI connection',
    ['返回 AI 连接'] = 'Back to AI connection',
    ['本机 AI'] = 'Local AI',
    ['远程 AI'] = 'Remote AI',
    ['局域网 AI'] = 'LAN AI',
    ['请检查是否在同一局域网'] = 'Check that both devices share a network',
    ['无法启用安全连接'] = 'Secure connection unavailable',
    ['请检查游戏运行环境'] = 'Check the game runtime',
    ['在这台电脑上运行'] = 'Runs on this PC',
    ['在另一台电脑上运行'] = 'Runs on another PC',
    ['已选择'] = 'Selected',
    ['切换到本机'] = 'Use local AI',
    ['设置连接'] = 'Set up',
    ['关闭 AI'] = 'Turn off AI',
    ['AI 已关闭'] = 'AI is off',
    ['仍可正常游戏和回放'] = 'Play or watch replays as usual',
    ['选择下方的 AI 即可开启建议'] = 'Choose an AI below for advice',
    ['连接电脑上的 AI'] = 'Connect to AI on a PC',
    ['获取出牌建议，或开启自动托管'] = 'Get advice or use autoplay',
    ['正在回放'] = 'Replay in progress',
    ['回放期间不连接 AI'] = 'AI is paused during replays',
    ['结束回放后使用已选设置'] = 'Your selection applies after the replay',
    ['连接远程 AI'] = 'Connect to remote AI',
    ['打开回放库'] = 'Open replay library',
    ['回放无需联网'] = 'Replays work offline',
    ['已连接'] = 'Connected',
    ['上次响应'] = 'Last reply',
    ['网络延迟'] = 'Network delay',
    ['已重新连接'] = 'Reconnected',
    ['点「托管」继续游戏'] = 'Select Autoplay to resume',
    ['连接已断开'] = 'Connection lost',
    ['正在重新连接'] = 'Reconnecting...',
    ['托管暂停，恢复后可手动开启'] = 'Autoplay paused. Resume after reconnecting',
    ['托管暂停，正在重连'] = 'Autoplay paused. Reconnecting...',
    ['等待本机 AI'] = 'Waiting for local AI',
    ['请用脚本或启动器启动 AI'] = 'Start AI with a script or the launcher',
    ['选择模型并启动，游戏会自动连接'] = 'Start a model to connect automatically',
    ['连接码无效'] = 'Invalid code',
    ['请重新复制连接码'] = 'Copy a new connection code',
    ['选择「更换服务器」后重新粘贴'] = 'Select Change server and paste again',
    ['无法保存连接设置'] = 'Could not save connection',
    ['AI 正在使用中'] = 'AI is busy',
    ['服务器连接数已满'] = 'Server is at capacity',
    ['空闲后将自动连接'] = 'Will connect when available',
    ['无法连接服务器'] = 'Server unreachable',
    ['请检查网络和电脑上的 AI'] = 'Check the network and host PC',
    ['正在自动重试'] = 'Retrying automatically',
    ['正在连接'] = 'Connecting...',
    ['正在验证连接码'] = 'Checking connection code',
    ['请稍候'] = 'Please wait',
    ['请查看 AI 连接设置'] = 'Check AI connection settings',
    ['更换服务器'] = 'Change server',
    ['断开连接'] = 'Disconnect',
    ['在电脑上启动局域网或公网服务'] = 'Start LAN or public mode on the PC',
    ['复制电脑提供的整行连接码'] = 'Copy the full connection code',
    ['在这里粘贴，核对服务器后再连接'] = 'Paste here and check the server address',
    ['仅连接你信任的服务器'] = 'Only connect to servers you trust',
    ['粘贴连接码'] = 'Paste connection code',
    ['连接后会发送公开牌局信息'] = 'The server will receive the public board',
    ['连接码将保存在本机，断开后清除'] = 'Code saved on this device until you disconnect',
    ['请先复制连接码'] = 'Copy a connection code first',
    ['格式不正确，请复制完整连接码'] = 'Invalid format. Copy the entire code',
    ['请核对服务器'] = 'Check the server address',
    ['重新粘贴'] = 'Paste again',
    ['确认连接'] = 'Connect',
    ['自动操作'] = 'Autoplay',
    ['面板大小'] = 'Panel size',
    ['高亮手牌'] = 'Highlight hand',
    ['牌序建议'] = 'Order suggestions',
    ['手牌顺序'] = 'Hand order',
    ['小丑顺序'] = 'Joker order',
    ['重置'] = 'Reset',
    ['局内预测'] = 'Predictions',
    ['连续开局'] = 'Auto-restart',
    ['点击接管'] = 'Click to take over',
    ['点击接管仅限 JimboMind'] = 'Click takeover requires JimboMind',
    ['过盲率仅限 JimboMind'] = 'Blind odds require JimboMind',
    ['保存胜局'] = 'Save wins',
    ['回放库'] = 'Replay library',
    ['循环'] = 'Loop',
    ['后台'] = 'Background',
    ['通关'] = 'Win', ['过盲'] = 'Blind',
    ['高牌'] = 'High Card', ['对子'] = 'Pair', ['两对'] = 'Two Pair',
    ['三条'] = 'Three of a Kind', ['顺子'] = 'Straight', ['同花'] = 'Flush',
    ['葫芦'] = 'Full House', ['四条'] = 'Four of a Kind', ['同花顺'] = 'Straight Flush',
    ['皇家同花顺'] = 'Royal Flush', ['五条'] = 'Five of a Kind',
    ['同花葫芦'] = 'Flush House', ['同花五条'] = 'Flush Five',
    ['等待牌桌'] = 'Waiting for table',
    ['极速'] = 'Turbo', ['极限'] = 'Max',
    ['重试次数已用完'] = 'Retry limit reached',
    ['检查牌局后按 F9 重试'] = 'Check the board and press F9',
    ['顾问离线'] = 'Advisor offline',
    ['检查服务后按 F9 重试'] = 'Check the service and press F9',
    ['回放未保存'] = 'Replay not saved',
    ['检查磁盘后打开回放库重试'] = 'Check disk and open library to retry',
    ['回放未保存，打开回放库重试'] = 'Unsaved replay. Open library to retry',
    ['推理进程中断，重试将重新加载'] = 'Worker stopped. Retry to reload',
    ['重新加载模型'] = 'Reloading model',
    ['有对局未能保存，请检查存档目录'] = 'A run could not be saved. Check the save directory.',
    ['胜'] = 'W', ['负'] = 'L',
    ['历史记录读取失败'] = 'Could not read history',
    ['托管历史胜率'] = 'Autoplay history',
    ['全部对局'] = 'All runs',
    ['同模型、牌组和注级'] = 'Model + deck + stake',
    ['已暂停'] = 'Paused',
    ['点「重试」重新分析，或手动操作'] = 'Retry or play manually',
    ['加载回放'] = 'Loading replay',
    ['正在开局'] = 'Starting run',
    ['选择回放'] = 'Select replay',
    ['等待开局'] = 'Waiting for run',
    ['开局超时'] = 'Run start timed out',
    ['新局种子、牌组或注级不符'] = 'Run seed, deck or stake does not match',
    ['本局失败'] = 'Run lost', ['本局通关'] = 'Run won',
    ['游戏菜单中'] = 'Game menu open',
    ['返回牌局后继续托管'] = 'Return to the table to continue autoplay',
    ['牌堆预览中'] = 'Deck preview',
    ['移开鼠标后自动继续'] = 'Move cursor away to resume',
    ['移开鼠标后重新分析'] = 'Move cursor away to retry',
    ['路线未加载'] = 'Route not loaded',
    ['本地回放'] = 'Local replay',
    ['点「回放」浏览，或启动模型服务'] = 'Open replays or start a model',
    ['顾问已切换'] = 'Advisor changed',
    ['等待牌组'] = 'Waiting for deck',
    ['仅支持普通局'] = 'Standard runs only',
    ['仅支持普通局前八底注'] = 'Standard runs up to Ante 8 only',
    ['牌数尚未同步，稍后按 F9'] = 'Waiting for cards. Press F9 later',
    ['等待结算'] = 'Waiting for payout',
    ['F10 停止持续托管'] = 'F10 stops continuous autoplay',
    ['等待结算界面'] = 'Waiting for payout screen',
    ['关闭弹窗后继续，F10 停止'] = 'Close the dialog to continue. F10 stops autoplay',
    ['等待动画'] = 'Waiting for animation',
    ['路线暂停'] = 'Route paused',
    ['牌局未推进，重新分析 '] = 'The run did not advance. Analyzing again ',
    ['正在检查当前局面并恢复托管'] = 'Checking the current state and resuming autoplay',
    ['观察中'] = 'Observing',
    ['正在思考'] = 'Thinking',
    ['分析已暂停'] = 'Analysis paused',
    ['执行中'] = 'Executing',
    ['切换顾问'] = 'Changing advisor',
    ['无法读取路线文件'] = 'Could not read route file',
    ['重新观察'] = 'Observing again',
    ['顾问设置'] = 'Advisor settings',
    ['持续托管'] = 'Continuous autoplay',
    ['通关或失败后自动开始下一局'] = 'Start another run after a win or loss',
    ['沿用牌组和注级，随机生成种子'] = 'Keep the deck and stake, and generate a random seed',
    ['返回牌局后点「托管」或按 F10'] = 'Return to the table, then press Autoplay or F10',
    ['胜率'] = 'Win chance', ['过盲率'] = 'Blind clear odds',
    ['自动保存胜局'] = 'Save winning runs automatically',
    ['从新局开始记录手动、托管和单步操作'] = 'Record manual, autoplay and step actions from a new run',
    ['通关后加入回放库，播放回放不会重复保存'] = 'Add wins to the replay library. Replays are not saved again',
    ['管理回放'] = 'Manage replays',
    ['点「托管」或按 F10 继续'] = 'Press Autoplay or F10 to continue',
    ['打开顾问设置'] = 'Open advisor settings',
    ['手动接管'] = 'Manual takeover',
    ['点击游戏按钮接管 JimboMind'] = 'Click a game button to take over JimboMind',
    ['关闭后，托管时拦截游戏按钮点按'] = 'When off, game-button clicks are blocked during autoplay',
    ['点「暂停」或按 F10 后可手动操作'] = 'Press Pause or F10 before playing manually',
    ['等待顾问重连'] = 'Reconnecting',
    ['重连后重新分析，可点「暂停」'] = 'Analyze again after reconnecting. Press Pause to stop',
    ['重新分析 · '] = 'Analyzing again · ',
    ['等待有效建议，可点「暂停」'] = 'Waiting for a valid move',
    ['确认执行结果'] = 'Confirming result',
    ['等待牌局变化'] = 'Waiting for the table to change',
    ['等待操作生效'] = 'Action pending',
    ['确认未生效后点「重试」'] = 'Retry only if nothing happened',
    ['挑战盲注'] = 'Select blind', ['跳过盲注'] = 'Skip blind', ['重掷首领'] = 'Reroll boss',
    ['兑现奖励'] = 'Cash out', ['离开商店'] = 'Leave shop', ['刷新商店'] = 'Reroll shop',
    ['跳过卡包'] = 'Skip pack', ['购买'] = 'Buy', ['购买并使用'] = 'Buy and use',
    ['卖出'] = 'Sell', ['使用'] = 'Use', ['打开卡包'] = 'Open pack', ['兑换优惠券'] = 'Redeem voucher',
    ['选择'] = 'Choose', ['向左移位'] = 'Move joker left', ['向右移位'] = 'Move joker right',
    ['手牌左移'] = 'Move hand left', ['手牌右移'] = 'Move hand right',
    ['出牌'] = 'Play hand', ['弃牌'] = 'Discard',
    ['小盲注'] = 'Small blind', ['大盲注'] = 'Big blind', ['首领盲注'] = 'Boss blind',
    ['慢速'] = 'Slow', ['标准'] = 'Normal', ['快速'] = 'Fast',
    ['商店'] = 'Shop', ['选盲注'] = 'Blind select', ['结算'] = 'Payout', ['开包'] = 'Pack', ['牌桌'] = 'Table',
    ['黑桃'] = 'Spades', ['方片'] = 'Diamonds', ['梅花'] = 'Clubs', ['红桃'] = 'Hearts',
    ['背面牌'] = 'Face-down card', ['张'] = ' cards',
    ['可过关'] = ' clears', ['还差 '] = ' short', ['有背面牌，不估分'] = 'Hidden card · no estimate',
    ['刷新费用   $'] = 'Reroll cost   $', ['本轮收入   +$'] = 'Round income   +$',
    ['带着 $'] = 'Enter the next round with $', ['进入下一轮'] = 'Enter next round', ['更换首领   $10'] = 'Change boss   $10',
    ['放弃剩余选择'] = 'Skip the remaining choices',
    ['回放 '] = 'Replay ', ['人类 · 复现'] = 'Human · replay', ['人类 · 推断'] = 'Human · inference',
    ['人类'] = 'Human', ['人类模仿'] = 'Human imitation', ['星核 02'] = 'Nucleus 02', ['星核 01 末手'] = 'Nucleus 01 finish',
    ['星核 01'] = 'Nucleus 01', ['播放中'] = 'Playing',
    ['托管中'] = 'Autoplay', ['后台托管'] = 'Autoplay in background', ['离线'] = 'Offline', ['顾问'] = 'Advisor',
    ['暂停'] = 'Pause', ['回放'] = 'Replay', ['播放'] = 'Play', ['托管'] = 'Autoplay',
    ['已通关'] = 'Run won', ['本局结束'] = 'Run over', ['预测暂停 · 请重试'] = 'Prediction paused · press Retry',
    ['点'] = 'points', ['等待'] = 'Waiting', ['等待牌桌稳定'] = 'Waiting for the table',
    ['拖动标题可移动面板'] = 'Drag the title to move the panel', ['自定义路线   ·   F8 收起'] = 'Custom route   ·   F8 collapse',
    ['返回顾问'] = 'Return to advisor', ['设置'] = 'Settings', ['重试'] = 'Retry', ['单步'] = 'Step',
    ['阶段'] = 'Phase', ['底注'] = 'Ante', ['盲注'] = 'Blind', ['金额'] = 'Money', ['分数'] = 'Score',
    ['手牌'] = 'Hand', ['小丑'] = 'Jokers', ['消耗牌'] = 'Consumables', ['补充包'] = 'Boosters',
    ['优惠券'] = 'Vouchers', ['包内卡牌'] = 'Pack cards', ['局面'] = 'state',
    ['请勾选预设局并输入路线种子'] = 'Select a seeded run and enter its route seed',
    ['无法识别本局种子'] = 'Could not identify the run seed', ['路线头部无效'] = 'Invalid route header',
    ['路线种子无效'] = 'Invalid route seed', ['路线文件名无效'] = 'Invalid route filename',
    ['没有种子 '] = 'No route for seed ', ['路线种子不符'] = 'Route seed does not match',
    ['路线格式有误'] = 'Invalid route format', ['路线长度有误'] = 'Invalid route length',
    ['请核对牌组和注级 '] = 'Check the deck and stake ', ['无法唯一定位，请从开局回放'] = 'Could not locate the state uniquely. Start the replay from the beginning',
    ['路线已结束'] = 'Route finished', ['上一步尚未推进，请检查牌桌'] = 'Check the previous action',
    ['无法还原记录的牌序'] = 'Could not restore the recorded card order', ['目标手牌不匹配'] = 'Target hand does not match',
    ['路线动作无效'] = 'Invalid route action',
    ['种子回放'] = 'Seed replays', ['输入部分种子'] = 'Enter part of a seed', ['搜索'] = 'Search', ['清空'] = 'Clear', ['刷新'] = 'Refresh',
    ['当前局'] = 'Current run', ['多模型'] = 'Multiple models',
    ['还没有回放'] = 'No replays yet', ['没有匹配的种子'] = 'No matching seeds',
    ['手动或 AI 通关后可自动收录，也可导入路线'] = 'Win a run or import a route to see it here',
    ['试试更短的种子片段，或清空搜索'] = 'Try a shorter seed fragment, or clear the search',
    ['首页'] = 'First', ['上一页'] = 'Previous', ['下一页'] = 'Next', ['末页'] = 'Last',
    ['选择种子查看回放详情'] = 'Select a seed for details', ['找不到对应牌组或注级'] = 'The deck or stake could not be found',
    ['接续本局'] = 'Resume this run', ['从头回放'] = 'Replay from start', ['手动胜局'] = 'Manual win',
    ['从头回放会结束并替换当前牌局'] = 'Restarting replaces your current run',
    ['从头回放将开启预设局并替换现有进度'] = 'Starting this seed replaces your saved run',
    ['无法还原顾问牌序'] = 'Could not restore the advisor card order',
    ['返回牌局后点「托管」'] = 'Return to the table, then press Autoplay',
    ['返回列表'] = 'Back to list', ['返回设置'] = 'Back to settings', ['返回牌局'] = 'Back to table',
    ['返回'] = 'Back',

    ['无效文件'] = 'invalid files',
}

local function current_language()
    local settings = rawget(_G, 'G') and G.SETTINGS
    if not settings then return '' end
    local value = settings.language or settings.locale or settings.language_code or settings.LANGUAGE
    if type(value) == 'table' then value = value.code or value.id or value.language end
    return tostring(value or ''):lower():gsub('_', '-'):gsub('%s+', '-')
end

function L.is_chinese()
    local language = current_language()
    return language:match('^zh') ~= nil
        or language:match('chinese') ~= nil
        or language:match('中文') ~= nil
        or language:match('简体') ~= nil
end

local function translate_patterns(value)
    -- Match the currency sign literally and allow the HUD to vary its spacing.
    local income=value:match('^本轮收入%s*%+%$(%-?%d+%.?%d*)$')
    if income then return 'Round income +$'..income end
    local balance=value:match('^带着%s*%$(%-?%d+%.?%d*)%s*进入下一轮$')
    if balance then return 'Enter the next round with $'..balance end
    local fee = value:match('^刷新费用%s*%$(%-?%d+%.?%d*)$')
    if fee then return 'Reroll  $'..fee end
    local scene = value:match('^(.-)分析失败，按 F9 重试$')
    if scene then return 'Analysis failed. Press F9 to retry' end
    local action, action_detail = value:match('^(.-)  /  (.+)$')
    if action_detail then
        local count = action_detail:match('^(%d+) 张$')
        local detail=count and count..(count=='1' and ' card' or ' cards') or L.text(action_detail)
        return (action=='出牌' and 'Play' or L.text(action))..' / '..detail
    end
    local blind, target = value:match('^(.-)    目标 (%d+)$')
    if blind and translations[blind] then return L.text(blind)..'    Target '..target end
    local entity, target_count = value:match('^(.+)    目标 (%d+) 张$')
    if entity then return entity..'    Target '..target_count..' cards' end
    local seed = value:match('^回放 (.+)$')
    if seed then return 'Replay '..seed end
    local manual_win=value:match('^手动胜局  (.+)$')
    if manual_win then return 'Manual win  '..manual_win end
    local model = value:match('^AI 参与 · (.+)$')
    if model then return 'AI assisted · '..model end
    local model_name = value:match('^AI · (.+)$')
    if model_name then return 'AI · '..model_name end
    local manual = value:match('^手动 · (.+)$')
    if manual then return 'Manual · '..manual end
    local n = value:match('^注级 (%d+)$')
    if n then return 'Stake '..n end
    local step = value:match('^第 (%d+) / (%d+) 步$')
    if step then return ('Step %s / %s'):format(value:match('^第 (%d+)'), value:match('/ (%d+)')) end
    local prev = value:match('^上步  (.+)$')
    if prev then return 'Last  '..prev end
    local ignored = value:match('^已忽略 (%d+) 个无效文件$')
    if ignored then return 'Ignored '..ignored..' invalid files' end
    local records = value:match('^  (%d+) / (%d+) 条$')
    if records then
        local first, last = value:match('^  (%d+) / (%d+) 条$')
        return ('  %s / %s records'):format(first, last)
    end
    local card_label, stake, count = value:match('^(.+)    (.+)    (%d+) 步$')
    if card_label then return ('%s    %s    %s steps'):format(card_label, L.text(stake), count) end
    local replay_step = value:match('^(复原牌序后第 .+ 张)$')
    if replay_step then return replay_step:gsub('复原牌序后第 ', 'After sorting, cards '):gsub(' 张', '') end
    local hand_step = value:match('^(从左数第 .+ 张)$')
    if hand_step then return hand_step:gsub('从左数第 ', 'Cards from the left '):gsub(' 张', '') end
    local no_seed = value:match('^没有种子 (.+) 的路线$')
    if no_seed then return 'No route for seed '..no_seed end
    local check_deck = value:match('^请核对牌组和注级 (.+)$')
    if check_deck then return 'Check the deck and stake '..check_deck end
    local mismatch = value:match('^第 (%d+) 步 · (.+)不符$')
    if mismatch then
        local step, field = value:match('^第 (%d+) 步 · (.+)不符$')
        return ('Step %s · %s does not match'):format(step, L.text(field))
    end
    if value == 'F7 自定义路线   ·   F8 收起' then return 'F7 Route     F8 Collapse' end
    if value:match('^    F7 返回顾问$') then return '    F7 return to advisor' end
    local replay_current, replay_total = value:match('^第 (%d+) / (%d+) 步    F7 返回顾问$')
    if replay_current then
        return ('Step %s / %s    F7 return to advisor'):format(replay_current, replay_total)
    end
    local delay = value:match('^重新分析 · (.+) 秒$')
    if delay then return 'Analyzing again · '..delay..' seconds' end
    local retry_count = value:match('^牌局未推进，重新分析 (%d+/%d+)$')
    if retry_count then return 'The run did not advance. Analyzing again '..retry_count end
    local points = value:match('^([+-]?[%d%.]+) 点$')
    if points then return points..' pts' end
    local n, m = value:match('^预估 %+(%-?%d+)   还差 (%-?%d+)$')
    if n then return ('Estimated +%s   %s short'):format(n, m) end
    n = value:match('^预估 %+(%-?%d+)   可过关$')
    if n then return ('Estimated +%s   clears'):format(n) end
    local keep, redraw = value:match('^保留 (%d+) 张，重抽 (%d+) 张$')
    if keep then return ('Keep %s, redraw %s'):format(keep, redraw) end
    n = value:match('^目标 (%d+) 张$')
    if n then return ('Target %s cards'):format(n) end
    local recent = value:match('^最近 (%d+) 局$')
    if recent then return ('Last %s runs'):format(recent) end
    local count = value:match('^(%d+) 步$')
    if count then return count..' steps' end
    return nil
end

function L.text(value)
    if type(value) ~= 'string' or L.is_chinese() then return value end
    return translations[value] or translate_patterns(value) or value
end

setmetatable(L, {__call = function(_, value) return L.text(value) end})
return L
