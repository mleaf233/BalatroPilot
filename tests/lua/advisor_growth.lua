-- The forecast is a hypothetical purchase, independent of the executable action.
package.loaded['balatropilot.snapshot']={}
local A=dofile('mod/BalatroPilot/actions.lua')
G={shop_jokers={cards={{}}}}
local reply='12-2|NextRound|0|-|-|-|G26|j_square|8|400000|235600|403850|282|375'
local move=assert(A.parse(reply,'12-2','shop'))
assert(move.kind=='NextRound' and not move.win and move.growth.key=='j_square')
assert(move.growth.remaining==8 and move.growth.goal==400000)
assert(move.growth.before==235600 and move.growth.after==403850)
assert(move.growth.p==28.2 and move.growth.q==37.5)
assert(not A.parse(reply,'12-1','shop'))
assert(not pcall(A.parse,reply:gsub('375$','1010'),'12-2','shop'))
assert(A.parse('12-3|BuyCard|1|-|-|-|V4|902','12-3','shop').win==902)
assert(not A.parse('12-4|BuyCard|1|-|-|-','12-4','shop').growth)
