--==============================================================================================
-- CCB 1.9：城邦外交干预面板（UI 上下文 · S1 · 第四版）
--
-- 三个按钮（巩固防线 / 发展区域 / 组建军队）插进原版城邦详情页的 `SubMenu` 栈 ——
-- 就在「和平战争 / 征兵」两个按钮的正下方，样式与之完全一致（CityStateSubMenuButton，宽度 parent-4）。
-- 插进原版 Stack 之后由引擎自己排版 → 「征兵」下面的「城邦总览」与报表区**整体下移**，不用改任何原版坐标。
--
-- 历史教训（别再走回头路）：
--   ① 同名覆盖 CityStates.xml → 压不过 DLC 替换版（Base/Expansion1/Expansion2 各一份），且弄坏原版界面；
--   ② 抢 CityStates 的 Lua 上下文（ReplaceUIScript）→ 与玩家自己的 MPT 工具箱（工坊 3830792693，
--      自带 CityStates.xml 且把 QuestIcon 注释掉了）冲突 → 原版 CityStates.lua:877 nil，城邦列表/使者全废；
--   ③ 自己上下文 + 绝对坐标 + QueuePopup → 能显示但 **QueuePopup 会把城邦界面关掉**（PartialScreen 被隐藏）；
--      不用 QueuePopup 又会被城邦面板盖住。
--   ⇒ 第四版：只在自己上下文里放 <Instance> 模板，运行时 BuildInstanceForControl 插进原版 SubMenu 栈。
--
-- 本文件职责：
--   · 轮询城邦界面（ContextPtr:SetUpdate，每 10 帧一次）拿到当前显示的城邦；
--   · 首次需要时把三个按钮插进 SubMenu（懒加载，控件没建好就下个 tick 再试）；
--   · 按「本地玩家是否为该城邦的宗主国」设置启用/禁用与提示文案；
--   · 点击 → UI.RequestPlayerOperation(EXECUTE_SCRIPT) 发给玩法层（scripts/ccb_cs_intervention.lua）。
-- S1 阶段玩法层只校验并打日志，不改任何游戏状态。
--==============================================================================================

local CCB_CS_TAG = "[CCB-CS]";

local CCB_FRAME_THROTTLE = 10;   -- 每 10 帧查一次城邦界面状态

local m_frameCount   :number = 0;
local m_built        :boolean = false;   -- 三个按钮是否已插入原版 SubMenu
local m_btnDefense   :table = nil;
local m_btnDistrict  :table = nil;
local m_btnArmy      :table = nil;
local m_shownCS      :number = -1;       -- 当前详情页显示的城邦玩家 ID
local m_lastApplied  :number = -1;       -- 上次刷新按钮状态的城邦（用于节流）
local m_tickCount    :number = 0;
local m_lastFinger  :string = nil;
local m_lastFavor   :number = nil;   -- 上一次读到的外交支持（用于打变化日志）

local function CCB_Log(s:string)
	print(CCB_CS_TAG .. " " .. tostring(s));
end

-- ===========================================================================
-- S3b：判断该城邦的「专业化区域」是否已全部建完
--   （建完 ⇒ 点「发展区域」要打开自定义选择面板；没建完 ⇒ 直接发命令，玩法层自动排专业化区域）
--   与 scripts/ccb_cs_intervention.lua 的 SPEC_BY_KIND 保持一致
-- ===========================================================================
local SPEC_BY_KIND = {
	MILITARISTIC = { "DISTRICT_ENCAMPMENT" },
	INDUSTRIAL   = { "DISTRICT_INDUSTRIAL_ZONE" },
	TRADE        = { "DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR" },
	CULTURE      = { "DISTRICT_THEATER" },
	SCIENTIFIC   = { "DISTRICT_CAMPUS" },
	RELIGIOUS    = { "DISTRICT_HOLY_SITE" },
};

local function CCB_GetCityStateKind(csPlayerID:number)
	local ok, leader = pcall(function() return PlayerConfigurations[csPlayerID]:GetLeaderTypeName(); end );
	if not ok or leader == nil then return nil end
	local okL, info = pcall(function() return GameInfo.Leaders[leader]; end );
	if not okL or info == nil then return nil end
	return string.match(tostring(info.InheritFrom or leader), "LEADER_MINOR_CIV_(%w+)");
end

local function CCB_CapitalHasDistrict(csPlayerID:number, districtType:string)
	local row = GameInfo.Districts[districtType];
	if row == nil then return true end
	local ok, has = pcall(function()
		return Players[csPlayerID]:GetCities():GetCapitalCity():GetDistricts():HasDistrict(row.Index) == true;
	end );
	return ok and has == true;
end

local function CCB_SpecificationComplete(csPlayerID:number)
	local kind = CCB_GetCityStateKind(csPlayerID);
	local spec = SPEC_BY_KIND[kind or ""];
	if spec == nil then return false end
	for _, dName in ipairs(spec) do
		if not CCB_CapitalHasDistrict(csPlayerID, dName) then
			return false;
		end
	end
	return true;
end

-- ===========================================================================
-- 发送命令到玩法层（照 CCB 泰姬陵弹窗：UI.RequestPlayerOperation(EXECUTE_SCRIPT)）
-- ===========================================================================
local function CCB_SendCommand(command:string)
	local localID = Game.GetLocalPlayer();
	if localID == nil or localID == -1 then
		return;
	end
	if m_shownCS == nil or m_shownCS < 0 then
		CCB_Log("未选中城邦，忽略命令 " .. tostring(command));
		return;
	end

	-- S3b：发展区域 + 专业化区域已齐 → 先开「自定义选择面板」，由它带 districtType 再发命令
	if command == 'DISTRICT' and CCB_SpecificationComplete(m_shownCS) then
		CCB_Log(string.format("城邦=%d 专业化区域已齐 → 打开自定义选择面板", m_shownCS));
		LuaEvents.CCB_CSChooser_Open(m_shownCS);
		return;
	end

	local kParameters = {};
	kParameters.OnStart      = 'OnPlayerCommandSetObjectState';   -- gameplay 侧接收事件
	kParameters.ccbCSCommand = command;                          -- 'DEFENSE' / 'DISTRICT' / 'ARMY'
	kParameters.csPlayerID   = m_shownCS;                        -- 目标城邦玩家 ID
	kParameters.playerID     = localID;                          -- 发起者（玩法层会再校验）

	UI.RequestPlayerOperation(localID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	CCB_Log(string.format("发送命令 %s → 城邦=%d（发起者=%d）", tostring(command), m_shownCS, localID));

	-- 诊断：外交支持只有 UI 侧能读（gameplay 侧没有 Player:GetFavor）→ 在这里打一下，便于验证扣费
	pcall(function()
		local f = Players[localID]:GetFavor();
		CCB_Log(string.format("点击时 外交支持=%s", tostring(f)));
	end );
end

-- ===========================================================================
-- 反查：当前详情页显示的是哪个城邦玩家
-- 原版 CityStates.lua：Name = pPlayerConfig:GetCivilizationShortDescription()，
-- ViewCityState 里写成 Locale.ToUpper(kCityState.Name) → 这里用同样算法反查
-- ===========================================================================
local function CCB_FindCityStateByName(nameText:string)
	if nameText == nil or nameText == "" then
		return -1;
	end
	local ok, ids = pcall(function() return PlayerManager.GetAliveMinorIDs(); end );
	if not ok or ids == nil then
		return -1;
	end
	for _, id in ipairs(ids) do
		local cfg = PlayerConfigurations[id];
		if cfg ~= nil then
			local okN, n = pcall(function() return Locale.ToUpper(cfg:GetCivilizationShortDescription()); end );
			if okN and n == nameText then
				return id;
			end
		end
	end
	return -1;
end

-- ===========================================================================
-- 从 BuildInstanceForControl 的返回值里抠出按钮控件
--   ⚠ 实测（2026-12-16）：返回值的结构**不是** `{ Button = control }`（那一版判断永远失败 →
--     每 10 帧又插 3 个按钮 → 几十个按钮 + 反复 CalculateSize 造成闪烁）。
--     这里做兼容：直接是控件 / 表里有 Button / 表里任意一个控件值。
-- ===========================================================================
local function CCB_ExtractButton(inst)
	if inst == nil then
		return nil;
	end
	local function LooksLikeControl(v)
		if v == nil then return false end
		local t = type(v);
		if t ~= "table" and t ~= "userdata" then return false end
		local ok, has = pcall(function() return v.RegisterCallback ~= nil; end );
		return ok and has;
	end
	if LooksLikeControl(inst) then
		return inst;
	end
	if type(inst) == "table" then
		if LooksLikeControl(inst.Button) then
			return inst.Button;
		end
		for k, v in pairs(inst) do
			if LooksLikeControl(v) then
				return v;
			end
		end
	end
	return nil;
end

local function CCB_DescribeInst(inst)
	local t = type(inst);
	if t == "table" then
		local keys = {};
		for k, v in pairs(inst) do
			table.insert(keys, tostring(k) .. ":" .. type(v));
		end
		return "table{" .. table.concat(keys, ", ") .. "}";
	end
	return t;
end

-- ===========================================================================
-- 把三个按钮插进原版 SubMenu 栈（**无论成败只尝试一次**，绝不重复插入）
-- ===========================================================================
local m_buildAttempted :boolean = false;

local function CCB_EnsureButtons()
	if m_built then
		return true;
	end
	if m_buildAttempted then
		return false;   -- 试过了（失败也记下了），不再重复插入
	end

	local pSubMenu = ContextPtr:LookUpControl("/InGame/CityStates/SubMenu");
	if pSubMenu == nil then
		return false;   -- 城邦界面还没加载，这次不算尝试，下个 tick 再看
	end

	m_buildAttempted = true;

	local function Build(locTag, command)
		-- ⚠ 原版用法（InstanceManager.lua:291）：第二个参数是**接收结果的表**，
		--   控件会填在 controlTable[<Instance 里的控件 ID>] 里。
		--   之前误把 `{}` 当字面量传进去又读返回值 → 永远拿不到控件。
		local controlTable = {};
		local okBuild, errBuild = pcall(function()
			ContextPtr:BuildInstanceForControl("CCB_CSButtonInstance", controlTable, pSubMenu);
		end );
		if not okBuild then
			CCB_Log("[诊断] BuildInstanceForControl 抛错: " .. tostring(errBuild));
			return nil;
		end
		local btn = controlTable.Button;
		if btn == nil then
			btn = CCB_ExtractButton(controlTable);
		end
		if btn == nil then
			CCB_Log("[诊断] controlTable 里没有 Button，实际内容=" .. CCB_DescribeInst(controlTable));
			return nil;
		end
		pcall(function() btn:SetText(Locale.Lookup(locTag)); end );
		pcall(function() btn:RegisterCallback( Mouse.eLClick, function() CCB_SendCommand(command); end ); end );
		return btn;
	end

	m_btnDefense  = Build("LOC_CCB_CS_DEFENSE_BUTTON",  'DEFENSE');
	m_btnDistrict = Build("LOC_CCB_CS_DISTRICT_BUTTON", 'DISTRICT');
	m_btnArmy     = Build("LOC_CCB_CS_ARMY_BUTTON",     'ARMY');

	if m_btnDefense == nil or m_btnDistrict == nil or m_btnArmy == nil then
		CCB_Log("⚠ 插入三个按钮失败（拿不到按钮控件）——已停止重试，不会再重复插入");
		return false;
	end

	m_built = true;

	-- 让原版排版重新算一遍：SubMenu 变高了 → 下面的「城邦总览」+ 报表区整体下移
	pcall(function() pSubMenu:CalculateSize(); end );
	local pStack = ContextPtr:LookUpControl("/InGame/CityStates/SingleViewStack");
	if pStack ~= nil then
		pcall(function() pStack:CalculateSize(); end );
	end

	CCB_Log("已把三个按钮插入原版 SubMenu（只插一次）");
	return true;
end

-- ===========================================================================
-- 按宗主国状态刷新三个按钮
-- ===========================================================================
local function CCB_ApplySuzerainState(csPlayerID:number)
	if not m_built then
		return;
	end

	local localID = Game.GetLocalPlayer();
	local isSuzerain = false;
	local pCS = Players[csPlayerID];
	if pCS ~= nil and localID ~= nil and localID ~= -1 then
		local ok, suz = pcall(function() return pCS:GetInfluence():GetSuzerain(); end );
		if ok then
			isSuzerain = (suz == localID);
		end
	end

	local notSuzTip   = Locale.Lookup("LOC_CCB_CS_NOT_SUZERAIN");
	local tipDefense  = isSuzerain and Locale.Lookup("LOC_CCB_CS_DEFENSE_TOOLTIP")  or notSuzTip;
	local tipDistrict = isSuzerain and Locale.Lookup("LOC_CCB_CS_DISTRICT_TOOLTIP") or notSuzTip;
	local tipArmy     = isSuzerain and Locale.Lookup("LOC_CCB_CS_ARMY_TOOLTIP")     or notSuzTip;

	pcall(function()
		m_btnDefense:SetDisabled(not isSuzerain);
		m_btnDistrict:SetDisabled(not isSuzerain);
		m_btnArmy:SetDisabled(not isSuzerain);
		m_btnDefense:SetToolTipString(tipDefense);
		m_btnDistrict:SetToolTipString(tipDistrict);
		m_btnArmy:SetToolTipString(tipArmy);
	end );

	if csPlayerID ~= m_lastApplied then
		m_lastApplied = csPlayerID;
		CCB_Log(string.format("按钮状态刷新 城邦=%d 本地=%d 是否宗主国=%s",
			csPlayerID, localID, tostring(isSuzerain)));
	end
end

-- ===========================================================================
-- 每帧（节流）盯城邦界面
-- ===========================================================================
local function CCB_Tick()
	local pSingle = ContextPtr:LookUpControl("/InGame/CityStates/SingleCityState");
	local pName   = ContextPtr:LookUpControl("/InGame/CityStates/CityStateName");

	if pSingle == nil or pName == nil then
		return;   -- 城邦界面没建好（还没打开过 / 本局无 PartialScreen）
	end
	if pSingle:IsHidden() then
		m_shownCS = -1;
		return;
	end

	local nameText = pName:GetText();
	local csID = CCB_FindCityStateByName(nameText);

	local finger = string.format("详情页 名称=[%s] 城邦=%d 已插入=%s", tostring(nameText), csID, tostring(m_built));
	if finger ~= m_lastFinger then
		m_lastFinger = finger;
		CCB_Log("[诊断] " .. finger);
	end

	if csID < 0 then
		m_shownCS = -1;
		return;
	end
	m_shownCS = csID;

	-- 外交支持变化日志：只有 UI 侧能读 GetFavor（gameplay 侧没有）→ 在这里盯数值变化，
	-- 用来验证「每次干预扣 1 点」是否真的生效
	do
		local lid = Game.GetLocalPlayer();
		if lid ~= nil and lid ~= -1 then
			local okF, favor = pcall(function() return Players[lid]:GetFavor(); end );
			if okF and favor ~= nil then
				if m_lastFavor ~= nil and favor ~= m_lastFavor then
					CCB_Log(string.format("[诊断] 外交支持 %s → %s", tostring(m_lastFavor), tostring(favor)));
				end
				m_lastFavor = favor;
			end
		end
	end

	if not CCB_EnsureButtons() then
		return;
	end

	-- 换城邦时立刻刷新；同一城邦则每 6 个 tick（约 1 秒）刷一次，防宗主国变动
	if csID ~= m_lastApplied or (m_tickCount % 6) == 0 then
		CCB_ApplySuzerainState(csID);
	end
end

local function CCB_OnUpdate()
	m_frameCount = m_frameCount + 1;
	if m_frameCount == 1 then
		CCB_Log("[诊断] OnUpdate 首次被调用（SetUpdate 生效）");
	end
	if (m_frameCount % CCB_FRAME_THROTTLE) ~= 0 then
		return;
	end
	m_tickCount = m_tickCount + 1;
	local ok, err = pcall(CCB_Tick);
	if not ok then
		CCB_Log("⚠ Tick 出错: " .. tostring(err));
	end
end

-- ===========================================================================
-- 启动
-- ===========================================================================
-- ⚠ 实测：AddUserInterfaces 加载的上下文默认 IsHidden=true，而隐藏状态 SetUpdate 不跑
--   （首测日志里没有任何 OnUpdate 输出）→ 必须让上下文常显；面板内容本来就是插入原版栈的，
--   本上下文自身没有任何可见控件，常显不会挡鼠标。
pcall(function() ContextPtr:SetHide(false); end );
ContextPtr:SetUpdate(CCB_OnUpdate);

CCB_Log("城邦外交干预面板（S1 第四版：按钮插入原版 SubMenu 栈）已加载");
