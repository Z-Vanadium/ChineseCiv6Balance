-- 2026-12-27 单独在主仓根目录运行 lua dev_script/test_forest_fire.lua。
-- SQL 负责发奖。本测试模拟不同的地图事件、读档顺序与植树操作，只检查树种及属性。
local report = print
local names = {"FOREST","JUNGLE","CCB_PLANTED_FOREST","CCB_POPLAR",
               "BURNING_FOREST","BURNT_FOREST","BURNING_JUNGLE","BURNT_JUNGLE"}
local woods, jungle, planted, poplar = 1,2,3,4
GameInfo = {Features={},Terrains={[0]={TerrainType="TERRAIN_GRASS"},
    [1]={TerrainType="TERRAIN_DESERT"},[2]={TerrainType="TERRAIN_DESERT_HILLS"}},
    UnitOperations={UNITOPERATION_PLANT_FOREST={Hash=11},UNITOPERATION_REMOVE_FEATURE={Hash=12}}}
for i,n in ipairs(names) do GameInfo.Features["FEATURE_"..n]={Index=i} end
local plots, dead, deny
local function make(id,kind,terrain)
    local p={f=kind,props={},writes=0,terrain=terrain or 0,res=-1}
    function p:GetX() return id end
    function p:GetY() return 0 end
    function p:GetIndex() return id end
    function p:GetFeatureType() return self.f end
    function p:GetTerrainType() return self.terrain end
    function p:GetResourceType() return self.res end
    function p:GetProperty(k) return self.props[k] end
    function p:SetProperty(k,v) self.props[k]=v end
    plots[id]=p
    return p
end
Map={GetPlotCount=function()return 4 end,GetPlotByIndex=function(i)return plots[i] end,
     GetPlot=function(x,y)assert(y==0)return plots[x] end}
UnitManager={GetUnit=function(id,unit)if not dead and id==0 then return plots[unit] end end}
local function set(p,f)
    p.f=f
    if Events.FeatureAddedToMap then Events.FeatureAddedToMap.fn(p:GetX(),0) end
end
TerrainBuilder={SetFeatureType=function(p,f)
    assert(p.f>=1 and p.f<=4,"must not overwrite burning or unrelated features")
    if deny then return false end
    p.writes=p.writes+1
    assert(p.writes<10,"reentrant replacement")
    set(p,f)
    return true
end}
local function hook()
    local h={}
    h.Add=function(fn) h.fn=fn end
    return h
end
local function tick() GameEvents.OnGameTurnStarted.fn() end
local function reload(notify)
    Events={UnitOperationStarted=hook(),UnitOperationAdded=hook(),UnitChargesChanged=hook(),
            FeatureAddedToMap=notify and hook() or nil}
    GameEvents={OnGameTurnStarted=hook()}
    dofile("scripts/ccb_planted_forest.lua")
    tick()
end
local function reset()
    plots={}
    for i=0,3 do make(i,i+1,i==3 and 1 or 0) end
end
print=function()end
local runs=0
for _,notify in ipairs({true,false}) do
    for _,resume in ipairs({"never","burning","ash","regrowth"}) do
        for _,ash in ipairs({true,false}) do
            for _,mixed in ipairs({true,false}) do
                reset()
                reload(notify)
                for i=0,3 do
                    local p=plots[i]
                    set(p,((i==1)~=mixed) and 7 or 5)
                end
                tick()
                if resume=="burning" then reload(notify) end
                for i=0,3 do
                    local p=plots[i]
                    if ash then set(p,p.f+1) end
                    assert(p.props.CCB_FIRE_ORIGIN=="FEATURE_"..names[i+1])
                    assert(p.writes==0)
                end
                tick()
                if resume=="ash" then reload(notify) end
                for i=0,3 do
                    local p=plots[i]
                    set(p,(p.f==7 or p.f==8) and jungle or woods)
                end
                if resume=="regrowth" then reload(notify) else tick() end
                for i=0,3 do
                    local p=plots[i]
                    assert(p.f==i+1 and not p.props.CCB_FIRE_ORIGIN)
                    assert(p.props.CCB_PLANTED_FOREST==(p.f==planted and 1 or nil))
                    local writes=p.writes
                    set(p,p.f)
                    tick()
                    assert(p.writes==writes and writes<=1)
                end
                reload(notify)
                for i=0,3 do assert(plots[i].f==i+1) end
                runs=runs+1
            end
        end
    end
end
-- 旧版在火场中存盘。保留旧造林标记，胡杨不扩张至资源格。
reset()
plots[0].f=5
plots[0].props.CCB_PLANTED_FOREST=0
plots[1].f=7
plots[2].f=6
plots[2].props.CCB_PLANTED_FOREST=1
plots[3].f=6
plots[3].terrain=2
plots[3].res=nil
reload(true)
for i=0,3 do set(plots[i],i==1 and jungle or woods) end
tick()
for i=0,3 do assert(plots[i].f==i+1) end
local p=plots[3]
set(p,5)
set(p,6)
deny=true
set(p,woods)
assert(p.props.CCB_FIRE_ORIGIN=="FEATURE_CCB_POPLAR")
deny=false
tick()
assert(p.f==poplar and not p.props.CCB_FIRE_ORIGIN)
set(p,5)
p.res=1
set(p,woods)
assert(p.f~=poplar and not p.props.CCB_FIRE_ORIGIN)
-- 被清除后不得复生。模拟末次劳动力耗尽、显式砍伐及下一场独立火灾。
p=plots[2]
set(p,5)
set(p,-1)
tick()
assert(not next(p.props))
set(p,woods)
assert(p.f==woods)
Events.UnitChargesChanged.fn(0,2,0)
dead=true
Events.UnitOperationStarted.fn(0,2,11)
assert(p.f==planted)
dead=false
set(p,5)
set(p,woods)
assert(p.f==planted)
Events.UnitOperationStarted.fn(0,2,12)
set(p,-1)
tick()
set(p,woods)
assert(p.f==woods and not next(p.props))
-- 落地和首次巡检都无法转换时，应跨回合、读档保留已确认的植树身份。
for _,resume in ipairs({false,true}) do
    reset()
    reload(true)
    local plot=plots[0]
    set(plot,-1)
    tick()
    deny=true
    Events.UnitOperationStarted.fn(0,0,11)
    set(plot,woods)
    tick()
    assert(plot.f==woods and plot.props.CCB_PLANTED_FOREST==1)
    deny=false
    if resume then reload(true) else tick() end
    assert(plot.f==planted and plot.writes==1)
    -- 只有操作、没有实际落地时不得把后续自然生长误认成人工林。
    set(plot,-1)
    tick()
    Events.UnitOperationStarted.fn(0,0,11)
    tick()
    set(plot,woods)
    assert(plot.f==woods and not next(plot.props))
end
report("PASS",runs,"four-plot fire scenarios, old saves, failed restoration, planting, clearing and repeated fires")
