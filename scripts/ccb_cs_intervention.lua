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

local function GrantBuilding(city, row)
	if city == nil or row == nil then return false end

	-- 主方案：进队列 + 立刻完工（探针 S0 已验证这两个 API 在 gameplay 可用）
	local queue = nil;
	pcall(function() queue = city:GetBuildQueue(); end );
	if queue ~= nil then
		pcall(function() queue:CreateBuilding(row.Index); end );
		pcall(function() queue:FinishProgress(); end );
		if HasBuilding(city, row.BuildingType) then
			Log("城墙已建成（CreateBuilding + FinishProgress）: " .. row.BuildingType);
			return true;
		end
	end

	-- 兜底 1：CreateIncompleteBuilding(hash, plotIndex, 100)
	local plotIndex = -1;
	pcall(function()
		local plot = Map.GetPlot(city:GetX(), city:GetY());
		if plot ~= nil then plotIndex = plot:GetIndex(); end
	end );
	if queue ~= nil and plotIndex >= 0 then
		pcall(function() queue:CreateIncompleteBuilding(row.Hash, plotIndex, 100); end );
		if HasBuilding(city, row.BuildingType) then
			Log("城墙已建成（CreateIncompleteBuilding）: " .. row.BuildingType);
			return true;
		end
	end

	-- 兜底 2：WorldBuilder 直接造（游戏实时库/编辑器脚本里用的那一套）
	local okWb, wbRes = pcall(function()
		local cm = WorldBuilder.CityManager();
		local wbCity = cm:GetCity(city:GetOwner(), city:GetID());
		if wbCity == nil then return "GetCity=nil" end
		cm:CreateBuilding(wbCity, row.BuildingType, 100, plotIndex);
		return "ok";
	end );
	if HasBuilding(city, row.BuildingType) then
		Log("城墙已建成（WorldBuilder）: " .. row.BuildingType);
		return true;
	end
	Log(string.format("⚠ 城墙未能建成：%s（WorldBuilder 返回 %s）", row.BuildingType, tostring(wbRes)));
	return false;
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

local function TechEra(player)
	local best = GameInfo.Eras[GameConfiguration.GetStartEra()] or GameInfo.Eras["ERA_ANCIENT"];
	local known = player:GetTechs();
	for tech in GameInfo.Technologies() do
		local era = tech.EraType and GameInfo.Eras[tech.EraType];
		if era and era.ChronologyIndex > best.ChronologyIndex and known:HasTech(tech.Index) then
			best = era;
		end
	end
	return best.EraType;
end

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

local function LandSlot(plot, csID)
	if plot:GetOwner() ~= csID or plot:IsWater() or plot:IsMountain() or plot:IsImpassable() then return false; end
	for _, unit in ipairs(Units.GetUnitsInPlot(plot) or {}) do
		if unit:GetOwner() ~= csID or unit:GetCombat() > 0 then return false; end
	end
	return true;
end

local function DoArmy(id, csID, plan)
	local era = TechEra(Players[id]);
	local names = armies[era];
	if not names then return false, "UNITS"; end
	local slots = {};
	for _, p in ipairs(Nearby(plan.cap)) do
		if LandSlot(p, csID) then table.insert(slots, p); end
	end
	if #slots < 2 then return false, "SLOTS"; end

	local units = Players[csID]:GetUnits();
	local created = {};
	local function SpawnPair()
		local used = {};
		for i, name in ipairs(names) do
			local row = GameInfo.Units[name];
			if not row then return false; end
			for _, p in ipairs(slots) do
				if not used[p:GetIndex()] then
					local ok, _, uid = pcall(function()
						return WorldBuilder.UnitManager():Create(row.Index, csID, p);
					end);
					local unit = ok and uid ~= nil and units:FindID(uid) or nil;
					-- 沿用旧版第二种创建接口。已经返回 ID 时不重复创建。
					if not unit and (not ok or uid == nil) and units.Create then
						local alt, result = pcall(function() return units:Create(row.Index, p); end);
						if alt and result then unit = result; end
					end
					if unit then
						created[i] = unit;
						used[p:GetIndex()] = true;
						unit:SetProperty(PROP_GIFT_UNIT, 1);
						break;
					end
				end
			end
			if not created[i] then return false; end
		end
		return true;
	end
	local ok, done = pcall(SpawnPair);
	if not ok or not done then
		for _, unit in ipairs(created) do
			local removed, err = pcall(function() units:Destroy(unit); end);
			if not removed then Log("出兵回滚失败 " .. tostring(err)); end
		end
		Log("未能完整出兵 " .. tostring(done));
		return false, "UNITS";
	end
	Log(string.format("组建军队 城邦=%d 科技时代=%s 单位=%s,%s", csID, era, names[1], names[2]));
	return true;
end

-- 2026-12-19 只在首都辖地尝试。采用原版 BlackDeathScenario_Support.lua 的
-- gameplay 签名 (city, district.Index, 100, plotIndex)，不走有崩溃记录的生产队列入口。
local function CanTry(plot, csID, cap, row)
	if plot:GetOwner() ~= csID or plot:IsCity() or plot:IsNaturalWonder() then return false; end
	if Cities and Cities.GetPlotPurchaseCity then
		local owner = Cities.GetPlotPurchaseCity(plot);
		if owner and owner:GetID() ~= cap:GetID() then return false; end
	end
	local existing = plot:GetDistrictType();
	if existing >= 0 then return existing == row.Index; end
	if plot:IsWater() ~= (row.DistrictType == "DISTRICT_HARBOR") then return false; end
	if plot:IsMountain() or plot:IsImpassable() then return false; end
	if plot.GetWonderType and (plot:GetWonderType() or -1) >= 0 then return false; end
	return true;
end

local function PlaceDistrict(csID, cap, row, plots)
	local reason = "SITE";
	local tech, civic;
	local function Try()
		for _, plot in ipairs(plots) do
			if CanTry(plot, csID, cap, row) then
				local ok, status, need = pcall(function()
					return WorldBuilder.CityManager():CreateDistrict(cap, row.Index, 100, plot:GetIndex());
				end);
				if not ok then
					Log("区域放置接口失败 " .. tostring(status));
					return false, "BUILD";
				end
				if R.Complete(cap, row) then
					Log(string.format("区域完工 城邦=%d 区域=%s 地块=%d", csID, row.DistrictType, plot:GetIndex()));
					return true;
				end
				if status == true then return false, "BUILD"; end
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
	local plots = Nearby(plan.cap);
	local failure = "SITE";
	for _, name in ipairs(plan.choices) do
		local ok, why = PlaceDistrict(csID, plan.cap, GameInfo.Districts[name], plots);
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

local function Execute(id, csID, command, plan)
	if command == "ARMY" then return DoArmy(id, csID, plan); end
	if command == "DISTRICT" then return DoDistrict(csID, plan); end
	return GrantBuilding(plan.cap, plan.wall), "BUILD";
end

local function Process(id, csID, command, args)
	if args.playerID ~= id or args.turn ~= Game.GetCurrentGameTurn() then return "STALE"; end
	local minor = false;
	for _, candidate in ipairs(PlayerManager.GetAliveMinorIDs()) do
		if candidate == csID then minor = true; break; end
	end
	if not minor then return "CITY"; end
	local reason, plan = R.Check(id, csID, command);
	if reason then return reason; end
	if command == "DISTRICT" then
		if args.world ~= plan.world or args.mode ~= plan.mode then return "STALE"; end
		if plan.mode == "CUSTOM" then
			local found = false;
			for _, name in ipairs(plan.choices) do
				if name == args.districtType then found = true; break; end
			end
			if not found then return "STALE"; end
			plan.choices = { args.districtType };
		elseif args.districtType ~= nil then
			return "STALE";
		end
	end

	local actor, cs = Players[id], Players[csID];
	if not ChangeFavor(actor, -R.Cost) then return "PAY"; end
	local ok, done, why = pcall(Execute, id, csID, command, plan);
	if not ok or not done then
		if not ok then Log("执行异常 " .. tostring(done)); end
		if not ChangeFavor(actor, R.Cost) then return "REFUND"; end
		return why or "BUILD";
	end
	if command == "DISTRICT" then
		cs:SetProperty(R.WorldKey, plan.world);
	else
		cs:SetProperty(R.Cooldown[command].key, plan.turn);
	end
	Log(string.format("成功 %s 玩家=%d 城邦=%d 回合=%d 世界时代=%s 费用=%d",
		command, id, csID, plan.turn, tostring(plan.world), R.Cost));
end

local function OnCCBCSCommand(id, args)
	if type(args) ~= "table" then return; end
	local command, csID = args.ccbCSCommand, args.csPlayerID;
	if command ~= "ARMY" and command ~= "DISTRICT" and command ~= "DEFENSE" then return; end
	if type(csID) ~= "number" or type(id) ~= "number" or id < 0 or not Players[id] then return; end
	local ok, reason = pcall(Process, id, csID, command, args);
	if not ok then Log("命令异常 " .. tostring(reason)); reason = "BUILD"; end
	if reason then
		Log(string.format("拒绝 %s 玩家=%d 城邦=%d 原因=%s", command, id, csID, reason));
	end
	-- 仅显示结果，不让本地界面回调决定执行是否成功。
	if ExposedMembers and ExposedMembers.CCB_CS_Result then
		pcall(ExposedMembers.CCB_CS_Result, id, csID, command, reason);
	end
end

GameEvents.OnPlayerCommandSetObjectState.Add(OnCCBCSCommand);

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

-- 2026-12-19 对齐 GS 顶栏回合。只在正常回合开始发放，读档不补发过去回合。
local function DisplayTurn(turn)
	if GameCapabilities and GameCapabilities.HasCapability("CAPABILITY_DISPLAY_NORMALIZED_TURN") then
		return turn - GameConfiguration.GetStartTurn() + 1;
	end
	return turn;
end

local strategic = { "RESOURCE_HORSES", "RESOURCE_IRON", "RESOURCE_NITER", "RESOURCE_OIL" };
local function Supply(cs, turn)
	if DisplayTurn(turn) < R.Param("RESOURCE_START_TURN", 31) then return; end
	local amount = R.Param("RESOURCE_AMOUNT", 2);
	local resources = cs:GetResources();
	for _, name in ipairs(strategic) do
		local row = GameInfo.Resources[name];
		local key = "CCB_CS_SUPPLY_" .. name;
		if row and cs:GetProperty(key) ~= turn then
			local ok, err = pcall(function() resources:ChangeResourceAmount(row.Index, amount); end);
			if ok then cs:SetProperty(key, turn);
			else Log("战略资源发放失败 " .. name .. " " .. tostring(err)); end
		end
	end
end

local function OnTurnStarted()
	local turn = Game.GetCurrentGameTurn();
	for _, id in ipairs(PlayerManager.GetAliveMinorIDs()) do
		local cs = Players[id];
		if cs then
			local ok, err = pcall(Supply, cs, turn);
			if not ok then Log("城邦补给异常 " .. tostring(err)); end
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
Log(string.format("城邦干预 v2 就绪 费用=%d 防线=%d 军队=%d 区域=每城邦每世界时代一次 资源=T%d起每种%d",
	R.Cost, R.Cooldown.DEFENSE.turns, R.Cooldown.ARMY.turns, R.Param("RESOURCE_START_TURN",31), R.Param("RESOURCE_AMOUNT",2)));
