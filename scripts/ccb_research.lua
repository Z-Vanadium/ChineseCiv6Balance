-------------------------------------------------------------------------------
--	FILE:   ccb_research.lua
--	PURPOSE: 额外科文面板 · 研究次数（Gameplay 侧 —— 权威计数）
--	         ① 激活「文艺复兴及以后」的大科学家 → 研究次数 +1
--	         ② 玩家买到「立项建筑」（BUILDING_CCB_RESEARCH_ADV_GUIDANCE）后的第一个回合开始
--	            → 扣 1 次（幂等：属性 CCB_ADV_GUIDANCE_CHARGE_PAID 记过就不再扣）
--	存储：player:SetProperty  —— 读档/重连后仍在（存档会保存玩家属性）
--	      CCB_RESEARCH_CHARGES          当前可用次数
--	      CCB_ADV_GUIDANCE_CHARGE_PAID  已为「高级制导」扣过 1 次 = 1
--	UI 侧：ui/ccb_research_panel.lua 只**读**这两个属性做门槛校验，自己不改数
--	机制依据：docs/额外科文面板_研究次数_待定方案.md §2.1 / §2.2
--	          GameEvents.OnGreatPersonActivated 有原版生产用例：
--	          DLC\VikingsScenario\Scripts\VikingScenario.lua:180
--	          （UI 侧的同名事件 Events.UnitGreatPersonActivated 只有 UI 上下文能用，gameplay 用不了）
-------------------------------------------------------------------------------

local PROP_CHARGES  = 'CCB_RESEARCH_CHARGES';
local PROP_PAID_ADV = 'CCB_ADV_GUIDANCE_CHARGE_PAID';
local BUILDING_ADV  = 'BUILDING_CCB_RESEARCH_ADV_GUIDANCE';
local SCIENTIST_CLASS = 'GREAT_PERSON_CLASS_SCIENTIST';

-- 只认文艺复兴及以后（用户 2026-10-15 定：文艺复兴前的科学家激活不给次数）
local CHARGE_ERAS = {
	ERA_RENAISSANCE = true,
	ERA_INDUSTRIAL  = true,
	ERA_MODERN      = true,
	ERA_ATOMIC      = true,
	ERA_INFORMATION = true,
};

-- ---------------------------------------------------------------- 工具
-- 事件参数给的是 Type 哈希（同原版 VikingScenario 的用法）→ 先按 Type 查，
-- 查不到再按 Index 兜底（引擎若改传行号也认）
local m_byIndex = nil;
local function IndividualInfo(key)
	if key == nil then return nil; end;
	local info = nil;
	local ok = pcall(function() info = GameInfo.GreatPersonIndividuals[key]; end);
	if ok and info ~= nil then return info; end;
	if m_byIndex == nil then
		m_byIndex = {};
		for row in GameInfo.GreatPersonIndividuals() do
			m_byIndex[row.Index] = row;
		end;
	end;
	return m_byIndex[key];
end;

local function IsRealPlayer(pPlayer)
	if pPlayer == nil then return false; end;
	local okB, isBarb = pcall(function() return pPlayer:IsBarbarian(); end);
	if okB and isBarb then return false; end;
	local okF, isFree = pcall(function() return pPlayer:IsFreeCities(); end);
	if okF and isFree then return false; end;
	return true;
end;

local function ChargesOf(pPlayer)
	local v = pPlayer:GetProperty(PROP_CHARGES);
	if v == nil then return 0; end;
	return v;
end;

local function SetCharges(pPlayer, n, why)
	if n == nil then n = 0; end;
	if n < 0 then n = 0; end;
	pPlayer:SetProperty(PROP_CHARGES, n);
	print(string.format('[CCB-Res] p%s 研究次数 → %d（%s）',
		tostring(pPlayer:GetID()), n, tostring(why)));
	return n;
end;

-- ---------------------------------------------------------------- ① 次数来源
function OnCCBGreatPersonActivated(ownerID, unitID, gpType, gpClass)
	local pPlayer = Players[ownerID];
	if not IsRealPlayer(pPlayer) then return; end;

	local info = IndividualInfo(gpType);
	-- 诊断一把：这四项 + 解析结果原样写进日志（首次实机验证靠它）
	print(string.format('[CCB-Res] 伟人激活：player=%s unit=%s gpType=%s gpClass=%s → 个体=%s 类别=%s 时代=%s',
		tostring(ownerID), tostring(unitID), tostring(gpType), tostring(gpClass),
		tostring(info ~= nil and info.GreatPersonIndividualType or nil),
		tostring(info ~= nil and info.GreatPersonClassType or nil),
		tostring(info ~= nil and info.EraType or nil)));

	if info == nil then
		print('[CCB-Res] ⚠ 无法把事件参数解析成伟人个体行 → 不给次数（请把上面这行发给开发者）');
		return;
	end;
	if info.GreatPersonClassType ~= SCIENTIST_CLASS then
		return;		-- 只有大科学家给次数
	end;
	if not CHARGE_ERAS[info.EraType] then
		print('[CCB-Res] 时代过早（' .. tostring(info.EraType) .. '）→ 不给次数');
		return;
	end;

	SetCharges(pPlayer, ChargesOf(pPlayer) + 1, '激活大科学家 ' .. tostring(info.GreatPersonIndividualType));
end;

GameEvents.OnGreatPersonActivated.Add(OnCCBGreatPersonActivated);

-- ---------------------------------------------------------------- ② 立项扣次数
-- 立项 = 用标准金币购买命令买下隐藏建筑（金币由引擎扣，不由 Lua 动金库）。
-- Lua 只负责在"看到这座建筑"时扣掉那 1 次研究次数。
-- ⚠ 为什么放到下一回合开始而不是点击那一刻：扣次数必须在 gameplay（权威）侧做，
--   而工程里的 UI→gameplay 桥（PlayerOperation/EXECUTE_SCRIPT）没法知道引擎买没买成；
--   放在回合开始扫一遍最稳，且面板的门槛读的是同一个属性 → 玩家无感。
local function SweepFounding(playerID)
	local pPlayer = Players[playerID];
	if not IsRealPlayer(pPlayer) then return; end;
	if pPlayer:GetProperty(PROP_PAID_ADV) == 1 then return; end;		-- 幂等

	local bInfo = GameInfo.Buildings[BUILDING_ADV];
	if bInfo == nil then
		print('[CCB-Res] ⚠ 找不到立项建筑行：' .. BUILDING_ADV);
		return;
	end;

	local hasBuilding = false;
	local pCities = pPlayer:GetCities();
	if pCities ~= nil then
		for _, pCity in pCities:Members() do
			local ok, v = pcall(function() return pCity:GetBuildings():HasBuilding(bInfo.Index); end);
			if ok and v then
				hasBuilding = true;
				break;
			end;
		end;
	end;
	if not hasBuilding then return; end;

	local before = ChargesOf(pPlayer);
	pPlayer:SetProperty(PROP_PAID_ADV, 1);
	local after = SetCharges(pPlayer, before - 1, '高级制导立项完成，扣 1 次');
	if before <= 0 then
		print(string.format('[CCB-Res] ⚠ p%s 立项时次数为 %d（正常应为 ≥1，说明绕过了面板门槛）',
			tostring(playerID), before));
	end;
end;

function OnCCBResearchTurnBegin(turn)
	for _, playerID in ipairs(PlayerManager.GetAliveIDs()) do
		local ok, err = pcall(SweepFounding, playerID);
		if not ok then
			print('[CCB-Res] 扫立项建筑出错：' .. tostring(err));
		end;
	end;
end;

GameEvents.OnGameTurnStarted.Add(OnCCBResearchTurnBegin);

print('[CCB-Res] gameplay script loaded（研究次数 + 立项扣次数）.');
