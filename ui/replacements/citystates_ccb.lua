--==============================================================================================
-- CCB 1.9：城邦界面「外交干预」三个按钮（用户 2026-12-16 需求 · S1 阶段）
--
-- 需求：在**城邦详情页**（宗主国视角）加入三个可交互按钮 ——
--   ① 巩固防线（让城邦修城墙）② 发展区域（让城邦修区域）③ 组建军队（让城邦出兵）。
--   只有**该城邦的宗主国**才能交互（非宗主国：按钮灰掉 + 提示）。
--
-- 本文件（S1）：只做「按钮上线 + 宗主国判定 + 把点击送到玩法层并打日志」，
--   **不执行任何游戏效果**（效果在 S2/S3 再做）。
--
-- 落地方式（与 CCB_ProductionPanel / CCB_LaunchBar 同一套先例）：
--   · modinfo ReplaceUIScript：LuaContext=CityStates，LuaReplace=ui/replacements/citystates_ccb.lua
--     （GS 原版由 Expansion2.modinfo 的 Expansion2_CityStates 把 CityStates 上下文替换成
--      CityStates_Expansion2.lua，所以我们必须用更高的 LoadOrder 压过它）
--   · 先 include 原版链，再覆盖全局函数 ViewCityState（原版只在文件内部以全局名调用它）
--   · 三个按钮的 XML 在 ui/replacements/CityStates.xml（整份照抄 GS 版后插进 SubMenu）
--   ⚠ include 必须是顶层语句（docs\Civ6开发排坑实录.md §二十四）
--   ⚠ 若别的模组在后面覆盖了 CityStates.xml，Controls 上就没有我们的按钮 → 本文件全部走 nil 兜底，
--     只在日志上留一句警告，不影响原版界面。
--==============================================================================================

include("CityStates_Expansion2");

local CCB_CS_TAG = "[CCB-CS]";

local m_ccbTargetCS :number = -1;   -- 当前详情页展示的城邦玩家 ID
local m_ccbBound    :boolean = false;  -- 回调是否已绑

-- ===========================================================================
-- 发送命令到玩法层（照 CCB 泰姬陵弹窗：UI.RequestPlayerOperation(EXECUTE_SCRIPT)）
-- ===========================================================================
local function CCB_SendCommand(command:string)
	local localID = Game.GetLocalPlayer();
	if localID == nil or localID == -1 then
		return;
	end
	if m_ccbTargetCS == nil or m_ccbTargetCS < 0 then
		print(CCB_CS_TAG .. " 未选中城邦，忽略命令 " .. tostring(command));
		return;
	end

	local kParameters = {};
	kParameters.OnStart        = 'OnPlayerCommandSetObjectState';   -- gameplay 侧的接收事件
	kParameters.ccbCSCommand   = command;                          -- 'DEFENSE' / 'DISTRICT' / 'ARMY'
	kParameters.csPlayerID     = m_ccbTargetCS;                    -- 目标城邦的玩家 ID
	kParameters.playerID       = localID;                          -- 发起者（玩法层会再校验一次）

	UI.RequestPlayerOperation(localID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	print(string.format("%s 发送命令 %s → 城邦=%d（发起者=%d）",
		CCB_CS_TAG, tostring(command), m_ccbTargetCS, localID));
end

-- ===========================================================================
-- 按钮回调（只绑一次；控件不存在就整体跳过）
-- ===========================================================================
local function CCB_BindButtons()
	if m_ccbBound then
		return;
	end
	if Controls == nil or Controls.CCB_CSDefenseButton == nil then
		return;
	end
	m_ccbBound = true;

	Controls.CCB_CSDefenseButton:RegisterCallback( Mouse.eLClick, function() CCB_SendCommand('DEFENSE');  end );
	Controls.CCB_CSDistrictButton:RegisterCallback( Mouse.eLClick, function() CCB_SendCommand('DISTRICT'); end );
	Controls.CCB_CSArmyButton:RegisterCallback( Mouse.eLClick, function() CCB_SendCommand('ARMY');         end );
end

-- ===========================================================================
-- 刷新三个按钮的显隐 / 启用 / 提示
-- ===========================================================================
local function CCB_RefreshButtons(iPlayer:number)
	if Controls == nil or Controls.CCB_CSDefenseButton == nil then
		-- XML 覆盖没生效（或别的模组压过了）——只提示一次
		if not m_ccbBound then
			print(CCB_CS_TAG .. " ⚠ Controls 上没有 CCB_CS* 按钮（CityStates.xml 覆盖未生效？）");
		end
		return;
	end

	local localID = Game.GetLocalPlayer();
	local isSuzerain = false;
	local pCS = Players[iPlayer];
	if pCS ~= nil and localID ~= nil and localID ~= -1 then
		local ok, suz = pcall(function() return pCS:GetInfluence():GetSuzerain(); end );
		if ok then
			isSuzerain = (suz == localID);
		end
	end

	local notSuzTooltip = Locale.Lookup("LOC_CCB_CS_NOT_SUZERAIN");
	local tipDefense  = isSuzerain and Locale.Lookup("LOC_CCB_CS_DEFENSE_TOOLTIP")  or notSuzTooltip;
	local tipDistrict = isSuzerain and Locale.Lookup("LOC_CCB_CS_DISTRICT_TOOLTIP") or notSuzTooltip;
	local tipArmy     = isSuzerain and Locale.Lookup("LOC_CCB_CS_ARMY_TOOLTIP")     or notSuzTooltip;

	-- 显示（与原版征兵/和平战争一致：进入详情页就显示；是否可用由宗主国决定）
	Controls.CCB_CSDefenseButton:SetHide(false);
	Controls.CCB_CSDistrictButton:SetHide(false);
	Controls.CCB_CSArmyButton:SetHide(false);

	Controls.CCB_CSDefenseButton:SetDisabled(not isSuzerain);
	Controls.CCB_CSDistrictButton:SetDisabled(not isSuzerain);
	Controls.CCB_CSArmyButton:SetDisabled(not isSuzerain);

	Controls.CCB_CSDefenseButton:SetToolTipString(tipDefense);
	Controls.CCB_CSDistrictButton:SetToolTipString(tipDistrict);
	Controls.CCB_CSArmyButton:SetToolTipString(tipArmy);

	print(string.format("%s 刷新按钮 城邦=%d 本地=%d 是否宗主国=%s",
		CCB_CS_TAG, iPlayer, localID, tostring(isSuzerain)));
end

-- ===========================================================================
-- 覆盖原版 ViewCityState：先跑原版，再配置我们的按钮
-- ===========================================================================
if ViewCityState ~= nil then
	local BASE_CCB_ViewCityState = ViewCityState;
	function ViewCityState(iPlayer:number)
		BASE_CCB_ViewCityState(iPlayer);
		m_ccbTargetCS = iPlayer;
		CCB_BindButtons();
		CCB_RefreshButtons(iPlayer);
	end
	print(CCB_CS_TAG .. " 已覆盖 ViewCityState（城邦外交干预按钮）");
else
	print(CCB_CS_TAG .. " ⚠ 未找到 ViewCityState（原版城邦界面脚本没被 include？）——本功能停用");
end
