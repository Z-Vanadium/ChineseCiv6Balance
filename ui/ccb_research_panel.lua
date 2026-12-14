-------------------------------------------------------------------------------
--	FILE:   ccb_research_panel.lua
--	PURPOSE: 额外科文面板 · UI 侧（研究次数 + 研究项目「高级制导」立项）
--	架构（用户 2026-12-15 拍板）= A「纯数据放行 + 隐藏立项建筑」：
--	  ① 面板只做三件事：读玩家属性做门槛校验 / 显示 / 发**标准金币购买命令**
--	     CityManager.RequestCommand(city, CityCommandTypes.PURCHASE, {...})
--	     —— 金币由引擎扣，不由 Lua 改金库（多人/读档天然安全）。
--	  ② 买下隐藏建筑 → sql 的 GameModifiers+需求集才放行 PROJECT_CCB_ADV_GUIDANCE。
--	  ③ 研究次数的扣减在 gameplay 侧（scripts/ccb_research.lua），本文件只读不改。
--	启动条件（全部满足才弹）：有 ≥1 次研究次数 + 三个前置科技齐 + 尚未立项
--	重弹行为：照 ui/ccb_tajmahal_popup.lua 的做法 —— 点「稍后决定」后，下回合开始再弹
--	机制依据：docs\额外科文面板_研究次数_待定方案.md §2.2/§2.5/§2.7、§四 架构 A
-------------------------------------------------------------------------------

local PROP_CHARGES  = 'CCB_RESEARCH_CHARGES';			-- gameplay 侧写入
local PROP_PAID_ADV = 'CCB_ADV_GUIDANCE_CHARGE_PAID';	-- gameplay 侧写入（已扣过 1 次）
local BUILDING_ADV  = 'BUILDING_CCB_RESEARCH_ADV_GUIDANCE';
local PREREQ_TECHS  = { 'TECH_LASERS', 'TECH_GUIDANCE_SYSTEMS', 'TECH_ROCKETRY' };

local m_building = nil;
do
	local info = GameInfo.Buildings[BUILDING_ADV];
	if info ~= nil then m_building = info; end;
end;
local m_goldYield = GameInfo.Yields['YIELD_GOLD'];

local function Log(msg)
	print('[CCB-ResUI] ' .. tostring(msg));
end;

-- ---------------------------------------------------------------- 上下文状态
local function HasBuildingInAnyCity(pPlayer)
	if m_building == nil then return false; end;
	local pCities = pPlayer:GetCities();
	if pCities == nil then return false; end;
	for _, pCity in pCities:Members() do
		local ok, v = pcall(function() return pCity:GetBuildings():HasBuilding(m_building.Index); end);
		if ok and v then return true; end;
	end;
	return false;
end;

local function PurchaseParams()
	local t = {};
	if m_building == nil or m_goldYield == nil then return t; end;
	t[CityCommandTypes.PARAM_BUILDING_TYPE] = m_building.Hash;	-- 原版 ProductionPanel.lua:468-479 同款
	t[CityCommandTypes.PARAM_YIELD_TYPE]    = m_goldYield.Index;
	return t;
end;

local function GetState()
	local localPlayer = Game.GetLocalPlayer();
	if localPlayer == nil or localPlayer == PlayerTypes.NONE then return nil; end;
	local pPlayer = Players[localPlayer];
	if pPlayer == nil then return nil; end;

	local st = {
		playerID = localPlayer,
		charges = pPlayer:GetProperty(PROP_CHARGES) or 0,
		techs = {},
		techsOk = true,
		founded = (pPlayer:GetProperty(PROP_PAID_ADV) == 1),
		city = nil,
		cost = nil,
		gold = 0,
		canBuy = false,
		failReasons = {},
	};

	local pTechs = pPlayer:GetTechs();
	for _, techType in ipairs(PREREQ_TECHS) do
		local info = GameInfo.Technologies[techType];
		local has = false;
		if info ~= nil and pTechs ~= nil then
			local ok, v = pcall(function() return pTechs:HasTech(info.Index); end);
			has = (ok and v == true);
		end;
		table.insert(st.techs, {
			type = techType,
			name = (info ~= nil) and Locale.Lookup(info.Name) or techType,
			has  = has,
		});
		if not has then st.techsOk = false; end;
	end;

	-- 立项建筑固定落在首都（市中心恒存在 → 不必让玩家选城；项目本身任意城市可造）
	local pCities = pPlayer:GetCities();
	if pCities ~= nil then
		local okC, pCapital = pcall(function() return pCities:GetCapitalCity(); end);
		if okC then st.city = pCapital; end;
	end;
	if HasBuildingInAnyCity(pPlayer) then st.founded = true; end;

	local okT, gold = pcall(function() return pPlayer:GetTreasury():GetGoldBalance(); end);
	if okT and gold ~= nil then st.gold = gold; end;

	if st.city ~= nil and m_building ~= nil and m_goldYield ~= nil then
		local okP, cost = pcall(function()
			return st.city:GetGold():GetPurchaseCost(m_goldYield.Index, m_building.Hash);
		end);
		if okP then st.cost = cost; end;

		local tParams = PurchaseParams();
		local okCan, canStart, results = pcall(function()
			return CityManager.CanStartCommand(st.city, CityCommandTypes.PURCHASE, false, tParams, true);
		end);
		if okCan then
			st.canBuy = (canStart == true);
			if not st.canBuy and type(results) == 'table' then
				for k, v in pairs(results) do
					if v == true then table.insert(st.failReasons, tostring(k)); end;
				end;
			end;
		else
			Log('CanStartCommand 调用失败：' .. tostring(canStart));
		end;
	end;

	return st;
end;

local function IsEligible(st)
	return st ~= nil and st.charges >= 1 and st.techsOk and not st.founded;
end;

-- ---------------------------------------------------------------- 面板显示
local function RefreshLabels(st)
	if st == nil then return; end;

	Controls.CCBResCharges:SetText(Locale.Lookup('LOC_CCB_RESEARCH_CHARGES_FMT', st.charges));

	local labels = { 'CCBResPrereq1', 'CCBResPrereq2', 'CCBResPrereq3' };
	for i, tech in ipairs(st.techs) do
		local ctrl = Controls[labels[i]];
		if ctrl ~= nil then
			local key = tech.has and 'LOC_CCB_RESEARCH_PREREQ_OK' or 'LOC_CCB_RESEARCH_PREREQ_MISSING';
			ctrl:SetText(Locale.Lookup(key, tech.name));
		end;
	end;

	local costTxt;
	if st.cost ~= nil then
		costTxt = Locale.Lookup('LOC_CCB_RESEARCH_COST_FMT', st.cost);
	else
		costTxt = Locale.Lookup('LOC_CCB_RESEARCH_COST_UNKNOWN');
	end;
	Controls.CCBResCost:SetText(costTxt);

	-- 状态行 + 立项按钮
	local canFound = (st.charges >= 1) and st.techsOk and (not st.founded) and st.canBuy;
	local statusText;
	if st.founded then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_FOUNDED');
	elseif st.charges < 1 then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_CHARGE');
	elseif not st.techsOk then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_TECH');
	elseif st.city == nil then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_CITY');
	elseif not st.canBuy then
		-- 引擎给的原因代号（买不起 / 已达上限…）直接附在后面，排障时一眼看到
		local extra = (#st.failReasons > 0) and (' ' .. table.concat(st.failReasons, '/')) or '';
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_CANT_BUY') .. extra;
	else
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_READY');
	end;
	Controls.CCBResStatus:SetText(statusText);
	Controls.CCBResBtnFound:SetDisabled(not canFound);
	Controls.CCBResBtnFound:SetToolTipString(statusText);
end;

local function HidePanel()
	pcall(function() UIManager:DequeuePopup(ContextPtr); end);
	ContextPtr:SetHide(true);
end;

local function ShowPanel(why)
	local st = GetState();
	if not IsEligible(st) then
		Log('（' .. tostring(why) .. '）不满足弹出条件：次数=' .. tostring(st and st.charges)
			.. ' 三科技齐=' .. tostring(st and st.techsOk) .. ' 已立项=' .. tostring(st and st.founded));
		return;
	end;
	RefreshLabels(st);
	ContextPtr:SetHide(false);
	UIManager:QueuePopup(ContextPtr, PopupPriority.High);
	Log(string.format('（%s）弹出面板：次数=%s 金价=%s 现有金币=%s canBuy=%s',
		tostring(why), tostring(st.charges), tostring(st.cost), tostring(st.gold), tostring(st.canBuy)));
end;

-- ---------------------------------------------------------------- 立项
local function OnFound()
	local st = GetState();
	if not IsEligible(st) then
		Log('立项被拒：条件不满足');
		return;
	end;
	if st.city == nil then
		Log('立项被拒：没有城市');
		return;
	end;
	if not st.canBuy then
		Log('立项被拒：CanStartCommand=false，引擎原因=' .. table.concat(st.failReasons, '/'));
		return;
	end;

	local tParams = PurchaseParams();
	CityManager.RequestCommand(st.city, CityCommandTypes.PURCHASE, tParams);
	UI.PlaySound('Purchase_With_Gold');
	Log(string.format('已发立项购买命令：城=%s 建筑=%s 金价=%s（金币由引擎扣）',
		tostring(st.city:GetName()), BUILDING_ADV, tostring(st.cost)));
	HidePanel();
end;

-- ---------------------------------------------------------------- 触发
local function OnTurnBegin()
	ShowPanel('回合开始');
end;

local function OnGreatPersonActivated(unitOwner, unitID, gpClassID, gpIndividualID)
	local localPlayer = Game.GetLocalPlayer();
	if unitOwner ~= localPlayer then return; end;
	ShowPanel('大科学家激活');
end;

local function Initialize()
	ContextPtr:SetHide(true);
	Controls.CCBResBtnFound:RegisterCallback(Mouse.eLClick, OnFound);
	Controls.CCBResBtnLater:RegisterCallback(Mouse.eLClick, function()
		HidePanel();
		Log('稍后决定（下回合再弹）');
	end);

	if m_building == nil then
		Log('⚠ 找不到立项建筑 ' .. BUILDING_ADV .. '（sql 没加载？）');
	end;

	pcall(function() Events.TurnBegin.Add(OnTurnBegin); end);
	pcall(function() Events.UnitGreatPersonActivated.Add(OnGreatPersonActivated); end);
	Log('UI panel script loaded（研究次数 + 高级制导立项）');
end;

Initialize();
