-- 2026-12-19 CCB。详情页、自选页、玩法层共用，只读取游戏状态。
CCB_CS_Rules = {};
local R = CCB_CS_Rules;

function R.Param(name, default)
	local value = GlobalParameters and GlobalParameters["CCB_CS_" .. name];
	return tonumber(value) or default;
end

R.Cost = R.Param("FAVOR_COST", 1);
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
		if row and R.Complete(city, row) then free = true; break; end
	end
	local choices = {};
	for _, name in ipairs(free and custom or spec) do
		local row = GameInfo.Districts[name];
		if row and not R.Complete(city, row) then table.insert(choices, name); end
	end
	if #choices == 0 then return nil, "NO_DISTRICT"; end
	return choices, free and "CUSTOM" or "AUTO";
end

-- GS 的玩法 Player 可能不提供 GetFavor。最后用 UI 的只读接口按发令者编号查游戏状态。
-- 不接收命令参数里的费用、余额或界面本地玩家编号。
function R.Favor(id)
	local player = Players[id];
	if not player then return nil; end
	if player.GetFavor then
		local ok, value = pcall(function() return player:GetFavor(); end);
		if ok and type(value) == "number" then return value; end
	end
	local dip = player:GetDiplomacy();
	if dip and dip.GetFavor then
		local ok, value = pcall(function() return dip:GetFavor(); end);
		if ok and type(value) == "number" then return value; end
	end
	if ExposedMembers and ExposedMembers.CCB_CS_ReadFavor then
		local ok, value = pcall(ExposedMembers.CCB_CS_ReadFavor, id);
		if ok and type(value) == "number" then return value; end
	end
	return nil;
end

-- 第一个返回值是按钮禁用原因。第二个返回值为倒计时或重新计算的执行方案。
function R.Check(id, csID, command)
	local actor, cs = Players[id], Players[csID];
	if not actor or not cs or cs:IsMajor() then return "CITY"; end
	if cs:GetInfluence():GetSuzerain() ~= id then return "NOT_SUZERAIN"; end
	local cap = cs:GetCities():GetCapitalCity();
	if not cap then return "CITY"; end
	local plan = { cap = cap, turn = Game.GetCurrentGameTurn(), world = Game.GetEras():GetCurrentEra() };
	local cd = R.Cooldown[command];
	if cd then
		local last = cs:GetProperty(cd.key);
		if type(last) == "number" then
			local left = cd.turns - (plan.turn - last);
			if left > 0 then return "CD", left; end
		end
	elseif command == "DISTRICT" then
		if type(plan.world) ~= "number" or plan.world < 0 then return "WORLD"; end
		if cs:GetProperty(R.WorldKey) == plan.world then return "USED"; end
	else
		return "STALE";
	end
	if command == "DEFENSE" then
		for era, name in ipairs(walls) do
			local row = GameInfo.Buildings[name];
			if row and not cap:GetBuildings():HasBuilding(row.Index) then
				if actor:GetEra() < era then return "WALL" .. era; end
				plan.wall = row;
				break;
			end
		end
		if not plan.wall then return "MAX_WALL"; end
	elseif command == "DISTRICT" then
		plan.choices, plan.mode = R.Choices(csID, cap);
		if not plan.choices then return plan.mode; end
	end
	local favor = R.Favor(id);
	if favor == nil then return "BALANCE"; end
	if favor < R.Cost then return "FAVOR"; end
	return nil, plan;
end

function R.Message(reason, n)
	if not reason then return ""; end
	return Locale.Lookup("LOC_CCB_CS_" .. reason, n or R.Cost);
end
