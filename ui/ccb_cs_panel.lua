--==============================================================================================
-- CCB 1.9：城邦外交干预面板（UI 上下文 · S1）
--
-- 面板本体在 ui/ccb_cs_panel.xml（独立上下文，AddUserInterfaces 登记 id=CCB_CSPanel_UI）。
-- 显隐由 ui/replacements/citystates_ccb.lua 通过 LuaEvents 驱动：
--     LuaEvents.CCB_CSPanel_Show(csPlayerID)   ← 打开某城邦详情页时
--     LuaEvents.CCB_CSPanel_Hide()             ← 回到列表 / 关闭城邦界面时
--
-- S1 只做「按钮 + 宗主国判定 + 把点击送到玩法层并打日志」，**不改任何游戏状态**。
-- 宗主国判定用原版同款 API：Players[城邦]:GetInfluence():GetSuzerain() == 本地玩家
-- （原版 CityStates.lua:1454 的 suzerainID 就是这么取的）。
--==============================================================================================

local CCB_CS_TAG = "[CCB-CS]";

local m_ccbTargetCS :number = -1;   -- 当前打开的城邦玩家 ID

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
	kParameters.OnStart      = 'OnPlayerCommandSetObjectState';   -- gameplay 侧接收事件
	kParameters.ccbCSCommand = command;                          -- 'DEFENSE' / 'DISTRICT' / 'ARMY'
	kParameters.csPlayerID   = m_ccbTargetCS;                    -- 目标城邦玩家 ID
	kParameters.playerID     = localID;                          -- 发起者（玩法层会再校验）

	UI.RequestPlayerOperation(localID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	print(string.format("%s 发送命令 %s → 城邦=%d（发起者=%d）",
		CCB_CS_TAG, tostring(command), m_ccbTargetCS, localID));
end

-- ===========================================================================
-- 显隐与状态刷新
-- ===========================================================================
local function CCB_ShowPanel(csPlayerID:number)
	if Controls == nil or Controls.CCB_CSButtonStack == nil then
		print(CCB_CS_TAG .. " ⚠ 面板控件缺失（CCB_CSPanel_UI 没加载？）");
		return;
	end

	m_ccbTargetCS = csPlayerID;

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

	Controls.CCB_CSButtonStack:SetHide(false);

	Controls.CCB_CSDefenseButton:SetDisabled(not isSuzerain);
	Controls.CCB_CSDistrictButton:SetDisabled(not isSuzerain);
	Controls.CCB_CSArmyButton:SetDisabled(not isSuzerain);

	Controls.CCB_CSDefenseButton:SetToolTipString(tipDefense);
	Controls.CCB_CSDistrictButton:SetToolTipString(tipDistrict);
	Controls.CCB_CSArmyButton:SetToolTipString(tipArmy);

	print(string.format("%s 面板显示 城邦=%d 本地=%d 是否宗主国=%s",
		CCB_CS_TAG, csPlayerID, localID, tostring(isSuzerain)));
end

local function CCB_HidePanel()
	if Controls ~= nil and Controls.CCB_CSButtonStack ~= nil then
		Controls.CCB_CSButtonStack:SetHide(true);
	end
	m_ccbTargetCS = -1;
end

-- ===========================================================================
-- 回调注册 + 事件订阅
-- ===========================================================================
if Controls ~= nil and Controls.CCB_CSDefenseButton ~= nil then
	Controls.CCB_CSDefenseButton:RegisterCallback( Mouse.eLClick,  function() CCB_SendCommand('DEFENSE');  end );
	Controls.CCB_CSDistrictButton:RegisterCallback( Mouse.eLClick, function() CCB_SendCommand('DISTRICT'); end );
	Controls.CCB_CSArmyButton:RegisterCallback( Mouse.eLClick,     function() CCB_SendCommand('ARMY');     end );
else
	print(CCB_CS_TAG .. " ⚠ 面板控件缺失（CCB_CSPanel_UI 没加载？）——按钮不可用");
end

LuaEvents.CCB_CSPanel_Show.Add(CCB_ShowPanel);
LuaEvents.CCB_CSPanel_Hide.Add(CCB_HidePanel);

print(CCB_CS_TAG .. " 城邦外交干预面板（S1）已加载");
