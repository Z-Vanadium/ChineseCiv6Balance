-------------------------------------------------------------------------------
--	FILE:   ccb_research_panel.lua
--	PURPOSE: 额外科文面板 · UI 侧（研究次数 + 研究项目「高级制导」立项）
--
--	★ 2026-12-15 用户改口径：**不要回合中弹窗** → 改成常驻入口：
--	   左上方 LaunchBar 那一排（科技/市政/政体/宗教/伟人/巨作）末尾多一个「额外科文面板」
--	   按钮（ui\replacements\launchbar_ccb.lua），点它开/关本窗口（非模态，不挡地图）。
--	   本文件**不再自己弹窗**：没有 TurnBegin 自动弹出、没有「稍后决定」重弹。
--	   唯一残留的提示 = 拿到新研究次数时点亮那个按钮上的 [ICON_New] 角标（不打断操作）。
--
--	架构（2026-12-15 实机后定稿）：
--	  ① 面板只做三件事：读玩家属性做门槛校验 / 显示 / 发一次 EXECUTE_SCRIPT 请求。
--	  ② 立项的**权威记账全在 gameplay 侧**（scripts\ccb_research.lua）：校验 → 扣金币 →
--	     AttachModifierByID 挂放行修正器 → 扣 1 次研究次数。
--	     ⚠ 原来的「标准金币购买命令」(`CityManager.RequestCommand(PURCHASE)` 买隐藏建筑)
--	       实测被引擎拒绝（`CanStartCommand(PURCHASE)` 恒 false，日志 canBuy=false）→ 已废弃。
--	  ③ 那座隐藏建筑只剩一个用途：当**价格探针**——`city:GetGold():GetPurchaseCost()`
--	     能拿到引擎自己算的立项价（随速度、受折价影响，自己按表算会错）。
--	机制依据：docs\额外科文面板_研究次数_待定方案.md §2.2/§2.5/§2.7、§7
-------------------------------------------------------------------------------

local PROP_CHARGES  = 'CCB_RESEARCH_CHARGES';			-- gameplay 侧写入
local PROP_PAID_ADV = 'CCB_ADV_GUIDANCE_CHARGE_PAID';	-- gameplay 侧写入（已立项 = 1）
local BUILDING_ADV  = 'BUILDING_CCB_RESEARCH_ADV_GUIDANCE';	-- 只用来问价
local PREREQ_TECHS  = { 'TECH_LASERS', 'TECH_GUIDANCE_SYSTEMS', 'TECH_ROCKETRY' };

local m_isOpen = false;		-- 窗口当前是否打开（LaunchBar 按钮是开关）
-- 乐观标记：玩家已点「立项」且 UI 侧校验通过，但 gameplay 尚未把属性写回来。
-- 作用 = 让按钮**立刻**置灰（用户 2026-12-15 要的成功提示）；权威状态（st.founded）一到就被清掉。
local m_pendingFound = false;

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
-- 兜底：若哪天改成"发建筑"的写法，有这座建筑也算已立项（当前 gameplay 不发改建筑）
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
		affordable = false,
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
		-- 金价只能问引擎（购买折价会变：实测同一存档里 3000 与 2550 都出现过）
		local okP, cost = pcall(function()
			return st.city:GetGold():GetPurchaseCost(m_goldYield.Index, m_building.Hash);
		end);
		if okP then st.cost = cost; end;
	end;

	-- ★ 2026-12-15：**不再问 `CityManager.CanStartCommand(PURCHASE)`**。
	--   实测那条对"隐藏立项建筑"恒为 false（引擎不接受买它），立项已改成
	--   gameplay Lua 记账（扣金币 + AttachModifierByID）。这里只判"金币够不够"。
	st.affordable = (st.cost ~= nil and st.gold >= st.cost);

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
	-- ★ 2026-12-15 用户要求：点「立项」且请求被受理后，按钮**马上置灰**当作成功提示。
	--   但立项的权威结算在 gameplay（异步），属性要下一帧才回来 —— 所以用"乐观置灰"
	--   m_pendingFound：玩家点了且 UI 侧校验通过就先把按钮灰掉 + 显示「已立项」，
	--   等 gameplay 的属性回来（st.founded）再以真实状态为准；
	--   若整整一个回合都没被确认（请求被拒/丢失），OnTurnBegin 会把按钮恢复可点并记日志。
	if st.founded then
		m_pendingFound = false;		-- 权威状态已确认 → 撤掉乐观标记
	end;
	local foundedNow = (st.founded or m_pendingFound);

	local canFound = (st.charges >= 1) and st.techsOk and (not foundedNow) and st.affordable;
	local statusText;
	if foundedNow then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_FOUNDED');
	elseif st.charges < 1 then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_CHARGE');
	elseif not st.techsOk then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_TECH');
	elseif st.city == nil then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_CITY');
	elseif not st.affordable then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_CANT_BUY');
	else
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_READY');
	end;
	Controls.CCBResStatus:SetText(statusText);
	Controls.CCBResBtnFound:SetDisabled(not canFound);
	Controls.CCBResBtnFound:SetToolTipString(statusText);
end;

-- ---------------------------------------------------------------- 开 / 关窗口
-- 非模态窗口：不 QueuePopup（那会把地图变成不可点的模态），只 SetHide 上下文。
-- 上下文由 AddUserInterfaces 生成，默认隐藏，Initialize 里再显式藏一次。
local function ClosePanel(why)
	ContextPtr:SetHide(true);
	m_isOpen = false;
	Log('关闭面板（' .. tostring(why) .. '）');
end;

local function OpenPanel(why)
	local st = GetState();
	RefreshLabels(st);		-- 打开就刷新（不管满不满足条件都要能看 —— 用户要的是"点进去就能查看"）
	ContextPtr:SetHide(false);
	m_isOpen = true;
	Log(string.format('（%s）打开面板：次数=%s 三科技齐=%s 已立项=%s 金价=%s 金币=%s 买得起=%s',
		tostring(why), tostring(st and st.charges), tostring(st and st.techsOk), tostring(st and st.founded),
		tostring(st and st.cost), tostring(st and st.gold), tostring(st and st.affordable)));
end;

local function TogglePanel()
	if m_isOpen then
		ClosePanel('按钮再点一次');
	else
		OpenPanel('左上角按钮');
	end;
end;

-- ---------------------------------------------------------------- 立项
-- ★ 2026-12-15 实机后改的架构：立项**不再**走引擎的金币购买命令
--   （`CityManager.CanStartCommand(PURCHASE)` 对隐藏立项建筑恒为 false，实测日志
--   `金价=3000 金币=2886345 canBuy=false`）。
--   现在 UI 只发一次 EXECUTE_SCRIPT 请求，由 gameplay（scripts\ccb_research.lua）
--   校验 + 扣金币 + 挂放行修正器 + 扣 1 次次数，全部在权威侧一次做完。
local function OnFound()
	local st = GetState();
	if not IsEligible(st) then
		Log('立项被拒：条件不满足（次数/三科技/已立项）');
		return;
	end;
	if not st.affordable then
		Log(string.format('立项被拒：金币不足（需要 %s，现有 %s）',
			tostring(st.cost), tostring(st.gold)));
		return;
	end;

	local kParameters = {};
	kParameters.OnStart     = 'OnPlayerCommandSetObjectState';	-- gameplay 侧由该事件接收
	kParameters.ccbResearch = 'FOUND_ADV_GUIDANCE';
	kParameters.playerID    = st.playerID;
	kParameters.gold        = st.cost;		-- 金价由引擎报价给出（受折价影响），gameplay 只做区间校验
	UI.RequestPlayerOperation(st.playerID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	UI.PlaySound('Purchase_With_Gold');

	-- ★ 立刻置灰（乐观）：请求已发出且 UI 侧校验通过 → 先把按钮灰掉并显示「已立项」，
	--   给玩家明确反馈；gameplay 那边写回属性后再以真实状态为准（见 RefreshLabels 的
	--   m_pendingFound 逻辑与 OnTurnBegin 的兜底回退）。
	m_pendingFound = true;
	Log(string.format('已发立项请求：player=%s 金价=%s（金币与次数由 gameplay 侧结算）；按钮已置灰等待确认',
		tostring(st.playerID), tostring(st.cost)));

	-- 不关窗口：让玩家看到按钮变灰 + 状态行变化
	RefreshLabels(GetState());
end;

-- ---------------------------------------------------------------- 触发
-- 窗口开着时，每回合开始刷新一次（金价 / 科技进度 / 立项状态都会变）
local function OnTurnBegin()
	local st = GetState();
	-- 兜底回退：乐观置灰后整整一个回合都没等到 gameplay 的确认（请求被拒/丢失）
	-- → 把按钮恢复可点并记一笔，免得玩家以为已经立项了却看不到项目
	if m_pendingFound and st ~= nil and not st.founded then
		m_pendingFound = false;
		Log('⚠ 立项请求 1 回合内未被 gameplay 确认 → 按钮恢复可点（请查 [CCB-Res] 日志）');
	end;
	if m_isOpen then
		RefreshLabels(st);
	end;
end;

-- 拿到新的研究次数：**不弹窗**，只让左上角那个按钮亮起 [ICON_New] 角标
local function OnGreatPersonActivated(unitOwner, unitID, gpClassID, gpIndividualID)
	local localPlayer = Game.GetLocalPlayer();
	if unitOwner ~= localPlayer then return; end;
	pcall(function() LuaEvents.CCB_ResearchPanel_NewCharge(); end);
end;

local function Initialize()
	ContextPtr:SetHide(true);
	Controls.CCBResBtnFound:RegisterCallback(Mouse.eLClick, OnFound);
	Controls.CCBResBtnClose:RegisterCallback(Mouse.eLClick, function() ClosePanel('关闭按钮'); end);

	if m_building == nil then
		Log('⚠ 找不到立项建筑 ' .. BUILDING_ADV .. '（sql 没加载？金价会读不到）');
	end;

	-- 左上角 LaunchBar 按钮（ui\replacements\launchbar_ccb.lua）开/关本窗口
	pcall(function() LuaEvents.CCB_ResearchPanel_Toggle.Add(TogglePanel); end);
	pcall(function() Events.TurnBegin.Add(OnTurnBegin); end);
	pcall(function() Events.UnitGreatPersonActivated.Add(OnGreatPersonActivated); end);
	Log('UI panel script loaded【v2】研究次数 + 高级制导立项；左上角按钮开关、不再弹窗'
		.. '（立项走 gameplay 结算，会看到 [CCB-Res] 收到立项请求/立项成功）');
end;

Initialize();
