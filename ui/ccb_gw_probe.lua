--[[ ==========================================================================================
  CCB 巨作产出探针（只读诊断，不改任何规则）
  2026-12-15 为「女王图书馆：同作者第二件艺术画不给产出 / 主题化倍率」问题而临时加入。

  用途：每回合把本地玩家每座城市、每栋有巨作槽位的建筑的真实状态写进 Lua.log：
        · 每个槽位的槽位类型 + 巨作 + 作者 + 对象类型
        · 引擎算出的该建筑巨作文化/信仰/科技…产出（CityBuildings:GetBuildingYieldFromGreatWorks）
        · 引擎算出的该建筑巨作旅游（GetBuildingTourismFromGreatWorks）
        · 引擎判定是否已主题化（IsBuildingThemedCorrectly）
  这是 UI 侧 API（gameplay 侧读不到建筑巨作），所以本文件必须走 AddUserInterfaces（InGame）。

  日志里用 `[CCB-GWPROBE]` 前缀，测完告诉我就删掉。
  ⚠ 只读：不 Attach 修正器、不改数据库、不改玩家状态。
========================================================================================== ]]

local CCB_GW_PROBE_DEBUG = true;   -- 测完改 false（或直接告诉我删除本文件）
local CCB_GW_PROBE_TAG = "[CCB-GWPROBE]";

local function CCB_GWLog(msg)
    print(CCB_GW_PROBE_TAG .. " " .. tostring(msg));
end

-- 取槽位类型名
local function CCB_GWSlotTypeName(slotTypeIndex)
    if slotTypeIndex == nil or slotTypeIndex < 0 then
        return "?";
    end
    local info = GameInfo.GreatWorkSlotTypes[slotTypeIndex];
    if info == nil then
        return "?(idx=" .. tostring(slotTypeIndex) .. ")";
    end
    return info.GreatWorkSlotType;
end

local function CCB_GWDumpBuilding(cityName, pCityBldgs, pBuildingInfo)
    local buildingIndex = pBuildingInfo.Index;
    local numSlots = pCityBldgs:GetNumGreatWorkSlots(buildingIndex);
    if numSlots == nil or numSlots <= 0 then
        return;
    end

    local themed = "?";
    local ok, v = pcall(function() return pCityBldgs:IsBuildingThemedCorrectly(buildingIndex); end);
    if ok then
        themed = tostring(v);
    end

    CCB_GWLog(string.format("建筑 %s（城=%s）槽位=%d 已主题化=%s",
        pBuildingInfo.BuildingType, cityName, numSlots, themed));

    local occupied = 0;
    for slot = 0, numSlots - 1 do
        local slotTypeName = "?";
        local gwIndex = -1;
        local okSlot, st = pcall(function() return pCityBldgs:GetGreatWorkSlotType(buildingIndex, slot); end);
        if okSlot then
            slotTypeName = CCB_GWSlotTypeName(st);
        end
        local okGw, gw = pcall(function() return pCityBldgs:GetGreatWorkInSlot(buildingIndex, slot); end);
        if okGw and gw ~= nil and gw ~= -1 then
            gwIndex = gw;
            occupied = occupied + 1;
            local gwType = "?";
            local person = "?";
            local obj = "?";
            local creator = "?";
            local okT, t = pcall(function() return pCityBldgs:GetGreatWorkTypeFromIndex(gwIndex); end);
            if okT and t ~= nil then
                local info = GameInfo.GreatWorks[t];
                if info ~= nil then
                    gwType = info.GreatWorkType;
                    person = info.GreatPersonIndividualType or "?";
                    obj = info.GreatWorkObjectType or "?";
                else
                    gwType = "?(idx=" .. tostring(t) .. ")";
                end
            end
            local okC, c = pcall(function() return pCityBldgs:GetCreatorNameFromIndex(gwIndex); end);
            if okC and c ~= nil then
                creator = Locale.Lookup(c);
            end
            CCB_GWLog(string.format("   槽%d [%s] 巨作=%s 作者=%s(%s) 对象=%s",
                slot, slotTypeName, gwType, person, creator, obj));
        else
            CCB_GWLog(string.format("   槽%d [%s] 空", slot, slotTypeName));
        end
    end

    for y in GameInfo.Yields() do
        local okY, yieldValue = pcall(function()
            return pCityBldgs:GetBuildingYieldFromGreatWorks(y.Index, buildingIndex);
        end);
        if okY and yieldValue ~= nil and yieldValue > 0 then
            CCB_GWLog(string.format("   引擎产出 %s = %s", y.YieldType, tostring(yieldValue)));
        end
    end

    local okT1, tourismRegular = pcall(function()
        return pCityBldgs:GetBuildingTourismFromGreatWorks(false, buildingIndex);
    end);
    local okT2, tourismReligion = pcall(function()
        return pCityBldgs:GetBuildingTourismFromGreatWorks(true, buildingIndex);
    end);
    CCB_GWLog(string.format("   引擎旅游 普通=%s 宗教=%s 已占用槽=%d/%d",
        tostring(okT1 and tourismRegular or "?"),
        tostring(okT2 and tourismReligion or "?"),
        occupied, numSlots));
end

local function CCB_GWDumpAll()
    if not CCB_GW_PROBE_DEBUG then
        return;
    end

    local playerID = Game.GetLocalPlayer();
    if playerID == nil or playerID == -1 then
        return;
    end
    local pPlayer = Players[playerID];
    if pPlayer == nil then
        return;
    end

    CCB_GWLog("================= dump 开始 =================");

    local cities = pPlayer:GetCities();
    if cities ~= nil then
        for _, pCity in cities:Members() do
            local pCityBldgs = pCity:GetBuildings();
            if pCityBldgs ~= nil then
                local cityName = Locale.ToUpper(pCity:GetName());
                for pBuildingInfo in GameInfo.Buildings() do
                    if pCityBldgs:HasBuilding(pBuildingInfo.Index) then
                        local ok, err = pcall(CCB_GWDumpBuilding, cityName, pCityBldgs, pBuildingInfo);
                        if not ok then
                            CCB_GWLog("!! 建筑 dump 出错 " .. pBuildingInfo.BuildingType .. ": " .. tostring(err));
                        end
                    end
                end
            end
        end
    end

    CCB_GWLog("================= dump 结束 =================");
end

Events.LocalPlayerTurnBegin.Add(CCB_GWDumpAll);
Events.LoadScreenClose.Add(CCB_GWDumpAll);

if CCB_GW_PROBE_DEBUG then
    print(CCB_GW_PROBE_TAG .. " 已注册（回合开始 + 载入完成时 dump）");
end
