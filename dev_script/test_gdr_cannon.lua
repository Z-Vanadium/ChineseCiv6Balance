-- 2026-12-22 离线回归，在主仓根目录执行 lua dev_script/test_gdr_cannon.lua。
-- 重点复现旧版漏报：没有 UnitOperationStarted 和完整战报，仅有六参数交战事件。
local function event()
    local handler
    return setmetatable({Add=function(f) handler=f end, Remove=function(f) assert(f==handler) handler=nil end},
        {__call=function(_,...) if handler then return handler(...) end end})
end
local turn, me = 105, 0
local chargeKey, breachKey = "ABILITY_CCB_GDR_CHARGED", "ABILITY_CCB_GDR_BREACHED"
Game = {GetCurrentGameTurn=function() return turn end, GetLocalPlayer=function() return me end}
GameInfo = {
    Units={UNIT_GIANT_DEATH_ROBOT={Index=1}}, Projects={PROJECT_CCB_PARTICLE_CANNON={Index=2}},
    UnitAbilities={[chargeKey]={},[breachKey]={}},
    UnitOperations={UNITOPERATION_RANGE_ATTACK={Hash=555,Index=33}},
}
GameEvents = {CCB_Command_GdrCharge=event(),OnGameTurnStarted=event(),OnCombatOccurred=event()}
Events = {UnitOperationStarted=event(),UnitOperationsCleared=event(),LoadGameViewStateDone=event(),
    LocalPlayerChanged=event(),LocalPlayerTurnBegin=event(),LocalPlayerTurnEnd=event()}
Map = {GetPlotDistance=function(x,y,tx,ty) return math.abs(x-tx) end}
Players = {}
PlayerManager = {GetAliveIDs=function() return {0,1} end}
for pid=0,1 do
    local p={units={},paid=0}
    Players[pid]=p
    function p:GetUnits() return self end
    function p:GetProperty(key) assert(key=="CCB_PARTICLE_CANNON_PAID") return self.paid end
    function p:FindID(id) return self.units[id] end
    function p:Members() return pairs(self.units) end
    for id=1,3 do
        local u={pid=pid,id=id,x=2*pid,hp=100,moves=4,kind=id==3 and 2 or 1,props={},abilities={}}
        function u:GetOwner() return self.pid end
        function u:GetID() return self.id end
        function u:GetType() return self.kind end
        function u:GetUnitType() return self.kind end
        function u:GetX() return self.x end
        function u:GetY() return 3 end
        function u:GetMovesRemaining() return self.moves end
        function u:ChangeMovesRemaining(n) self.moves=self.moves+n end
        function u:SetProperty(k,v) self.props[k]=v end
        function u:GetProperty(k) return self.props[k] end
        function u:GetAbility() return self end
        function u:GetAbilityCount(k) return self.abilities[k] or 0 end
        function u:ChangeAbilityCount(k,v) self.abilities[k]=self:GetAbilityCount(k)+v end
        function u:IsDelayedDeath() return self.hp==0 end
        p.units[id]=u
    end
end
local a,a2,b=Players[0].units[1],Players[0].units[2],Players[1].units[1]
local function advance()
    turn=turn+1
    a.moves,a2.moves=4,4
    GameEvents.OnGameTurnStarted(turn)
    Events.LocalPlayerTurnBegin()
end
local cmd,combat=GameEvents.CCB_Command_GdrCharge,GameEvents.OnCombatOccurred
dofile("scripts/ccb_gdr_cannon.lua")

-- 实际 UI 模块搭配只读替身，验证确认消息仅在本地播放、热座隔离与读档重建。
local sounds,texts,visible,update,shutdown,lastX=0,{},0
ExposedMembers,Controls,ContextPtr={},{Markers={}},{SetHide=function() end}
local mounted=false
function ContextPtr:LookUpControl(k) assert(k=="/InGame/WorldViewControls") return {} end
function Controls.Markers:ChangeParent(w) mounted=true end
function Controls.Markers:SetHide(v) mounted=not v end
function ContextPtr:SetUpdate(f) update=f end
function ContextPtr:SetShutdown(f) shutdown=f end
function include(name) assert(name=="InstanceManager") end
InstanceManager={new=function(self) return self end}
function InstanceManager:ResetInstances() visible=0 end
function InstanceManager:GetInstance() visible=visible+1 return {Anchor={SetWorldPositionVal=function(_,x) lastX=x end}} end
function InstanceManager:ReleaseInstance() visible=visible-1 end
UnitManager={GetUnit=function(pid,id) return Players[pid].units[id] end}
EventSubTypes={PLOT=1}
Locale={Lookup=function(s) return s end}
PlayersVisibility={[0]={IsVisible=function() return true end}}
local switch
UI={GridToWorld=function(x,y) return x,y,0 end,
    AddWorldViewText=function(kind,text,x,y) assert(kind==1 and y==3) table.insert(texts,text) end,
    SetSoundSwitchValue=function(group,value) switch=group.."/"..value end,
    PlaySound=function(s) assert(s=="Unit_Selected" and switch=="Unit/GiantDeathRobot") sounds=sounds+1 end}
dofile("ui/ccb_gdr_feedback.lua")
Events.LoadGameViewStateDone()
cmd(0,1)
Players[0].paid=1
cmd(0,1)
a.abilities.ABILITY_CCB_GDR_CANNON=1
a2.abilities.ABILITY_CCB_GDR_CANNON=1
a.moves=2
cmd(0,1)
update(1)
assert(sounds==0 and #texts==0 and visible==0)
a.moves=3
cmd(0,1) cmd(0,1)
update(1)
assert(a.moves==0 and sounds==1 and texts[1]=="LOC_CCB_GDR_CHARGED_FLOAT" and visible==1)
combat(0,1,1,1,-1,-1)
assert(a.props.CCB_GDR_CHARGED==1 and not b.props.CCB_GDR_BREACHED_TURN)
a.x=4 update(0.21) assert(mounted and lastX==4) a.x=0
me=1 Events.LocalPlayerChanged() update(1) assert(visible==0)
me=0 Events.LocalPlayerChanged() update(1) assert(visible==1 and sounds==1)
cmd(0,2)
update(1) assert(sounds==2 and visible==2)
advance()
assert(a.abilities[chargeKey]==1)
combat(1,1,0,1,-1,-1) -- 挨打
combat(0,1,1,-1,-1,3) -- 攻城
b.x=1
combat(0,1,1,1,-1,-1) -- 邻格，没有证据不能猜成远射
assert(a.abilities[chargeKey]==1 and not b.props.CCB_GDR_BREACHED_TURN)
b.x=2
combat(0,1,1,1,-1,-1) -- 隔格，无操作事件
combat(0,1,1,1,-1,-1) -- 重复战报
combat(0,2,1,1,-1,-1) -- 再次命中，不叠加
update(1)
assert(visible==0 and sounds==2 and #texts==3 and texts[3]=="LOC_CCB_GDR_BREACHED_FLOAT")
assert(a.abilities[chargeKey]==0 and a2.abilities[chargeKey]==0)
assert(b.props.CCB_GDR_BREACHED_TURN==turn and b.abilities[breachKey]==1)
Events.LoadGameViewStateDone() update(1)
assert(b.abilities[breachKey]==1 and sounds==2)
advance()
assert(not b.props.CCB_GDR_BREACHED_TURN and b.abilities[breachKey]==0)
b.x=1
for _,code in ipairs({33,555}) do
    cmd(0,1) advance()
    Events.UnitOperationStarted(0,1,code) Events.UnitOperationsCleared(0,1)
    combat(0,1,1,1,-1,-1) assert(a.abilities[chargeKey]==1)
    Events.UnitOperationStarted(0,1,code) combat(0,1,1,1,-1,-1)
    assert(b.abilities[breachKey]==1 and a.abilities[chargeKey]==0)
    advance()
end
cmd(0,1) advance() b.hp=0 b.x=2
combat(0,1,1,1,-1,-1)
assert(b.abilities[breachKey]==0 and a.abilities[chargeKey]==0)
cmd(0,1) advance() combat(0,1,1,3,-1,-1)
assert(a.abilities[chargeKey]==0 and not Players[1].units[3].abilities[breachKey])
cmd(0,1) advance() advance()
assert(a.abilities[chargeKey]==0 and not a.props.CCB_GDR_CHARGED)
update(1)
local before=#texts
ExposedMembers.CCB_GdrFeedback("charge",1,1,2,3)
PlayersVisibility[0].IsVisible=function() return false end
ExposedMembers.CCB_GdrFeedback("breach",1,1,2,3,0)
update(1)
assert(#texts==before and visible==0)
shutdown()
assert(not mounted and not ExposedMembers.CCB_GdrFeedback)
print("P32 v2: six-argument gameplay and local UI passed")
