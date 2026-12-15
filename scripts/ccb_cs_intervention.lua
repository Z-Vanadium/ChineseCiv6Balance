--==============================================================================================
-- CCB 1.9：城邦外交干预 —— 玩法层（gameplay）· S2
--
-- 用户 2026-12-16 定稿规则（S2 实现到「巩固防线」+「组建军队」；「发展区域」在 S3）：
--   ① 三个按钮只在城邦详情页出现、只有宗主国可点（UI 侧已做；本文件再复核一次宗主国）
--   ② 货币 = 外交支持，每次干预扣 1（COST_FAVOR，后续会加大；用修正器 CCB_MOD_CS_FAVOR_COST 实现）
--   ③ 巩固防线：冷却 10 回合；城墙立刻出现；
--        时代门控（用**玩家**时代 + **城邦**科技两道门槛）：
--          古典(≥1)   → BUILDING_WALLS     (需 TECH_MASONRY)
--          中世纪(≥2) → BUILDING_CASTLE    (需 TECH_CASTLES)
--          文艺复兴(≥3)→ BUILDING_STAR_FORT (需 TECH_SIEGE_TACTICS)
--        「钢铁城墙」= 科技 STEEL 给的城市防御（不是新建筑）：
--        宗主国完成 TECH_STEEL 且城邦已有星形要塞 → 立刻把 CCB_MOD_CS_URBAN_DEFENSES
--        挂到城邦玩家身上（照抄 STEEL_UNLOCK_URBAN_DEFENSES 的效果，DefenseValue=300）
--   ④ 组建军队：冷却 10 回合；按**玩家**时代给 2 个近战单位（见 ARMY_BY_ERA）；
--        我方赠送的单位不占城邦维护金 → 单位打 CCB_CS_GIFT 标记，每回合把维护金补给城邦
--
-- 探针 S0 已实测可用的 API：GetInfluence():GetSuzerain() / Player:GetEra() / GetTechs():HasTech()
-- GetTreasury():ChangeGoldBalance() / GetBuildQueue():CreateBuilding()+FinishProgress() /
-- GetBuildings():HasBuilding() / Player:GetUnits():FindID() / unit:SetProperty() /
-- Player:AttachModifierByID() / WorldBuilder.UnitManager():Create() / PlayerManager.GetAliveMinorIDs()
-- 不可用（UI 专用）：Player:GetFavor()（⇒ 外交支持只由 UI 侧读取显示）、GetBuildQueue():CanProduce()
--==============================================================================================

local CCB_CS_TAG = "[CCB-CS]";

-- 数值统一走 GlobalParameters（数据层 sql/CCB_CityStateIntervention.sql；
-- 仿 knowledge\城邦任务协商 的 CQR_* 做法）→ 以后调"外交支持成本 / 冷却 / 每时代次数"只改 SQL 数字
local function GetParam(name:string, default:number)
	local ok, v = pcall(function() return GlobalParameters[name]; end );
	if ok and v ~= nil then
		if type(v) == "number" then return v end
		local n = tonumber(v);
		if n ~= nil then return n end
	end
	return default;
end

local COST_FAVOR       = GetParam("CCB_CS_FAVOR_COST",        1);  -- 每次干预扣多少外交支持
local WALL_COOLDOWN    = GetParam("CCB_CS_WALL_COOLDOWN",    10);  -- 「巩固防线」冷却回合
local ARMY_COOLDOWN    = GetParam("CCB_CS_ARMY_COOLDOWN",    10);  -- 「组建军队」冷却回合
local DISTRICT_PER_ERA = GetParam("CCB_CS_DISTRICT_PER_ERA",  1);  -- 「发展区域」每时代机会数（目前每时代 1 次）

local PROP_WALL_TURN  = "CCB_CS_WALL_TURN";    -- 记在**城邦玩家**身上
local PROP_ARMY_TURN  = "CCB_CS_ARMY_TURN";
local PROP_GIFT_UNIT  = "CCB_CS_GIFT";         -- 记在**单位**身上（免维护费标记）
local PROP_URBAN_DEF  = "CCB_CS_URBAN_DEF";    -- 记在城邦玩家身上（钢铁城墙已给过）
local PROP_DIST_ERA   = "CCB_CS_DISTRICT_ERA"; -- 记在**请求者**身上：最近一次用掉「发展区域」机会的时代

-- 城邦类型 → 专业化区域（用户 2026-12-16 定稿；宗教城邦＝圣地）
-- 城邦类型取自「领袖的 InheritFrom」，与 UI 侧 CityStates.lua 的 GetCityStateType 同法
local SPEC_BY_KIND = {
	MILITARISTIC = { "DISTRICT_ENCAMPMENT" },
	INDUSTRIAL   = { "DISTRICT_INDUSTRIAL_ZONE" },
	TRADE        = { "DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR" },   -- 商业型要两个都建完
	CULTURE      = { "DISTRICT_THEATER" },
	SCIENTIFIC   = { "DISTRICT_CAMPUS" },
	RELIGIOUS    = { "DISTRICT_HOLY_SITE" },
};

-- 专业化区域都已建成后，玩家可**自定义**的区域候选（S3b 的备选清单）
local CUSTOM_DISTRICTS = {
	"DISTRICT_CAMPUS", "DISTRICT_HOLY_SITE", "DISTRICT_ENCAMPMENT", "DISTRICT_INDUSTRIAL_ZONE",
	"DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR", "DISTRICT_THEATER",
	"DISTRICT_ENTERTAINMENT_COMPLEX", "DISTRICT_AQUEDUCT",
};

-- 城墙三段：building / 需要的城邦科技 / 需要的玩家时代（0=远古 1=古典 2=中世纪 3=文艺复兴 …）
local WALL_TIERS = {
	{ building = "BUILDING_WALLS",     tech = "TECH_MASONRY",       era = 1 },
	{ building = "BUILDING_CASTLE",    tech = "TECH_CASTLES",       era = 2 },
	{ building = "BUILDING_STAR_FORT", tech = "TECH_SIEGE_TACTICS", era = 3 },
};

-- 按**玩家**时代给 2 个近战单位（索引 = Player:GetEra() 的值；S0 探针实测：远古=0、中世纪=2）
local ARMY_BY_ERA = {
	[0] = { "UNIT_WARRIOR",             "UNIT_WARRIOR" },              -- 远古：2 勇士
	[1] = { "UNIT_SWORDSMAN",           "UNIT_WARRIOR" },              -- 古典：1 剑客 + 1 勇士
	[2] = { "UNIT_MAN_AT_ARMS",         "UNIT_MAN_AT_ARMS" },          -- 中世纪：2 披甲战士
	[3] = { "UNIT_MUSKETMAN",           "UNIT_MUSKETMAN" },            -- 文艺复兴：2 火枪手
	[4] = { "UNIT_LINE_INFANTRY",       "UNIT_LINE_INFANTRY" },        -- 工业：2 线列步兵
	[5] = { "UNIT_INFANTRY",            "UNIT_INFANTRY" },             -- 现代：2 步兵
	[6] = { "UNIT_MECHANIZED_INFANTRY", "UNIT_MECHANIZED_INFANTRY" },  -- 原子能：2 机械化步兵
	[7] = { "UNIT_MECHANIZED_INFANTRY", "UNIT_MECHANIZED_INFANTRY" },  -- 信息：同上
	[8] = { "UNIT_MECHANIZED_INFANTRY", "UNIT_MECHANIZED_INFANTRY" },  -- 未来：同上
};

local function Log(s)
	print(CCB_CS_TAG .. " " .. tostring(s));
end

-- ===========================================================================
-- 小工具
-- ===========================================================================
local function GetTurn()
	local ok, t = pcall(function() return Game.GetCurrentGameTurn(); end );
	return ok and t or 0;
end

local function GetSuzerain(csPlayerID)
	local ok, pCS = pcall(function() return Players[csPlayerID]; end );
	if not ok or pCS == nil then return nil end
	local okS, suz = pcall(function() return pCS:GetInfluence():GetSuzerain(); end );
	if not okS then return nil end
	return suz;
end

local function GetEra(playerID)
	local ok, p = pcall(function() return Players[playerID]:GetEra(); end );
	if ok and p ~= nil then return p end
	return 0;
end

local function HasTech(playerID, techType)
	local row = GameInfo.Technologies[techType];
	if row == nil then return false end
	local ok, res = pcall(function()
		return Players[playerID]:GetTechs():HasTech(row.Index);
	end );
	return ok and res == true;
end

local function GetCapital(csPlayerID)
	local ok, pCS = pcall(function() return Players[csPlayerID]; end );
	if not ok or pCS == nil then return nil, nil end
	local okC, cities = pcall(function() return pCS:GetCities(); end );
	if not okC or cities == nil then return pCS, nil end
	local okCap, cap = pcall(function() return cities:GetCapitalCity(); end );
	if not okCap then return pCS, nil end
	return pCS, cap;
end

local function HasBuilding(city, buildingType)
	local row = GameInfo.Buildings[buildingType];
	if row == nil or city == nil then return false end
	local ok, res = pcall(function() return city:GetBuildings():HasBuilding(row.Index); end );
	return ok and res == true;
end

local function HasDistrict(city, districtType)
	local row = GameInfo.Districts[districtType];
	if row == nil or city == nil then return false end
	local ok, res = pcall(function() return city:GetDistricts():HasDistrict(row.Index); end );
	return ok and res == true;
end

-- 城邦类型：MILITARISTIC / INDUSTRIAL / TRADE / CULTURE / SCIENTIFIC / RELIGIOUS
-- 取自「该城邦玩家的领袖 InheritFrom」（原版 UI GetCityStateType 同法；探针 S0 已实测可读）
local function GetCityStateKind(csPlayerID)
	local ok, leader = pcall(function() return PlayerConfigurations[csPlayerID]:GetLeaderTypeName(); end );
	if not ok or leader == nil then return nil end
	local okL, info = pcall(function() return GameInfo.Leaders[leader]; end );
	if not okL or info == nil then return nil end
	local inherit = info.InheritFrom or leader;
	inherit = tostring(inherit);
	return string.match(inherit, "LEADER_MINOR_CIV_(%w+)");   -- 如 LEADER_MINOR_CIV_CULTURAL → "CULTURAL"
end

local function GetPropInt(player, prop)
	local ok, v = pcall(function() return player:GetProperty(prop); end );
	if ok and type(v) == "number" then return v end
	return nil;
end

local function SetPropInt(player, prop, value)
	pcall(function() player:SetProperty(prop, value); end );
end

-- 扣外交支持：**优先用 gameplay 侧的直连 API**（研发自 knowledge\城邦任务协商：
-- 它的 NegotiableCityStateQuests_Script.lua 就是 pPlayer:GetDiplomacy():ChangeFavor(-N)）；
-- 只有这个接口不可用时才回落到我们的修正器 CCB_MOD_CS_FAVOR_COST（Amount = -1）。
local function ChargeFavor(playerID, amount)
	amount = amount or COST_FAVOR;
	local pPlayer = Players[playerID];
	if pPlayer == nil then
		Log("⚠ 扣外交支持失败：玩家不存在 " .. tostring(playerID));
		return false;
	end

	local okDirect, errDirect = pcall(function()
		pPlayer:GetDiplomacy():ChangeFavor(-amount);
	end );
	if okDirect then
		Log(string.format("已扣外交支持 %d（ChangeFavor，玩家=%d）", amount, playerID));
		return true;
	end

	local okMod, errMod = pcall(function()
		pPlayer:AttachModifierByID("CCB_MOD_CS_FAVOR_COST");
	end );
	if okMod then
		Log(string.format("已扣外交支持 %d（修正器兜底，玩家=%d；ChangeFavor 不可用: %s）",
			amount, playerID, tostring(errDirect)));
		return true;
	end
	Log(string.format("⚠ 扣外交支持失败（玩家=%d）ChangeFavor=%s 修正器=%s",
		playerID, tostring(errDirect), tostring(errMod)));
	return false;
end

-- ===========================================================================
-- 巩固防线：立刻建成下一段城墙
-- ===========================================================================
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

local function DoDefense(ePlayer, csPlayerID, cap)
	local turn = GetTurn();
	local pCS = Players[csPlayerID];

	-- 冷却
	local lastTurn = GetPropInt(pCS, PROP_WALL_TURN);
	if lastTurn ~= nil and (turn - lastTurn) < WALL_COOLDOWN then
		Log(string.format("拒绝「巩固防线」：冷却中（剩余 %d 回合）", WALL_COOLDOWN - (turn - lastTurn)));
		return false;
	end

	-- 找「下一段」城墙
	local target, why = nil, nil;
	local playerEra = GetEra(ePlayer);
	for _, tier in ipairs(WALL_TIERS) do
		local row = GameInfo.Buildings[tier.building];
		if row ~= nil and not HasBuilding(cap, tier.building) then
			-- 用户 2026-12-16 定稿：**只按玩家时代判定**（古典→远古城墙 / 中世纪→中世纪城墙 / 文艺复兴→星形要塞）。
			-- 城邦科技不再作为门槛（实测城邦常常没有砌砖等科技，会把按钮彻底卡死）；
			-- 科技状态只打进日志备查。
			if playerEra >= tier.era then
				target = row;
			else
				why = string.format("%s 需要 玩家时代≥%d（当前 %d；城邦科技 %s=%s）",
					tier.building, tier.era, playerEra, tier.tech, tostring(HasTech(csPlayerID, tier.tech)));
			end
			break   -- 只看第一个缺失的那一段
		end
	end

	if target == nil then
		Log("拒绝「巩固防线」：" .. tostring(why or "该城邦防线已完备（已到星形要塞，再等钢铁城墙）"));
		return false;
	end

	-- 扣费 + 冷却 + 执行
	ChargeFavor(ePlayer);
	SetPropInt(pCS, PROP_WALL_TURN, turn);
	local okBuild = GrantBuilding(cap, target);
	Log(string.format("「巩固防线」%s：城邦=%d 目标=%s 回合=%d",
		okBuild and "完成" or "失败", csPlayerID, target.BuildingType, turn));
	return okBuild;
end

-- ===========================================================================
-- 组建军队：按玩家时代送 2 个近战单位（不占城邦维护金）
-- ===========================================================================
-- 找一个能放单位的格子：先市中心，再四邻（尽量选城邦自己的地）
local function PickSpawnPlot(cap, attempt)
	local cx, cy = cap:GetX(), cap:GetY();
	local offsets = {
		{0, 0},
		{0, -1}, {1, 0}, {0, 1}, {-1, 0},
		{1, -1}, {1, 1}, {-1, 1}, {-1, -1},
	};
	local pick = offsets[((attempt - 1) % #offsets) + 1];
	local ok, plot = pcall(function() return Map.GetPlot(cx + pick[1], cy + pick[2]); end );
	if ok and plot ~= nil then
		return plot;
	end
	return nil;
end

local function DoArmy(ePlayer, csPlayerID, cap)
	local turn = GetTurn();
	local pCS = Players[csPlayerID];

	local lastTurn = GetPropInt(pCS, PROP_ARMY_TURN);
	if lastTurn ~= nil and (turn - lastTurn) < ARMY_COOLDOWN then
		Log(string.format("拒绝「组建军队」：冷却中（剩余 %d 回合）", ARMY_COOLDOWN - (turn - lastTurn)));
		return false;
	end

	local era = GetEra(ePlayer);
	local unitNames = ARMY_BY_ERA[era] or ARMY_BY_ERA[8];

	ChargeFavor(ePlayer);
	SetPropInt(pCS, PROP_ARMY_TURN, turn);

	local spawned, failed = 0, 0;
	for i, unitName in ipairs(unitNames) do
		local row = GameInfo.Units[unitName];
		if row == nil then
			Log("⚠ 单位类型不存在: " .. tostring(unitName));
			failed = failed + 1;
		else
			local plot = PickSpawnPlot(cap, i);
			local okWb, p1, unitID = pcall(function()
				return WorldBuilder.UnitManager():Create(row.Index, csPlayerID, plot);
			end );
			local unit = nil;
			if okWb and unitID ~= nil then
				local okF, u = pcall(function() return pCS:GetUnits():FindID(unitID); end );
				if okF then unit = u end
			end
			if unit == nil then
				-- 兜底：Player:GetUnits():Create
				pcall(function()
					local created = pCS:GetUnits():Create(row.Index, plot);
					unit = created;
				end );
			end
			if unit ~= nil then
				pcall(function() unit:SetProperty(PROP_GIFT_UNIT, 1); end );
				spawned = spawned + 1;
			else
				failed = failed + 1;
				Log(string.format("⚠ 出兵失败: %s（WorldBuilder 返回 unitID=%s）", unitName, tostring(unitID)));
			end
		end
	end

	Log(string.format("「组建军队」完成：城邦=%d 时代=%d 成功=%d 失败=%d 回合=%d",
		csPlayerID, era, spawned, failed, turn));
	return spawned > 0;
end

-- ===========================================================================
-- 发展区域（S3a）：
--   用户 2026-12-16 定稿：
--     · 每进入一个新时代，每个玩家获得 1 次机会（记在请求者身上：最近用掉机会的时代）
--     · 城邦专业化区域还没建完 → 只能排它自己类型的专业化区域（自动选）
--     · 专业化区域都建完 → 才允许玩家自定义（S3b 的选择界面，本轮先拦下并说明）
--     · 日志要记清「谁宗主时是否消耗了这次机会」
--
-- ⚠ 2026-12-16 实测崩溃（原生 EXCEPTION_ACCESS_VIOLATION 读 0x0，pcall 拦不住）：
--     一下点了「发展区域」游戏就崩，日志停在「已扣外交支持」之后 —— 即死在入队那一段。
--     当时试的两条路：`CityManager.RequestOperation(city, CityOperationTypes.BUILD, …)`（UI 服务端专用）
--     和 `GetBuildQueue():CreateDistrict(row.Hash)`。
--     ⇒ 两条都撤掉，改用**原版 WorldBuilder 脚本那一套**（Base\Assets\UI\WorldBuilderPlacement.lua:1160）：
--         WorldBuilder.CityManager():CreateDistrict(city, DistrictType, level, plotIndex)
--       它会返回 (bStatus, sStatus) —— 位置不合法/缺人口缺科技都会如实回报，不会崩。
--       我们按「市中心周围一圈圈试」挑合法格。
--     level：100 = 直接建成；**这里用小数值**（<100）→ 只放一个"未完工区域"，
--       由城邦 AI 接着修（＝用户要的"慢慢敲"）；每回合跟踪日志能看到它有没有建成。
-- ===========================================================================

local DISTRICT_BUILD_LEVEL = 1;   -- 1 = 只开工（0~100）；100 = 直接建成

-- 在城邦首都周围找合法格放置区域（返回 是否成功, 说明）
local function PlaceDistrict(city, csPlayerID, row)
	if city == nil or row == nil then return false, "参数为空" end

	-- 拿 WorldBuilder 侧的 city 句柄（WorldBuilderPlacement.lua 同法：CityManager.GetCity(playerID, cityID)）
	local wbCity = nil;
	pcall(function()
		wbCity = WorldBuilder.CityManager():GetCity(csPlayerID, city:GetID());
	end );
	if wbCity == nil then
		return false, "WorldBuilder.CityManager():GetCity 取不到城";
	end

	local cx, cy = city:GetX(), city:GetY();
	-- 候选格：先四邻，再对角，再半径 2
	local offsets = {
		{0, -1}, {1, 0}, {0, 1}, {-1, 0},
		{1, -1}, {1, 1}, {-1, 1}, {-1, -1},
		{0, -2}, {2, 0}, {0, 2}, {-2, 0},
		{2, -1}, {2, 1}, {1, 2}, {-1, 2}, {-2, 1}, {-2, -1}, {-1, -2}, {1, -2},
		{2, -2}, {2, 2}, {-2, 2}, {-2, -2},
	};

	local function TechName(idx)
		if idx == nil or idx < 0 then return "无" end
		local ok, row = pcall(function() return GameInfo.Technologies[idx]; end );
		return (ok and row ~= nil) and tostring(row.TechnologyType) or ("index=" .. tostring(idx));
	end
	local function CivicName(idx)
		if idx == nil or idx < 0 then return "无" end
		local ok, row = pcall(function() return GameInfo.Civics[idx]; end );
		return (ok and row ~= nil) and tostring(row.CivicType) or ("index=" .. tostring(idx));
	end

	-- 一轮「逐格尝试」；返回 ok / 说明 / 缺的科技 / 缺的市政
	local function TryOnce()
		local lastReason = "无可选格";
		local neededTech, neededCivic = -1, -1;
		for _, off in ipairs(offsets) do
			local okP, plot = pcall(function() return Map.GetPlot(cx + off[1], cy + off[2]); end );
			if okP and plot ~= nil then
				local plotIndex = -1;
				pcall(function() plotIndex = plot:GetIndex(); end );
				if plotIndex >= 0 then
					-- 先打印再调用：万一又崩，日志能定位到这次调用
					Log(string.format("尝试放置 %s 于 (%d,%d)", row.DistrictType, cx + off[1], cy + off[2]));
					local ok, bStatus, sStatus = pcall(function()
						return WorldBuilder.CityManager():CreateDistrict(wbCity, row.DistrictType, DISTRICT_BUILD_LEVEL, plotIndex);
					end );
					if ok and bStatus == true then
						return true, string.format("已放置于 (%d,%d) 施工进度=%d", cx + off[1], cy + off[2], DISTRICT_BUILD_LEVEL);
					end
					if ok and sStatus ~= nil and type(sStatus) == "table" then
						neededTech  = sStatus.NeededTech  or -1;
						neededCivic = sStatus.NeededCivic or -1;
						lastReason = string.format("(需求 人口=%s 科技=%s 市政=%s)",
							tostring(sStatus.NeededPopulation),
							TechName(neededTech), CivicName(neededCivic));
					elseif not ok then
						lastReason = tostring(bStatus);   -- pcall 失败时第二个返回值是错误信息
					end
				end
			end
		end
		return false, "全部候选格都放不下：" .. tostring(lastReason), neededTech, neededCivic;
	end

	local ok, info, neededTech, neededCivic = TryOnce();
	if ok then
		return true, info;
	end

	-- 城邦缺区域的科技/市政 ⇒ 两条路（由 GlobalParameters CCB_CS_GRANT_DISTRICT_PREREQ 决定，默认 0）
	--   0（默认）：拒绝，日志写明缺什么，**不扣外交支持、不消耗机会**
	--   1：照原版 WorldBuilderPlacement.lua:1167-1173 的做法，把缺的科技/市政补给城邦（进度 100）后重试
	local missingPrereq = ((neededTech ~= nil and neededTech >= 0) or (neededCivic ~= nil and neededCivic >= 0));
	if not missingPrereq then
		return false, info;
	end

	if GetParam("CCB_CS_GRANT_DISTRICT_PREREQ", 0) == 0 then
		return false, info .. string.format("（城邦缺少前置：科技=%s 市政=%s；如需自动补给它，把 GlobalParameters 的 CCB_CS_GRANT_DISTRICT_PREREQ 改成 1）",
			TechName(neededTech), CivicName(neededCivic));
	end

	if neededTech ~= nil and neededTech >= 0 then
		local okT = pcall(function()
			WorldBuilder.PlayerManager():SetPlayerHasTech(csPlayerID, neededTech, 100);
		end );
		Log(string.format("城邦=%d 缺科技 %s → 已按 WorldBuilder 做法补给（成功=%s）",
			csPlayerID, TechName(neededTech), tostring(okT)));
	end
	if neededCivic ~= nil and neededCivic >= 0 then
		local okC = pcall(function()
			WorldBuilder.PlayerManager():SetPlayerHasCivic(csPlayerID, neededCivic, 100);
		end );
		Log(string.format("城邦=%d 缺市政 %s → 已按 WorldBuilder 做法补给（成功=%s）",
			csPlayerID, CivicName(neededCivic), tostring(okC)));
	end

	local ok2, info2 = TryOnce();
	if ok2 then
		return true, info2 .. "（已先补给前置科技/市政）";
	end
	return false, info2;
end

local function DoDistrict(ePlayer, csPlayerID, cap, chosenDistrict)
	local pCS = Players[csPlayerID];
	local era = GetEra(ePlayer);

	-- ① 时代机会（每人每时代 1 次）
	local usedEra = GetPropInt(ePlayer, PROP_DIST_ERA);
	if usedEra ~= nil and usedEra == era then
		Log(string.format("拒绝「发展区域」：本时代机会已用完（玩家=%d 时代=%d 每时代 %d 次）",
			ePlayer, era, DISTRICT_PER_ERA));
		return false;
	end

	-- ② 专业化区域是否已建完
	local kind = GetCityStateKind(csPlayerID);
	local spec = SPEC_BY_KIND[kind or ""] or {};
	local missing = {};
	for _, dName in ipairs(spec) do
		if not HasDistrict(cap, dName) then
			table.insert(missing, dName);
		end
	end

	local targetName = nil;
	if kind == nil or #spec == 0 then
		Log(string.format("拒绝「发展区域」：认不出该城邦类型（cs=%d leader=%s）", csPlayerID, tostring(kind)));
		return false;
	elseif #missing > 0 then
		-- 专业化区域还没建完 ⇒ 只能用该类型的专业化区域（忽略任何自定义选择）
		targetName = missing[1];
		if chosenDistrict ~= nil then
			Log(string.format("「发展区域」专业化区域尚未建完（还缺 %s），忽略自定义选择 %s",
				table.concat(missing, ","), tostring(chosenDistrict)));
		end
	else
		-- 专业化区域已齐 ⇒ 允许玩家自定义（S3b：UI 里的选择面板会把 chosenDistrict 传进来）
		if chosenDistrict == nil then
			Log(string.format("拒绝「发展区域」：专业化区域已齐（城邦=%d 类型=%s）→ 需要玩家在面板里选择目标区域（未消耗机会）",
				csPlayerID, tostring(kind)));
			return false;
		end
		local allowed = false;
		for _, dName in ipairs(CUSTOM_DISTRICTS) do
			if dName == chosenDistrict then allowed = true; break end
		end
		if not allowed then
			Log("拒绝「发展区域」：自定义区域不在候选清单内 " .. tostring(chosenDistrict));
			return false;
		end
		if HasDistrict(cap, chosenDistrict) then
			Log(string.format("拒绝「发展区域」：该城邦已有 %s", tostring(chosenDistrict)));
			return false;
		end
		targetName = chosenDistrict;
	end

	local row = GameInfo.Districts[targetName];
	if row == nil then
		Log("拒绝「发展区域」：区域类型不存在 " .. tostring(targetName));
		return false;
	end

	-- ③ 先放置，成功了才扣费/记机会（避免"崩了/失败了还白扣一次外交支持和一次机会"）
	local okPlace, placeInfo = PlaceDistrict(cap, csPlayerID, row);
	if not okPlace then
		Log(string.format("「发展区域」失败：城邦=%d 目标=%s 原因=%s（未扣外交支持、未消耗机会）",
			csPlayerID, targetName, tostring(placeInfo)));
		return false;
	end

	ChargeFavor(ePlayer);
	SetPropInt(ePlayer, PROP_DIST_ERA, era);
	pcall(function() pCS:SetProperty(PROP_DIST_ORDER, targetName); end );
	SetPropInt(pCS, PROP_DIST_ORDER_TUR, GetTurn());

	Log(string.format("「发展区域」消耗机会：玩家=%d 城邦=%d 类型=%s 时代=%d 目标=%s 结果=%s（按最后生效的命令执行）",
		ePlayer, csPlayerID, tostring(kind), era, targetName, tostring(placeInfo)));
	return true;
end

-- ===========================================================================
-- 命令入口（UI: UI.RequestPlayerOperation(EXECUTE_SCRIPT) → 这里）
-- ===========================================================================
local function OnCCBCSCommand(ePlayer, params)
	if params == nil or params.ccbCSCommand == nil then
		return;   -- 共用事件，不是我们的命令
	end

	local command    = params.ccbCSCommand;
	local csPlayerID = params.csPlayerID;
	local turn       = GetTurn();

	if csPlayerID == nil then
		Log(string.format("拒绝：缺少 csPlayerID（命令=%s 发起者=%s 回合=%s）",
			tostring(command), tostring(ePlayer), tostring(turn)));
		return;
	end
	if params.playerID ~= nil and params.playerID ~= ePlayer then
		Log(string.format("拒绝：playerID 不匹配（ePlayer=%s params.playerID=%s）",
			tostring(ePlayer), tostring(params.playerID)));
		return;
	end

	local pCS, cap = GetCapital(csPlayerID);
	if pCS == nil then
		Log("拒绝：城邦玩家不存在 cs=" .. tostring(csPlayerID));
		return;
	end
	if cap == nil then
		Log("拒绝：城邦没有首都 cs=" .. tostring(csPlayerID));
		return;
	end

	-- 宗主国复核（服务端权威，S0 探针已验证该 API 在 gameplay 可读）
	local suz = GetSuzerain(csPlayerID);
	local isSuzerain = (suz ~= nil and suz == ePlayer);
	Log(string.format("收到命令 %s | 城邦=%s 城市=%s 宗主=%s 请求者=%s 是否宗主国=%s 回合=%s",
		tostring(command), tostring(csPlayerID), tostring(cap:GetName()),
		tostring(suz), tostring(ePlayer), tostring(isSuzerain), tostring(turn)));
	if not isSuzerain then
		Log("拒绝：请求者不是该城邦的宗主国");
		return;
	end

	if command == 'DEFENSE' then
		DoDefense(ePlayer, csPlayerID, cap);
	elseif command == 'ARMY' then
		DoArmy(ePlayer, csPlayerID, cap);
	elseif command == 'DISTRICT' then
		-- params.districtType：S3b 的自定义选择（专业化区域已齐时由 UI 选择面板传入）
		DoDistrict(ePlayer, csPlayerID, cap, params.districtType);
	else
		Log("未知命令: " .. tostring(command));
	end
end

GameEvents.OnPlayerCommandSetObjectState.Add(OnCCBCSCommand);

-- ===========================================================================
-- 每回合维护：① 钢铁城墙（自动化）② 赠送单位军费补偿
-- ===========================================================================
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

-- 发展区域的订单跟踪：入队后每回合看一眼「建成了没 / 还在队列里吗 / 是不是被 AI 改单了」
local PROP_DIST_ORDER     = "CCB_CS_DIST_ORDER";       -- 记在城邦玩家身上：区域类型名
local PROP_DIST_ORDER_TUR = "CCB_CS_DIST_ORDER_TURN";  -- 记在城邦玩家身上：下单回合
local DIST_ORDER_WATCH_MAX = 8;                         -- 最多盯 8 回合，避免刷日志

local function DoDistrictOrderWatch(csPlayerID, pCS, cap)
	local ok, orderName = pcall(function() return pCS:GetProperty(PROP_DIST_ORDER); end );
	if not ok or orderName == nil or type(orderName) ~= "string" then
		return;
	end

	local orderTurn = GetPropInt(pCS, PROP_DIST_ORDER_TUR) or 0;
	local turn = GetTurn();

	if HasDistrict(cap, orderName) then
		Log(string.format("「发展区域」建成：城邦=%d 区域=%s（耗时 %d 回合）", csPlayerID, orderName, turn - orderTurn));
		pcall(function() pCS:SetProperty(PROP_DIST_ORDER, ""); end );
		return;
	end

	local inQueue = false;
	local row = GameInfo.Districts[orderName];
	if row ~= nil then
		pcall(function() inQueue = cap:GetBuildQueue():HasBeenPlaced(row.Hash) == true; end );
	end

	Log(string.format("「发展区域」进度：城邦=%d 区域=%s 下单回合=%d 现在=%d 仍在队列=%s",
		csPlayerID, orderName, orderTurn, turn, tostring(inQueue)));

	if (turn - orderTurn) >= DIST_ORDER_WATCH_MAX then
		Log(string.format("「发展区域」跟踪结束（%s 回合仍未建成，可能被城邦 AI 改单）：城邦=%d 区域=%s",
			tostring(DIST_ORDER_WATCH_MAX), csPlayerID, orderName));
		pcall(function() pCS:SetProperty(PROP_DIST_ORDER, ""); end );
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

local function OnTurnStarted()
	local okIds, ids = pcall(function() return PlayerManager.GetAliveMinorIDs(); end );
	if not okIds or ids == nil then return end

	for _, csPlayerID in ipairs(ids) do
		local pCS, cap = GetCapital(csPlayerID);
		if pCS ~= nil then
			pcall(DoUrbanDefensesFor, csPlayerID, pCS, cap);
			pcall(DoGiftUnitCompensation, csPlayerID, pCS);
			pcall(DoDistrictOrderWatch, csPlayerID, pCS, cap);
		end
	end
end

GameEvents.OnGameTurnStarted.Add(OnTurnStarted);

-- ===========================================================================
-- 时代变化 → 重置「发展区域」的时代机会（仿 knowledge\城邦任务协商：它在 gameplay 脚本里
-- 用 Events.GameEraChanged 清玩家属性）。这里两种事件都试（GameEvents 优先），日志会说明哪种挂上了。
-- ===========================================================================
local function OnEraChanged(eraPrev, eraNew)
	Log(string.format("时代变化（%s → %s）→ 重置所有玩家的「发展区域」时代机会",
		tostring(eraPrev), tostring(eraNew)));
	local okIds, ids = pcall(function() return PlayerManager.GetWasEverAliveMajors(); end );
	if not okIds or ids == nil then
		pcall(function() ids = PlayerManager.GetAliveMajorIDs(); end );
	end
	if ids ~= nil then
		for _, pid in ipairs(ids) do
			local pPlayer = Players[pid];
			if pPlayer ~= nil then
				pcall(function() pPlayer:SetProperty(PROP_DIST_ERA, nil); end );
			end
		end
	end
end

do
	local registered = false;
	if GameEvents ~= nil and GameEvents.GameEraChanged ~= nil then
		local ok = pcall(function() GameEvents.GameEraChanged.Add(OnEraChanged); end );
		registered = ok;
		if ok then
			Log("已注册时代变化事件（GameEvents.GameEraChanged）");
		end
	end
	if not registered and Events ~= nil and Events.GameEraChanged ~= nil then
		local ok = pcall(function() Events.GameEraChanged.Add(OnEraChanged); end );
		registered = ok;
		if ok then
			Log("已注册时代变化事件（Events.GameEraChanged）");
		end
	end
	if not registered then
		Log("⚠ 时代变化事件挂不上（GameEvents/Events 都没有 GameEraChanged）→ 退回每回合比对时代");
	end
end

Log(string.format("城邦外交干预（S3：巩固防线 + 发展区域 + 组建军队）已注册 | 参数：外交支持=%d 城墙冷却=%d 军队冷却=%d 区域每时代=%d",
	COST_FAVOR, WALL_COOLDOWN, ARMY_COOLDOWN, DISTRICT_PER_ERA));
