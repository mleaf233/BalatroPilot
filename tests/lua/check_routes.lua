-- Validate actual route files with the same parser the game uses, without starting a game.
local root=assert(arg[1])
local names={}
for i=2,#arg do names[#names+1]=arg[i] end
love={filesystem={
    getDirectoryItems=function() return names end,
    read=function(path,size)
        local f=assert(io.open(root..'/'..path,'rb'))
        local s=f:read(size or '*a')
        f:close()
        return s
    end
}}
package.loaded['balatropilot.actions']={}
local R=dofile('mod/BalatroPilot/route.lua')
local list,invalid=R.list()
assert(invalid==0 and #list==#names and #names>0)
local total,recorded=0,0
for _,meta in ipairs(list) do
    local r=assert(R.read(meta.seed,meta.file))
    assert(#r.rows==meta.count)
    total=total+#r.rows
    if r.recorded then recorded=recorded+1 end
end
print(('BNR1 %d BNR2 %d steps %d'):format(#list-recorded,recorded,total))
