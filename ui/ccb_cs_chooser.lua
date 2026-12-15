--==============================================================================================
-- CCB 1.9：城邦外交干预 · S3b 自定义区域选择面板（UI 上下文）
--
-- 触发：ui/ccb_cs_panel.lua 判定「该城邦的专业化区域已全部建完」时 →
--       LuaEvents.CCB_CSChooser_Open(csPlayerID)  打开本面板（见 ui/ccb_cs_chooser.xml）。
-- 作用：列出候选区域（城邦还没有的那些），玩家点一个 →
--       UI.RequestPlayerOperation(EXECUTE_SCRIPT, {ccbCSCommand='DISTRICT', csPlayerID=…, districtType=…})
--       → scripts/ccb_cs_intervention.lua 的 DoDistrict 用这个 districtType（校验候选清单后照办）。
--
-- 打开方式仿 knowledge\城邦任务协商 的 Open()：QueuePopup(Low + 三个 kParameters) + ChangeParent 到 /InGame/Screens
-- （⚠ 不带参数的 QueuePopup(High) 会把城邦界面关掉，我们 S1 实测过）。
--==============================================================================================

local CCB_CS_TAG = "[CCB-CS]";

-- 与 scripts/ccb_cs_intervention.lua 的 CUSTOM_DISTRICTS 保持一致（新增候选两边都要加）
local CUSTOM_DISTRICTS = {
	"DISTRICT_CAMPUS", "DISTRICT_HOLY_SITE", "DISTRICT_ENCAMPMENT", "DISTRICT_INDUSTRIAL_ZONE",
	"DISTRICT_COMMERCIAL_HUB", "DISTRICT_HARBOR", "DISTRICT_THEATER",
	"DISTRICT_ENTERTAINMENT_COMPLEX", "DISTRICT_AQUEDUCT",
};

local m_csID :number = -1;      -- 目标城邦玩家
local m_pool = {};              -- 复用的行实例 { {Button=控件}, ... }

local function CCB_Log(s:string)
	print(CCB_CS_TAG .. " [选择面板] " .. tostring(s));
end

-- ===========================================================================
-- 候选清单：城邦首都还没有的那些区域
-- ===========================================================================
local function CCB_CapitalHasDistrict(csPlayerID:number, districtType:string)
	local row = GameInfo.Districts[districtType];
	if row == nil then return true end   -- 拿不准就当作"已有"，不列出来
	local ok, has = pcall(function()
		local pCS = Players[csPlayerID];
		local cap = pCS:GetCities():GetCapitalCity();
		return cap:GetDistricts():HasDistrict(row.Index) == true;
	end );
	return ok and has == true;
end

local function CCB_GetCandidates(csPlayerID:number)
	local list = {};
	for _, dName in ipairs(CUSTOM_DISTRICTS) do
		if not CCB_CapitalHasDistrict(csPlayerID, dName) then
			table.insert(list, dName);
		end
	end
	return list;
end

-- ===========================================================================
-- 打开 / 关闭
-- ===========================================================================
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

local function CCB_Pick(districtType:string)
	local localID = Game.GetLocalPlayer();
	if localID == nil or localID == -1 or m_csID < 0 then
		CCB_CloseChooser();
		return;
	end
	local kParameters = {};
	kParameters.OnStart      = 'OnPlayerCommandSetObjectState';
	kParameters.ccbCSCommand = 'DISTRICT';
	kParameters.csPlayerID   = m_csID;
	kParameters.playerID     = localID;
	kParameters.districtType = districtType;

	UI.RequestPlayerOperation(localID, PlayerOperations.EXECUTE_SCRIPT, kParameters);
	CCB_Log(string.format("选择区域 %s → 城邦=%d", tostring(districtType), m_csID));
	CCB_CloseChooser();
end

local function CCB_OpenChooser(csPlayerID:number)
	if Controls == nil or Controls.CCB_CSChooserStack == nil then
		CCB_Log("⚠ 控件缺失（CCB_CSChooser_UI 没加载？）");
		return;
	end

	local candidates = CCB_GetCandidates(csPlayerID);
	if #candidates == 0 then
		CCB_Log("城邦=" .. tostring(csPlayerID) .. " 没有可选的新区域，放弃打开面板");
		return;
	end

	m_csID = csPlayerID;

	-- 填行（复用实例池，多出来的隐藏）
	for i, dName in ipairs(candidates) do
		local inst = CCB_GetRow(i);
		if inst ~= nil and inst.Button ~= nil then
			local row = GameInfo.Districts[dName];
			local label = Locale.Lookup((row ~= nil and row.Name) or dName);
			inst.Button:SetText(label);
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

CCB_Log("自定义区域选择面板（S3b）已加载");
