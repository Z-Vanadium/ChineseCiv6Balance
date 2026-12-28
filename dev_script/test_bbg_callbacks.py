"""Offline BBG gameplay callback regressions. Requires lupa with Lua 5.3."""
from pathlib import Path
import re
import unittest

from lupa.lua53 import LuaRuntime


SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
GAME = (SCRIPTS / "bbg_script.lua").read_text(encoding="utf-8-sig")
UI = (SCRIPTS / "bbg_uitogameplay.lua").read_text(encoding="utf-8-sig")


def function(source, name):
    start = source.index("function " + name + "(")
    end = source.index("\nend", start)
    return re.sub(r":\s*(?:number|object|table|string)\b", "", source[start:end+4]) + "\n"


class BBGCallbacks(unittest.TestCase):
    def test_one_per_city_uses_assigned_city(self):
        lua = LuaRuntime()
        lua.execute("""
        local limited_ui_table = {[4]="PARK", [5]="MUSEUM"}
        Players={[0]={IsMajor=function() return true end}}
        function city(owner,id)
            return {GetOwner=function() return owner end, GetID=function() return id end}
        end
        local a,b,c = city(0,1),city(0,2),city(1,1)
        CityManager={GetCityAt=function() return a end}
        local assignments={[0]=a,b,c,a,a,nil}
        local types={[0]=4,4,4,4,5,4}
        Map={GetAdjacentPlot=function(x,y,i)
            return {i=i,GetImprovementType=function() return types[i] end}
        end}
        Cities={GetPlotPurchaseCity=function(plot) return assignments[plot.i] end}
        local removed={}
        ImprovementBuilder={SetImprovementType=function(plot,kind)
            assert(kind==-1)
            table.insert(removed,plot.i)
        end}
        """ + function(GAME, "OnCityBuiltExtraUiClean") + """
        OnCityBuiltExtraUiClean(0,1,1,1)
        assert(#removed==1 and removed[1]==3)
        """)

    def test_amani_buffer_and_destination_membership(self):
        lua = LuaRuntime()
        lua.execute("""
        print=function() end
        local tBufferedParams={CSBufferedParams={}}
        local active=false
        local routes, sent, traders = {}, {}, {27,27}
        local function minor() return false end
        Players={[0]={IsTurnActive=function() return active end,CanUnreadyTurn=function() return not active end}}
        for id=21,27 do Players[id]={IsMajor=minor} end
        local city={
            GetProperty=function() return traders end,
            SetProperty=function(_,k,v) assert(k=="CS_TRADERS") traders=v end,
            GetTrade=function() return {GetOutgoingRoutes=function() return routes end} end
        }
        CityManager={GetCity=function(owner,id) if owner==0 and id==3 then return city end end}
        Amani_RecalculateCity=function() end
        PlayerOperations={}
        UI={RequestPlayerOperation=function(pid,op,arg)
            table.insert(sent,arg.iTargetPlayerID)
            OnGameplaySetCSTrader(pid,arg)
        end}
        """ + function(GAME, "OnGameplaySetCSTrader")
            + "local " + function(UI, "HasRouteToCityState")
            + function(UI, "OnTradeRouteActivityChanged")
            + function(UI, "OnLocalPlayerTurnBegin") + """
        local function update(id) OnTradeRouteActivityChanged(0,0,3,id,7) end
        for id=21,24 do update(id) end
        update(21)
        OnLocalPlayerTurnBegin()
        assert(#sent==0)
        active=true
        update(27)
        assert(#traders==0)
        routes={{DestinationCityPlayer=22},{DestinationCityPlayer=22}}
        update(22)
        table.remove(routes)
        update(22)
        OnLocalPlayerTurnBegin()
        OnLocalPlayerTurnBegin()
        assert(table.concat(sent,",")=="-27,22,22,-23,-24,-21")
        assert(#traders==1 and traders[1]==22)
        routes={}
        update(22)
        assert(#traders==0)
        -- Restore route 25 without a second activity event before the queue drains.
        active=false
        update(25)
        routes={{DestinationCityPlayer=25}}
        active=true
        OnLocalPlayerTurnBegin()
        assert(#sent==7)
        -- A lost origin city invalidates queued removals too.
        active=false
        update(26)
        CityManager.GetCity=function() return nil end
        active=true
        OnLocalPlayerTurnBegin()
        assert(#sent==7)
        """)

    def test_research_after_elimination(self):
        lua = LuaRuntime()
        lua.execute("""
        print=function() end
        Game={GetCurrentGameTurn=function() return 1 end}
        GameConfiguration={GetStartTurn=function() return 0 end}
        PlayerManager={GetAliveMajorIDs=function() return {0,2} end}
        Players={} PlayerConfigurations={}
        GameInfo={Technologies=function()
            local row={Index=0}
            return function() local r=row row=nil return r end
        end}
        local chosen={}
        for _,id in ipairs({0,2}) do
            PlayerConfigurations[id]={GetLeaderTypeName=function() return 'L' end,
                GetHandicapTypeID=function() return 1 end}
            Players[id]={GetCulture=function() return nil end,
                GetTechs=function() return {
                    GetResearchingTech=function() return -1 end,
                    GetScienceYield=function() return 1 end,
                    HasTech=function() return false end,
                    SetResearchingTech=function(_,tech) chosen[id]=tech end
                } end}
        end
        """ + function(GAME, "NoMoreStack") + """
        NoMoreStack()
        assert(chosen[0]==0 and chosen[2]==0 and chosen[1]==nil)
        """)

    def test_research_expanded_tree_and_prerequisites(self):
        lua = LuaRuntime()
        lua.execute("""
        Game={GetCurrentGameTurn=function() return 8 end}
        GameConfiguration={GetStartTurn=function() return 0 end}
        PlayerManager={GetAliveMajorIDs=function() return {2} end}
        PlayerConfigurations={[2]={GetLeaderTypeName=function() return 'L' end,
            GetHandicapTypeID=function() return 1 end}}
        local function rows()
            local i=0
            local ids={0,1,79}
            return function()
                i=i+1
                if ids[i] then return {Index=ids[i]} end
            end
        end
        GameInfo={Technologies=rows,Civics=rows}
        local done={[1]=true}
        local function has(_,k) return done[k] end
        local function can(_,k) return k~=0 end
        local function idle() return -1 end
        local function yield() return 1 end
        local picks={}
        local function pick(_,k) table.insert(picks,k) end
        Players={[2]={
            GetCulture=function() return {GetProgressingCivic=idle,GetCultureYield=yield,
                HasCivic=has,CanProgress=can,SetProgressingCivic=pick} end,
            GetTechs=function() return {GetResearchingTech=idle,GetScienceYield=yield,
                HasTech=has,CanResearch=can,SetResearchingTech=pick} end
        }}
        """ + function(GAME, "NoMoreStack") + """
        NoMoreStack()
        assert(table.concat(picks,",")=="79,79")
        done[79]=true
        NoMoreStack()
        assert(#picks==2)
        done[0]=true
        NoMoreStack()
        assert(#picks==2)
        """)

    def test_gilgamesh_player_id_can_match_attacking_unit_id(self):
        lua = LuaRuntime()
        lua.execute("""
        iTrait_GilgameshXPRange=5
        NO_UNIT=-1 NO_DISTRICT=-1
        local received=0
        local unit={GetX=function() return 0 end,GetY=function() return 1 end}
        local units={FindID=function() return unit end,Members=function() return ipairs({unit}) end}
        PlayerManager={GetAliveMajorIDs=function() return {0,1,2} end}
        PlayerConfigurations={} Players={}
        for id=0,2 do
            PlayerConfigurations[id]={GetLeaderTypeName=function()
                return id==2 and "LEADER_GILGAMESH" or "L"
            end}
            Players[id]={GetReligion=function() end, GetUnits=function() return units end,
                GetDiplomacy=function() return {
                    HasAllied=function(_,pid) return id==0 and pid==2 end,
                    IsAtWarWith=function(_,pid) return id==2 and pid==1 end
                } end}
        end
        Map={GetPlot=function() return {GetIndex=function() return 0 end} end,
            GetPlotDistance=function() return 1 end}
        ApplyGilgameshTrait_XP=function(id) assert(id==2) received=received+1 end
        """ + function(GAME, "OnGilgaCombatOccurred") + """
        OnGilgaCombatOccurred(0,2,1,3,-1,-1)
        assert(received==1)
        """)


if __name__ == "__main__":
    unittest.main()
