-- 2026-12-19 自选页只负责选择，确认时由详情页和玩法层分别复核。
include("CCB_CS_Rules.lua");
local R = CCB_CS_Rules;
local m_csID, m_world, m_turn = -1, nil, nil;
local m_pool = {};
local function CCB_Log(s) print("[CCB-CS] [选择面板] " .. tostring(s)); end

local function CCB_CloseChooser()
	pcall(function() UIManager:DequeuePopup(ContextPtr); end );
	pcall(function() ContextPtr:SetHide(true); end );
	m_csID = -1;
end

local function CCB_GetRow(index:number)
	if m_pool[index] == nil then
		local inst = {};
		ContextPtr:BuildInstanceForControl("CCB_CSDistrictChoiceInstance", inst, Controls.CCB_CSChooserStack);
		m_pool[index] = inst;
	end
	return m_pool[index];
end

local function CCB_Pick(name)
	if m_csID >= 0 then LuaEvents.CCB_CSChooser_Pick(name, m_csID, m_world, m_turn); end
	CCB_CloseChooser();
end

local function CCB_OpenChooser(csPlayerID, world, turn)
	local reason, plan = R.Check(Game.GetLocalPlayer(), csPlayerID, "DISTRICT");
	if reason or plan.mode ~= "CUSTOM" or plan.world ~= world or plan.turn ~= turn then return; end
	local candidates = plan.choices;
	-- 2026-12-22 打开自选页不扣费，确认后仍由玩法层复核。
	local cost = R.CostText("DISTRICT", plan);
	Controls.CCB_CSChooserTitle:SetText(Locale.Lookup("LOC_CCB_CS_CHOOSER_TITLE") .. "  [ICON_Favor] " .. tostring(plan.cost));
	m_csID, m_world, m_turn = csPlayerID, world, turn;

	-- 填行（复用实例池，多出来的隐藏）
	for i, dName in ipairs(candidates) do
		local inst = CCB_GetRow(i);
		if inst ~= nil and inst.Button ~= nil then
			local row = GameInfo.Districts[dName];
			local label = Locale.Lookup((row ~= nil and row.Name) or dName);
			inst.Button:SetText(label);
			inst.Button:SetToolTipString(cost);
			local chosen = dName;   -- 每个循环捕获自己的值
			inst.Button:RegisterCallback( Mouse.eLClick, function() CCB_Pick(chosen); end );
			inst.Button:SetHide(false);
		end
	end
	for i = #candidates + 1, #m_pool do
		local inst = m_pool[i];
		if inst ~= nil and inst.Button ~= nil then
			inst.Button:SetHide(true);
		end
	end

	-- 显示（照 knowledge\城邦任务协商 的 Open）：QueuePopup(Low + 三个 kParameters)，不抢最上层、不关 PartialScreen
	pcall(function() ContextPtr:SetHide(false); end );
	pcall(function()
		if not UIManager:IsInPopupQueue(ContextPtr) then
			local kParameters = {};
			kParameters.RenderAtCurrentParent = true;
			kParameters.InputAtCurrentParent  = true;
			kParameters.AlwaysVisibleInQueue  = true;
			UIManager:QueuePopup(ContextPtr, PopupPriority.Low, kParameters);
			ContextPtr:ChangeParent(ContextPtr:LookUpControl("/InGame/Screens"));
		end
	end );

	CCB_Log(string.format("打开选择面板：城邦=%d 候选=%d 个（%s）",
		csPlayerID, #candidates, table.concat(candidates, ",")));
end

-- ===========================================================================
-- 事件绑定
-- ===========================================================================
if Controls ~= nil and Controls.CCB_CSChooserClose ~= nil then
	Controls.CCB_CSChooserClose:RegisterCallback( Mouse.eLClick, CCB_CloseChooser );
	if Controls.CCB_CSChooserConsumer ~= nil then
		Controls.CCB_CSChooserConsumer:RegisterCallback( Mouse.eLClick, CCB_CloseChooser );
	end
else
	CCB_Log("⚠ 控件没建好（CCB_CSChooser_UI）");
end

LuaEvents.CCB_CSChooser_Open.Add(CCB_OpenChooser);

-- 初始隐藏（不靠 SetUpdate，所以隐藏没关系）
pcall(function() ContextPtr:SetHide(true); end );

ContextPtr:SetShutdown(function()
	LuaEvents.CCB_CSChooser_Open.Remove(CCB_OpenChooser);
end);
CCB_Log("自选区域 v3 就绪");
