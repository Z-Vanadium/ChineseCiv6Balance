"""Offline checks for BBG Expanded callbacks. Run using Python with lupa."""
from pathlib import Path
from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1] / "lua/BBG_Expanded"


def load(name, setup, checks):
    lua = LuaRuntime()
    lua.execute(setup)
    lua.execute((ROOT / name).read_text(encoding="utf-8-sig"))
    lua.execute(checks)


load("Malaysia.lua", """
PlayerManager={GetWasEverAliveIDs=function() return {0} end}
PlayerConfigurations={[0]={GetLeaderTypeName=function() return 'L' end}}
GameInfo={Notifications={NOTIFICATION_CITYSTATE_QUEST_COMPLETED={Hash=99}},
 LeaderTraits=function() return ipairsRows end}
function ipairsRows(_,last)
 if not last then return {LeaderType='L',TraitType='TRAIT_CIVILIZATION_CVS_MALAYSIA_UA'} end
end
Events={NotificationAdded={Add=function(f) notify=f end}}
Game={GetCurrentGameTurn=function() return 5 end}
local props={}
count=0
Players={[0]={GetProperty=function(_,k) return props[k] end,
 SetProperty=function(_,k,v) props[k]=v end,
 GetInfluence=function() return {GiveFreeTokenToPlayer=function(_,id)
 assert(id==9) count=count+1 end} end},
 [9]={IsMajor=function() return false end,GetInfluence=function()
 return {GetSuzerain=function() return suz end} end}}
NotificationManager={Find=function() return {GetType=function() return kind end,
 GetTarget=function() return 9,0 end} end}
""", """
suz=1 kind=5 notify(0,1)
kind=99 suz=-1 notify(0,2)
suz=0 notify(0,3)
suz=1 notify(1,4)
assert(count==0)
notify(0,5) notify(0,5)
assert(count==1)
notify(0,6) assert(count==2)
""")

load("Thule.lua", """
include=function() end
GameInfo={Improvements={IMPROVEMENT_LIME_THULE_WHALESPERM={Index=8}},
 Resources={RESOURCE_WHALES={Index=7}}}
Events={ImprovementAddedToMap={Add=function(f) spawn=f end}}
plot={} Map={GetPlot=function() return plot end}
Cities={GetPlotPurchaseCity=function(p) assert(p==plot) return city end}
removed=0 whales=0
ImprovementBuilder={SetImprovementType=function() removed=removed+1 end}
ResourceBuilder={SetResourceType=function(p,id,n)
 assert(p==plot and id==7 and n==1) whales=whales+1 end}
""", """
spawn(0,0,9) assert(removed==0)
spawn(0,0,8) assert(removed==1 and whales==0)
pop=1 city={GetPopulation=function() return pop end,
 ChangePopulation=function(_,n) pop=pop+n end}
spawn(0,0,8) assert(pop==1 and whales==0)
pop=2 spawn(0,0,8) assert(pop==1 and whales==1 and removed==3)
""")
print("Expanded quest and whale callbacks passed")
