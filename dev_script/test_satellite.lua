-- Lua 5.3 offline harness. Two independent human players, 40x24 cylindrical grid.
local function bus()
    return setmetatable({}, {__index=function(t,name)
        local fns={}
        local ev=setmetatable({
            Add=function(fn) fns[fn]=true end,
            Remove=function(fn) fns[fn]=nil end
        }, {__call=function(_,...)
            for f in pairs(fns) do f(...) end
        end})
        t[name]=ev
        return ev
    end})
end
function include(f) if f=="CCB_SatelliteRules.lua" then assert(load(rules))() end end
local function obj(items)
    function items:FindID(i) return self[i] end
    function items:Members() return ipairs(self) end
    return items
end
local n,turn,localID=40,100,0
local function dist(x,y,a,b)
    local dr=y-b
    local dq=x-a-math.floor(y/2)+math.floor(b/2)
    local function len(q) return math.max(math.abs(dr),math.abs(q),math.abs(q+dr)) end
    return math.min(len(dq-n),len(dq),len(dq+n))
end
local function no() return false end
local function yes() return true end
local function zero() return 0 end
local function nothing() end
local function plot(x,y)
    if y<0 or y>=24 then return end
    x=x%n
    return {GetX=function() return x end,GetY=function() return y end,GetIndex=function() return y*n+x end,
        IsCity=no,IsWater=no,IsMountain=no,IsHills=no,GetOwner=zero,GetTerrainType=zero,GetContinentType=zero}
end
local function idx(x,y) return plot(x,y):GetIndex() end
Map={GetPlot=plot,GetPlotDistance=dist,GetGridSize=function() return n,24 end,
     GetPlotByIndex=function(i) return plot(i%n,math.floor(i/n)) end,GetPlotCount=function() return n*24 end,
     GetPlotXYWithRangeCheck=function(x,y,dx,dy,r) if dist(x,y,x+dx,y+dy)<=r then return plot(x+dx,y+dy) end end}
Game={GetCurrentGameTurn=function() return turn end,GetLocalPlayer=function() return localID end}
Players={}; PlayersVisibility={}
local launch,move="PROJECT_CCB_MILITARY_RECON","PROJECT_CCB_SATELLITE_REORBIT"
GameInfo={Projects={},Terrains={[0]={Name="plains"}},Continents={[0]={Description="area"}},
    Units={{Combat=10,RangedCombat=0,Bombard=0},{Combat=0,RangedCombat=0,Bombard=0}}}
for i,t in ipairs({launch,move,"PROJECT_LAUNCH_EARTH_SATELLITE"}) do
    local row={Index=i,Hash=i+777,ProjectType=t}
    GameInfo.Projects[t]=row; GameInfo.Projects[i]=row
end
local queue={head=0,GetProjectCost=function() return 200 end,
    GetCurrentProductionTypeHash=function(self) return self.head end,GetSize=function(self) return #self+1 end,
    GetAt=function(self,i) return self[i] end}
local function city(id,i)
    local c=plot(3+i,4)
    c.GetID=function() return i end
    c.GetOwner=function() return id end
    c.GetName=function() return "Base "..i end
    c.GetBuildQueue=function() return queue end
    return c
end
local function unit(t,x,y)
    local u={t=t,x=x,y=y,buff=0}
    function u:GetAbility() return self end
    function u:GetX() return self.x end
    function u:GetY() return self.y end
    function u:GetType() return self.t end
    function u:GetAbilityCount(k) return self.buff end
    function u:ChangeAbilityCount(k,d) self.buff=self.buff+d end
    return u
end
for id=0,1 do
    local p={id=id,cities=obj({city(id,1),city(id,2),city(id,3)}),
        units=obj({unit(1,11,10),unit(2,10,10),unit(1,15,10),unit(1,16,10)}),props={},earth=1}
    function p:GetID() return self.id end
    function p:GetProperty(k) return self.props[k] end
    function p:SetProperty(k,v) self.props[k]=v end
    function p:GetUnits() return self.units end
    function p:GetStats() return self end
    function p:GetNumProjectsAdvanced() return self.earth end
    p.IsTurnActive=yes
    Players[id]=p
    local v={c={}}
    function v:GetVisibilityCount(i) return self.c[i] or 0 end
    function v:ChangeVisibilityCount(i,d)
        if self.fail==i then error("injected failure") end
        self.c[i]=self:GetVisibilityCount(i)+d
        assert(self.c[i]>=0)
    end
    function v:IsVisible(x,y) return self:GetVisibilityCount(idx(x,y))>0 end
    PlayersVisibility[id]=v
end
PlayerManager={GetWasEverAliveMajors=function() return {Players[0],Players[1]} end}
CityManager={GetCity=function(id,c) return Players[id].cities[c] end}
local function loadGame()
    Events=bus();GameEvents=bus();LuaEvents=bus()
    assert(load(gameplay))()
end
loadGame()
local p,v=Players[0],PlayersVisibility[0]
local a,b,c=idx(10,10),idx(12,10),idx(29,10)
local function get(i) return CCBSatellite.Find(CCBSatellite.Read(p),i) end
local function project(i,kind) Events.CityProjectCompleted(0,i,kind) end
local function target(i,x,rev)
    GameEvents.CCB_SetSatelliteTarget(0,{baseCity=i,serial=i,plot=x,revision=rev or 0,turn=turn})
end
assert(#CCBSatellite.Area(a)==91 and #CCBSatellite.Area(idx(0,12))==91 and #CCBSatellite.Area(0)==51)
Events.CityProjectCompleted(0,1,1,true)
project(1,2)
assert(get(1)==nil)
project(1,1); project(1,1); project(1,2)
assert(#CCBSatellite.Read(p)==1 and get(1).target==-1 and get(1).revision==0)
target(1,-1);target(1,960);target(1,a,4)
assert(get(1).target==-1)
v.c[a]=1
target(1,a); target(1,c)
assert(get(1).target==a and v.c[a]==2 and v.c[b]==1 and not v.c[c])
assert(p.units[1].buff==1 and p.units[2].buff==0 and p.units[3].buff==1 and p.units[4].buff==0)
assert(Players[1].units[1].buff==0 and not PlayersVisibility[1].c[a])
p.units[1].x=16;GameEvents.OnUnitMoved(0,1);assert(p.units[1].buff==0)
p.units[1].x=11;Events.UnitTeleported(0,1);assert(p.units[1].buff==1)
p.units[1].buff=0;Events.UnitUpgraded(0,1);assert(p.units[1].buff==1)
local save=p:GetProperty(CCBSatellite.key)
p:SetProperty(CCBSatellite.key,save:gsub(",410,",",429,"))
GameEvents.OnUnitMoved(0,1);assert(p.units[1].buff==0)
p:SetProperty(CCBSatellite.key,save)
GameEvents.OnUnitMoved(0,1);assert(p.units[1].buff==1)
GameEvents.CCB_SetSatelliteTarget(1,{baseCity=1,serial=1,plot=c,revision=0,turn=turn})
assert(PlayersVisibility[1]:GetVisibilityCount(c)==0)
project(2,1);target(2,b)
assert(v.c[a]==2 and v.c[b]==1 and p.units[1].buff==1)
loadGame()
GameEvents.OnGameTurnStarted()
assert(v.c[a]==2 and v.c[b]==1 and p.units[1].buff==1)
v.c[b]=0;GameEvents.OnGameTurnStarted();assert(v.c[b]==1)
project(1,2);project(1,2)
target(1,c,0); target(1,a,1)
assert(get(1).target==a and get(1).revision==1 and get(1).ready)
v.fail=c;target(1,c,1);v.fail=nil
assert(get(1).target==a and v:GetVisibilityCount(c-1)==0 and get(1).ready)
target(1,c,1)
assert(v.c[c]==1 and v.c[a]==2 and v.c[b]==1)
p.cities[2]=nil; Events.CityRemovedFromMap(0,2)
assert(v.c[a]==1 and v.c[b]==0 and v.c[c]==1 and p.units[1].buff==0)
GameEvents.CityConquered(1,0,5,4,4)
assert(v.c[c]==0 and #CCBSatellite.Read(p)==0)
print("Gameplay transitions, duplicate requests, unit movement, edge, wrap, overlap, reload, rollback, loss passed")

-- Reuse a clean city. Test production filtering and UI through their actual callbacks.
Mouse={eLClick="left",eRClick="right",eMouseEnter="enter",eMouseExit="exit"}
local multi={RegisterCallback=function(self,k,f) self[k]=f end,SetSelected=nothing,SetToolTipString=nothing,SetDisabled=nothing}
Controls={CCBQueueMultiButton=multi,CCBClearQueueButton={RegisterCallback=nothing,SetDisabled=nothing}}
ContextPtr={SetInputHandler=nothing,SetShutdown=nothing,SetHideHandler=nothing,SetShowHandler=nothing,IsHidden=yes}
UI={PlaySound=nothing,GetColorValue=zero,GetHeadSelectedCity=nothing}
Locale={Lookup=function(key,...) return key end}
local actual,calls={},0
function PopulateProjects(data) actual=data.ProjectItems end
function AdvanceProject() calls=calls+1 end
CityProductionDirectives={PROJECT=5}
assert(load(prod))()
local function listed()
    PopulateProjects({City=p.cities[3],ProjectItems={{Type=launch},{Type=move},{Type="OTHER"}}})
    return actual[1].Type
end
p.earth=0;assert(listed()=="OTHER");p.earth=1
assert(listed()==launch)
multi.left();AdvanceProject(p.cities[3],actual[1]);assert(calls==1)
queue.head=778;assert(listed()=="OTHER");queue.head=0
queue[1]={Directive=5,ProjectType=1};assert(listed()=="OTHER");queue[1]=nil
local function ctrl()
    return setmetatable({RegisterCallback=function(self,i,f) self[i]=f end,SetText=function(self,t) self.text=t end,
        SetDisabled=function(self,d) self.disabled=d end,SetHide=function(self,d) self.hidden=d end,GetSizeY=zero,
        IsHidden=function(self) return self.hidden end,GetSizeX=function() return 702 end}, {__index=function() return nothing end})
end
for _,k in ipairs(controls) do Controls[k]=ctrl() end
Controls.ButtonStack=ctrl()
local items,markers,world={},{},ctrl()
GameConfiguration={IsHotseat=no}
function ContextPtr:LookUpControl(path)
    assert(path=="/InGame/WorldViewControls")
    return world
end
function Controls.MarkerLayer:ChangeParent(parent) self.parent=parent end
UI.GridToWorld=function(x,y) return x,y,7 end
-- InGame.lua loads AddUserInterfaces contexts hidden, independent of the child controls.
ContextPtr.hidden=true
function ContextPtr:SetHide(hidden) self.hidden=hidden end
function ContextPtr:IsHidden() return self.hidden end
function ContextPtr:BuildInstanceForControl(name,row,parent)
    if name=="LaunchBarPinInstance" then
        row.Pin=ctrl()
    elseif name=="LaunchBarItem" then
        row.LaunchItemButton=ctrl();row.LaunchItemIcon=ctrl();row.AlertIndicator=ctrl()
        function row.LaunchItemIcon:SetTexture(name) self.texture=name end
        function row.LaunchItemIcon:SetColor(value) self.tint=value end
        items[#items+1]=row
    elseif name=="SatelliteMarker" then
        assert(parent==Controls.MarkerLayer)
        row.Anchor=ctrl();row.Icon=ctrl();row.Badge=ctrl();row.Count=ctrl()
        function row.Icon:SetIcon(name,size) self.icon=name;self.size=size end
        function row.Anchor:SetWorldPositionVal(x,y,z)
            assert(z==7);self.target=idx(x,y)
        end
        markers[#markers+1]=row
    else for _,k in ipairs(controls) do row[k]=ctrl() end end
end
function ContextPtr:SetUpdate(f) self.tick=f end
function ContextPtr:ClearUpdate() self.tick=nil end
function ContextPtr:SetShutdown(f) self.shutdown=f end
function LateInitialize() end
function TruncateStringWithTooltip(ctrl,w,t) ctrl:SetText(t) end
UIManager={GetScreenSizeVal=function() return 1280,720 end}
Mouse={eLClick="left",eRClick="right",eMouseEnter="enter",eMouseExit="exit"}
PlayerOperations={EXECUTE_SCRIPT=1}
PlayerConfigurations={[0]={GetCivilizationShortDescription=function() return "Test" end}}
UILens={GetOverlay=ctrl}
UI.LookAtPlot=nothing
local cursor=0
UI.GetCursorPlotID=function() return cursor end
UI.RequestPlayerOperation=function(id,op,args) GameEvents[args.OnStart](id,args) end
assert(load(panel))()
-- The harness shares one ContextPtr between the two independent UI contexts.
local panelShutdown=ContextPtr.shutdown
assert(load(bar))()
LateInitialize()
assert(#items==2 and items[2].AlertIndicator.hidden)
-- On DX11 an explicit 0xffffffff tint left only the empty button frame.
local research=items[1]
assert(research.LaunchItemIcon.texture=="CCB_FrontierBlue.dds")
assert(rawget(research.LaunchItemIcon,"tint")==nil, "research DDS must keep the default tint")
LuaEvents.CCB_ResearchPanel_NewCharge()
assert(not research.AlertIndicator.hidden and items[2].AlertIndicator.hidden)
research.LaunchItemButton.left()
assert(research.AlertIndicator.hidden and Controls.Page.hidden)
local toggle=items[2].LaunchItemButton.left
toggle()
assert(not ContextPtr:IsHidden() and not Controls.Page.hidden, "empty satellite panel is invisible")
assert(Controls.Action.hidden and Controls.Status.text=="LOC_CCB_SAT_EMPTY")
toggle()
assert(Controls.Page.hidden and Controls.PickMap.hidden and Controls.Strip.hidden)
assert(not ContextPtr:IsHidden(), "hidden context stops polling for new satellites")
project(3,1);assert(listed()=="OTHER")
ContextPtr.tick(.5)
assert(not items[2].AlertIndicator.hidden)
items[2].LaunchItemButton.left()
assert(not ContextPtr:IsHidden() and not Controls.Page.hidden and not Controls.Action.hidden)
Controls.Action.left()
assert(not ContextPtr:IsHidden() and not Controls.PickMap.hidden and not Controls.Strip.hidden)
Controls.PickMap.left()
assert(get(3).target==-1 and not Controls.Confirm.disabled)
Controls.PickMap.right()
assert(get(3).ready and not Controls.Page.hidden and Controls.PickMap.hidden)
assert(#markers==0 and Controls.MarkerLayer.hidden)
Controls.Action.left();Controls.PickMap.left();Controls.Confirm.left()
assert(#markers==0)
ContextPtr.tick(.5)
assert(get(3).target==0 and not get(3).ready and listed()==move and items[2].AlertIndicator.hidden)
local mark=markers[1]
assert(#markers==1 and mark.Anchor.target==0 and mark.Badge.hidden and not mark.Anchor.hidden)
assert(mark.Icon.icon=="ICON_TECH_SATELLITES" and mark.Icon.size==30)
assert(not Controls.MarkerLayer.hidden and Controls.MarkerLayer.parent==world)
Controls.Action.left();assert(not Controls.Strip.hidden);Controls.Confirm.left()
project(3,2);ContextPtr.tick(.5);assert(listed()=="OTHER")
Controls.Action.left();Controls.PickMap.left();assert(Controls.Confirm.disabled)
cursor=b;Controls.PickMap.left();assert(v.c[0]==1 and v.c[b]==0)
assert(mark.Anchor.target==0 and not Controls.MarkerLayer.hidden)
local request=UI.RequestPlayerOperation
UI.RequestPlayerOperation=nothing
Controls.Confirm.left();ContextPtr.tick(7)
assert(get(3).target==0 and mark.Anchor.target==0 and not Controls.MarkerLayer.hidden)
UI.RequestPlayerOperation=request
Controls.Action.left();Controls.PickMap.left();Controls.Confirm.left()
assert(mark.Anchor.target==0)
ContextPtr.tick(.5)
assert(v.c[0]==0 and v.c[b]==1 and get(3).target==b and listed()==move)
assert(#markers==1 and mark.Anchor.target==b)
Controls.Close.left()
assert(not Controls.MarkerLayer.hidden and Controls.Page.hidden)
local raw=p:GetProperty(CCBSatellite.key)
p:SetProperty(CCBSatellite.key,raw.."4,1,164,100,"..b..",0,0;")
ContextPtr.tick(.5)
assert(#markers==1 and not mark.Badge.hidden and mark.Count.text=="2")
p:SetProperty(CCBSatellite.key,raw.."4,1,164,100,"..c..",0,0;")
ContextPtr.tick(.5)
assert(#markers==2 and mark.Badge.hidden and markers[2].Anchor.target==c and not markers[2].Anchor.hidden)
p:SetProperty(CCBSatellite.key,raw);ContextPtr.tick(.5)
assert(markers[2].Anchor.hidden and not mark.Anchor.hidden)
p:SetProperty(CCBSatellite.key,nil);ContextPtr.tick(.5)
assert(Controls.MarkerLayer.hidden)
p:SetProperty(CCBSatellite.key,raw);Events.LoadGameViewStateDone()
assert(not Controls.MarkerLayer.hidden and mark.Anchor.target==b)
GameConfiguration.IsHotseat=yes
Events.LocalPlayerTurnEnd();assert(Controls.MarkerLayer.hidden)
Events.LocalPlayerTurnBegin();assert(not Controls.MarkerLayer.hidden)
localID=1;Events.LocalPlayerChanged()
assert(Controls.MarkerLayer.hidden and Controls.Page.hidden and Controls.PickMap.hidden and items[2].AlertIndicator.hidden)
ContextPtr.tick(.5);assert(Controls.MarkerLayer.hidden)
localID=0;Events.LocalPlayerChanged();ContextPtr.tick(.5)
assert(not Controls.MarkerLayer.hidden and mark.Anchor.target==b)
panelShutdown()
assert(Controls.MarkerLayer.hidden and Controls.MarkerLayer.parent==Controls.MarkerHost)
print("Satellite markers: pending, timeout, plot zero, reorbit, stacking, loss, restore, local visibility and shutdown passed")
print("Production X5 and queue, launch bar, hidden context, empty panel, reopen, HUD selection, cancel, locate, reorbit and player switch passed")
