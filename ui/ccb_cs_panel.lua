-- 2026-12-19 CCB 城邦详情页。独立上下文插入原版或 MPT 的 SubMenu。
include("CCB_CS_Rules.lua");
local R = CCB_CS_Rules;
local m_built = false;
local m_btnDefense, m_btnDistrict, m_btnArmy;
local m_shownCS = -1;
local m_frames = 0;
local m_feedback = {};
local m_displayedEra = {};
local function CCB_Log(s) print("[CCB-CS] " .. tostring(s)); end

-- 用传入的实际发令者编号读取余额，联机时不能改成查询本地玩家。
local function ReadFavor(id)
	local p = Players[id];
	if p and p.GetFavor then return p:GetFavor(); end
end

local function ShowResult(id, csID, command, reason)
	if id == Game.GetLocalPlayer() and csID == m_shownCS then
		-- 可预判的禁用原因在下一帧重新计算，不让过期的余额或冷却信息覆盖可用状态。
		if reason and reason ~= "FAVOR" and reason ~= "CD" and reason ~= "USED" and reason ~= "NOT_SUZERAIN" then
			m_feedback[command] = { code = reason, expires = m_frames + 300 };
		else m_feedback[command] = nil; end
	end
end

ExposedMembers.CCB_CS_ReadFavor = ReadFavor;
-- 2026-12-27 只在本地帧循环读取结果，玩法层不再调用界面函数刷新按钮。
local m_pending;
local function Busy()
	local p = m_pending;
	if not p then return false; end
	local reply = ExposedMembers[R.ReplyKey(p.id)];
	if reply and reply.token == p.token and reply.turn == p.turn and reply.cs == p.cs
		and reply.command == p.command then
		m_pending = nil;
		CCB_Log("回执 " .. p.command .. " 结果=" .. tostring(reply.reason or "OK"));
		ShowResult(p.id, p.cs, p.command, reply.reason);
	elseif p.turn ~= Game.GetCurrentGameTurn() or p.id ~= Game.GetLocalPlayer() or m_frames >= p.expires then
		-- 超时只解锁本地按钮，绝不自动重发、扣款或退款。
		m_pending = nil;
		CCB_Log("回执等待结束 " .. p.command);
	end
	return m_pending ~= nil;
end

-- 详情页每十帧刷新一次。切换城邦后不向上一座城邦发令。
local function StillSelected(target)
	local view = ContextPtr:LookUpControl("/InGame/CityStates/SingleCityState");
	local label = ContextPtr:LookUpControl("/InGame/CityStates/CityStateName");
	local cfg = PlayerConfigurations[target];
	return view and not view:IsHidden() and label and cfg
		and label:GetText() == Locale.ToUpper(cfg:GetCivilizationShortDescription());
end

local function CCB_SendCommand(command, chosen, chooserCS, chooserWorld, chooserTurn)
	if Busy() then return; end
	local id, target = Game.GetLocalPlayer(), m_shownCS;
	if not id or id < 0 or target < 0 or not StillSelected(target) then return; end
	local reason, plan = R.Check(id, target, command);
	if reason then ShowResult(id, target, command, reason); return; end
	-- 时代在按钮刷新与点击之间变化时，让玩家先看到新价。
	if m_displayedEra[command] ~= plan.priceEra then
		ShowResult(id, target, command, "STALE");
		return;
	end
	if chosen then
		if chooserCS ~= target or chooserWorld ~= plan.world or chooserTurn ~= plan.turn or plan.mode ~= "CUSTOM" then
			ShowResult(id, target, command, "STALE");
			return;
		end
	elseif plan.mode == "CUSTOM" then
		LuaEvents.CCB_CSChooser_Open(target, plan.world, plan.turn);
		return;
	end
	m_feedback[command] = nil;
	local previous = ExposedMembers[R.ReplyKey(id)];
	local token = m_frames + 1;
	if previous and previous.token == token then token = token + 1; end
	m_pending = { id=id, cs=target, command=command, turn=plan.turn, token=token, expires=m_frames+300 };
	CCB_Log(string.format("发送 %s 玩家=%d 城邦=%d 回合=%d 序号=%d", command, id, target, plan.turn, token));
	local ok, sent = pcall(function()
		return UI.RequestPlayerOperation(id, PlayerOperations.EXECUTE_SCRIPT, {
			OnStart = R.Event, ccbCSCommand = command, csPlayerID = target, token = token,
			playerID = id, turn = plan.turn, world = plan.world, priceEra = plan.priceEra,
			mode = plan.mode, districtType = chosen
		});
	end);
	if not ok or sent == false then
		m_pending = nil;
		CCB_Log("发送失败 " .. tostring(sent));
		ShowResult(id, target, command, "STALE");
	end
end

local function Choose(name, csID, world, turn)
	CCB_SendCommand("DISTRICT", name, csID, world, turn);
end
LuaEvents.CCB_CSChooser_Pick.Add(Choose);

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
local function RefreshButton(btn, command, id, csID)
	local reason, plan = R.Check(id, csID, command);
	m_displayedEra[command] = plan.priceEra;
	local feedback = m_feedback[command];
	local label = Locale.Lookup("LOC_CCB_CS_" .. command .. "_BUTTON");
	local hint = Locale.Lookup("LOC_CCB_CS_" .. command .. "_TOOLTIP");
	local cost = R.CostText(command, plan);
	local note = "";
	if reason then
		note = R.Message(reason, plan.left);
	elseif feedback and feedback.expires > m_frames then
		note = R.Message(feedback.code);
	end
	if note ~= "" then
		label = label .. " · " .. note;
		hint = note .. "[NEWLINE]" .. hint;
	elseif plan.cost then
		label = label .. "  [ICON_Favor] " .. tostring(plan.cost);
	end
	btn:SetText(label);
	btn:SetDisabled(reason ~= nil or m_pending ~= nil);
	if cost ~= "" then hint = hint .. "[NEWLINE]" .. cost; end
	btn:SetToolTipString(hint);
end

local function CCB_Tick()
	Busy();
	local single = ContextPtr:LookUpControl("/InGame/CityStates/SingleCityState");
	local name = ContextPtr:LookUpControl("/InGame/CityStates/CityStateName");
	local id = Game.GetLocalPlayer();
	local csID = -1;
	if id and id >= 0 and single and name and not single:IsHidden() then
		csID = CCB_FindCityStateByName(name:GetText());
	end
	if m_shownCS ~= csID then m_feedback = {}; m_displayedEra = {}; m_shownCS = csID; end
	if csID < 0 or not CCB_EnsureButtons() then return; end
	RefreshButton(m_btnDefense, "DEFENSE", id, csID);
	RefreshButton(m_btnDistrict, "DISTRICT", id, csID);
	RefreshButton(m_btnArmy, "ARMY", id, csID);
end

local lastError;
local function CCB_OnUpdate()
	m_frames = m_frames + 1;
	if m_frames % 10 ~= 0 then return; end
	local ok, err = pcall(CCB_Tick);
	if not ok and err ~= lastError then
		lastError = err;
		CCB_Log("刷新失败 " .. tostring(err));
	end
end

local function Shutdown()
	LuaEvents.CCB_CSChooser_Pick.Remove(Choose);
	if ExposedMembers.CCB_CS_ReadFavor == ReadFavor then ExposedMembers.CCB_CS_ReadFavor = nil; end
end

ContextPtr:SetHide(false);
ContextPtr:SetUpdate(CCB_OnUpdate);
ContextPtr:SetShutdown(Shutdown);
CCB_Log("城邦详情页 v4 就绪");
