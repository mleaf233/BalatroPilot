-- The live advisor and its input handlers are already installed by Lovely.
local mod=SMODS.current_mod
function mod.config_tab()
    G.FUNCS.bp_mod_settings=function()
        G.FUNCS['openModUI_'..mod.id]({config={page='config'}})
    end
    return {n=G.UIT.ROOT,config={align='cm',padding=.07,colour=G.C.CLEAR},
        nodes=require('balatropilot.settings').rows('bp_mod_settings')}
end
