-- Register a real module under the name Lovely supplies in the game.
local dir='mod/BalatroPilot/'
local function loadMod(name)
    local mod=dofile(dir..name..'.lua')
    if mod~=nil then package.loaded['balatropilot.'..name]=mod end
    return mod
end
return loadMod
