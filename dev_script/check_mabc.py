"""Check Qin district bonuses on conquest using the registered MABC Lua and CCB SQL."""
from pathlib import Path
import re
import sqlite3
from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8-sig")


db = sqlite3.connect(":memory:")
db.row_factory = sqlite3.Row
db.executescript(read("MABC/NEW_ADJACENCY_BONUS_BY_RUIVO_CORE_TABLE.sql"))
db.execute(re.search(r"INSERT INTO Ruivo_New_Adjacency\s+.*?;", read("sql/Base/China.sql"), re.S)[0])
rows = [dict(row) for row in db.execute("SELECT * FROM Ruivo_New_Adjacency")]
assert len(rows) == 6
db.close()

lua = LuaRuntime()
lua.globals().rows = lua.table_from(rows, recursive=True)
lua.execute("""
local function hook()
    local handlers={}
    return {Add=function(f) table.insert(handlers,f) end,
        run=function(...) for _,f in ipairs(handlers) do f(...) end end}
end
Events={LoadGameViewStateDone=hook(),PlayerTurnActivated=hook(),
    RandomEventOccurred=hook(),DistrictBuildProgressChanged=hook()}
GameEvents={CityConquered=hook(),RuivoADJBonusSetProperty=hook()}
local function iterator(t)
    return function()
        local i=0
        return function() i=i+1 return t[i] end
    end
end
GameInfo={Ruivo_BinaryList={[0]={Num=1},{Num=2},{Num=4}},
    LeaderTraits=iterator({{LeaderType="QIN",TraitType="FIRST_EMPEROR_TRAIT"}}),
    Ruivo_New_Adjacency=iterator(rows)}
local districts={}
for i,row in ipairs(rows) do
    districts[i]={Index=i,DistrictType=row.DistrictType}
    if i%2==0 then row.DistrictModifiers=false end -- accept both booleans and SQLite integers
end
GameInfo.Districts=setmetatable(districts,{__call=iterator(districts)})
setmetatable(GameInfo,{__index=function() return iterator({}) end})
function include(name) assert(name=="RUIVO_STAT_MODULE_GP.lua") end
local function config(leader)
    return {GetCivilizationTypeName=function() return "CIV" end,
            GetLeaderTypeName=function() return leader end}
end
PlayerConfigurations={[0]=config("QIN"),[1]=config("OTHER")}
owner=0
writes=0
plot={GetX=function() return 2 end,GetY=function() return 1 end,
    GetProperty=function(t,k) return t[k] end,
    SetProperty=function(t,k,v) writes=writes+1 t[k]=v end}
local wonder={GetWonderType=function() return 42 end, IsWonderComplete=function() return true end}
Map={GetPlot=function() return plot end,GetAdjacentPlot=function(x,y,d) if d<3 then return wonder end end}
local district={IsComplete=function() return true end,GetOwner=function() return owner end,
    GetType=function() return current end,GetX=plot.GetX,GetY=plot.GetY}
local city={GetDistricts=function() return {GetNumDistricts=function() return 1 end,
    GetDistrictByIndex=function() return district end} end}
local player={GetCities=function() return {Members=function() return ipairs({city}) end} end}
Players={[0]=player,[1]=player}
Cities={GetPlotPurchaseCity=function() return city end}
CityManager={GetCity=function() if not delayed then return city end end}
""")
for name in ("RUIVO_STAT_MODULE_GP", "NEW_ADJACENCY_BONUS_BY_RUIVO_GP"):
    lua.execute(re.sub(r":(?:number|table|string|boolean)\b", "", read("MABC/" + name + ".lua")))

lua.execute("""
Events.LoadGameViewStateDone.run()
local turn=Events.PlayerTurnActivated.run
for i,row in ipairs(rows) do
    local id=row.ID
    current=i
    local entries=Ruivo_Adjacency_Cache.byDistrict[row.DistrictType]
    table.insert(entries,{ID="OTHER", TraitType="FIRST_EMPEROR_TRAIT",
        AdjacencyType="FROM_UI_SEA_LEVEL", ModifierOwner="DistrictModifiers",YieldChange=1})
    plot.OTHER_TOTAL,plot.OTHER_1=1,1
    local function check(n)
        assert(plot[id.."_TOTAL"]==n and plot[id.."_ACTUAL_AMOUNT"]==n,id)
        assert(plot[id.."_1"]==n%2 and plot[id.."_2"]==math.floor(n/2) and plot[id.."_4"]==0,id)
    end
    owner=0
    turn(0,true)
    check(3)
    owner=1
    GameEvents.CityConquered.run(1,0,42)
    check(0)
    local before=writes
    turn(1,true)
    assert(before==writes,"repeated refresh wrote properties")
    owner=0
    GameEvents.CityConquered.run(0,1,42)
    check(3)
    owner=1
    delayed=true
    GameEvents.CityConquered.run(1,0,42)
    delayed=false
    turn(1,true)
    check(0)
    assert(plot.OTHER_TOTAL==1 and plot.OTHER_1==1)
end
""")
print("MABC Qin conquest, repeated refresh, recapture and delayed city lookup passed")
