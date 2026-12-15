--==============================================================================================
-- CCB 1.9：城邦外交干预面板（UI 上下文 · S1 · 第二版）
--
-- 面板本体在 ui/ccb_cs_panel.xml（独立上下文，AddUserInterfaces 登记 id=CCB_CSPanel_UI）。
--
-- ⚠ 2026-12-16 历史（两次踩坑，务必先看）：
--   ① 第一版想"同名覆盖 CityStates.xml + ImportFiles"加按钮 → 压不过 DLC 的替换版，还弄坏了原版城邦界面。
--   ② 第二版用 ReplaceUIScript 覆盖 CityStates 的 **Lua 上下文**（include("CityStates_Expansion2")）→
--      与玩家自己的 MPT 工具箱（工坊 3830792693 = CCB2，它有 ReplaceUIScript IG_BCS_CityStates，
--      用 InGame/BetterCityStates/CityStates_MPT.lua + 自带 CityStates.xml，其中 QuestIcon 被注释掉）冲突：
--      变成"原版 Lua 配 MPT 的 XML" → 原版 CityStates.lua:877 kInst.QuestIcon nil → 城邦列表每行抛错
--      （新发现城邦不进列表、使者 +/- 失效）。
--   ⇒ 现在：**一个原版文件都不碰**（不改 XML、不换 Lua 上下文），改为本上下文自己**轮询**城邦界面：
--      看 /InGame/CityStates/SingleCityState 是否显示 + 读 CityStateName 的文字反查是哪个城邦玩家。
--      ⚠ 不要用 UIManager:QueuePopup 显示：实测一 QueuePopup 就把城邦界面(PartialScreen)关掉，
--        面板随之消失（日志：面板显示 → 紧接着「详情页未打开」）。
--      ⚠ 也不要把本上下文 SetHide(true)：隐藏后 ContextPtr:SetUpdate 不再跑，轮询会死。
--
-- S1 只做「按钮 + 宗主国判定 + 把点击送到玩法层并打日志」，**不改任何游戏状态**。
--==============================================================================================

local CCB_CS_TAG = "[CCB-CS]";

local CCB_FRAME_THROTTLE = 10;   -- 每 10 帧查一次城邦界面状态

local m_frameCount :number = 0;
local m_visible    :boolean = false;
local m_shownCS    :number = -1;

-- ===========================================================================
-- 反查：当前详情页显示的是哪个城邦玩家
-- 原版 CityStates.lua 用 `Name = pPlayerConfig:GetCivilizationShortDescription()`，
-- 再由 ViewCityState 写成 `Locale.ToUpper(kCityState.Name)` → 这里用同样的算法反查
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
-- 发送命令到玩法层（照 CCB 泰姬陵弹窗：UI.RequestPlayerOperation(EXECUTE_SCRIPT)）
-- ===========================================================================
local function CCB_SendCommand(command:string)
	local localID = Game.GetLocalPlayer();
	if localID == nil or localID == -1 then
		return;
	end
	if m_shownCS == nil or m_shownCS < 0 then
		print(CCB_CS_TAG .. " 未选中城邦，忽略命令 " .. tostring(command));
		return;
	end

	local kParameters = {};
	kParameters.OnStart      = 'OnPlayerCommandSetObjectState';   -- gameplay 侧接收事件
	kParameters.ccbCSCommand = command;                          -- 'DEFENSE' / 'DISTRICT' / 'ARMY'
	kParameters.csPlayerID   = m_shownCS;                        -- 目标城邦玩家 ID
	kParameters.playerID     = localID;                          -- 发起者（玩法层会再校验）

	UI.RequestPlayerOperation(localID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	print(string.format("%s 发送命令 %s → 城邦=%d（发起者=%d）",
		CCB_CS_TAG, tostring(command), m_shownCS, localID));
end

-- ===========================================================================
-- 定位：按用户 2026-12-16 指定的位置 —— 城邦详情页「城邦总览」横栏右下，
--       即【派遣使者】【受影响于】【任务】【关系】四个小按钮的**右侧**空白条。
--   原版几何推导（Base / Expansion2 / MPT 三份 CityStates.xml 的详情页布局一致）：
--     SlideAnim  Anchor=R,T End=-1,27 Size=514 → 左缘=屏右-515，顶=27
--     Grid        Offset=3,70  Size=parent-55   → 左缘=屏右-512，顶=97，宽 459
--     SingleViewStack Offset=1,80               → 顶=177
--       SubMenu(和平战争/征兵) 高 74             → 下一个(表头 40) → ReportArea 顶=291
--     ReportDeco  Offset=0,2 宽 parent-10 居中   → 左=屏右-501，右=屏右-62，顶=293
--     四个小按钮 Anchor=R,T Offset=224 (170×21)  → 占 x=[屏右-456, 屏右-286]，y=343..427
--     ⇒ 右侧空条：x ∈ [屏右-286, 屏右-62]（约 224 宽），纵向 343..427（84 高）
--     我们放 3 个 200×21（StackPadding 4 → 总高 71）：左缘 屏右-280，顶 345
--   ⚠ Anchor="R,T" 在本上下文不可靠（曾把按钮算到屏幕外）→ 一律绝对坐标
-- ===========================================================================
local CCB_PANEL_OFFSET_RIGHT = 280;   -- 左缘距屏幕右缘
local CCB_PANEL_OFFSET_TOP   = 345;   -- 顶距屏幕上缘

local function CCB_PositionPanel()
	if Controls == nil or Controls.CCB_CSButtonStack == nil then
		return 0, 0;
	end
	local screenX, screenY = 0, 0;
	local okSize, a, b = pcall(function()
		local x, y = UIManager:GetScreenSizeVal();
		return x, y;
	end );
	if okSize then
		screenX, screenY = a or 0, b or 0;
	end
	local posX = screenX - CCB_PANEL_OFFSET_RIGHT;
	local posY = CCB_PANEL_OFFSET_TOP;
	pcall(function()
		Controls.CCB_CSButtonStack:SetOffsetX(posX);
		Controls.CCB_CSButtonStack:SetOffsetY(posY);
	end );
	return posX, posY;
end

-- 诊断用：打印按钮栈的几何信息（看它到底在不在屏幕上）
local function CCB_GeometryDebug(tag:string)
	if Controls == nil or Controls.CCB_CSButtonStack == nil then
		return;
	end
	local ok, msg = pcall(function()
		local st = Controls.CCB_CSButtonStack;
		return string.format("size=%sx%s offset=%s,%s hidden=%s",
			tostring(st:GetSizeX()), tostring(st:GetSizeY()),
			tostring(st:GetOffsetX()), tostring(st:GetOffsetY()),
			tostring(st:IsHidden()));
	end );
	print(string.format("%s [几何] %s %s", CCB_CS_TAG, tag, tostring(ok and msg or ("ERR:" .. tostring(msg)))));
end

-- ===========================================================================
-- 显示 / 隐藏
-- ===========================================================================
local function CCB_ShowPanel(csPlayerID:number)
	if Controls == nil or Controls.CCB_CSButtonStack == nil then
		print(CCB_CS_TAG .. " ⚠ 面板控件缺失（CCB_CSPanel_UI 没加载？）");
		return;
	end

	m_shownCS = csPlayerID;
	m_visible = true;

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

	-- 绝对定位（屏幕右缘-280, 顶 345）
	local px, py = CCB_PositionPanel();
	CCB_GeometryDebug(string.format("显示时 目标=(%s,%s)", tostring(px), tostring(py)));

	-- ⚠ 不能用 UIManager:QueuePopup：实测 QueuePopup 一执行，城邦界面(PartialScreen)就被关掉
	--   （日志：面板显示 → 紧接着「详情页未打开」），按钮也跟着消失。
	--   本上下文是 InGame 子上下文、加载晚于 PartialScreens，本来就画在它上面，不需要弹窗层。
	pcall(function() ContextPtr:SetHide(false); end );

	print(string.format("%s 面板显示 城邦=%d 本地=%d 是否宗主国=%s",
		CCB_CS_TAG, csPlayerID, localID, tostring(isSuzerain)));
end

local function CCB_HidePanel()
	if not m_visible then
		return;
	end
	m_visible = false;
	m_shownCS = -1;

	if Controls ~= nil and Controls.CCB_CSButtonStack ~= nil then
		Controls.CCB_CSButtonStack:SetHide(true);
	end
	-- ⚠ 绝不能把本上下文 SetHide(true)：上下文一旦隐藏，ContextPtr:SetUpdate 的每帧回调就不再跑
	--   （实测），轮询会彻底死掉 → 按钮永远不再出现。上下文常显，靠按钮栈自己隐藏。
end

-- ===========================================================================
-- 每帧（节流）盯城邦界面
-- ===========================================================================
local m_lastFingerprint = nil;   -- 状态指纹：只在变化时打印，避免刷日志

local function CCB_Fingerprint(s)
	if s == m_lastFingerprint then
		return;
	end
	m_lastFingerprint = s;
	print(CCB_CS_TAG .. " [诊断] " .. tostring(s));
end

local function CCB_Tick()
	local pSingle = ContextPtr:LookUpControl("/InGame/CityStates/SingleCityState");
	local pName   = ContextPtr:LookUpControl("/InGame/CityStates/CityStateName");

	if pSingle == nil or pName == nil then
		-- 诊断：两条候选路径都试一下，看看哪条能取到控件
		local pAlt  = ContextPtr:LookUpControl("/InGame/PartialScreens/CityStates/SingleCityState");
		local pRoot = ContextPtr:LookUpControl("/InGame/CityStates");
		CCB_Fingerprint(string.format("详情控件=nil pSingle=%s pName=%s 备用路径=%s 根=%s",
			tostring(pSingle ~= nil), tostring(pName ~= nil), tostring(pAlt ~= nil), tostring(pRoot ~= nil)));
		CCB_HidePanel();
		return;
	end

	local detailShown = not pSingle:IsHidden();
	if not detailShown then
		CCB_Fingerprint("详情页未打开（SingleCityState 隐藏中）");
		CCB_HidePanel();
		return;
	end

	local nameText = pName:GetText();
	local csID = CCB_FindCityStateByName(nameText);
	CCB_Fingerprint(string.format("详情页已打开 名称=[%s] 反查城邦=%d", tostring(nameText), csID));

	if csID < 0 then
		CCB_HidePanel();
		return;
	end

	if (not m_visible) or csID ~= m_shownCS then
		CCB_ShowPanel(csID);
	end
end

local function CCB_OnUpdate()
	m_frameCount = m_frameCount + 1;
	if m_frameCount == 1 then
		print(CCB_CS_TAG .. " [诊断] OnUpdate 首次被调用（SetUpdate 生效）");
	end
	if (m_frameCount % CCB_FRAME_THROTTLE) ~= 0 then
		return;
	end
	local ok, err = pcall(CCB_Tick);
	if not ok then
		print(CCB_CS_TAG .. " ⚠ Tick 出错: " .. tostring(err));
	end
end

-- ===========================================================================
-- 回调注册 + 启动
-- ===========================================================================
if Controls ~= nil and Controls.CCB_CSDefenseButton ~= nil then
	Controls.CCB_CSDefenseButton:RegisterCallback( Mouse.eLClick,  function() CCB_SendCommand('DEFENSE');  end );
	Controls.CCB_CSDistrictButton:RegisterCallback( Mouse.eLClick, function() CCB_SendCommand('DISTRICT'); end );
	Controls.CCB_CSArmyButton:RegisterCallback( Mouse.eLClick,     function() CCB_SendCommand('ARMY');     end );
else
	print(CCB_CS_TAG .. " ⚠ 面板控件缺失（CCB_CSPanel_UI 没加载？）——按钮不可用");
end

-- ⚠ 实测（2026-12-16）：AddUserInterfaces 加载的上下文**默认 IsHidden=true**，
--   而隐藏状态下 ContextPtr:SetUpdate 的每帧回调**根本不会跑**（首测日志里没有任何 OnUpdate 输出）。
--   ⇒ 这里必须把上下文本身设为可见（按钮栈仍 Hidden="1"，所以画面上什么都不显示），
--     轮询才能活；显隐只切换按钮栈 + 弹窗层。
local okH, wasHidden = pcall(function() return ContextPtr:IsHidden(); end );
pcall(function() ContextPtr:SetHide(false); end );

ContextPtr:SetUpdate(CCB_OnUpdate);

print(string.format("%s [诊断] 上下文加载时 IsHidden=%s（已强制 SetHide(false)）SetUpdate=%s",
	CCB_CS_TAG, tostring(okH and wasHidden or "?"), tostring(ContextPtr.SetUpdate ~= nil)));

-- 诊断：载入时的屏幕尺寸与按钮栈几何
do
	local okS, ssx, ssy = pcall(function()
		local a, b = UIManager:GetScreenSizeVal();
		return a, b;
	end );
	print(string.format("%s [几何] 载入时 屏幕=%s x %s", CCB_CS_TAG, tostring(ssx), tostring(ssy)));
	CCB_GeometryDebug("载入时");
end

print(CCB_CS_TAG .. " 城邦外交干预面板（S1 第二版：轮询城邦界面，不碰原版文件）已加载");
