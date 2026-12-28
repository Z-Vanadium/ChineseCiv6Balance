-- 2026-12-19 CCB。详情页、自选页、玩法层共用，只读取游戏状态。
CCB_CS_Rules = {};
local R = CCB_CS_Rules;
-- 2026-12-27 只使用独立事件。回执仅供 UI 轮询，不写入存档。
R.Event = "CCB_CityStateIntervention";
function R.ReplyKey(id) return "CCB_CS_Reply_" .. tostring(id); end

function R.Param(name, default)
	local value = GlobalParameters and GlobalParameters["CCB_CS_" .. name];
	return tonumber(value) or default;
end

R.WorldKey = "CCB_CS_DISTRICT_WORLD_ERA";
R.Cooldown = {
	ARMY    = { key = "CCB_CS_ARMY_TURN", turns = R.Param("ARMY_COOLDOWN", 10) },
	DEFENSE = { key = "CCB_CS_WALL_TURN", turns = R.Param("WALL_COOLDOWN", 10) }
};

local walls = { "BUILDING_WALLS", "BUILDING_CASTLE", "BUILDING_STAR_FORT" };
local specialty = {
	MILITARISTIC = { "DISTRICT_ENCAMPMENT" },
	INDUSTRIAL   = { "DISTRICT_INDUSTRIAL_ZONE" },
	TRADE        = { "DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR" },
	CULTURAL     = { "DISTRICT_THEATER" },
	SCIENTIFIC   = { "DISTRICT_CAMPUS" },
	RELIGIOUS    = { "DISTRICT_HOLY_SITE" }
};
local custom = {
	"DISTRICT_CAMPUS", "DISTRICT_HOLY_SITE", "DISTRICT_ENCAMPMENT", "DISTRICT_INDUSTRIAL_ZONE",
	"DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR", "DISTRICT_THEATER",
	"DISTRICT_ENTERTAINMENT_COMPLEX", "DISTRICT_AQUEDUCT"
};

function R.Complete(city, row)
	local districts = city:GetDistricts();
	if not districts:HasDistrict(row.Index) then return false; end
	if districts.IsComplete then return districts:IsComplete(row.Index) == true; end
	if districts.Members then
		for _, d in districts:Members() do
			if d:GetType() == row.Index and d.IsComplete then return d:IsComplete(); end
		end
	end
	return true;
end

-- 商业城邦两项满足任意一项就可自选，否则按表中顺序尝试。
function R.Choices(id, city)
	local cfg = PlayerConfigurations[id];
	local leader = cfg and GameInfo.Leaders[cfg:GetLeaderTypeName()];
	local spec = leader and specialty[string.match(leader.InheritFrom or leader.LeaderType or "", "^LEADER_MINOR_CIV_(%w+)$")];
	if not spec then return nil, "KIND"; end
	local free = false;
	for _, name in ipairs(spec) do
		local row = GameInfo.Districts[name];
		if row and R.Complete(city, row) then free = true; break end
	end
	local choices = {};
	-- 2026/12/29 在建区域尚不能解锁自选，也不能作为干预目标重复开工。
	local districts = city:GetDistricts();
	for _, name in ipairs(free and custom or spec) do
		local row = GameInfo.Districts[name];
		if row and not districts:HasDistrict(row.Index) then table.insert(choices, name); end
	end
	if #choices == 0 then return nil, "NO_DISTRICT"; end
	return choices, free and "CUSTOM" or "AUTO";
end

-- 2026-12-27 优先由游戏核心读余额。GS 没有对应方法时才调用只读桥。
-- UI 自身绝不回调，失效读数拒绝执行，不信任命令携带的费用或余额。
function R.Favor(id, trace)
	local player = Players[id];
	if not player then return nil; end
	local function Read(source, fn, self)
		if not fn then return nil; end
		if trace then trace("余额读取 " .. source); end
		local ok, value = pcall(fn, self);
		if ok and type(value) == "number" and value == value then return value; end
		return nil;
	end
	local amount = Read("Player", player.GetFavor, player);
	if amount ~= nil then return amount; end
	local dip = player:GetDiplomacy();
	if dip then
		amount = Read("Diplomacy", dip.GetFavor, dip);
		if amount ~= nil then return amount; end
	end
	if trace and ExposedMembers then
		return Read("UI", ExposedMembers.CCB_CS_ReadFavor, id);
	end
	return nil;
end

-- 2026-12-22 计价与兵种共用同一科技时代，开局时代为下限。市政不能抬高军价。
local function TechEra(player)
	local best = GameInfo.Eras[GameConfiguration.GetStartEra()] or GameInfo.Eras["ERA_ANCIENT"];
	local known = player:GetTechs();
	if not best or not known then return nil; end
	for tech in GameInfo.Technologies() do
		local era = tech.EraType and GameInfo.Eras[tech.EraType];
		if era and era.ChronologyIndex > best.ChronologyIndex and known:HasTech(tech.Index) then
			best = era;
		end
	end
	return best.EraType;
end

-- 2026-12-22 无论按钮能否使用，都让界面拿到本次报价。命令执行时重新计算。
-- 区域和城墙使用世界时代，保留玩家时代对修墙的解锁限制。
function R.Check(id, csID, command, trace)
	local actor, cs = Players[id], Players[csID];
	local plan = { turn = Game.GetCurrentGameTurn(), world = Game.GetEras():GetCurrentEra() };
	if not actor or not cs or cs:IsMajor() then return "CITY", plan; end
	local cd = R.Cooldown[command];
	if not cd and command ~= "DISTRICT" then return "STALE", plan; end

	if command == "ARMY" then
		plan.priceEra = TechEra(actor);
	elseif type(plan.world) == "number" and plan.world >= 0 then
		local era = GameInfo.Eras[plan.world];
		plan.priceEra = era and era.EraType;
	end
	if plan.priceEra then
		local cost = R.Param("FAVOR_" .. command .. "_" .. plan.priceEra);
		if cost and cost >= 1 and cost == math.floor(cost) then plan.cost = cost; end
	end

	if cs:GetInfluence():GetSuzerain() ~= id then return "NOT_SUZERAIN", plan; end
	plan.cap = cs:GetCities():GetCapitalCity();
	if not plan.cap then return "CITY", plan; end
	if not plan.priceEra then return "WORLD", plan; end
	if not plan.cost then return "PRICE", plan; end
	if cd then
		local last = cs:GetProperty(cd.key);
		if type(last) == "number" then
			local left = cd.turns - (plan.turn - last);
			if left > 0 then plan.left = left; return "CD", plan; end
		end
	elseif cs:GetProperty(R.WorldKey) == plan.world then
		return "USED", plan;
	end
	if command == "DEFENSE" then
		for era, name in ipairs(walls) do
			local row = GameInfo.Buildings[name];
			if row and not plan.cap:GetBuildings():HasBuilding(row.Index) then
				if actor:GetEra() < era then return "WALL" .. era, plan; end
				plan.wall = row;
				break
			end
		end
		if not plan.wall then return "MAX_WALL", plan; end
	elseif command == "DISTRICT" then
		plan.choices, plan.mode = R.Choices(csID, plan.cap);
		if not plan.choices then return plan.mode, plan; end
	end
	local favor = R.Favor(id, trace);
	if favor == nil then return "BALANCE", plan; end
	if favor < plan.cost then return "FAVOR", plan; end
	return nil, plan;
end

function R.Message(reason, n)
	if not reason then return ""; end
	if n then return Locale.Lookup("LOC_CCB_CS_" .. reason, n); end
	return Locale.Lookup("LOC_CCB_CS_" .. reason);
end

-- 只在 UI 中调用。费用来自与玩法层相同的 R.Check。
function R.CostText(command, plan)
	if not plan.cost then return ""; end
	local era = GameInfo.Eras[plan.priceEra];
	local tag = command == "ARMY" and "LOC_CCB_CS_ARMY_COST" or "LOC_CCB_CS_COST";
	return Locale.Lookup(tag, plan.cost, Locale.Lookup(era.Name));
end
