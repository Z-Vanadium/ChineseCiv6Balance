-- ===========================================================================
-- CCB 1.9 · LaunchBar（左上方那一排「科技 / 市政 / 政体 / 宗教 / 伟人 / 巨作」）
--           末尾追加一个「前沿科学技术研究」常驻按钮（2026-12-15 用户需求）
-- ---------------------------------------------------------------------------
-- 用户原话：「整个研究面板位于游戏左上角，和科技、文化、政体一栏，有个独立的窗口，
--           点进去就能查看相关的研究项目」→ 不要回合中弹窗。
--
-- 写法完全照抄原版 DLC\Expansion2\UI\Replacements\LaunchBar_Expansion2.lua:96-113
-- （它就是用这招把「世界气候」按钮加进同一排的）：
--   ① `include` 原版（⚠ 必须是**顶层语句**，写进 if/pcall 里整个上下文会直接死，
--      见 docs\Civ6开发排坑实录.md §二十四）
--   ② 把上一层定义的 `LateInitialize` 存成另一个全局函数，再覆盖它
--   ③ 覆盖版里**先** BuildInstanceForControl 加按钮，**最后**才调用被缓存的那个
--      （它会 RefreshView → RealizeBacking 重算整条背板的宽度；顺序反了我们的按钮会溢出背板）
--   ④ 按钮用原版 LaunchBar.xml 里现成的 <Instance Name="LaunchBarItem">：
--      LaunchItemButton（带贴图的按钮）+ LaunchItemIcon（图标）+ AlertIndicator（[ICON_New] 提示角标）
--
-- 与面板的通信：LuaEvents.CCB_ResearchPanel_Toggle / _NewCharge（UI 侧事件总线，
--   自定义名字不需要预先声明，工程内已有先例：LuaEvents.UIBBGGovChanged 等）
-- ===========================================================================

include("LaunchBar_Expansion2");

-- ② 缓存上一层（XP2 / XP1 / Base 串起来之后的那个）LateInitialize
CCB_LaunchBar_LateInitializeBase = LateInitialize;

local m_uiResearchInstance = {};

-- ③ 按钮回调 → 通知面板开/关；顺手熄灭角标
function CCB_OnLaunchBarResearchClicked()
	if m_uiResearchInstance ~= nil and m_uiResearchInstance.AlertIndicator ~= nil then
		m_uiResearchInstance.AlertIndicator:SetHide(true);
	end;
	LuaEvents.CCB_ResearchPanel_Toggle();
end;

function LateInitialize()
	-- 我们的按钮（⚠ 必须在被缓存的 LateInitialize 之前建，理由见文件头 ③）
	ContextPtr:BuildInstanceForControl("LaunchBarItem", m_uiResearchInstance, Controls.ButtonStack);
	m_uiResearchInstance.LaunchItemButton:RegisterCallback(Mouse.eLClick, CCB_OnLaunchBarResearchClicked);
	m_uiResearchInstance.LaunchItemButton:RegisterCallback(Mouse.eMouseEnter, PlayMouseoverSound);
	m_uiResearchInstance.LaunchItemButton:SetTexture("LaunchBar_Hook_GovernmentButton");
	m_uiResearchInstance.LaunchItemButton:SetToolTipString(Locale.Lookup("LOC_CCB_RESEARCH_PANEL_TOOLTIP"));
	-- 2026-12-21 保留 49px 动态按钮的状态帧。原版科技图案与右上角加号分层，提醒移到右下。
	local icon = m_uiResearchInstance.LaunchItemIcon;
	icon:SetSizeVal(40, 40);
	icon:SetTexture("CCB_FrontierBlue.dds");
	local function addLayer(texture, size, x, y)
		local layer = {};
		ContextPtr:BuildInstanceForControl("LaunchBarPinInstance", layer, icon);
		layer.Pin:SetAnchor("C,C");
		layer.Pin:SetOffsetVal(x, y);
		layer.Pin:SetSizeVal(size, size);
		layer.Pin:SetTexture(0, 0, texture);
		layer.Pin:SetColor(0xffffffff);
	end;
	addLayer("LaunchBar_Hook_TechTree", 38, 0, 0);
	addLayer("CCB_FrontierPlus.dds", 18, 12, -12);
	m_uiResearchInstance.AlertIndicator:SetAnchor("R,B");
	m_uiResearchInstance.AlertIndicator:SetHide(true);

	-- 2026-12-21 军事卫星。复用科技树的 38 像素图标，仍由原版计算背板。
	local satellite = {};
	ContextPtr:BuildInstanceForControl("LaunchBarItem", satellite, Controls.ButtonStack);
	satellite.LaunchItemButton:SetTexture("LaunchBar_Hook_GovernmentButton");
	satellite.LaunchItemButton:SetToolTipString(Locale.Lookup("LOC_CCB_SAT_TITLE"));
	satellite.LaunchItemIcon:SetIcon("ICON_TECH_SATELLITES", 38);
	satellite.LaunchItemButton:RegisterCallback(Mouse.eMouseEnter, PlayMouseoverSound);
	satellite.LaunchItemButton:RegisterCallback(Mouse.eLClick, function()
		LuaEvents.CCB_SatelliteToggle();
	end);
	satellite.AlertIndicator:SetHide(true);
	local function Alert(ready) satellite.AlertIndicator:SetHide(not ready); end
	LuaEvents.CCB_SatelliteAlert.Add(Alert);
	ContextPtr:SetShutdown(function() LuaEvents.CCB_SatelliteAlert.Remove(Alert); end);
	LuaEvents.CCB_SatelliteRefresh();

	ContextPtr:BuildInstanceForControl("LaunchBarPinInstance", {}, Controls.ButtonStack);

	-- 新拿到研究次数时点亮角标（不弹窗，只提示）
	LuaEvents.CCB_ResearchPanel_NewCharge.Add(function()
		if m_uiResearchInstance ~= nil and m_uiResearchInstance.AlertIndicator ~= nil then
			m_uiResearchInstance.AlertIndicator:SetHide(false);
		end;
	end);

	print('[CCB-ResUI] LaunchBar 按钮已加入（前沿科学技术研究）');

	-- ④ 最后再让原版刷新视图（会重算背板宽度）
	CCB_LaunchBar_LateInitializeBase();
end;
