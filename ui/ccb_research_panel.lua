-- 2026-12-20 CCB 1.9 · 额外科文面板 v4。左栏只选项目，右栏唯一按钮发立项请求。
-- 结算及玩家属性仍归 scripts/ccb_research.lua，列表顺序与存档无关。
local POINTS = "CCB_RESEARCH_CHARGES";
local PROBE = GameInfo.Buildings["BUILDING_CCB_RESEARCH_ADV_GUIDANCE"];
local GOLD = GameInfo.Yields["YIELD_GOLD"];
local POINT_COST = 1;
local PROJECTS = {
	{
		key = "FOUND_ADV_GUIDANCE", project = "PROJECT_CCB_ADV_GUIDANCE",
		paid = "CCB_ADV_GUIDANCE_CHARGE_PAID", icon = "ICON_TECH_GUIDANCE_SYSTEMS",
		effect = "LOC_CCB_RESEARCH_EFFECT_GUIDANCE",
		techs = { "TECH_LASERS", "TECH_GUIDANCE_SYSTEMS", "TECH_ROCKETRY" },
	},
	{
		key = "FOUND_URANIUM_ENRICH", project = "PROJECT_CCB_URANIUM_ENRICH",
		paid = "CCB_URANIUM_ENRICH_CHARGE_PAID", icon = "ICON_TECH_NUCLEAR_FUSION",
		effect = "LOC_CCB_RESEARCH_EFFECT_URANIUM_ENRICH",
		techs = { "TECH_NUCLEAR_FUSION" }, civic = "CIVIC_GLOBALIZATION",
	},
};

local cards, rows = {}, {};
local selected, pending, visible = 1, nil, false;
local lastPrice, bodyWidth, dirty = nil, 806, false;
local function Text(key, ...)
	return Locale.Lookup("LOC_CCB_RESEARCH_" .. key, ...);
end;

local function Log(message)
	print("[CCB-ResUI] " .. message);
end;

local function LocalPlayer()
	local id = Game.GetLocalPlayer();
	if id ~= nil and id ~= PlayerTypes.NONE then return Players[id], id; end;
	return nil, nil;
end;

-- 开局未坐城也应能看成本。只有首都的有效报价可以提交，估算永远只用于显示。
local function Costs(player)
	local speed = GameInfo.GameSpeeds[GameConfiguration.GetGameSpeedType()];
	local scale = speed and speed.CostMultiplier / 100 or 1;
	local cities = player:GetCities();
	local capital;
	if cities then
		local ok, city = pcall(function() return cities:GetCapitalCity(); end);
		if ok then capital = city; end;
	end;
	local quote, estimate;
	if PROBE then
		local multiplier = tonumber(GlobalParameters.GOLD_PURCHASE_MULTIPLIER);
		if multiplier then estimate = math.floor(PROBE.Cost * scale * multiplier + 0.5); end;
	end;
	if capital and PROBE and GOLD then
		local ok, value = pcall(function()
			return capital:GetGold():GetPurchaseCost(GOLD.Index, PROBE.Hash);
		end);
		if ok and type(value) == "number" and value >= 100 and value <= 1000000 then quote = value; end;
	end;
	return capital, quote, estimate, scale;
end;

local function Production(state, project)
	if not project then return "—"; end;
	if state.city then
		local ok, value = pcall(function()
			return state.city:GetBuildQueue():GetProjectCost(project.Index);
		end);
		if ok and type(value) == "number" and value > 0 then
			return "[ICON_Production] " .. tostring(math.floor(value));
		end;
	end;
	local base = math.floor(project.Cost * state.scale + 0.5);
	return "[ICON_Production] " .. Text("ESTIMATE", base);
end;

local function Prerequisite(player, entry, kind, typeName)
	local tech = kind == "TECH";
	local info = (tech and GameInfo.Technologies or GameInfo.Civics)[typeName];
	local met = false;
	if info then
		if tech then
			met = player:GetTechs():HasTech(info.Index);
		else
			met = player:GetCulture():HasCivic(info.Index);
		end;
	end;
	table.insert(entry.requirements, {
		kind = kind, icon = "ICON_" .. typeName, met = met,
		name = info and Locale.Lookup(info.Name) or typeName,
	});
	if met then entry.count = entry.count + 1; end;
end;

local function ReadState()
	local player, id = LocalPlayer();
	if not player then return nil; end;
	local state = { id = id, points = player:GetProperty(POINTS) or 0,
		gold = math.floor(player:GetTreasury():GetGoldBalance()), projects = {} };
	state.city, state.price, state.estimate, state.scale = Costs(player);
	if pending and pending.player ~= id then pending = nil; end;
	for index, def in ipairs(PROJECTS) do
		local data = GameInfo.Projects[def.project];
		local entry = { data = data, paid = player:GetProperty(def.paid) == 1,
			complete = false, requirements = {}, count = 0 };
		if entry.paid and pending and pending.index == index then
			pending = nil;
			UI.PlaySound("Purchase_With_Gold");
			Log("立项已确认 " .. def.key);
		end;
		if entry.paid and data then
			local ok, n = pcall(function() return player:GetStats():GetNumProjectsAdvanced(data.Index); end);
			entry.complete = ok and n ~= nil and n > 0;
		end;
		for _, tech in ipairs(def.techs) do Prerequisite(player, entry, "TECH", tech); end;
		if def.civic then Prerequisite(player, entry, "CIVIC", def.civic); end;
		state.projects[index] = entry;
	end;
	return state;
end;

-- 一次只允许一笔在途请求。未获 gameplay 确认前显示等待，避免把共用的最后一点许给两个项目。
local function Status(state, index)
	local item = state.projects[index];
	if item.complete then return "COMPLETE"; end;
	if item.paid then return "FUNDED"; end;
	if pending then return pending.index == index and "PENDING" or "BUSY"; end;
	if not item.data then return "UNAVAILABLE"; end;
	if not state.city then return "NO_CITY"; end;
	if state.points < POINT_COST then return "NO_POINT"; end;
	if item.count < #item.requirements then return "LOCKED"; end;
	if not state.price then return "UNAVAILABLE"; end;
	if state.gold < state.price then return "NO_GOLD"; end;
	return "READY";
end;

local function Layout()
	local x, y = UIManager:GetScreenSizeVal();
	local width, height = math.min(1216, x - 52), math.min(666, y - 84);
	Controls.Page:SetSizeVal(width, height);
	Controls.Page:ReprocessAnchoring();
	bodyWidth = width - 374 - 36;
	local col = math.floor((bodyWidth - 8) / 3);
	Controls.PointsCell:SetSizeX(col);
	Controls.GoldCell:SetSizeX(col);
	Controls.GoldCell:SetOffsetVal(col + 4, 0);
	Controls.ProductionCell:SetSizeX(bodyWidth - (col + 4) * 2);
	Controls.ProductionCell:SetOffsetVal((col + 4) * 2, 0);
	Controls.Details:SetSizeX(bodyWidth);
	Controls.Effect:SetWrapWidth(bodyWidth - 28);
	Controls.Reason:SetWrapWidth(bodyWidth - 210);
	Controls.Footer:SetWrapWidth(width - 48);
	Controls.Cards:CalculateSize();
	Controls.ListScroll:CalculateSize();
end;

local function DrawRequirements(item)
	for index, req in ipairs(item.requirements) do
		local row = rows[index];
		if not row then
			row = {};
			ContextPtr:BuildInstanceForControl("ResearchRequirement", row, Controls.RequiredList);
			rows[index] = row;
		end;
		row.Root:SetHide(false);
		row.Root:SetSizeX(bodyWidth);
		row.Portrait:SetIcon(req.icon, 38);
		row.Kind:SetText(Text(req.kind));
		row.Name:SetText(req.name);
		row.Met:SetHide(not req.met);
		row.Missing:SetHide(req.met);
	end;
	for i = #item.requirements + 1, #rows do rows[i].Root:SetHide(true); end;
	Controls.RequiredList:CalculateSize();
	Controls.Progress:SetText(Text("PROGRESS", item.count, #item.requirements));
	local effectY = 126 + #item.requirements * 44;
	Controls.EffectHeader:SetOffsetVal(0, effectY);
	Controls.Effect:SetOffsetVal(14, effectY + 46);
	Controls.Effect:SetText(Locale.Lookup(PROJECTS[selected].effect));
	Controls.Effect:ReprocessAnchoring();
	Controls.Details:SetSizeY(effectY + 58 + math.max(48, Controls.Effect:GetSizeY()));
	Controls.DetailScroll:CalculateSize();
end;

local function Draw(state)
	if not state then return; end;
	dirty = false;
	lastPrice = state.price;
	Controls.Balance:SetText(Text("CHARGES_FMT", state.points));
	Controls.Treasury:SetText(Text("TREASURY", state.gold));
	for index, card in ipairs(cards) do
		local item = state.projects[index];
		card.Selected:SetHide(index ~= selected);
		card.Summary:SetText(Text("PROGRESS", item.count, #item.requirements));
		card.State:SetText(Text("STATE_" .. Status(state, index)));
	end;
	local item = state.projects[selected];
	local status = Status(state, selected);
	local price = state.price and tostring(state.price) or (state.estimate and Text("ESTIMATE", state.estimate) or "—");
	Controls.ProjectName:SetText(cards[selected].titleText);
	Controls.Stage:SetText(Text("STATE_" .. status));
	Controls.Points:SetText(tostring(POINT_COST));
	Controls.Gold:SetText("[ICON_Gold] " .. price);
	Controls.Production:SetText(Production(state, item.data));
	DrawRequirements(item);
	local reason = Text("HELP_" .. status);
	Controls.Reason:SetText(reason);
	Controls.Found:SetDisabled(status ~= "READY");
	Controls.Found:SetToolTipString(reason);
	Controls.Footer:SetText(Text(state.price and "FOOTER_TEXT" or "FOOTER_ESTIMATE"));
end;

local function Pick(index)
	selected = index;
	Draw(ReadState());
	Controls.DetailScroll:SetScrollValue(0);
	Log("选择 " .. PROJECTS[index].key);
end;

local function AddCard(index, def)
	local card = {};
	ContextPtr:BuildInstanceForControl("ResearchCard", card, Controls.Cards);
	local data = GameInfo.Projects[def.project];
	card.titleText = data and Locale.Lookup(data.Name) or Text("STATE_UNAVAILABLE");
	card.Title:SetText(card.titleText);
	card.Portrait:SetIcon(def.icon, 42);
	card.Select:RegisterCallback(Mouse.eLClick, function() Pick(index); end);
	card.Select:RegisterCallback(Mouse.eMouseEnter, function() card.Hover:SetHide(false); end);
	card.Select:RegisterCallback(Mouse.eMouseExit, function() card.Hover:SetHide(true); end);
	cards[index] = card;
end;

local function Found()
	if not visible or pending then return; end;
	local state = ReadState();
	if not state or Status(state, selected) ~= "READY" or state.price ~= lastPrice then
		-- 价格或资格在查看期间发生变化时先刷新，不能按玩家没看过的报价提交。
		Draw(state);
		return;
	end;
	local def = PROJECTS[selected];
	pending = { player = state.id, index = selected };
	Draw(state);
	local ok, result = pcall(function()
		return UI.RequestPlayerOperation(state.id, PlayerOperations.EXECUTE_SCRIPT, {
			OnStart = "OnPlayerCommandSetObjectState", ccbResearch = def.key,
			playerID = state.id, gold = state.price,
		});
	end);
	if not ok or result == false then
		pending = nil;
		Log("立项请求发送失败 " .. def.key .. " " .. tostring(result));
	else
		Log("已发立项请求 " .. def.key .. " gold=" .. tostring(state.price));
	end;
	Draw(ReadState());
end;

local function Close()
	visible = false;
	ContextPtr:SetHide(true);
end;

local function Toggle()
	if visible then Close(); return; end;
	local state = ReadState();
	if not state then return; end;
	visible = true;
	ContextPtr:SetHide(false);
	Layout();
	Draw(state);
	Log("打开双栏面板 " .. PROJECTS[selected].key .. " points=" .. tostring(state.points)
		.. " gold=" .. tostring(state.price) .. " base=" .. tostring(state.estimate));
end;

-- 仅在可见且有事件或待确认请求时刷新。无须每帧重建列表，隐藏期间的确认在重开时读取。
local elapsed = 0;
local function Update(dt)
	if not visible or not (dirty or pending) then return; end;
	elapsed = elapsed + dt;
	if elapsed < 0.15 then return; end;
	elapsed = 0;
	local player = LocalPlayer();
	if dirty or (player and pending and player:GetProperty(PROJECTS[pending.index].paid) == 1) then
		Draw(ReadState());
	end;
end;

local function MarkDirty()
	dirty = true;
end;

local function TurnBegin()
	if pending then
		local player, id = LocalPlayer();
		if player and pending.player == id and player:GetProperty(PROJECTS[pending.index].paid) ~= 1 then
			Log("立项请求未被确认，恢复按钮 " .. PROJECTS[pending.index].key);
		end;
		pending = nil;
	end;
	MarkDirty();
end;

local POINT_ERAS = { ERA_INDUSTRIAL = true, ERA_MODERN = true, ERA_ATOMIC = true, ERA_INFORMATION = true };
local function GreatPerson(owner, unitID, classID, individualID)
	if owner ~= Game.GetLocalPlayer() then return; end;
	-- UI 事件先给类别再给个体，顺序与 gameplay 的 OnGreatPersonActivated 相反。
	local info = individualID and GameInfo.GreatPersonIndividuals[individualID];
	if info and info.GreatPersonClassType == "GREAT_PERSON_CLASS_SCIENTIST" and POINT_ERAS[info.EraType] then
		if not visible then LuaEvents.CCB_ResearchPanel_NewCharge(); end;
		MarkDirty();
	end;
end;

-- 2026-12-20 · 热重载时 Lua 全局环境先失效，不能把旧事件回调留在下一份面板中。
local listeners = {};
local function Listen(event, callback)
	event.Add(callback);
	table.insert(listeners, { event = event, callback = callback });
end;

local function Shutdown()
	visible = false;
	ContextPtr:ClearUpdate();
	for _, listener in ipairs(listeners) do
		listener.event.Remove(listener.callback);
	end;
	listeners = {};
end;

local function Initialize()
	Close();
	for i, def in ipairs(PROJECTS) do AddCard(i, def); end;
	Controls.Total:SetText(Text("TOTAL", #PROJECTS));
	Controls.Close:RegisterCallback(Mouse.eLClick, Close);
	Controls.Found:RegisterCallback(Mouse.eLClick, Found);
	ContextPtr:SetShutdown(Shutdown);
	Listen(LuaEvents.CCB_ResearchPanel_Toggle, Toggle);
	ContextPtr:SetUpdate(Update);
	Listen(Events.UnitGreatPersonActivated, GreatPerson);
	Listen(Events.TurnBegin, TurnBegin);
	Listen(Events.TreasuryChanged, MarkDirty);
	Listen(Events.CivicCompleted, MarkDirty);
	Listen(Events.ResearchCompleted, MarkDirty);
	Listen(Events.CityAddedToMap, MarkDirty);
	Listen(Events.CityProductionCompleted, MarkDirty);
	Listen(Events.LocalPlayerChanged, function()
		Close();
		selected, pending, lastPrice = 1, nil, nil;
		Controls.ListScroll:SetScrollValue(0);
		Controls.DetailScroll:SetScrollValue(0);
	end);
	Listen(Events.SystemUpdateUI, function(event)
		if visible and event == SystemUpdateUI.ScreenResize then
			Layout();
			Draw(ReadState());
		end;
	end);
	Log("UI panel script loaded【v4 · 双栏研究项目】cards=" .. tostring(#cards));
end;

Initialize();
