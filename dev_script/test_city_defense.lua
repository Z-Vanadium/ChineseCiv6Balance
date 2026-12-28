-- P33 真实脚本离线回归。攻击前/后两种事件顺序，不依赖 UI 发出伤害修正。
local function noop() end
local function yes() return true end
local function no() return false end
local function bus()
    return setmetatable({},{__index=function(t,k)
        local handlers={}
        local e=setmetatable({
            Add=function(f) handlers[f]=true end, Remove=function(f) handlers[f]=nil end
        },{__call=function(_,...)
            for fn in pairs(handlers) do fn(...) end
        end})
        t[k]=e; return e
    end})
end
Events=bus();GameEvents=bus();LuaEvents=bus()
local myID,seen,speed,price=0,false,50,nil
Game={GetLocalPlayer=function() return myID end}
GameConfiguration={IsHotseat=no,GetGameSpeedType=function() return speed end}
PlayerTypes={NONE=-1}
DefenseTypes={DISTRICT_GARRISON=0,DISTRICT_OUTER=1}
UnitOperationTypes={WMD_STRIKE=7}
CityCommandTypes={WMD_STRIKE=8}
GlobalParameters={GOLD_PURCHASE_MULTIPLIER=2}
local tech=setmetatable({},{__index=function(_,k) return {Name=k,Index=k} end})
local probes={}
local byHash={}
for name,cost in pairs(probeCosts) do
    local hash=#byHash+1
    probes[name]={Hash=hash,Cost=cost}
    byHash[hash]=probes[name]
end
local defenseProbe=assert(probes.BUILDING_CCB_RESEARCH_CITY_DEFENSE)
GameInfo={Buildings=probes,
    Technologies=tech,Civics=tech,Yields={YIELD_GOLD={Index=0}},
    GameSpeeds={[50]={CostMultiplier=50},[100]={CostMultiplier=100}},
    Projects={},UnitOperations={},WMDs={[0]={BlastRadius=1},[1]={BlastRadius=2}}}
for i,key in ipairs({"ADV_GUIDANCE","URANIUM_ENRICH","PARTICLE_CANNON","CITY_DEFENSE"}) do
    local k="PROJECT_CCB_"..key
    GameInfo.Projects[i]={ProjectType=k,Index=i,Hash=i+100,Name="LOC_"..k.."_NAME",Cost=assert(cardPrices[k])}
    GameInfo.Projects[k]=GameInfo.Projects[i]
end
local function plot(x,y) return {GetIndex=function() return x+100*y end} end
Map={GetPlot=plot,GetPlotDistance=function(x,y,a,b) return math.max(math.abs(x-a), math.abs(y-b)) end}
local all,at={},{}
Players={};PlayersVisibility={}
for id=0,1 do
    local p={id=id,gold=7000,props={CCB_RESEARCH_CHARGES=2},cities={},districts={}}
    function p:GetCities() return self.cities end
    function p.cities:Members() return ipairs(self) end
    function p.cities:GetCapitalCity() return self[1] end
    function p:GetDistricts() return self.districts end
    function p.districts:FindID(i) return self[i] end
    function p:GetProperty(k) return self.props[k] end
    function p:SetProperty(k,v) self.props[k]=v end
    function p:GetID() return self.id end
    function p:GetGoldBalance() return self.gold end
    function p:ChangeGoldBalance(delta) self.gold=self.gold+delta end
    function p:AttachModifierByID(k) if self.fail then error("cancel") end; self.mod=k end
    function p:HasTech(k) return not self.lockTech end
    function p:HasCivic(k) return not self.lockCivic end
    p.IsBarbarian=no;p.IsFreeCities=no;p.IsTurnActive=yes
    p.GetTreasury=function(self) return self end;p.GetTechs=p.GetTreasury;p.GetCulture=p.GetTreasury
    Players[id]=p;all[#all+1]=p
    PlayersVisibility[id]={IsVisible=function() return seen end}
end
local function city(p,x)
    local c={owner=p.id,x=x,hp={[0]=0,[1]=0},max={[0]=200,[1]=300}}
    c.GetGold=function(self) return self end;c.GetBuildQueue=c.GetGold
    function c:GetPurchaseCost(_,hash)
        -- 2026-12-23 联机实测，探针 1500 报 3000，3000 报 6000。模拟引擎独立于 UI 估价。
        if hash==defenseProbe.Hash and price then return price end
        assert(speed==50)
        return 2*assert(byHash[hash]).Cost
    end
    function c:GetProjectCost(i) return GameInfo.Projects[i].Cost*speed/100 end
    function c:GetID() return self.x end
    c.GetX=c.GetID;c.GetY=function() return 5 end
    function c:GetOwner() return self.owner end
    function c:GetDamage(k) return self.hp[k] end
    function c:GetMaxDamage(k) return self.max[k] end
    function c:SetDamage(k,n)
        local old=self.hp[k]
        self.hp[k]=n
        Events.DistrictDamageChanged(self.owner,self.x,k,n,old)
    end
    p.cities[#p.cities+1]=c;p.districts[x]=c;at[x]=c
    return c
end
local p,enemy=Players[0],Players[1]
local a,b,other=city(p,10),city(p,13),city(enemy,7)
CityManager={GetDistrictAt=function(x,y) return at[x] end}
PlayerManager={GetWasEverAliveMajors=function() return all end}
PlayerManager.GetAliveMajors=PlayerManager.GetWasEverAliveMajors
local function ctrl()
    return setmetatable({
        SetText=function(t,s) t.text=s end, SetHide=function(t,v) t.hidden=v end,
        SetSizeVal=function(t,w,h) t.w=w;t.h=h end,
        SetDisabled=function(t,v) t.disabled=v end, GetSizeY=function() return 48 end,
        RegisterCallback=function(t,k,f) t[k]=f end,SetWorldPositionVal=function(t,x,y,z) t.x=x end,
    },{__index=function() return noop end})
end
local function controls()
    return setmetatable({},{__index=function(t,k) t[k]=ctrl(); return t[k] end})
end
local cards,marks={},{}
local function ctx()
    local c=ctrl()
    function c:BuildInstanceForControl(kind,t)
        setmetatable(t,getmetatable(controls()))
        if kind=="ResearchCard" then cards[#cards+1]=t end
        if kind=="CityShield" then marks[#marks+1]=t end
    end
    function c:LookUpControl() return ctrl() end
    function c:SetUpdate(f) self.tick=f end
    function c:SetShutdown(f) self.shutdown=f end
    return c
end
Locale={Lookup=function(tag) return tag end,GetCurrentLanguage=function() return "zh_Hans_CN" end}
Mouse={eLClick="click",eMouseEnter="enter",eMouseExit="exit"}
UIManager={GetScreenSizeVal=function() return 1280,720 end}
PlayerOperations={EXECUTE_SCRIPT=1}
WorldRenderView={VIEW_2D=2}
local view=3
UI={GetWorldRenderView=function() return view end, GridToWorld=function(x,y) return x,y,0 end,PlaySound=noop,
    RequestPlayerOperation=function(id,_,args) GameEvents[args.OnStart](id,args) end}
local pulses=0
WorldView={PlayEffectAtXY=function(key) assert(key=="CCB_CITY_SHIELD_ACTIVATE"); pulses=pulses+1 end}
local function run(code) assert(load(code))() end
run(research);run(defense)
ContextPtr=ctx();Controls=controls()
local panelUI=Controls
run(panel)
assert(#cards==4)
LuaEvents.CCB_ResearchPanel_Toggle()
local function cost(i,g,h)
    cards[i].Select.click()
    assert(panelUI.Gold.text=="[ICON_Gold] "..g, panelUI.Gold.text)
    assert(panelUI.Production.text=="[ICON_Production] "..math.floor(h),panelUI.Production.text)
end
local guidance=probes.BUILDING_CCB_RESEARCH_ADV_GUIDANCE
local cannon=probes.BUILDING_CCB_RESEARCH_PARTICLE_CANNON or guidance
cost(1,2*guidance.Cost,cardPrices.PROJECT_CCB_ADV_GUIDANCE/2);cost(4,3000,500)
assert(panelUI.Effect.text=="所有城市获得能量护盾，防御力+20。获得大规模杀伤武器的抗性。")
cost(3,2*cannon.Cost,cardPrices.PROJECT_CCB_PARTICLE_CANNON/2)
cost(2,2*guidance.Cost,cardPrices.PROJECT_CCB_URANIUM_ENRICH/2)
p.cities[1]=nil;cards[4].Select.click()
assert(panelUI.Found.disabled and panelUI.Gold.text:find("3000",1,true),panelUI.Gold.text)
speed=100;cards[4].Select.click();assert(panelUI.Production.text:find("1000",1,true))
speed=50;p.cities[1]=a
price=2550;cost(4,2550,500);price=nil
p.lockTech=true;cost(4,3000,500);assert(panelUI.Found.disabled)
p.lockTech=nil;p.lockCivic=true;cost(4,3000,500);assert(panelUI.Found.disabled)
p.lockCivic=nil;cost(4,3000,500);assert(not panelUI.Found.disabled)
price=2950;panelUI.Found.click();assert(p.gold==7000)
price=nil;cost(4,3000,500)
-- 共享探针的两张卡同样要拒绝过时报价。任何未登记的项目都不能先扣款。
local shared="BUILDING_CCB_RESEARCH_ADV_GUIDANCE"
for _,key in ipairs({"ADV_GUIDANCE","URANIUM_ENRICH","PARTICLE_CANNON","CITY_DEFENSE"}) do
    local probe=(key=="ADV_GUIDANCE" or key=="URANIUM_ENRICH") and shared or "BUILDING_CCB_RESEARCH_"..key
    local bid={playerID=0,ccbResearch="FOUND_"..key,probe=probe,gold=2*probes[probe].Cost-100}
    OnCCBResearchCommand(0,bid)
    local name="PROJECT_CCB_"..key
    local row=GameInfo.Projects[name]
    GameInfo.Projects[name]=nil
    bid.gold=bid.gold+100
    OnCCBResearchCommand(0,bid)
    GameInfo.Projects[name]=row
    assert(p.gold==7000 and p.props.CCB_RESEARCH_CHARGES==2 and not p.mod,key)
end
local guidanceBid={playerID=0,ccbResearch="FOUND_ADV_GUIDANCE",probe=shared,gold=2*guidance.Cost}
p.cities[1]=nil
OnCCBResearchCommand(0,guidanceBid)
p.cities[1]=a
assert(p.gold==7000 and p.props.CCB_RESEARCH_CHARGES==2)
-- 回滚后没有成功标记，UI 先等确认再允许手动重试，不能自动重发。
p.fail=true;panelUI.Found.click();p.fail=nil
ContextPtr.tick(1);assert(panelUI.Found.disabled)
ContextPtr.tick(6);assert(not panelUI.Found.disabled and p.gold==7000 and p.props.CCB_RESEARCH_CHARGES==2)
local function request(id,cost)
    OnCCBResearchCommand(0,{playerID=id,ccbResearch="FOUND_CITY_DEFENSE",gold=cost,probe="BUILDING_CCB_RESEARCH_CITY_DEFENSE"})
end
request(1,3000);request(0,1500);request(0,6000);assert(enemy.gold==7000 and p.gold==7000)
p.fail=true;request(0,3000);p.fail=nil;assert(p.gold==7000)
local attach=p.AttachModifierByID
p.AttachModifierByID=no;request(0,3000);p.AttachModifierByID=attach;assert(p.gold==7000)
local oldBalance=p.gold
p.gold=2999;cost(4,3000,500);assert(panelUI.Found.disabled);request(0,3000);assert(p.gold==2999)
p.gold=oldBalance;cost(4,3000,500)
OnCCBResearchCommand(0,{playerID=0,ccbResearch="FOUND_CITY_DEFENSE",gold=3000,probe="BUILDING_CCB_RESEARCH_ADV_GUIDANCE"})
assert(p.gold==7000 and not p.props.CCB_CITY_DEFENSE_CHARGE_PAID)
panelUI.Found.click();request(0,3000)
assert(p.gold==4000 and p.mod=="CCB_MOD_ALLOW_PROJECT_CITY_DEFENSE")
assert(p.props.CCB_RESEARCH_CHARGES==1 and not p.props.CCB_CITY_DEFENSE_DONE)
-- Gameplay 不能直接询价时，保留界面取得的折后价格。缺失项目标识时拒绝。
local getGold=other.GetGold
other.GetGold=nil
local bid={playerID=1,ccbResearch="FOUND_CITY_DEFENSE",gold=2550}
OnCCBResearchCommand(1,bid);assert(enemy.gold==7000)
bid.probe="BUILDING_CCB_RESEARCH_CITY_DEFENSE"
OnCCBResearchCommand(1,bid);assert(enemy.gold==4450 and not enemy.props.CCB_CITY_DEFENSE_DONE)
OnCCBResearchCommand(1,{playerID=1,ccbResearch="FOUND_URANIUM_ENRICH",probe=shared,gold=1250})
assert(enemy.gold==3200 and enemy.props.CCB_URANIUM_ENRICH_CHARGE_PAID==1)
other.GetGold=getGold
-- Gameplay 能取到真实折扣时，默认探针按折后价结算。
local originalCost=a.GetPurchaseCost
a.GetPurchaseCost=function(self,yieldID,hash)
    if hash==guidance.Hash then return 1250 end
    return originalCost(self,yieldID,hash)
end
OnCCBResearchCommand(0,{playerID=0,ccbResearch="FOUND_ADV_GUIDANCE",probe=shared,gold=1500})
assert(p.gold==4000 and not p.props.CCB_ADV_GUIDANCE_CHARGE_PAID)
cost(1,1250,cardPrices.PROJECT_CCB_ADV_GUIDANCE/2);panelUI.Found.click()
assert(p.gold==2750 and p.props.CCB_ADV_GUIDANCE_CHARGE_PAID==1)
a.GetPurchaseCost=originalCost
print("P33 research: four cards, independent prices, stale quote, prerequisites, rollback and duplicate passed")
ContextPtr=ctx(); Controls=controls();run(shields)
local function tick() ContextPtr.tick(1) end
Events.CityProjectCompleted(0,10,4,true);tick()
assert(Controls.Shields.hidden and not p.props.CCB_CITY_DEFENSE_DONE)
Events.CityProjectCompleted(0,10,4,false);tick()
assert(p.props.CCB_CITY_DEFENSE_DONE==1 and pulses==2 and #marks==2 and not Controls.Shields.hidden)
Events.CityProjectCompleted(0,10,4,false);tick();assert(pulses==2)
Events.LoadGameViewStateDone();tick();assert(pulses==2)
myID=1;Events.LocalPlayerChanged();tick();assert(Controls.Shields.hidden)
seen=true;Events.CityVisibilityChanged();tick();assert(not Controls.Shields.hidden)
seen=false;Events.CityVisibilityChanged();tick();assert(Controls.Shields.hidden)
myID=0;Events.LocalPlayerChanged();view=2;tick();assert(not Controls.Shields.hidden and marks[1].Ring.w==330)
view=3;tick();assert(not Controls.Shields.hidden and marks[1].Ring.w==512 and pulses==2)
print("P33 shields: completion, no replay, owner, opponent, fog and strategic view passed")
local requests=0
function fVanillaAdvanceProject() requests=requests+1 end
function CCB_IsMultiActive() return true end
function CCB_RequestBuild() error("X5 on a one-time project") end
run(advance)
AdvanceProject(a,{Type="PROJECT_CCB_CITY_DEFENSE"})
assert(requests==1)
local function launch() Events.UnitOperationStarted(1,99,7) end
local function explosion(x,w)
    GameEvents.OnNuclearWeaponDetonated(1,x,5,w)
    Events.WMDDetonated(x,5,1,w)
end
local function hit(c) c:SetDamage(0,200);c:SetDamage(1,300) end
local function check(c,g,w)
    assert(c.hp[0]==g and c.hp[1]==w,table.concat({c.x,c.hp[0],c.hp[1]},"/"))
end
-- 同回合先受常规炮击，核爆触发时原版已写完两池。
a:SetDamage(0,80);a:SetDamage(1,70);Events.GameCoreEventPublishComplete()
launch();hit(a);explosion(11,0);Events.GameCoreEventPublishComplete()
check(a,180,220);check(b,0,0)
-- 同回合第二枚热核，触发在伤害之前。用发射井命令，包含距离 2 的第二座城。
Events.CityCommandStarted(1,7,1,7,8)
explosion(11,1);hit(a);hit(b);Events.GameCoreEventPublishComplete()
check(a,200,300);check(b,100,150)
-- 无墙，伤害通知延迟到批次结束。无项目的另一方不获防御。
a.hp[0]=0;a.hp[1]=0;a.max[1]=0
launch();explosion(9,1);a.hp[0]=200;hit(other);Events.GameCoreEventPublishComplete()
check(a,100,0);check(other,200,300)
-- 受击后才触发，原版未发 DistrictDamageChanged，且已有残墙。
a.hp[0]=45;a.hp[1]=270;a.max[1]=300;launch()
a.hp[0]=200;a.hp[1]=300;explosion(10,0);check(a,145,300)
-- 没有发射命令事件也要保留同回合已受的普通伤害。
a:SetDamage(0,60);a:SetDamage(1,80);Events.GameCoreEventPublishComplete()
hit(a);explosion(10,0);check(a,160,230)
-- 原版只写入部分伤害且先通知区域，另一条未收到损伤通知。不可取此次损伤的一半。
a.hp[0]=0;a.hp[1]=0;launch();a:SetDamage(0,120)
Events.WMDDetonated(10,5,1,0);GameEvents.OnNuclearWeaponDetonated(1,10,5,0)
Events.GameCoreEventPublishComplete();check(a,100,150)
-- 同地点另一发只有备用通知。已归零的城墙不能重生。
a.hp[0]=40;a.hp[1]=300;launch();hit(a);Events.WMDDetonated(10,5,1,0)
Events.GameCoreEventPublishComplete();check(a,140,300)
-- 读档后以当前受伤量为起点，不继承上局旧值；爆心为友方也生效。
a.hp[0]=58;a.hp[1]=12;Events.LoadGameViewStateDone()
hit(a);GameEvents.OnNuclearWeaponDetonated(0,10,5,0);check(a,158,162)
-- 没有引爆通知的发射不能给普通战斗减伤。
launch();a:SetDamage(0,190);a:SetDamage(1,283);Events.GameCoreEventPublishComplete()
check(a,190,283)
local added=city(p,23);Events.CityAddedToMap(0,23);tick();assert(#marks==3)
added.owner=1;table.remove(p.cities);enemy.cities[#enemy.cities+1]=added
p.districts[23]=nil;enemy.districts[23]=added
Events.CityTransfered(1,23,0);tick();assert(marks[3].Anchor.hidden)
launch();hit(added);explosion(23,0);check(added,200,300)
ContextPtr.shutdown()
print("P33 blast: normal fire, before/after, 120 to 20, partial walls, repeated hits, both radii, zero walls, transfer passed")
