-- Run from the mod root with Lua 5.3: lua dev_script/test_quest_commit.lua
local function source(path)
    local f = assert(io.open(path, "r"))
    local s = f:read("*a")
    f:close()
    return (s:gsub(":%s*table%f[%W]", ""):gsub(":%s*number%f[%W]", ""):gsub(":%s*string%f[%W]", ""))
end

function include(name)
    local path = (name == "CCB_CS_Rules.lua" and "scripts/" or "ui/quests/") .. name
    assert(load(source(path), "@" .. path))()
end

local function events()
    return setmetatable({}, {__index=function(t, key)
        local event = {}
        event.Add = function(f) event.fire = f end
        t[key] = event
        return event
    end})
end
Events, GameEvents, ExposedMembers = events(), events(), {}
GameConfiguration = {GetGameSpeedType=function() return 1 end}
GameInfo = {
    GameSpeeds={}, Technologies={[47]={Index=47}}, Civics={[48]={Index=48}},
    Quests={
        [1]={Index=1,QuestType='QUEST_SEND_TRADE_ROUTE'},
        [2]={Index=2,QuestType='QUEST_TRIGGER_TECH_BOOST'},
        [3]={Index=3,QuestType='QUEST_TRIGGER_CIVIC_BOOST'},
    },
}
GlobalParameters = {}
local properties = {CQR_SAMPLES={[2]={{QuestIndex=1},{QuestIndex=2,Param2=47}}}}
local favor, paymentFails, known, boosted = 0, false, false, false
local dip = {
    IsAtWarWith=function() return false end,
    ChangeFavor=function(_, amount)
        if paymentFails then return false end
        favor = favor + amount
    end,
}
local research = {
    HasTech=function() return known end, HasCivic=function() return known end,
    HasBoostBeenTriggered=function() return boosted end,
}
local player = {
    GetProperty=function(_,key) return properties[key] end,
    SetProperty=function(_,key,value) properties[key]=value end,
    GetDiplomacy=function() return dip end,
    GetTechs=function() return research end, GetCulture=function() return research end,
}
Players = {[0]=player,[2]={
    GetInfluence=function() return {GetSuzerain=function() return 0 end} end,
    GetCities=function() return {GetCapitalCity=function() return {} end} end,
}}
PlayerManager = {GetAliveMajorIDs=function() return {0} end,GetAliveMinorIDs=function() return {2} end}
local active, cancelFails, assignmentFails
local qm = {
    GetActiveQuests=function() return {active} end,
    CancelQuest=function(_,id)
        assert(id==active.ID)
        if cancelFails then return false end
        active=nil
    end,
    SetNewQuest=function(_,id,cs,idx,param)
        assert(id==0 and cs==2)
        if assignmentFails and idx==2 then error("assignment failure fixture") end
        active={Type=idx,ID=15,PrimaryParameter=param}
    end,
}
Game = {
    GetQuestsManager=function() return qm end, GetCurrentGameTurn=function() return 7 end,
    GetLocalPlayer=function() return 0 end, GetEras=function() return {GetCurrentEra=function() return 2 end} end,
}
dofile("scripts/ccb_cs_quests.lua")
Events.LoadGameViewStateDone.fire()
local key = CQR.ReplyKey(0)
local args = {CityStateID=2,Turn=7,WorldEra=2,ActiveKey="NONE",SlotIndex=2,OfferKey="2:47",Token=0}
local function choose(success)
    args.Token=args.Token+1
    GameEvents.CCB_CQRChooseQuest.fire(0,args)
    assert(ExposedMembers[key].Token==args.Token and ExposedMembers[key].Success==success)
end
choose(false) -- unknown balance
ExposedMembers.CCB_CS_ReadFavor=function(id) assert(id==0) return favor end
choose(false) -- insufficient
favor=75
paymentFails=true
choose(false)
local reroll={CityStateID=2,Turn=7,WorldEra=2,ActiveKey='NONE',SlotIndex=1,OldKey='1:-1',
    Replacement={QuestIndex=3,Param2=48},Token=10}
GameEvents.CCB_CQRReroll.fire(0,reroll)
assert(not ExposedMembers[key].Success and not properties.CQR_REROLLED_COUNT)
paymentFails=false
known=true
choose(false)
known=false
boosted=true
choose(false)
GameEvents.CCB_CQRReroll.fire(0,reroll)
assert(not ExposedMembers[key].Success and not properties.CQR_REROLLED_COUNT)
assert(not active and not properties.CQR_CHOOSE_COUNT and favor==75)
boosted=false
GameEvents.CCB_CQRReroll.fire(0,reroll)
assert(ExposedMembers[key].Success and properties.CQR_REROLLED_COUNT[2][1]==1 and favor==69)
GameEvents.CCB_CQRReroll.fire(0,reroll)
assert(not ExposedMembers[key].Success and favor==69)
active={Type=3,ID=14,PrimaryParameter=48}
args.ActiveKey='3:48'
cancelFails=true
choose(false)
assert(favor==69 and active.ID==14)
cancelFails=false
assignmentFails=true
choose(false)
assert(favor==69 and active.Type==3 and active.PrimaryParameter==48 and not properties.CQR_CHOOSE_COUNT)
assignmentFails=false
-- Simulate a different peer processing player 0's request. The UI bridge must
-- query the issuer, and ChangeFavor normally succeeds without returning a value.
Game.GetLocalPlayer=function() return 9 end
local queried
ExposedMembers.CCB_CS_ReadFavor=function(id) queried=id return id==0 and favor or 0 end
choose(true)
assert(queried==0 and favor==54 and active.Type==2 and active.PrimaryParameter==47 and properties.CQR_CHOOSE_COUNT[2]==1)
Game.GetLocalPlayer=function() return 0 end
choose(false)
assert(favor==54)

-- Run the panel's actual dispatch and receipt functions without Civ6 controls.
local ui=source("ui/quests/NegotiableCityStateQuests.lua")
assert(load(ui))
local part=assert(ui:match("(local pendingAction.-)local function CanSubmit"))
local send, poll, pending=assert(load(part .. "return SendQuestAction, PollQuestReply, function() return pendingAction end"))()
local sent, sound, refreshed
Controls={ConfirmButton={SetDisabled=function() end}}
ContextPtr={IsHidden=function()return false end}
PlayerOperations={}
m_SelectedCityStateID=2
m_ChooseSession={CityStateID=2,Turn=7,WorldEra=2,ActiveKey="NONE"}
UI={RequestPlayerOperation=function(_,_,a) sent=a end,PlaySound=function(s) sound=s end}
function Refresh() refreshed=true end
send("CCB_CQRChooseQuest",{})
poll()
assert(sent and not refreshed and not sound)
ExposedMembers[key]={CityStateID=2,Turn=7,Token=sent.Token,Success=false}
poll()
assert(refreshed and sound=="Confirm_Error")
send("CCB_CQRChooseQuest",{})
ExposedMembers[key]={CityStateID=2,Turn=7,Token=sent.Token,Success=true}
poll()
assert(sound=="ALERT_POSITIVE")
send("CCB_CQRReroll",{})
for frame=1,300 do poll() end
assert(sound=="Confirm_Error")

-- A city 2 reply cannot overwrite city 3's selection, even on rejection or timeout.
local unlocked
function ApplyQuestCardSelection()
    assert(not pending() and m_ChooseSession.SelectedSlotIndex==4)
    unlocked=true
end
for _,result in ipairs({"success","rejected","timeout"}) do
    m_SelectedCityStateID=2
    m_ChooseSession.CityStateID=2
    send("CCB_CQRReroll",{})
    m_SelectedCityStateID=3
    m_ChooseSession.CityStateID=3
    m_ChooseSession.SelectedSlotIndex=4
    sound, refreshed, unlocked=nil,false,false
    if result~="timeout" then
        ExposedMembers[key]={CityStateID=2,Turn=7,Token=sent.Token,Success=result=="success"}
    end
    for frame=1,300 do poll() end
    assert(not pending() and unlocked and not refreshed and not sound and m_ChooseSession.SelectedSlotIndex==4)
end

assert(load(assert(ui:match("function RefreshListOnly%(%)%s+.-\nend"))))()
cityStateListIM={ResetInstances=function() end}
Controls.CityStateListStack={CalculateSize=function() end}
function UpdateFilterOptionCounts() end
function ClearDetailPanel() m_SelectedCityStateID=nil end
function GetFilteredCityStates() return {{playerID=3}} end
function PopulateListRow(cs) m_ListInstances[cs.playerID]={} end
m_SelectedCityStateID=2
RefreshListOnly()
assert(not m_SelectedCityStateID)
m_SelectedCityStateID=3
RefreshListOnly()
assert(m_SelectedCityStateID==3)
print("PASS quest issuer balance, charge, stale boost, refund, restore, duplicate, cross-city receipts and filters")
