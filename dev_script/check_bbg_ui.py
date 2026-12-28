"""Exercise the loaded BBG UI scripts with Lua 5.3 and minimal UI stand-ins."""
import re
from pathlib import Path

from lupa.lua53 import LuaRuntime


UI = Path(__file__).resolve().parents[1] / "ui" / "replacements"


def source(path):
    text = (UI / path).read_text(encoding="utf-8-sig")
    return re.sub(r":\s*(?:ifunction|number|table|boolean|string)\b(?!\s*\()", "", text)


def check_routes():
    lua = LuaRuntime()
    lua.execute(source("tradesupport.lua"))
    lua.execute("""
        local trade = setmetatable({}, {__index=function()
            return function() return {0, 0, 0} end
        end})
        trade.CalculateOriginYieldsFromPotentialRoute = function() return {4, 0, 2} end
        local function getTrade()
            return {GetInternationalYieldModifier=function() return 1.5 end}
        end
        Game = {GetTradeManager=function() return trade end, GetLocalPlayer=function() return 0 end}
        Locale = {Lookup=function(k) return k end}
        local minor, owner, established, govType = true, 0, true, 1
        Players = {[0]={GetTrade=getTrade}, [1]={GetTrade=getTrade},
                   [7]={GetTrade=getTrade, IsMinor=function() return minor end}}
        GameInfo = {
            Yields={[0]={YieldType="YIELD_FOOD"}, [1]={YieldType="YIELD_PRODUCTION"},
                    [2]={YieldType="YIELD_GOLD"}},
            Modifiers={CS_AMANI_GIVES_2_FOOD_MODIFIER_BBG={}},
            Governors={GOVERNOR_THE_AMBASSADOR={Index=1}}
        }
        local gov = {GetType=function() return govType end, GetOwner=function() return owner end,
                     IsEstablished=function() return established end}
        local origin = {GetOwner=function() return 0 end, GetID=function() return 1 end,
                        GetReligion=function() return {GetMajorityReligion=function() return -1 end} end}
        local dest = {GetOwner=function() return 7 end, GetID=function() return 2 end,
                      GetAllAssignedGovernors=function() return {gov} end, GetName=function() return "CS" end}
        local function check(isDest, food, production, gold)
            local info = GetYieldsForRoute(origin, dest, isDest)
            local y = info.kYieldValues
            assert(y[1]==food and y[2]==production and y[3]==gold, table.concat(y,","))
            return info.TooltipText
        end
        assert(check(false,8,2,3):find("LOC_ROUTECHOOSER_YIELD_SOURCE_BONUSES"))
        check(true,0,0,0)
        minor=false check(false,6,0,3)
        minor=true owner=1 check(false,6,0,3)
        owner=0 established=false check(false,6,0,3)
        established=true govType=2 check(false,6,0,3)
        govType=1 GameInfo.Modifiers={} check(false,6,0,3)
    """)
    # Exercise the chooser up to SetSelected, without loading the entire Firaxis UI.
    chooser = source("compatibility/traderoutechooser.lua")
    start = chooser.index("function AddCityToDestinationStack(")
    stop = chooser.index("-- Setup city banner", start)
    lua.execute(chooser[start:stop] + "end")
    lua.execute("""
        UI = {GetColorValue=function() end}
        local selected
        m_RouteChoiceIM = {GetInstance=function() return {SelectorBrace={SetColor=function() end},
            Button={SetSelected=function(_,x) selected=x end}} end}
        local function city(player, id)
            return {GetID=function() return id end, GetOwner=function() return player end,
                    GetName=function() return "Same Name" end}
        end
        GetDestinationCity=function() return city(1,2) end
        GetOriginCity=function() return city(0,1) end
        AddCityToDestinationStack(city(1,2)) assert(selected==true)
        AddCityToDestinationStack(city(2,2)) assert(selected==false)
        AddCityToDestinationStack(city(1,3)) assert(selected==false)
        GetOriginCity=function() return nil end
        AddCityToDestinationStack(city(1,2)) assert(selected==false)
    """)


def check_rankings():
    lua = LuaRuntime()
    lua.execute("""
        Modding={IsModActive=function() return false end}
        include=function() end
        Locale={Lookup=function(key) return key end}
        g_victoryData={}
        local function player(id,team)
            return {GetID=function() return id end, GetTeam=function() return team end,
                    IsAlive=function() return true end}
        end
        Players={[0]=player(0,4), [1]=player(1,4), [2]=player(2,8)}
        PlayerManager={GetAliveMajorIDs=function() return {0,1,2} end}
        owners={0,1,2,-1,-1,-1,2}
        reads=0
        Map={GetPlotCount=function() return #owners end,GetPlotByIndex=function(i)
            reads=reads+1
            return {IsWater=function() return i==6 end,GetOwner=function() return owners[i+1] end}
        end}
        function PopulateOverallInstance(instance, victory, color)
            instance.color=color
            local data=g_victoryData[victory]
            if data then
                instance.score=(data.GetScore(Players[0])+data.GetScore(Players[1]))/2
                instance.text=data.GetText(Players[0])
            end
        end
    """)
    lua.execute(source("worldrankings_bbg.lua"))
    lua.execute("""
        local view={}
        PopulateOverallInstance(view,"VICTORY_TRADITIONAL_DOMINATION")
        assert(view.color=="DOMINATION" and view.score==2)
        assert(view.text:find("1 / 6") and reads==#owners)
        assert(Check_Progress_DominationVictory(4)==33.3)
        assert(Check_Progress_DominationVictory(4,0)==16.6)
        assert(Check_Progress_DominationVictory(4,2)==0)
        owners[4]=0
        PopulateOverallInstance(view,"VICTORY_TRADITIONAL_DOMINATION")
        assert(view.score==3 and view.text:find("2 / 6"))
        PopulateOverallInstance(view,"VICTORY_CULTURE","CULTURE")
        assert(view.color=="CULTURE")
        owners={} assert(Check_Progress_DominationVictory(4)==0)

        local noop=function() end
        local hidden, width
        local function button(n)
            return {GetSizeX=function() return n end, SetSizeX=function(_,v) n=v end}
        end
        g_ExtraTabsIM={ResetInstances=noop}
        g_TabSupportIM={ResetInstances=noop}
        UI={GetColorValueFromHexLiteral=noop}
        Controls={ExpandExtraTabs={SetHide=function(_,x) hidden=x end}}
        CreateTabs=function() return {SelectTab=noop,CenterAlignTabs=noop} end
        GameConfiguration={IsAnyMultiplayer=noop}
        Game={IsVictoryEnabled=noop}
        GameInfo={Victories=function() return ipairs({}) end}
        AddTab=function()
            if width then m_ExtraTabs={{Button=button(width)},{Button=button(15)}} end
        end
        PopulateTabs() assert(hidden)
        g_TabSupport=nil width=35
        PopulateTabs() assert(not hidden and m_ExtraTabs[2].Button:GetSizeX()==35)
    """)


if __name__ == "__main__":
    check_routes()
    check_rankings()
    print("BBG UI checks passed")
