-- 2026-12-19 CCB 1.9 WIP 城邦干预。玩法层复核发令者、余额和城邦状态。
include("CCB_CS_Rules.lua");
local R = CCB_CS_Rules;
local PROP_GIFT_UNIT = "CCB_CS_GIFT";
local PROP_URBAN_DEF = "CCB_CS_URBAN_DEF";
local function Log(s) print("[CCB-CS] " .. tostring(s)); end

local function GetSuzerain(id) return Players[id]:GetInfluence():GetSuzerain(); end
local function GetPropInt(player, key) return player:GetProperty(key); end
local function SetPropInt(player, key, value) player:SetProperty(key, value); end

local function HasTech(id, name)
	local row = GameInfo.Technologies[name];
	return row and Players[id]:GetTechs():HasTech(row.Index);
end

local function HasBuilding(city, name)
	local row = GameInfo.Buildings[name];
	return row and city and city:GetBuildings():HasBuilding(row.Index);
end

-- 2026-12-27 与 bbg_script 一样按建筑 Index 直接授予。绝不推进或结束 AI 的当前生产。
local function GrantBuilding(city, row)
	if not city or not row or not row.Index or row.Index < 0 then return false, "BUILD"; end
	local queue = city:GetBuildQueue();
	if not queue or not queue.CreateBuilding then return false, "BUILD"; end
	Log("修墙开始 " .. row.BuildingType);
	local ok, result = pcall(function() return queue:CreateBuilding(row.Index); end);
	local built = HasBuilding(city, row.BuildingType);
	Log("修墙回查 " .. row.BuildingType .. " 完成=" .. tostring(built) .. " 返回=" .. tostring(result));
	if not ok then Log("修墙接口异常 " .. tostring(result)); end
	if not built then return false, "BUILD"; end
	return true;
end

-- 2026-12-19 按宗主国已完成科技的最高时代选兵，跨时代提前研究也计入。
-- 只以开局时代为下限，决不使用可能由市政推进的 Player:GetEra()。
local armies = {
	ERA_ANCIENT      = { "UNIT_WARRIOR",       "UNIT_WARRIOR" },
	ERA_CLASSICAL    = { "UNIT_WARRIOR",       "UNIT_WARRIOR" },
	ERA_MEDIEVAL     = { "UNIT_SWORDSMAN",     "UNIT_MAN_AT_ARMS" },
	ERA_RENAISSANCE  = { "UNIT_MAN_AT_ARMS",   "UNIT_MUSKETMAN" },
	ERA_INDUSTRIAL   = { "UNIT_MUSKETMAN",     "UNIT_LINE_INFANTRY" },
	ERA_MODERN       = { "UNIT_LINE_INFANTRY", "UNIT_INFANTRY" },
	ERA_ATOMIC       = { "UNIT_INFANTRY",      "UNIT_MECHANIZED_INFANTRY" },
	ERA_INFORMATION  = { "UNIT_MECHANIZED_INFANTRY", "UNIT_MECHANIZED_INFANTRY" },
	ERA_FUTURE       = { "UNIT_MECHANIZED_INFANTRY", "UNIT_MECHANIZED_INFANTRY" }
};

-- 从市中心按六边形逐环遍历，固定方向，去掉边界环绕造成的重复格。
local function Nearby(city)
	local center = Map.GetPlot(city:GetX(), city:GetY());
	local plots = { center };
	local seen = { [center:GetIndex()] = true };
	local first = 1;
	for radius = 1, 3 do
		local last = #plots;
		for i = first, last do
			local p = plots[i];
			for dir = 0, 5 do
				local adj = Map.GetAdjacentPlot(p:GetX(), p:GetY(), dir);
				if adj and not seen[adj:GetIndex()] then
					seen[adj:GetIndex()] = true;
					table.insert(plots, adj);
				end
			end
		end
		first = last + 1;
	end
	return plots;
end

-- 2026-12-27 两个空位和兵种均先验证，生成前再查。避免创建失败时换接口重复生成。
local function LandSlot(plot, csID)
	if plot:GetOwner() ~= csID or plot:IsWater() or plot:IsMountain() or plot:IsImpassable() then return false; end
	if plot.GetUnitCount and plot:GetUnitCount() > 0 then return false; end
	local units = Units.GetUnitsInPlot(plot);
	return units == nil or next(units) == nil;
end

local function PlanArmy(csID, plan)
	local names = armies[plan.priceEra];
	if not names or not UnitManager or not UnitManager.InitUnit or not UnitManager.Kill then return "UNITS"; end
	for _, name in ipairs(names) do
		local row = GameInfo.Units[name];
		if not row or not row.Index or row.Index < 0 then return "UNITS"; end
	end
	plan.slots = {};
	for _, plot in ipairs(Nearby(plan.cap)) do
		if LandSlot(plot, csID) then
			table.insert(plan.slots, plot);
			if #plan.slots == 2 then return nil; end
		end
	end
	return "SLOTS";
end

local function DoArmy(csID, plan)
	local names = armies[plan.priceEra];
	local units = Players[csID]:GetUnits();
	local created = {};
	local function SpawnPair()
		for i, name in ipairs(names) do
			local p = plan.slots[i];
			if not LandSlot(p, csID) then return false; end
			Log(string.format("出兵开始 城邦=%d 序号=%d 类型=%s 地块=%d", csID, i, name, p:GetIndex()));
			-- 原版 AustraliaScenario.lua 的 Gameplay 入口，指定玩家、兵种和坐标。
			local unit = UnitManager.InitUnit(csID, name, p:GetX(), p:GetY());
			if not unit or unit:GetOwner() ~= csID then return false; end
			local uid = unit:GetID();
			if not uid or uid < 0 or uid == created[1] then return false; end
			created[i] = uid;
			local live = units:FindID(uid);
			if not live or live:GetType() ~= GameInfo.Units[name].Index
				or live:GetX() ~= p:GetX() or live:GetY() ~= p:GetY() then return false; end
			live:SetProperty(PROP_GIFT_UNIT, 1);
			Log("出兵回查 单位=" .. tostring(uid));
		end
		return true;
	end
	local ok, done = pcall(SpawnPair);
	if ok and done then return true; end
	-- 只按本次返回的城邦单位 ID 逆序回滚，删除后不再访问旧句柄。
	for i = #created, 1, -1 do
		local uid = created[i];
		Log("出兵回滚 单位=" .. tostring(uid));
		local okKill, removed = pcall(function()
			local unit = units:FindID(uid);
			if unit and unit:GetOwner() == csID then UnitManager.Kill(unit); end
			return units:FindID(uid) == nil;
		end);
		if not okKill or not removed then Log("出兵回滚失败 " .. tostring(removed)); end
	end
	Log("未能完整出兵 " .. tostring(done));
	return false, "UNITS";
end

-- 2026-12-27 先筛选城邦实际可用的地块。仅最终放置使用已实测的 Gameplay 接口。
local function CanTry(plot, csID, cap, row)
	if plot:GetOwner() ~= csID or plot:IsCity() or plot:IsNaturalWonder() then return false; end
	if plot:IsMountain() or plot:IsImpassable() or plot:GetDistrictType() >= 0 then return false; end
	if plot.GetWonderType and (plot:GetWonderType() or -1) >= 0 then return false; end
	if Cities and Cities.GetPlotPurchaseCity then
		local city = Cities.GetPlotPurchaseCity(plot);
		if city and (city:GetOwner() ~= csID or city:GetID() ~= cap:GetID()) then return false; end
	end
	local res = plot:GetResourceType();
	if res and res >= 0 then
		local info = GameInfo.Resources[res];
		if not info or info.ResourceClassType ~= "RESOURCECLASS_BONUS" then return false; end
	end
	local name = row.DistrictType;
	local harbor = name == "DISTRICT_HARBOR";
	if plot:IsWater() ~= harbor then return false; end
	if harbor and not plot:IsLake() and plot:GetTerrainType() ~= GameInfo.Terrains.TERRAIN_COAST.Index then
		return false;
	end
	local aqueduct = name == "DISTRICT_AQUEDUCT";
	local noCity = name == "DISTRICT_ENCAMPMENT" or row.NoAdjacentCity == true or row.NoAdjacentCity == 1;
	if not (harbor or aqueduct or noCity) then return true; end
	local land, byCapital, water = false, false, false;
	for dir = 0, 5 do
		local adj = Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), dir);
		if adj then
			if noCity and adj:IsCity() then return false; end
			if not adj:IsWater() then land = true; end
			if adj:GetX() == cap:GetX() and adj:GetY() == cap:GetY() then
				byCapital = true;
			elseif aqueduct then
				local index = adj:GetFeatureType();
				local feature = index and index >= 0 and GameInfo.Features[index];
				if adj:IsMountain() or adj:IsLake() or (feature and feature.FeatureType == "FEATURE_OASIS") then
					water = true;
				end
			end
		end
	end
	if harbor then return land; end
	-- 河流与市中心是否共用唯一的河边等细则由引擎终审。
	if aqueduct then return byCapital and (water or plot:IsRiver()); end
	return true;
end

local function PlanDistrict(csID, plan)
	local plots = Nearby(plan.cap);
	plan.sites = {};
	for _, name in ipairs(plan.choices) do
		local row = GameInfo.Districts[name];
		-- 已开工的同类区域也不重复创建，不接管 AI 的在建项目。
		if row and row.Index and row.Index >= 0 and not plan.cap:GetDistricts():HasDistrict(row.Index) then
			local sites = {};
			for _, plot in ipairs(plots) do
				if CanTry(plot, csID, plan.cap, row) then table.insert(sites, plot); end
			end
			if #sites > 0 then table.insert(plan.sites, {row=row, plots=sites}); end
		end
	end
	if #plan.sites == 0 then return "SITE"; end
end

local function PlaceDistrict(csID, cap, row, plots)
	local reason = "SITE";
	local tech, civic;
	local function Try()
		for _, plot in ipairs(plots) do
			if cap:GetDistricts():HasDistrict(row.Index) then return false, "BUILD"; end
			if CanTry(plot, csID, cap, row) then
				Log(string.format("区域开始 城邦=%d 类型=%s 地块=%d", csID, row.DistrictType, plot:GetIndex()));
				local ok, status, need = pcall(function()
					return WorldBuilder.CityManager():CreateDistrict(cap, row.Index, 100, plot:GetIndex());
				end);
				if R.Complete(cap, row) then
					Log(string.format("区域完工 城邦=%d 区域=%s 地块=%d", csID, row.DistrictType, plot:GetIndex()));
					return true;
				end
				if not ok or status == true then
					Log("区域放置未确认 " .. tostring(status));
					return false, "BUILD";
				end
				if type(need) == "table" then
					if (need.NeededPopulation or 0) > cap:GetPopulation() then
						reason = "POP";
					else
						if (need.NeededTech or -1) >= 0 then tech = need.NeededTech; end
						if (need.NeededCivic or -1) >= 0 then civic = need.NeededCivic; end
					end
				end
			end
		end
		return false, reason;
	end
	local done, why = Try();
	if done or why ~= "SITE" or not (tech or civic) then return done, why; end
	-- 沿用已开启的前置援助。只补目标区域本身缺少的前置，不增人口。
	if R.Param("GRANT_DISTRICT_PREREQ", 1) ~= 1 then return false, "PREREQ"; end
	local t = row.PrereqTech and GameInfo.Technologies[row.PrereqTech];
	local c = row.PrereqCivic and GameInfo.Civics[row.PrereqCivic];
	Log(string.format("区域前置检查 城邦=%d 类型=%s", csID, row.DistrictType));
	local pm = WorldBuilder.PlayerManager();
	if tech and t and tech == t.Index and not HasTech(csID, row.PrereqTech) then
		pm:SetPlayerHasTech(csID, tech, 100);
	elseif civic and c and civic == c.Index and not Players[csID]:GetCulture():HasCivic(civic) then
		pm:SetPlayerHasCivic(csID, civic, 100);
	else
		return false, "PREREQ";
	end
	Log(string.format("区域前置援助 城邦=%d 区域=%s", csID, row.DistrictType));
	return Try();
end

local function DoDistrict(csID, plan)
	local failure = "SITE";
	for _, site in ipairs(plan.sites) do
		local ok, why = PlaceDistrict(csID, plan.cap, site.row, site.plots);
		if ok then return true; end
		if why == "BUILD" then return false, why; end
		if why ~= "SITE" then failure = why; end
	end
	return false, failure;
end

-- 2026-12-19 余额由游戏重新读取。ChangeFavor 发生异常时不继续执行。
local function ChangeFavor(player, delta)
	if delta == 0 then return true; end
	local ok, result = pcall(function() return player:GetDiplomacy():ChangeFavor(delta); end);
	if not ok or result == false then
		Log(string.format("外交支持变动失败 delta=%d err=%s", delta, tostring(result)));
		return false;
	end
	return true;
end

local function Execute(csID, command, plan)
	if command == "ARMY" then return DoArmy(csID, plan); end
	if command == "DISTRICT" then return DoDistrict(csID, plan); end
	return GrantBuilding(plan.cap, plan.wall);
end

local function Process(id, csID, command, args)
	if args.playerID ~= id or args.turn ~= Game.GetCurrentGameTurn() then return "STALE"; end
	local minor = false;
	for _, candidate in ipairs(PlayerManager.GetAliveMinorIDs()) do
		if candidate == csID then minor = true; break end
	end
	if not minor then return "CITY"; end
	local reason, plan = R.Check(id, csID, command, Log);
	if reason then return reason; end
	if plan.cap:GetOwner() ~= csID then return "CITY"; end
	if args.priceEra ~= plan.priceEra then return "STALE"; end
	if command == "DISTRICT" then
		if args.world ~= plan.world or args.mode ~= plan.mode then return "STALE"; end
		if plan.mode == "CUSTOM" then
			local found = false;
			for _, name in ipairs(plan.choices) do
				if name == args.districtType then found = true; break end
			end
			if not found then return "STALE"; end
			plan.choices = { args.districtType };
		elseif args.districtType ~= nil then
			return "STALE";
		end
		reason = PlanDistrict(csID, plan);
	elseif command == "ARMY" then
		reason = PlanArmy(csID, plan);
	end
	if reason then return reason; end

	local actor, cs = Players[id], Players[csID];
	Log(string.format("预检通过 %s 计价时代=%s 开始扣费=%d", command, plan.priceEra, plan.cost));
	if not ChangeFavor(actor, -plan.cost) then return "PAY"; end
	Log("已扣费，开始执行 " .. command);
	local ok, done, why = pcall(Execute, csID, command, plan);
	if not ok or not done then
		if not ok then Log("执行异常 " .. tostring(done)); end
		Log("开始退款 " .. command);
		if not ChangeFavor(actor, plan.cost) then return "REFUND"; end
		Log(string.format("已退款 %s 玩家=%d 城邦=%d 计价时代=%s 费用=%d",
			command, id, csID, plan.priceEra, plan.cost));
		return why or "BUILD";
	end
	Log("写入冷却 " .. command);
	if command == "DISTRICT" then
		cs:SetProperty(R.WorldKey, plan.world);
	else
		cs:SetProperty(R.Cooldown[command].key, plan.turn);
	end
	Log(string.format("成功 %s 玩家=%d 城邦=%d 回合=%d 世界时代=%s 计价时代=%s 费用=%d",
		command, id, csID, plan.turn, tostring(plan.world), plan.priceEra, plan.cost));
end

local function OnCCBCSCommand(id, args)
	if type(args) ~= "table" then return; end
	local command, csID = args.ccbCSCommand, args.csPlayerID;
	if command ~= "ARMY" and command ~= "DISTRICT" and command ~= "DEFENSE" then return; end
	if type(csID) ~= "number" or type(id) ~= "number" or id < 0 or not Players[id] then return; end
	Log(string.format("收到 %s 玩家=%d 城邦=%d 回合=%s 序号=%s", command, id, csID, tostring(args.turn), tostring(args.token)));
	local ok, reason = pcall(Process, id, csID, command, args);
	if not ok then Log("命令异常 " .. tostring(reason)); reason = "BUILD"; end
	if reason then
		Log(string.format("拒绝 %s 玩家=%d 城邦=%d 原因=%s", command, id, csID, reason));
	end
	-- 2026-12-27 不在 GameCore 的操作事件里回调 UI。回执序号只关联界面，不参与规则。
	if ExposedMembers and type(args.token) == "number" then
		ExposedMembers[R.ReplyKey(id)] = { command=command, cs=csID, turn=args.turn, token=args.token, reason=reason };
	end
end

GameEvents.CCB_CityStateIntervention.Add(OnCCBCSCommand);

local function DoUrbanDefensesFor(csPlayerID, pCS, cap)
	local suz = GetSuzerain(csPlayerID);
	if suz == nil or suz < 0 then return end
	if GetPropInt(pCS, PROP_URBAN_DEF) ~= nil then return end            -- 已经给过
	if not HasBuilding(cap, "BUILDING_STAR_FORT") then return end       -- 需要文艺复兴城墙
	if not HasTech(suz, "TECH_STEEL") then return end                   -- 需要宗主国的钢铁科技

	local ok = pcall(function() pCS:AttachModifierByID("CCB_MOD_CS_URBAN_DEFENSES"); end );
	if ok then
		SetPropInt(pCS, PROP_URBAN_DEF, 1);
		Log(string.format("钢铁城墙：城邦=%d 已获得城市防御（宗主=%d 完成钢铁）", csPlayerID, suz));
	else
		Log(string.format("⚠ 钢铁城墙挂载失败：城邦=%d", csPlayerID));
	end
end

local function DoGiftUnitCompensation(csPlayerID, pCS)
	local okU, units = pcall(function() return pCS:GetUnits(); end );
	if not okU or units == nil then return end

	local total, count = 0, 0;
	for _, unit in units:Members() do
		local marked = false;
		pcall(function() marked = (unit:GetProperty(PROP_GIFT_UNIT) == 1); end );
		if marked then
			local okT, typeIndex = pcall(function() return unit:GetType(); end );
			local row = (okT and typeIndex ~= nil) and GameInfo.Units[typeIndex] or nil;
			local m = (row ~= nil) and row.Maintenance or nil;
			if type(m) == "number" and m > 0 then
				total = total + m;
			end
			count = count + 1;
		end
	end

	if total > 0 then
		local okG = pcall(function() pCS:GetTreasury():ChangeGoldBalance(total); end );
		if okG then
			Log(string.format("军费补偿：城邦=%d 单位=%d 补 %d 金", csPlayerID, count, total));
		end
	end
end

-- 2026-12-23 移除 T31 战略资源补正，保留钢铁城防与赠兵军费补偿。
local function OnTurnStarted()
	local turn = Game.GetCurrentGameTurn();
	for _, id in ipairs(PlayerManager.GetAliveMinorIDs()) do
		local cs = Players[id];
		if cs then
			local cap = cs:GetCities():GetCapitalCity();
			if cap then pcall(DoUrbanDefensesFor, id, cs, cap); end
			if cs:GetProperty("CCB_CS_UPKEEP_TURN") ~= turn then
				local paid, why = pcall(DoGiftUnitCompensation, id, cs);
				if paid then cs:SetProperty("CCB_CS_UPKEEP_TURN", turn);
				else Log("军费补偿异常 " .. tostring(why)); end
			end
		end
	end
end

GameEvents.OnGameTurnStarted.Add(OnTurnStarted);
Log(string.format("城邦干预 v4 就绪 按时代收费 防线=%d 军队=%d 区域=每城邦每世界时代一次",
	R.Cooldown.DEFENSE.turns, R.Cooldown.ARMY.turns));
