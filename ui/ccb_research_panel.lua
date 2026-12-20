-------------------------------------------------------------------------------
--	FILE:   ccb_research_panel.lua
--	PURPOSE: 额外科文面板 · UI 侧（研究点数 + 多个研究项目立项）
--
--	★ 2026-12-15 用户改口径：**不要回合中弹窗** → 改成常驻入口：
--	   左上方 LaunchBar 那一排（科技/市政/政体/宗教/伟人/巨作）末尾多一个「额外科文面板」
--	   按钮（ui\replacements\launchbar_ccb.lua），点它开/关本窗口（非模态，不挡地图）。
--
--	★ 2026-12-20 用户要求（本版）：
--	   「将这两个新项目加入面板UI，面板UI的美术风格多参考“城邦任务协商”的配色，
--	     每个研究项目做成一个小卡片，附有独立的“立项”按钮，塞进一个大UI页面里」
--	   → 页面 = ui\ccb_research_panel.xml 里的 CCBResPage；每个项目 = 一张
--	     <Instance Name="CCBResProjectCard"> 卡片（ContextPtr:BuildInstanceForControl 生成），
--	     卡片里的「立项」按钮各自独立，只作用于自己那个项目（按 key 回调）。
--
--	架构（2026-12-15 实机后定稿）：
--	  ① 面板只做三件事：读玩家属性做门槛校验 / 显示 / 发一次 EXECUTE_SCRIPT 请求。
--	  ② 立项的**权威记账全在 gameplay 侧**（scripts\ccb_research.lua）：校验 → 扣金币 →
--	     AttachModifierByID 挂放行修正器 → 扣 1 点研究点数。
--	     ⚠ 「标准金币购买命令」（`CityManager.RequestCommand(PURCHASE)` 买隐藏建筑）
--	       实测被引擎拒绝（`CanStartCommand(PURCHASE)` 恒 false）→ 已废弃。
--	  ③ 那座隐藏建筑只剩一个用途：当**价格探针**——`city:GetGold():GetPurchaseCost()`
--	     能拿到引擎自己算的立项价（随速度、受折价影响，自己按表算会错）。
--	机制依据：docs\额外科文面板_研究次数_待定方案.md §2.2/§2.5/§2.7、§7
-------------------------------------------------------------------------------

local PROP_POINTS  = 'CCB_RESEARCH_CHARGES';	-- gameplay 侧写入；存档兼容沿用的名字，语义 = 研究点数
local POINT_COST   = 1;							-- 2026-12-18 用户定案：所有项目点数成本 = 1
-- 价格探针建筑：金价由引擎报价（1500 标准 / 联机速折价后 ≈ 数值同 UI 里显示的）
-- ⚠ 目前两个项目金价相同，共用这一座探针；将来若某项目金价不同，要给它单独加一座探针建筑。
local PRICE_BUILDING = 'BUILDING_CCB_RESEARCH_ADV_GUIDANCE';

-- ────────────────────────────────────────────────────────────────
-- 项目表：必须与 scripts\ccb_research.lua 的 PROJECTS 保持一致
--   key       = 发给 gameplay 的 ccbResearch 键
--   paidProp  = gameplay 侧的"已立项"属性（幂等标记）
--   building  = 可选兜底：曾经"发建筑"写法用的隐藏建筑（有它就当已立项）
--   prereqs   = 门槛清单（kind = 'tech' / 'civic'），逐条显示 √/×
-- ────────────────────────────────────────────────────────────────
local PROJECTS = {
	{
		key       = 'FOUND_ADV_GUIDANCE',
		nameKey   = 'LOC_PROJECT_CCB_ADV_GUIDANCE_NAME',
		effectKey = 'LOC_PROJECT_CCB_ADV_GUIDANCE_DESCRIPTION',
		paidProp  = 'CCB_ADV_GUIDANCE_CHARGE_PAID',
		building  = PRICE_BUILDING,
		prereqs   = {
			{ kind = 'tech', type = 'TECH_LASERS' },
			{ kind = 'tech', type = 'TECH_GUIDANCE_SYSTEMS' },
			{ kind = 'tech', type = 'TECH_ROCKETRY' },
		},
	},
	{
		key       = 'FOUND_URANIUM_ENRICH',
		nameKey   = 'LOC_PROJECT_CCB_URANIUM_ENRICH_NAME',
		-- 卡片上不用 LOC_PROJECT_*_DESCRIPTION：那条以「研究点数解锁的额外研究项目。[NEWLINE]」开头，
		-- 在面板里是废话（点数成本单独显示），还会把卡片的效果栏挤到 3 行以上 → 用面板专用短句。
		effectKey = 'LOC_CCB_RESEARCH_EFFECT_URANIUM_ENRICH',
		paidProp  = 'CCB_URANIUM_ENRICH_CHARGE_PAID',
		building  = nil,
		prereqs   = {
			{ kind = 'tech',  type = 'TECH_NUCLEAR_FUSION' },	-- 核聚变
			{ kind = 'civic', type = 'CIVIC_GLOBALIZATION' },	-- 全球化
		},
	},
};

local m_isOpen = false;				-- 窗口当前是否打开（LaunchBar 按钮是开关）
-- 乐观标记：玩家已点某项目的「立项」且 UI 侧校验通过，但 gameplay 尚未把属性写回来。
-- 作用 = 让**该卡片**的按钮立刻置灰（用户 2026-12-15 要的成功提示）；权威状态一到就清掉。
local m_pendingFound = {};			-- key -> true
local m_cards = {};					-- key -> BuildInstanceForControl 填好的控件表

local m_priceInfo = nil;
do
	local info = GameInfo.Buildings[PRICE_BUILDING];
	if info ~= nil then m_priceInfo = info; end;
end;
local m_goldYield = GameInfo.Yields['YIELD_GOLD'];

local function Log(msg)
	print('[CCB-ResUI] ' .. tostring(msg));
end;

-- ---------------------------------------------------------------- 门槛校验
-- 返回 (是否满足, 显示名)
local function CheckPrereq(pPlayer, prereq)
	if prereq.kind == 'tech' then
		local info = GameInfo.Technologies[prereq.type];
		if info == nil then return false, prereq.type; end;
		local pTechs = pPlayer:GetTechs();
		if pTechs == nil then return false, Locale.Lookup(info.Name); end;
		local ok, v = pcall(function() return pTechs:HasTech(info.Index); end);
		return (ok and v == true), Locale.Lookup(info.Name);
	else
		local info = GameInfo.Civics[prereq.type];
		if info == nil then return false, prereq.type; end;
		local pCulture = pPlayer:GetCulture();
		if pCulture == nil then return false, Locale.Lookup(info.Name); end;
		local ok, v = pcall(function() return pCulture:HasCivic(info.Index); end);
		return (ok and v == true), Locale.Lookup(info.Name);
	end;
end;

-- ---------------------------------------------------------------- 上下文状态
local function HasBuildingInAnyCity(pPlayer, buildingType)
	local info = GameInfo.Buildings[buildingType];
	if info == nil then return false; end;
	local pCities = pPlayer:GetCities();
	if pCities == nil then return false; end;
	for _, pCity in pCities:Members() do
		local ok, v = pcall(function() return pCity:GetBuildings():HasBuilding(info.Index); end);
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
		points   = pPlayer:GetProperty(PROP_POINTS) or 0,
		city     = nil,
		cost     = nil,
		gold     = 0,
		affordable = false,
		projects = {},
	};

	-- 金价固定问首都（市中心恒存在 → 不必让玩家选城；项目本身任意城市可造）
	local pCities = pPlayer:GetCities();
	if pCities ~= nil then
		local okC, pCapital = pcall(function() return pCities:GetCapitalCity(); end);
		if okC then st.city = pCapital; end;
	end;

	local okT, gold = pcall(function() return pPlayer:GetTreasury():GetGoldBalance(); end);
	if okT and gold ~= nil then st.gold = gold; end;

	if st.city ~= nil and m_priceInfo ~= nil and m_goldYield ~= nil then
		-- 金价只能问引擎（购买折价会变：实测同一存档里 3000 与 2550 都出现过）
		local okP, cost = pcall(function()
			return st.city:GetGold():GetPurchaseCost(m_goldYield.Index, m_priceInfo.Hash);
		end);
		if okP then st.cost = cost; end;
	end;
	-- ★ 2026-12-15：**不再问 `CityManager.CanStartCommand(PURCHASE)`**（对隐藏立项建筑恒 false）。
	--   立项已改成 gameplay Lua 记账（扣金币 + AttachModifierByID），这里只判"金币够不够"。
	st.affordable = (st.cost ~= nil and st.gold >= st.cost);

	-- 逐个项目算状态
	for _, proj in ipairs(PROJECTS) do
		local pst = {
			def        = proj,
			founded    = (pPlayer:GetProperty(proj.paidProp) == 1),
			prereqs    = {},
			prereqsOk  = true,
		};
		for _, prereq in ipairs(proj.prereqs) do
			local has, name = CheckPrereq(pPlayer, prereq);
			table.insert(pst.prereqs, { name = name, has = has });
			if not has then pst.prereqsOk = false; end;
		end;
		-- 兜底：若哪天改回"发建筑"的写法，城里有那座隐藏建筑也算已立项
		if not pst.founded and proj.building ~= nil then
			if HasBuildingInAnyCity(pPlayer, proj.building) then pst.founded = true; end;
		end;
		st.projects[proj.key] = pst;
	end;

	return st;
end;

-- 立项资格：返回 (可立项, 原因码)
local function Eligibility(pst, st)
	if pst == nil or st == nil then return false, 'NOSTATE'; end;
	if pst.founded or m_pendingFound[pst.def.key] then return false, 'FOUNDED'; end;
	if st.points < POINT_COST then return false, 'NO_POINT'; end;
	if not pst.prereqsOk then return false, 'NO_PREREQ'; end;
	if st.city == nil then return false, 'NO_CITY'; end;
	if not st.affordable then return false, 'NO_GOLD'; end;
	return true, 'READY';
end;

-- ---------------------------------------------------------------- 面板显示
local function RefreshCard(pst, st)
	local card = m_cards[pst.def.key];
	if card == nil or card.Status == nil then return; end;

	pcall(function() card.Name:SetText(Locale.Lookup(pst.def.nameKey)); end);
	pcall(function() card.Points:SetText(Locale.Lookup('LOC_CCB_RESEARCH_POINTS_FMT', POINT_COST)); end);

	-- 前置条件：首行标题 + 每项一行（√/×）
	local lines = { Locale.Lookup('LOC_CCB_RESEARCH_PREREQ_HEADER') };
	for _, item in ipairs(pst.prereqs) do
		local key = item.has and 'LOC_CCB_RESEARCH_PREREQ_OK' or 'LOC_CCB_RESEARCH_PREREQ_MISSING';
		table.insert(lines, Locale.Lookup(key, item.name));
	end;
	pcall(function() card.Prereq:SetText(table.concat(lines, '[NEWLINE]')); end);

	pcall(function() card.Effect:SetText(Locale.Lookup(pst.def.effectKey)); end);

	local costTxt;
	if st.cost ~= nil then
		costTxt = Locale.Lookup('LOC_CCB_RESEARCH_COST_FMT', st.cost);
	else
		costTxt = Locale.Lookup('LOC_CCB_RESEARCH_COST_UNKNOWN');
	end;
	pcall(function() card.Cost:SetText(costTxt); end);

	-- 状态行 + 该卡片自己的「立项」按钮
	-- ★ 2026-12-15 用户要求：点「立项」且请求被受理后，按钮**马上置灰**当作成功提示。
	--   但立项的权威结算在 gameplay（异步），属性要下一帧才回来 —— 所以用"乐观置灰"
	--   m_pendingFound：玩家点了且 UI 侧校验通过就先把按钮灰掉 + 显示「已立项」，
	--   等 gameplay 的属性回来（pst.founded）再以真实状态为准；
	--   若整整一个回合都没被确认（请求被拒/丢失），OnTurnBegin 会把按钮恢复可点并记日志。
	if pst.founded then
		m_pendingFound[pst.def.key] = nil;		-- 权威状态已确认 → 撤掉乐观标记
	end;

	local canFound, reason = Eligibility(pst, st);
	local statusText;
	if reason == 'FOUNDED' then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_FOUNDED_GENERIC');
	elseif reason == 'NO_POINT' then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_CHARGE');
	elseif reason == 'NO_PREREQ' then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_PREREQ');
	elseif reason == 'NO_CITY' then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_CITY');
	elseif reason == 'NO_GOLD' then
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_NO_GOLD', st.cost or 0);
	else
		statusText = Locale.Lookup('LOC_CCB_RESEARCH_STATUS_READY');
	end;

	pcall(function() card.Status:SetText(statusText); end);
	pcall(function()
		card.Found:SetDisabled(not canFound);
		card.Found:SetToolTipString(statusText);
	end);
end;

local function RefreshAll(st)
	if st == nil then return; end;
	pcall(function() Controls.CCBResCharges:SetText(Locale.Lookup('LOC_CCB_RESEARCH_CHARGES_FMT', st.points)); end);
	for _, proj in ipairs(PROJECTS) do
		local pst = st.projects[proj.key];
		if pst ~= nil then RefreshCard(pst, st); end;
	end;
end;

-- ---------------------------------------------------------------- 卡片实例
-- 每个项目一张卡片：ContextPtr:BuildInstanceForControl(实例名, 接收表, 父控件)
-- ⚠ 2026-12-16 排障教训：第二个参数是**接收结果的表**，控件填在 接收表[XML 里的控件 ID]，
--   不是返回值；这里拿的是 controlTable.Name / .Status / .Found ...
local function BuildCards()
	for _, proj in ipairs(PROJECTS) do
		if m_cards[proj.key] == nil then
			local controlTable = {};
			local okBuild, errBuild = pcall(function()
				ContextPtr:BuildInstanceForControl('CCBResProjectCard', controlTable, Controls.CCBResCardStack);
			end);
			if not okBuild then
				Log('⚠ 卡片实例构建抛错（' .. tostring(proj.key) .. '）：' .. tostring(errBuild));
			elseif controlTable.Status == nil or controlTable.Found == nil then
				local ks = {};
				for k, v in pairs(controlTable) do table.insert(ks, tostring(k) .. ':' .. type(v)); end;
				Log('⚠ 卡片控件没拿到（' .. tostring(proj.key) .. '）：' .. table.concat(ks, ', '));
			else
				m_cards[proj.key] = controlTable;
				pcall(function()
					controlTable.Found:RegisterCallback(Mouse.eLClick, function() OnFound(proj.key); end);
				end);
			end;
		end;
	end;
end;

-- ---------------------------------------------------------------- 开 / 关窗口
-- 非模态窗口：不 QueuePopup（那会把地图变成不可点的模态），只 SetHide 上下文。
-- ⚠ 2026-12-15 排障教训：AddUserInterfaces 载入的上下文默认 IsHidden=true，
--   隐藏状态下 SetUpdate 回调**不会跑**，所以这里是 Initialize 里 SetHide(false) 一次，
--   之后靠 LaunchBar 按钮的 LuaEvents 开关（绝不再 SetHide(true)，否则回调会停）。
local function ClosePanel(why)
	ContextPtr:SetHide(true);
	m_isOpen = false;
	Log('关闭面板（' .. tostring(why) .. '）');
end;

local function OpenPanel(why)
	local st = GetState();
	RefreshAll(st);		-- 打开就刷新（不管满不满足条件都要能看 —— 用户要的是"点进去就能查看"）
	ContextPtr:SetHide(false);
	m_isOpen = true;
	local detail = {};
	if st ~= nil then
		for _, proj in ipairs(PROJECTS) do
			local pst = st.projects[proj.key];
			if pst ~= nil then
				local canFound, reason = Eligibility(pst, st);
				table.insert(detail, string.format('%s=%s(%s)', proj.key, tostring(canFound), reason));
			end;
		end;
	end;
	Log(string.format('（%s）打开面板：研究点数=%s 金价=%s 金币=%s 买得起=%s｜%s',
		tostring(why), tostring(st and st.points), tostring(st and st.cost), tostring(st and st.gold),
		tostring(st and st.affordable), table.concat(detail, ' ')));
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
--   （`CityManager.CanStartCommand(PURCHASE)` 对隐藏立项建筑恒为 false）。
--   现在 UI 只发一次 EXECUTE_SCRIPT 请求，由 gameplay（scripts\ccb_research.lua）
--   校验 + 扣金币 + 挂放行修正器 + 扣 1 点研究点数，全部在权威侧一次做完。
function OnFound(key)
	local st = GetState();
	if st == nil then return; end;
	local pst = st.projects[key];
	local canFound, reason = Eligibility(pst, st);
	if not canFound then
		Log(string.format('立项被拒（%s）：%s', tostring(key), tostring(reason)));
		return;
	end;

	local kParameters = {};
	kParameters.OnStart     = 'OnPlayerCommandSetObjectState';	-- gameplay 侧由该事件接收
	kParameters.ccbResearch = key;
	kParameters.playerID    = st.playerID;
	kParameters.gold        = st.cost;		-- 金价由引擎报价给出（受折价影响），gameplay 只做区间校验
	UI.RequestPlayerOperation(st.playerID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	UI.PlaySound('Purchase_With_Gold');

	-- ★ 立刻置灰（乐观）：请求已发出且 UI 侧校验通过 → 先把该卡片按钮灰掉并显示「已立项」，
	--   给玩家明确反馈；gameplay 那边写回属性后再以真实状态为准。
	m_pendingFound[key] = true;
	Log(string.format('已发立项请求：%s player=%s 金价=%s（金币与点数由 gameplay 侧结算）；该卡片按钮已置灰等待确认',
		tostring(key), tostring(st.playerID), tostring(st.cost)));

	-- 不关窗口：让玩家看到按钮变灰 + 状态行变化
	RefreshAll(GetState());
end;

-- ---------------------------------------------------------------- 触发
-- 窗口开着时，每回合开始刷新一次（金价 / 科技市政进度 / 立项状态都会变）
local function OnTurnBegin()
	local st = GetState();
	-- 兜底回退：乐观置灰后整整一个回合都没等到 gameplay 的确认（请求被拒/丢失）
	-- → 把按钮恢复可点并记一笔，免得玩家以为已经立项了却看不到项目
	if st ~= nil then
		for _, proj in ipairs(PROJECTS) do
			local pst = st.projects[proj.key];
			if m_pendingFound[proj.key] and pst ~= nil and not pst.founded then
				m_pendingFound[proj.key] = nil;
				Log('⚠ 立项请求（' .. tostring(proj.key)
					.. '）1 回合内未被 gameplay 确认 → 按钮恢复可点（请查 [CCB-Res] 日志）');
			end;
		end;
	end;
	if m_isOpen then
		RefreshAll(st);
	end;
end;

-- 拿到新的研究点数：**不弹窗**，只让左上角那个按钮亮起 [ICON_New] 角标
local function OnGreatPersonActivated(unitOwner, unitID, gpClassID, gpIndividualID)
	local localPlayer = Game.GetLocalPlayer();
	if unitOwner ~= localPlayer then return; end;
	pcall(function() LuaEvents.CCB_ResearchPanel_NewCharge(); end);
end;

local function Initialize()
	ContextPtr:SetHide(true);

	Controls.CCBResBtnClose:RegisterCallback(Mouse.eLClick, function() ClosePanel('关闭按钮'); end);

	if m_priceInfo == nil then
		Log('⚠ 找不到价格探针建筑 ' .. PRICE_BUILDING .. '（sql 没加载？金价会读不到）');
	end;

	BuildCards();

	-- 左上角 LaunchBar 按钮（ui\replacements\launchbar_ccb.lua）开/关本窗口
	pcall(function() LuaEvents.CCB_ResearchPanel_Toggle.Add(TogglePanel); end);
	pcall(function() Events.TurnBegin.Add(OnTurnBegin); end);
	pcall(function() Events.UnitGreatPersonActivated.Add(OnGreatPersonActivated); end);

	local names = {};
	for _, proj in ipairs(PROJECTS) do table.insert(names, proj.key); end;
	Log('UI panel script loaded【v3 · 大页面 + 每项目一张卡片】项目：' .. table.concat(names, ', ')
		.. '（左上角按钮开关、不再弹窗；立项走 gameplay 结算，会看到 [CCB-Res] 收到立项请求/立项成功）');
end;

Initialize();
