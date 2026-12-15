--[[ ==========================================================================================
  CCB 城邦外交干预 · 探针（S0）
  2026-12-16 为「宗主国可在城邦界面干预城邦（巩固防线 / 发展区域 / 组建军队）」做接口验证。

  设计原则：**默认只读**。会改游戏状态的三项（P4 给城邦送单位 / P5 给城邦塞城墙 /
  P10 给城邦加钱）由 CCB_CS_PROBE_MUTATE 开关控制，默认 false；
  只在**单人测试存档**里把它改成 true 再跑。

  日志前缀 [CCB-CSPROBE]，每行都带编号（P1..P15），方便按编号 grep。

  ⚠ 本次只做探针，不改任何玩法数值。测完删除本文件与 modinfo 登记即可。
========================================================================================== ]]

local CCB_CS_PROBE_DEBUG  = true;   -- 总开关（测完改 false 或删文件）
local CCB_CS_PROBE_MUTATE = false;  -- 会改状态的测试（只在单人测试存档里开）

local TAG = "[CCB-CSPROBE]";

local g_readOnlyDone = false;
local g_turnLogged   = 0;
local g_mutateState  = {};  -- 记录 P5 用的城邦城与观察轮数

-- ===========================================================================
-- 小工具
-- ===========================================================================

local function Log(code, msg)
    if msg == nil then
        print(TAG .. " " .. tostring(code));
    else
        print(TAG .. " " .. tostring(code) .. " " .. tostring(msg));
    end
end

-- gameplay 侧没有 Game.GetTurn()（那是 UI 侧），回合数用 Game.GetCurrentGameTurn()
local function SafeTurn()
    local ok, t = pcall(function() return Game.GetCurrentGameTurn(); end);
    return ok and t or "?"
end

-- 方法是否存在（pcall 取成员）
local function HasMethod(obj, name)
    if obj == nil then
        return false, "obj=nil";
    end
    local ok, v = pcall(function() return obj[name]; end);
    if not ok then
        return false, "err:" .. tostring(v);
    end
    return (v ~= nil), type(v);
end

-- 打印一批方法的存在性
local function ReportMethods(code, obj, names)
    if obj == nil then
        Log(code, "对象为 nil，跳过");
        return;
    end
    local parts = {};
    for _, n in ipairs(names) do
        local has = HasMethod(obj, n);
        table.insert(parts, n .. "=" .. (has and "Y" or "N"));
    end
    Log(code, table.concat(parts, " | "));
end

local function Try(code, label, fn)
    local ok, res = pcall(fn);
    if ok then
        Log(code, label .. " => " .. tostring(res));
    else
        Log(code, label .. " => ERR: " .. tostring(res));
    end
    return ok, res;
end

-- ===========================================================================
-- 只读探针
-- ===========================================================================

local function ProbeWorldBuilder()
    -- P1
    local t = type(WorldBuilder);
    Log("P1", "type(WorldBuilder)=" .. t);
    if t == "table" or t == "userdata" then
        Try("P1", "WorldBuilder.CityManager()", function() return type(WorldBuilder.CityManager()); end);
        Try("P1", "WorldBuilder.UnitManager()", function() return type(WorldBuilder.UnitManager()); end);
        Try("P1", "WorldBuilder.PlayerManager()", function() return type(WorldBuilder.PlayerManager()); end);
        Try("P1", "WorldBuilder.MapManager()", function() return type(WorldBuilder.MapManager()); end);
    end
end

local function ProbePlayerManagerAPIs()
    -- P15
    Try("P15", "GetAliveMajorIDs", function()
        local t = PlayerManager.GetAliveMajorIDs();
        return (t and #t) or "nil";
    end);
    Try("P15", "GetAliveMinorIDs", function()
        local t = PlayerManager.GetAliveMinorIDs();
        return (t and #t) or "nil";
    end);
    Try("P15", "GetAliveIDs", function()
        local t = PlayerManager.GetAliveIDs();
        return (t and #t) or "nil";
    end);
end

local function ProbePlayer(playerID)
    local pPlayer = Players[playerID];
    if pPlayer == nil then
        Log("PX", "playerID=" .. tostring(playerID) .. " 为 nil");
        return;
    end

    -- P13 身份/城邦类型
    Try("P13", "PlayerConfigurations[" .. playerID .. "]:GetLeaderTypeName()", function()
        return PlayerConfigurations[playerID]:GetLeaderTypeName();
    end);
    Try("P13", "Player:GetCivilizationType()", function() return pPlayer:GetCivilizationType(); end);
    ReportMethods("P13", pPlayer, { "IsCityState", "IsMajor", "IsMinor", "GetLeader", "GetCityStateType" });

    -- P3 宗主国
    local okInf, inf = pcall(function() return pPlayer:GetInfluence(); end);
    if not okInf or inf == nil then
        Log("P3", "GetInfluence() 不可用: " .. tostring(inf));
    else
        Try("P3", "GetInfluence():GetSuzerain()", function() return inf:GetSuzerain(); end);
        ReportMethods("P3", inf, { "GetSuzerain", "GetTokens", "GetTokensSpent", "GetEnvoyCount", "GetPointsPerTurn" });
    end

    -- P8 外交支持
    ReportMethods("P8", pPlayer, { "GetFavor", "GetFavorEnteringCongress", "GetTreasury", "GetTechs", "GetDiplomacy" });
    Try("P8", "Player:GetFavor()", function() return pPlayer:GetFavor(); end);

    -- P11 时代
    Try("P11", "Player:GetEra()", function()
        local era = pPlayer:GetEra();
        local info = era ~= nil and GameInfo.Eras[era] or nil;
        return tostring(era) .. " / " .. tostring(info and info.EraType or "?");
    end);
    ReportMethods("P11", pPlayer, { "GetEra", "GetEraScore", "GetEraTimer" });

    -- P14 运行时挂修正器
    ReportMethods("P14", pPlayer, { "AttachModifierByID", "AttachModifier", "RemoveModifier" });

    -- 科技读取（城墙时代门槛要用）
    local okT, techs = pcall(function() return pPlayer:GetTechs(); end);
    if okT and techs ~= nil then
        ReportMethods("P16", techs, { "HasTech", "GetTechProgress", "SetTechProgress", "GrantTech" });
        for _, techName in ipairs({ "TECH_MASONRY", "TECH_CASTLES", "TECH_SIEGE_TACTICS", "TECH_STEEL" }) do
            local row = GameInfo.Technologies[techName];
            if row ~= nil then
                Try("P16", "HasTech(" .. techName .. ")", function() return techs:HasTech(row.Index); end);
            end
        end
    end

    -- 金库
    local okTr, treasury = pcall(function() return pPlayer:GetTreasury(); end);
    if okTr and treasury ~= nil then
        ReportMethods("P10", treasury, { "GetGoldBalance", "ChangeGoldBalance", "GetBalance" });
        Try("P10", "GetGoldBalance()", function() return treasury:GetGoldBalance(); end);
    end
end

local function ProbeCity(cityOwnerID, city, tagPrefix)
    local pCity = city;
    if pCity == nil then
        return;
    end
    Log(tagPrefix, string.format("城 x=%s y=%s owner=%s", tostring(pCity:GetX()), tostring(pCity:GetY()), tostring(cityOwnerID)));

    -- P2 生产队列方法
    local okQ, queue = pcall(function() return pCity:GetBuildQueue(); end);
    if not okQ or queue == nil then
        Log("P2", "GetBuildQueue() 不可用: " .. tostring(queue));
    else
        ReportMethods("P2", queue, {
            "CreateBuilding", "CreateUnit", "CreateDistrict", "CreateProject", "CreateWonder",
            "CreateIncompleteBuilding", "CreateIncompleteDistrict",
            "FinishProgress", "CanProduce", "GetSize", "GetAt",
            "GetCurrentProductionTypeHash", "GetTurnsLeft", "HasBeenPlaced",
        });
        for _, bName in ipairs({ "BUILDING_WALLS", "BUILDING_CASTLE", "BUILDING_STAR_FORT" }) do
            local row = GameInfo.Buildings[bName];
            if row ~= nil then
                Try("P6", "CanProduce(" .. bName .. ")", function() return queue:CanProduce(row.Hash, true); end);
            end
        end
        for _, dName in ipairs({ "DISTRICT_CAMPUS", "DISTRICT_HOLY_SITE", "DISTRICT_ENCAMPMENT",
                                 "DISTRICT_INDUSTRIAL_ZONE", "DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR",
                                 "DISTRICT_THEATER", "DISTRICT_ENTERTAINMENT_COMPLEX", "DISTRICT_AQUEDUCT" }) do
            local row = GameInfo.Districts[dName];
            if row ~= nil then
                Try("P6", "CanProduce(" .. dName .. ")", function() return queue:CanProduce(row.Hash, true); end);
            end
        end
        for _, uName in ipairs({ "UNIT_WARRIOR", "UNIT_SWORDSMAN", "UNIT_MAN_AT_ARMS", "UNIT_MUSKETMAN",
                                 "UNIT_LINE_INFANTRY", "UNIT_INFANTRY", "UNIT_MECHANIZED_INFANTRY" }) do
            local row = GameInfo.Units[uName];
            if row ~= nil then
                Try("P6", "CanProduce(" .. uName .. ")", function() return queue:CanProduce(row.Hash, true); end);
            end
        end
        Try("P5", "GetCurrentProductionTypeHash()", function() return queue:GetCurrentProductionTypeHash(); end);
    end

    -- 建筑/区域读取方法（判断城墙段、专业化区域是否已建）
    local okB, bldgs = pcall(function() return pCity:GetBuildings(); end);
    if okB and bldgs ~= nil then
        ReportMethods("P17", bldgs, { "HasBuilding", "GetBuildingCount", "AddBuilding" });
        for _, bName in ipairs({ "BUILDING_WALLS", "BUILDING_CASTLE", "BUILDING_STAR_FORT" }) do
            local row = GameInfo.Buildings[bName];
            if row ~= nil then
                Try("P17", "HasBuilding(" .. bName .. ")", function() return bldgs:HasBuilding(row.Index); end);
            end
        end
    end
    local okD, dists = pcall(function() return pCity:GetDistricts(); end);
    if okD and dists ~= nil then
        ReportMethods("P18", dists, { "HasDistrict", "GetDistrict", "GetDistrictCount", "AddDistrict", "CanPlaceDistrict" });
        for _, dName in ipairs({ "DISTRICT_CAMPUS", "DISTRICT_HOLY_SITE", "DISTRICT_ENCAMPMENT",
                                 "DISTRICT_INDUSTRIAL_ZONE", "DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR",
                                 "DISTRICT_THEATER" }) do
            local row = GameInfo.Districts[dName];
            if row ~= nil then
                Try("P18", "HasDistrict(" .. dName .. ")", function() return dists:HasDistrict(row.Index); end);
            end
        end
    end

    -- P14 城市级挂修正器
    ReportMethods("P14", pCity, { "AttachModifierByID", "AttachModifier" });
end

local function ProbeUnits(playerID)
    -- P12 单位属性 + P19 Units:Create 方法
    local pPlayer = Players[playerID];
    if pPlayer == nil then
        return;
    end
    local okU, units = pcall(function() return pPlayer:GetUnits(); end);
    if not okU or units == nil then
        Log("P12", "GetUnits() 不可用: " .. tostring(units));
        return;
    end
    ReportMethods("P19", units, { "Create", "GetCount", "FindID" });

    local firstUnit = nil;
    for _, u in units:Members() do
        firstUnit = u;
        break;
    end
    if firstUnit == nil then
        Log("P12", "本地玩家没有单位，跳过属性测试");
        return;
    end
    Try("P12", "unit:GetType()", function() return firstUnit:GetType(); end);
    Try("P12", "unit:SetProperty('CCB_CS_PROBE_TMP',1)", function()
        firstUnit:SetProperty("CCB_CS_PROBE_TMP", 1);
        return "set ok";
    end);
    Try("P12", "unit:GetProperty('CCB_CS_PROBE_TMP')", function()
        return firstUnit:GetProperty("CCB_CS_PROBE_TMP");
    end);
    Try("P12", "unit:GetX()/GetY()", function()
        return tostring(firstUnit:GetX()) .. "," .. tostring(firstUnit:GetY());
    end);
end

local function ProbeReadOnlyInner()
    Log("=== 只读探针开始 ===");
    Log("SEED", "Game.GetLocalPlayer()=" .. tostring(Game.GetLocalPlayer()) ..
        " 当前回合=" .. tostring(SafeTurn()));

    ProbeWorldBuilder();
    ProbePlayerManagerAPIs();

    -- 时代变化事件是否存在
    Try("P11", "GameEvents.PlayerEraChanged 类型", function() return type(GameEvents.PlayerEraChanged); end);
    Try("P11", "GameEvents.OnPlayerCommandSetObjectState 类型", function() return type(GameEvents.OnPlayerCommandSetObjectState); end);
    Try("P11", "GameEvents.TechResearched 类型", function() return type(GameEvents.TechResearched); end);

    local localID = Game.GetLocalPlayer();
    if localID == nil or localID == -1 then
        Log("ERR", "本地玩家无效");
        return;
    end

    local okP, errP = pcall(ProbePlayer, localID);
    if not okP then Log("ERR", "ProbePlayer(本地) 出错: " .. tostring(errP)); end

    -- 本地玩家首都（CityBuildQueue / 建筑 / 区域 方法探针）
    local okCities, cities = pcall(function() return Players[localID]:GetCities(); end);
    if okCities and cities ~= nil then
        local cap = cities:GetCapitalCity();
        if cap ~= nil then
            local okC, errC = pcall(ProbeCity, localID, cap, "P2CITY-LOCAL");
            if not okC then Log("ERR", "ProbeCity(本地首都) 出错: " .. tostring(errC)); end
        else
            Log("P2CITY-LOCAL", "本地玩家没有首都");
        end
    end

    local okU, errU = pcall(ProbeUnits, localID);
    if not okU then Log("ERR", "ProbeUnits 出错: " .. tostring(errU)); end

    -- 所有城邦：宗主国 / 类型 / 可造清单
    local minorIDs = nil;
    local okMinor, res = pcall(function() return PlayerManager.GetAliveMinorIDs(); end);
    if okMinor then
        minorIDs = res;
    end
    if minorIDs == nil then
        Log("P15", "GetAliveMinorIDs 不可用，改用遍历 PlayerManager.GetAliveIDs 过滤");
        local okAll, all = pcall(function() return PlayerManager.GetAliveIDs(); end);
        if okAll and all ~= nil then
            minorIDs = {};
            for _, id in ipairs(all) do
                local p = Players[id];
                if p ~= nil then
                    local okMinor2, isMinor = pcall(function() return p:IsCityState(); end);
                    if okMinor2 and isMinor then
                        table.insert(minorIDs, id);
                    end
                end
            end
        end
    end

    if minorIDs == nil then
        Log("P15", "无法枚举城邦");
    else
        Log("P15", "存活城邦数=" .. tostring(#minorIDs));
        for _, csID in ipairs(minorIDs) do
            local pCS = Players[csID];
            if pCS ~= nil then
                Log("P13", "---- 城邦 playerID=" .. tostring(csID) .. " ----");
                local okP2, errP2 = pcall(ProbePlayer, csID);
                if not okP2 then Log("ERR", "ProbePlayer(" .. tostring(csID) .. ") 出错: " .. tostring(errP2)); end
                local okC, csCities = pcall(function() return pCS:GetCities(); end);
                if okC and csCities ~= nil then
                    local csCap = csCities:GetCapitalCity();
                    if csCap ~= nil then
                        local okC2, errC2 = pcall(ProbeCity, csID, csCap, "P6CITY-CS" .. tostring(csID));
                        if not okC2 then Log("ERR", "ProbeCity(" .. tostring(csID) .. ") 出错: " .. tostring(errC2)); end
                    else
                        Log("P6CITY-CS" .. tostring(csID), "该城邦没有首都（可能已被占领/未建城）");
                    end
                end
            end
        end
    end

    Log("=== 只读探针结束 ===");
end

-- 外层保护：任何一段出错都不影响已打印的内容，且把错误写进日志
local function ProbeReadOnly()
    local ok, err = pcall(ProbeReadOnlyInner);
    if not ok then
        Log("ERR", "只读探针被中断: " .. tostring(err));
    end
end

-- ===========================================================================
-- 可选：会改状态的探针（默认关闭，只在单人测试存档开）
-- ===========================================================================

local function MutateProbes()
    local localID = Game.GetLocalPlayer();
    if localID == nil or localID == -1 then
        return;
    end

    -- 找第一个有首都的城邦
    local csID, csCap = nil, nil;
    local okMinor, minorIDs = pcall(function() return PlayerManager.GetAliveMinorIDs(); end);
    if okMinor and minorIDs ~= nil then
        for _, id in ipairs(minorIDs) do
            local p = Players[id];
            if p ~= nil then
                local okC, csCities = pcall(function() return p:GetCities(); end);
                if okC and csCities ~= nil then
                    local cap = csCities:GetCapitalCity();
                    if cap ~= nil then
                        csID, csCap = id, cap;
                        break;
                    end
                end
            end
        end
    end
    if csID == nil then
        Log("MUT", "找不到可用城邦，跳过 mutation");
        return;
    end
    local pCS = Players[csID];
    Log("MUT", string.format("目标城邦 playerID=%s 城=%s", tostring(csID), tostring(csCap:GetName())));

    -- P4：WorldBuilder.UnitManager():Create 给城邦送 1 个勇士
    if not g_mutateState.P4Done then
        g_mutateState.P4Done = true;
        Try("P4", "WorldBuilder.UnitManager():Create(WARRIOR, csID, plot)", function()
            local row = GameInfo.Units["UNIT_WARRIOR"];
            local plot = Map.GetPlot(csCap:GetX(), csCap:GetY());
            local player, unitID = WorldBuilder.UnitManager():Create(row.Index, csID, plot);
            return "player=" .. tostring(player) .. " unitID=" .. tostring(unitID);
        end);
    end

    -- P5：给城邦塞 BUILDING_WALLS，看下一回合是否还在队列（AI 是否覆盖）
    if not g_mutateState.P5Done then
        g_mutateState.P5Done = true;
        local row = GameInfo.Buildings["BUILDING_WALLS"];
        local okB, has = pcall(function() return csCap:GetBuildings():HasBuilding(row.Index); end);
        Log("P5", "城邦已有远古城墙? " .. tostring(okB and has or "?"));
        if okB and not has then
            Try("P5", "CreateBuilding(BUILDING_WALLS)", function()
                csCap:GetBuildQueue():CreateBuilding(row.Index);
                return "已塞入队列";
            end);
            g_mutateState.P5ObserveTurns = 0;
        end
    else
        g_mutateState.P5ObserveTurns = (g_mutateState.P5ObserveTurns or 0) + 1;
        Try("P5", "观察队列当前生产（第 " .. tostring(g_mutateState.P5ObserveTurns) .. " 回合）", function()
            return csCap:GetBuildQueue():GetCurrentProductionTypeHash();
        end);
    end

    -- P10：给城邦加 5 金，看是否生效
    if not g_mutateState.P10Done then
        g_mutateState.P10Done = true;
        Try("P10", "城邦金库余额（加钱前）", function() return pCS:GetTreasury():GetGoldBalance(); end);
        Try("P10", "ChangeGoldBalance(+5)", function()
            pCS:GetTreasury():ChangeGoldBalance(5);
            return "已调用";
        end);
        Try("P10", "城邦金库余额（加钱后）", function() return pCS:GetTreasury():GetGoldBalance(); end);
    end
end

-- ===========================================================================
-- 事件钩子
-- ===========================================================================

local function OnTurnStarted(playerID)
    if not CCB_CS_PROBE_DEBUG then
        return;
    end
    -- 只跟本地玩家（简单、省日志）
    if playerID ~= Game.GetLocalPlayer() then
        return;
    end

    if not g_readOnlyDone then
        g_readOnlyDone = true;
        ProbeReadOnly();
    end

    if CCB_CS_PROBE_MUTATE then
        g_turnLogged = g_turnLogged + 1;
        if g_turnLogged <= 6 then
            Log("MUT", "第 " .. tostring(g_turnLogged) .. " 次 mutation 轮次");
            local okM, errM = pcall(MutateProbes);
            if not okM then Log("ERR", "MutateProbes 出错: " .. tostring(errM)); end
        end
    end
end

GameEvents.PlayerTurnStarted.Add(OnTurnStarted);

if CCB_CS_PROBE_DEBUG then
    print(TAG .. " 已注册（PlayerTurnStarted；MUTATE=" .. tostring(CCB_CS_PROBE_MUTATE) .. "）");
end
