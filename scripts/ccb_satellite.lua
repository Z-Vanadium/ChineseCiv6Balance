-- 2026-12-21 新增军事卫星。所有人执行相同的 Gameplay 事件，UI 只提交选点。
include("CCB_SatelliteRules.lua");
local S = CCBSatellite;
local SUPPORT = "ABILITY_CCB_SATELLITE_SUPPORT";
local NEXT = "CCB_SATELLITE_LAST_SERIAL";
local coverage = {};

local function Log(msg)
    print("[CCB-SAT] " .. msg);
end

local function Write(player, list)
    local parts = {};
    for i, s in ipairs(list) do
        parts[i] = string.format("%d,%d,%d,%d,%d,%d,%d;", s.serial, s.city, s.origin,
            s.turn, s.target, s.revision, s.ready and 1 or 0);
    end
    player:SetProperty(S.key, table.concat(parts));
end

local function Union(list)
    local area = {ids={}, has={}};
    for _, sat in ipairs(list) do
        if sat.target>=0 then
            for _, i in ipairs(S.Area(sat.target)) do
                if not area.has[i] then
                    area.ids[#area.ids+1]=i;
                    area.has[i]=true;
                end
            end
        end
    end
    return area;
end

-- 与原版 RoadVision 相同，叠加一份可见计数。永远不将总视野归零。
-- 读档沿用存档的引擎计数；只有确定已经归零才补一份，不对可见格重复加。
local function ChangeArea(id, old, new, repair)
    local vis = PlayersVisibility[id];
    if not vis then Log("visibility unavailable p="..id); return false; end
    local added, removed, restored = 0, 0, 0;
    local changed = {};
    local function change(i, delta)
        vis:ChangeVisibilityCount(i, delta);
        changed[#changed+1] = {i, delta};
    end
    local ok, err = pcall(function()
        for _, i in ipairs(new.ids) do
            if not old.has[i] then
                change(i, 1);
                added=added+1;
            elseif repair and vis:GetVisibilityCount(i)==0 then
                change(i, 1);
                restored=restored+1;
            end
        end
        for _, i in ipairs(old.ids) do
            if not new.has[i] and vis:GetVisibilityCount(i)>0 then
                change(i, -1);
                removed=removed+1;
            end
        end
    end);
    if not ok then
        Log("visibility error p="..id.." "..tostring(err));
        for j=#changed,1,-1 do
            local e = changed[j];
            local undo, why = pcall(function() vis:ChangeVisibilityCount(e[1], -e[2]); end);
            if not undo then Log("rollback failed "..tostring(why)); end
        end
        return false;
    end
    if #changed>0 then
        Log(string.format("vision p=%d tiles=%d added=%d removed=%d restored=%d",
            id,#new.ids,added,removed,restored));
    end
    return true;
end

local function UpdateUnit(unit, area)
    if not unit then return; end
    local info = GameInfo.Units[unit:GetType()];
    if not info or (info.Combat<=0 and info.RangedCombat<=0 and info.Bombard<=0) then return; end
    local ability = unit:GetAbility();
    if not ability then return; end
    local plot = Map.GetPlot(unit:GetX(),unit:GetY());
    local want = plot and area.has[plot:GetIndex()] and 1 or 0;
    local n = ability:GetAbilityCount(SUPPORT) or 0;
    if n~=want then
        ability:ChangeAbilityCount(SUPPORT, want-n);
        if ability:GetAbilityCount(SUPPORT)~=want then Log("ability mismatch "..info.UnitType); end
    end
end

local function RefreshUnits(player, area)
    for _, unit in player:GetUnits():Members() do UpdateUnit(unit, area); end
end

local function Apply(player, list, before)
    local id = player:GetID();
    local after = Union(list);
    if not ChangeArea(id, before, after, false) then return false; end
    Write(player, list);
    after.source=player:GetProperty(S.key);
    coverage[id] = after;
    RefreshUnits(player, after);
    return true;
end

-- 城市丢失时即使城市对象已经销毁，玩家记录仍保留原发射地和原覆盖区。
local function CheckBases(id, lostPlot, maintenance)
    local player = Players[id];
    if not player or not player:GetProperty(S.key) then return; end
    local list = S.Read(player);
    if #list==0 then return; end
    local keep = {};
    for _, sat in ipairs(list) do
        if sat.origin~=lostPlot and S.Base(id,sat) then keep[#keep+1]=sat; end
    end
    local before = Union(list);
    if #keep<#list then
        if Apply(player, keep, before) then Log("base lost p="..id.." remaining="..#keep); end
    elseif maintenance then
        before.source=player:GetProperty(S.key);
        coverage[id]=before;
        if #before.ids>0 then ChangeArea(id,before,before,true); end
        RefreshUnits(player,before);
    end
end

local function OnProject(id, cityID, projectID, cancelled)
    if cancelled==true then return; end
    local project = GameInfo.Projects[projectID];
    if not project then return; end
    local kind = project.ProjectType;
    if kind~=S.launch and kind~=S.reorbit then return; end
    local player, city = Players[id], CityManager.GetCity(id,cityID);
    if not player or not city or city:GetOwner()~=id then return; end
    CheckBases(id);
    local list = S.Read(player);
    local sat = S.Find(list,cityID);
    if not S.Allowed(kind,sat) then Log("duplicate or invalid project p="..id.." city="..cityID); return; end
    if kind==S.launch then
        local serial = (player:GetProperty(NEXT) or 0)+1;
        player:SetProperty(NEXT,serial);
        sat = {serial=serial, city=cityID, origin=Map.GetPlot(city:GetX(),city:GetY()):GetIndex(),
            turn=Game.GetCurrentGameTurn(),target=-1,revision=0,ready=true};
        list[#list+1]=sat;
    else
        sat.ready=true;
        sat.revision=sat.revision+1;
    end
    Write(player,list);
    Log(kind.." p="..id.." serial="..sat.serial.." city="..cityID.." rev="..sat.revision);
end

-- 只信引擎传入的玩家 ID。未确认、已失城、过期和重复请求都不能产生视野。
local function OnTarget(id, params)
    local player = Players[id];
    if not player or type(params)~="table" or params.turn~=Game.GetCurrentGameTurn() then return; end
    Log("received p="..id.." serial="..tostring(params.serial).." target="..tostring(params.plot));
    local i = params.plot;
    if type(i)~="number" or i<0 or i>=Map.GetPlotCount() or i%1~=0 or not Map.GetPlotByIndex(i) then return; end
    CheckBases(id);
    local list = S.Read(player);
    local sat = S.Find(list,params.baseCity);
    if not sat or not sat.ready or sat.serial~=params.serial or sat.revision~=params.revision
        or sat.target==i or not S.Base(id,sat) then
        Log("rejected target p="..id);
        return;
    end
    local before = Union(list);
    sat.target=i;
    sat.ready=false;
    if Apply(player,list,before) then
        Log("target p="..id.." serial="..sat.serial.." index="..i.." rev="..sat.revision);
    end
end

local function OnUnit(id, uid)
    local p=Players[id];
    if not p then return; end
    -- 同一进程载入早期存档时，不沿用另一局或另一回合的覆盖缓存。
    local raw=p:GetProperty(S.key);
    if not raw or raw=="" then coverage[id]=nil; return; end
    local area = coverage[id];
    if not area or raw~=area.source then
        area=Union(S.Read(p));
        area.source=raw;
        coverage[id]=area;
    end
    if #area.ids>0 then UpdateUnit(p:GetUnits():FindID(uid),area); end
end

local function OnTurn()
    for _, player in ipairs(PlayerManager.GetWasEverAliveMajors()) do
        CheckBases(player:GetID(),nil,true);
    end
end

local function Hook(event, name, fn)
    if not event then Log("missing event "..name); return; end
    event.Add(function(...)
        local ok, err = pcall(fn,...);
        if not ok then Log(name.." error "..tostring(err)); end
    end);
end

Hook(Events.CityProjectCompleted, "project", OnProject);
Hook(GameEvents.CCB_SetSatelliteTarget, "target", OnTarget);
Hook(GameEvents.OnGameTurnStarted, "turn", OnTurn);
Hook(GameEvents.OnUnitMoved, "move", OnUnit);
Hook(Events.UnitAddedToMap, "unit", OnUnit);
Hook(Events.UnitTeleported, "teleport", OnUnit);
Hook(Events.UnitUpgraded, "upgrade", OnUnit);
Hook(GameEvents.CityConquered, "capture", function(newID,oldID,cityID,x,y)
    local plot = Map.GetPlot(x,y);
    CheckBases(oldID,plot and plot:GetIndex());
end);
Hook(Events.CityRemovedFromMap, "remove", function(id) CheckBases(id); end);
Hook(Events.CityTransfered, "transfer", function(newID,cityID,oldID) CheckBases(oldID); end);
Log("gameplay v1 loaded");
