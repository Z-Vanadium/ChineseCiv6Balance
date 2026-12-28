-------------------------------------------------------------------------------
--	FILE:   ccb_research.lua
--	PURPOSE: 前沿科学技术研究 · 研究次数（Gameplay 侧 —— 权威记账）
--	         ① 激活「工业及以后」的大科学家 → 研究次数 +1
--	         ② 「立项」请求（UI 发的 PlayerOperation/EXECUTE_SCRIPT）→
--	            校验（次数≥1 + 项目前置齐 + 未立项 + 金币够）→ 扣金币 →
--	            AttachModifierByID 挂「放行项目」修正器 → 次数 −1、记幂等标记
--	存储：player:SetProperty  —— 读档/重连后仍在（存档会保存玩家属性）
--	      CCB_RESEARCH_CHARGES          当前可用次数
--	      CCB_ADV_GUIDANCE_CHARGE_PAID  已为「高级制导」立项 = 1
--	UI 侧：ui/ccb_research_panel.lua 只**读**这两个属性做门槛校验，自己不改数
--	机制依据：docs/额外科文面板_研究次数_待定方案.md §2.1 / §2.2 / §7
--	          · GameEvents.OnGreatPersonActivated 有原版生产用例：
--	            DLC\VikingsScenario\Scripts\VikingScenario.lua:180
--	            （UI 侧的同名事件 Events.UnitGreatPersonActivated 只有 UI 上下文能用）
--	          · UI→gameplay 桥：UI.RequestPlayerOperation(EXECUTE_SCRIPT,
--	            {OnStart='OnPlayerCommandSetObjectState', ...}) → 本文件
--	            GameEvents.OnPlayerCommandSetObjectState（先例 scripts\ccb_tajmahal.lua）
--	          · ChangeGoldBalance 的原版用例：DLC 场景的 *Scripts/*.lua（gameplay 侧）
-------------------------------------------------------------------------------

local PROP_CHARGES  = 'CCB_RESEARCH_CHARGES';
local PROP_PAID_ADV = 'CCB_ADV_GUIDANCE_CHARGE_PAID';
local SCIENTIST_CLASS = 'GREAT_PERSON_CLASS_SCIENTIST';
local PREREQ_TECHS  = { 'TECH_LASERS', 'TECH_GUIDANCE_SYSTEMS', 'TECH_ROCKETRY' };

-- 2026-12-18 用户改为「研究点数」（方案 A）：**只认工业及以后**的大科学家，每位 +1 点
--   （原口径「文艺复兴及以后」→ 现收窄，文艺复兴 4 位不再给点）
--   工业 3 + 现代 3 + 原子能 4 + 信息 3 = 13 位 ⇒ 一局最多 13 点；所有项目统一 1 点
local CHARGE_ERAS = {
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

-- ---------------------------------------------------------------- ② 立项（权威记账）
-- ★ 2026-12-15 实机后改的架构：
--   原先「立项 = 用 CityManager.RequestCommand(PURCHASE) 买一座隐藏建筑」**走不通** ——
--   引擎的 CanStartCommand(PURCHASE) 直接拒绝（日志：金价=3000 金币=2886345 canBuy=false），
--   因为 InternalOnly + PurchaseYield 留空 + MustPurchase 的"隐藏建筑"不在可购买判定里。
--   ⇒ 立项改由 gameplay 侧一次做完（同泰姬陵三选一那条已验证链路）：
--     ① 校验：次数 ≥1 / 三科技齐 / 未立项 / 金币够
--     ② 扣金币（ChangeGoldBalance，原版 DLC 场景脚本里在用）
--     ③ AttachModifierByID 挂「放行项目」的修正器（数据层仍用三科技需求集把关）
--     ④ 次数 −1、记 CCB_ADV_GUIDANCE_CHARGE_PAID=1（幂等）
--   金币与次数在同一次请求内同步结算 ⇒ 不再需要"回合开始扫建筑"那一套。
local MOD_ALLOW_PROJECT = 'CCB_MOD_ALLOW_PROJECT_ADV_GUIDANCE';
local PRICE_FLOOR = 100;			-- 只做区间兜底：金价由 UI 的 GetPurchaseCost 读出（受折价影响会变）
local PRICE_CEIL  = 1000000;

local function HasAllPrereqTechs(pPlayer, techList)
	local pTechs = pPlayer:GetTechs();
	if pTechs == nil then return false; end;
	for _, techType in ipairs(techList or PREREQ_TECHS) do
		local info = GameInfo.Technologies[techType];
		if info == nil then return false; end;
		local ok, has = pcall(function() return pTechs:HasTech(info.Index); end);
		if not (ok and has) then return false; end;
	end;
	return true;
end;

local function HasCivic(pPlayer, civicType)
	if civicType == nil then return true; end;
	local info = GameInfo.Civics[civicType];
	if info == nil then return false; end;
	local ok, has = pcall(function() return pPlayer:GetCulture():HasCivic(info.Index); end);
	return ok and has == true;
end;

-- ────────────────────────────────────────────────────────────────
-- 2026-12-18 研究点数（方案 A：每位工业及以后的大科学家 +1 点）+ 多项目立项表
--   所有项目统一：**1 点研究点数** + 金价（UI 用价格探针建筑问引擎；2026-12-23 实测：金币 = 探针 Cost × GOLD_PURCHASE_MULTIPLIER(2)，**不乘游戏速度系数**）
--   生产费用（2026-12-23 现值，标准速基准）：高级制导 400 / 铀矿浓缩 400 / 高能粒子巨炮 600；金价：前两项 1500（共用 750 探针）/ 巨炮 2000（独立 1000 探针）
--   新增项目只要在这张表加一条 + 数据层补项目/放行/完成效果即可
-- ────────────────────────────────────────────────────────────────
local PROJECTS = {
	FOUND_ADV_GUIDANCE = {
		label         = '高级制导',
		project       = 'PROJECT_CCB_ADV_GUIDANCE',
		probe         = 'BUILDING_CCB_RESEARCH_ADV_GUIDANCE',
		paidProp      = PROP_PAID_ADV,               -- 已立项标记（幂等）
		allowModifier = MOD_ALLOW_PROJECT,           -- 放行修正器（挂上后项目才进项目列表）
		techs         = PREREQ_TECHS,                -- 激光 + 制导系统 + 火箭研究
		civic         = nil,
	},
	FOUND_URANIUM_ENRICH = {
		label         = '铀矿浓缩技术',
		project       = 'PROJECT_CCB_URANIUM_ENRICH',
		probe         = 'BUILDING_CCB_RESEARCH_ADV_GUIDANCE',
		paidProp      = 'CCB_URANIUM_ENRICH_CHARGE_PAID',
		allowModifier = 'CCB_MOD_ALLOW_PROJECT_URANIUM_ENRICH',
		techs         = { 'TECH_NUCLEAR_FUSION' },   -- 核聚变
		civic         = 'CIVIC_GLOBALIZATION',       -- 全球化
	},
	-- 2026-12-21 P32；2026-12-23 改用独立价格探针（1000 → 2000 金）
	FOUND_PARTICLE_CANNON = {
		label         = '高能粒子巨炮',
		project       = 'PROJECT_CCB_PARTICLE_CANNON',
		paidProp      = 'CCB_PARTICLE_CANNON_PAID',
		allowModifier = 'CCB_MOD_ALLOW_PROJECT_PARTICLE_CANNON',
		probe         = 'BUILDING_CCB_RESEARCH_PARTICLE_CANNON',
		techs         = { 'TECH_ADVANCED_POWER_CELLS', 'TECH_NUCLEAR_FUSION' },
	},
	-- 2026-12-22 P33，扣款不代表已完成工程。
	FOUND_CITY_DEFENSE = {
		label = '近未来城市防御工程',
		paidProp = 'CCB_CITY_DEFENSE_CHARGE_PAID',
		allowModifier = 'CCB_MOD_ALLOW_PROJECT_CITY_DEFENSE',
		project = 'PROJECT_CCB_CITY_DEFENSE', probe = 'BUILDING_CCB_RESEARCH_CITY_DEFENSE',
		techs = { 'TECH_SMART_MATERIALS' }, civic = 'CIVIC_NEAR_FUTURE_GOVERNANCE',
	},
};

-- ⚠ 2026-12-15 排障教训：UI 那边点了按钮、日志里 `已发立项请求` 有了，但这里一行日志都没有 ——
--   根因**不是**桥不通，而是**读档只重载 UI 脚本，不重载 gameplay 脚本**
--   （`AddGameplayScripts` 每个进程只在第一次建世界时载一次）→ 内存里跑的还是旧版逻辑。
--   所以这里把"收到请求"这件事本身也打出来（限次，避免 OnPlayerCommandSetObjectState
--   被原版/BBG 的其它 object state 用法刷屏），并且载入时打一个版本号，一眼能确认是哪个版本在跑。
local m_cmdSeen = 0;

function OnCCBResearchCommand(ePlayer, params)
	if params ~= nil and params.ccbResearch == nil and m_cmdSeen < 3 then
		-- 不是我们的请求（原版/BBG 的 object state 用法）→ 头几次记一笔，方便确认事件本身通不通
		m_cmdSeen = m_cmdSeen + 1;
		print(string.format('[CCB-Res] 收到 OnPlayerCommandSetObjectState（非本模组用法）：ePlayer=%s OnStart=%s 键=%s',
			tostring(ePlayer), tostring(params.OnStart), tostring(params.objectID ~= nil and 'objectID' or '?')));
		return;
	end;
	if params == nil or params.ccbResearch == nil then
		return;
	end;
	local project = PROJECTS[params.ccbResearch];
	if project == nil then
		print('[CCB-Res] 收到未知立项键：' .. tostring(params.ccbResearch));
		return;
	end;

	print(string.format('[CCB-Res] 收到立项请求：%s ePlayer=%s playerID=%s 金价=%s',
		tostring(project.label), tostring(ePlayer), tostring(params.playerID), tostring(params.gold)));

	if params.playerID ~= nil and params.playerID ~= ePlayer then return; end;
	local playerID = ePlayer;
	if not GameInfo.Projects[project.project] then return; end;
	local pPlayer = Players[playerID];
	if not IsRealPlayer(pPlayer) then
		print('[CCB-Res] 立项被拒：玩家无效 ' .. tostring(playerID));
		return;
	end;

	if pPlayer:GetProperty(project.paidProp) == 1 then
		print(string.format('[CCB-Res] 立项被拒：p%s 已为「%s」立项过（幂等）',
			tostring(playerID), tostring(project.label)));
		return;
	end;

	local points = ChargesOf(pPlayer);
	if points < 1 then
		print(string.format('[CCB-Res] 立项被拒：研究点数不足（%s 需要 1 点，当前 %d）',
			tostring(project.label), points));
		return;
	end;

	if not HasAllPrereqTechs(pPlayer, project.techs) then
		print(string.format('[CCB-Res] 立项被拒：前置科技未齐（%s）', tostring(project.label)));
		return;
	end;
	if not HasCivic(pPlayer, project.civic) then
		print(string.format('[CCB-Res] 立项被拒：前置市政未齐（%s 需要 %s）',
			tostring(project.label), tostring(project.civic)));
		return;
	end;

	-- 金价：UI 用 city:GetGold():GetPurchaseCost(YIELD_GOLD, hash) 读出来的（会受折价影响）
	local price = tonumber(params.gold);
	if not price or price ~= math.floor(price) or price < PRICE_FLOOR or price > PRICE_CEIL then
		print('[CCB-Res] 立项被拒：金价异常 ' .. tostring(params.gold));
		return;
	end;

	-- 2026-12-23 每张卡绑定报价建筑。仅在 Gameplay 能取到真实报价时复核金额。
	-- 有的上下文没有 GetGold，基础估价不能覆盖 UI 已取得的总督或政策折扣。
	if params.probe ~= project.probe then return; end;
	local row = GameInfo.Buildings[project.probe];
	local capital = pPlayer:GetCities():GetCapitalCity();
	if not row or not capital then return; end;
	local ok, expected = pcall(function()
		return capital:GetGold():GetPurchaseCost(GameInfo.Yields["YIELD_GOLD"].Index, row.Hash);
	end);
	if ok and type(expected) == "number" and expected > 0 and expected ~= price then
		print('[CCB-Res] '..project.label..'报价变更，拒绝扣款 '..tostring(price)..' / '..tostring(expected));
		return;
	end;
	local okT, gold = pcall(function() return pPlayer:GetTreasury():GetGoldBalance(); end);
	if not okT or gold == nil or gold < price then
		print(string.format('[CCB-Res] 立项被拒：金币不足（需要 %d，现有 %s）',
			price, tostring(gold)));
		return;
	end;

	-- ② 扣金币
	local okGold, errGold = pcall(function()
		return pPlayer:GetTreasury():ChangeGoldBalance(-price);
	end);
	if not okGold or errGold == false then
		print('[CCB-Res] 立项失败：扣金币出错 ' .. tostring(errGold));
		return;
	end;

	-- ③ 挂放行修正器（项目从此出现在任意城市的项目列表里）
	local okMod, errMod = pcall(function() return pPlayer:AttachModifierByID(project.allowModifier); end);
	if not okMod or errMod == false then
		pPlayer:GetTreasury():ChangeGoldBalance(price);
		print('[CCB-Res] 立项失败：挂放行修正器出错 ' .. tostring(errMod));
		return;
	end;

	-- ④ 扣点数 + 幂等标记
	pPlayer:SetProperty(project.paidProp, 1);
	SetCharges(pPlayer, points - 1, project.label .. '立项完成（扣 ' .. price .. ' 金）');

	print(string.format('[CCB-Res] 立项成功：%s p%s 扣金=%d 剩余金币≈%s 研究点数 %d→%d 已挂 %s',
		tostring(project.label), tostring(playerID), price, tostring(math.floor(gold - price)),
		points, points - 1, tostring(project.allowModifier)));
end;

GameEvents.OnPlayerCommandSetObjectState.Add(OnCCBResearchCommand);

print('[CCB-Res] gameplay script loaded【v6 · 研究点数（方案A：工业及以后每位大科学家 +1 点）+ 多项目立项】'
	.. '（所有项目统一 1 点 + 金价；立项请求 → 扣金 + AttachModifierByID + 扣 1 点）；项目：' .. (function()
		local ks = {};
		for k in pairs(PROJECTS) do table.insert(ks, k); end;
		table.sort(ks);
		return table.concat(ks, ', ');
	end)());
