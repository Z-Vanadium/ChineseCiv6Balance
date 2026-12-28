-- 2026-12-21 CCB 1.9 · 前沿科学技术研究 v6。左栏只选项目，右栏唯一按钮发立项请求。
-- 结算及玩家属性仍归 scripts/ccb_research.lua，列表顺序与存档无关。
local POINTS = "CCB_RESEARCH_CHARGES";
local DEFAULT_PROBE = "BUILDING_CCB_RESEARCH_ADV_GUIDANCE";
local GOLD = GameInfo.Yields["YIELD_GOLD"];
local POINT_COST = 1;
local FUNDING_TIMEOUT = 6;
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
	-- 2026-12-21 P32；2026-12-23 改用独立价格探针（1000 → 2000 金）
	{
		key = "FOUND_PARTICLE_CANNON", project = "PROJECT_CCB_PARTICLE_CANNON",
		paid = "CCB_PARTICLE_CANNON_PAID", icon = "ICON_TECH_ADVANCED_POWER_CELLS",
		probe = "BUILDING_CCB_RESEARCH_PARTICLE_CANNON",
		effect = "LOC_CCB_RESEARCH_EFFECT_PARTICLE_CANNON",
		techs = { "TECH_ADVANCED_POWER_CELLS", "TECH_NUCLEAR_FUSION" },
	},
};

-- 2026-12-22 P33 仅随 GS 加载。旧数据库及非 GS 对局不展示未登记的卡片。
if GameInfo.Projects["PROJECT_CCB_CITY_DEFENSE"] then
	PROJECTS[#PROJECTS+1] = {
		key = "FOUND_CITY_DEFENSE", project = "PROJECT_CCB_CITY_DEFENSE",
		paid = "CCB_CITY_DEFENSE_CHARGE_PAID", icon = "ICON_TECH_SMART_MATERIALS",
		probe = "BUILDING_CCB_RESEARCH_CITY_DEFENSE", effect = "LOC_CCB_RESEARCH_EFFECT_CITY_DEFENSE",
		techs = { "TECH_SMART_MATERIALS" }, civic = "CIVIC_NEAR_FUTURE_GOVERNANCE",
	};
end;

local cards, rows = {}, {};
local selected, pending, visible = 1, nil, false;
local lastPrice, bodyWidth, dirty = nil, 806, false;
local function Log(message)
	print("[CCB-ResUI] " .. message);
end;

-- 2026-12-20 · UI 热重载不重建语言库。正常使用游戏翻译，旧对局缺键时用同源文本。
-- 文案只改 lang/chinese.xml 和 lang/english.xml，再运行 dev_script/sync_research_ui_text.py。
-- BEGIN GENERATED RESEARCH TEXT
local backup = {
	LOC_CCB_RESEARCH_PANEL_TITLE = { "前沿科学技术研究", "Frontier Science and Technology Research" },
	LOC_CCB_RESEARCH_BTN_FOUND_GENERIC = { "立项", "Start Project" },
	LOC_CCB_RESEARCH_CHARGES_FMT = { "可用研究点数：{1_Charges}", "Research Points available: {1_Charges}" },
	LOC_CCB_RESEARCH_LIST = { "研究项目", "Research Projects" },
	LOC_CCB_RESEARCH_TOTAL = { "共 {1_Num} 项", "{1_Num} total" },
	LOC_CCB_RESEARCH_TREASURY = { "国库  [ICON_Gold] {1_Gold}", "Treasury  [ICON_Gold] {1_Gold}" },
	LOC_CCB_RESEARCH_POINTS_LABEL = { "所需研究点数", "Research Points" },
	LOC_CCB_RESEARCH_GOLD_LABEL = { "立项金币", "Gold to Start" },
	LOC_CCB_RESEARCH_PRODUCTION_LABEL = { "所需生产力", "Production Cost" },
	LOC_CCB_RESEARCH_REQUIREMENTS = { "前置条件", "Prerequisites" },
	LOC_CCB_RESEARCH_PROGRESS = { "已满足 {1_Have} / {2_Total} 项", "{1_Have} / {2_Total} met" },
	LOC_CCB_RESEARCH_TECH = { "[ICON_Science] 科技", "[ICON_Science] Technology" },
	LOC_CCB_RESEARCH_CIVIC = { "[ICON_Culture] 市政", "[ICON_Culture] Civic" },
	LOC_CCB_RESEARCH_MET = { "已完成", "Completed" },
	LOC_CCB_RESEARCH_MISSING = { "未完成", "Incomplete" },
	LOC_CCB_RESEARCH_EFFECT_LABEL = { "项目完成效果", "On Completion" },
	LOC_CCB_RESEARCH_EFFECT_GUIDANCE = { "陆军远程单位、攻城单位和海军远程单位的 [ICON_Strength] 战斗力 +3。[NEWLINE]潜艇与核潜艇也享受此加成，进攻和防守时均生效。", "Land ranged, siege and naval ranged units gain +3 [ICON_Strength] Combat Strength.[NEWLINE]This includes Submarines and Nuclear Submarines and applies to both attack and defense." },
	LOC_CCB_RESEARCH_EFFECT_URANIUM_ENRICH = { "每座拥有已改良铀矿的城市每回合额外获得 +2 [ICON_Resource_Uranium] 铀。[NEWLINE]每座拥有机场的城市每回合额外获得 +1 [ICON_Resource_Uranium] 铀。两项效果可叠加。", "Cities with an improved Uranium mine gain +2 [ICON_Resource_Uranium] Uranium per turn.[NEWLINE]Cities with an Airport gain +1 [ICON_Resource_Uranium] Uranium per turn. Both bonuses can apply in the same city." },
	LOC_CCB_RESEARCH_EFFECT_PARTICLE_CANNON = { "末日机甲可蓄力，消耗全部剩余行动力（至少3点）。[NEWLINE]下一回合首次远程攻击单位时，战斗力+20。对城市和区域无效。[NEWLINE]击中敌方末日机甲会使其破损，战斗力-10，持续1回合。", "Giant Death Robots can spend all remaining Movement (at least 3) to charge.[NEWLINE]The first ranged attack against a unit next turn gains +20 Combat Strength. Cities and districts are excluded.[NEWLINE]An enemy Giant Death Robot hit by this attack loses 10 Combat Strength for 1 turn." },
	LOC_CCB_RESEARCH_EFFECT_CITY_DEFENSE = { "所有城市获得能量护盾，防御力+20。获得大规模杀伤武器的抗性。", "All cities gain an energy shield, +20 City Defense Strength, and resistance to weapons of mass destruction." },
	LOC_CCB_RESEARCH_ESTIMATE = { "约 {1_Value}", "~{1_Value}" },
	LOC_CCB_RESEARCH_FOOTER_TEXT = { "激活工业时代及以后的大科学家可获得 1 点研究点数。立项后，任选一座城市生产该项目。", "Activate a Great Scientist from the Industrial Era or later to earn 1 Research Point. Any city can produce a funded project." },
	LOC_CCB_RESEARCH_FOOTER_ESTIMATE = { "预估费用按当前游戏速度计算。建立首都后，立项金币按实际购买折扣计算。", "Estimates use the current game speed. Found your capital to see the actual Gold cost after discounts." },
	LOC_CCB_RESEARCH_STATE_READY = { "可立项", "Available" },
	LOC_CCB_RESEARCH_STATE_LOCKED = { "前置条件未满足", "Prerequisites missing" },
	LOC_CCB_RESEARCH_STATE_NO_POINT = { "研究点数不足", "Not enough points" },
	LOC_CCB_RESEARCH_STATE_NO_GOLD = { "金币不足", "Not enough Gold" },
	LOC_CCB_RESEARCH_STATE_NO_CITY = { "尚无首都", "No capital" },
	LOC_CCB_RESEARCH_STATE_PENDING = { "正在立项", "Submitting" },
	LOC_CCB_RESEARCH_STATE_BUSY = { "等待结算", "Waiting" },
	LOC_CCB_RESEARCH_STATE_FUNDED = { "已立项", "Funded" },
	LOC_CCB_RESEARCH_STATE_COMPLETE = { "已完成", "Completed" },
	LOC_CCB_RESEARCH_STATE_UNAVAILABLE = { "暂不可用", "Unavailable" },
	LOC_CCB_RESEARCH_HELP_READY = { "立项将扣除上方所示的研究点数和金币。", "Spend the Research Points and Gold shown above to start." },
	LOC_CCB_RESEARCH_HELP_LOCKED = { "请先完成上方标记为未完成的科技或市政。", "Complete the missing technologies or civics first." },
	LOC_CCB_RESEARCH_HELP_NO_POINT = { "激活工业时代及以后的大科学家可获得研究点数。", "Activate a Great Scientist from the Industrial Era or later to earn points." },
	LOC_CCB_RESEARCH_HELP_NO_GOLD = { "国库中的金币不足以支付立项费用。", "Your treasury cannot cover the Gold cost." },
	LOC_CCB_RESEARCH_HELP_NO_CITY = { "请先建立首都，再为项目立项。", "Found your capital before starting a project." },
	LOC_CCB_RESEARCH_HELP_PENDING = { "正在等待游戏确认本次立项。", "Waiting for the game to confirm funding." },
	LOC_CCB_RESEARCH_HELP_BUSY = { "请等待上一笔立项结算。", "Another project is awaiting confirmation." },
	LOC_CCB_RESEARCH_HELP_FUNDED = { "已支付立项费用，可在任意城市生产该项目。", "Funding paid. Produce this project in any city." },
	LOC_CCB_RESEARCH_HELP_COMPLETE = { "项目已完成，效果已生效。", "This project is complete and its effects are active." },
	LOC_CCB_RESEARCH_HELP_UNAVAILABLE = { "暂时无法读取项目或立项报价。", "Project data or a valid Gold price is unavailable." },
	LOC_PROJECT_CCB_ADV_GUIDANCE_NAME = { "高级制导", "Advanced Guidance" },
	LOC_PROJECT_CCB_URANIUM_ENRICH_NAME = { "铀矿浓缩技术", "Uranium Enrichment" },
	LOC_PROJECT_CCB_PARTICLE_CANNON_NAME = { "高能粒子巨炮", "High-Energy Particle Cannon" },
	LOC_PROJECT_CCB_CITY_DEFENSE_NAME = { "近未来城市防御工程", "Near-Future City Defense" },
};
-- END GENERATED RESEARCH TEXT

local language = Locale.GetCurrentLanguage and Locale.GetCurrentLanguage();
local localeID = type(language) == "string" and language or (language and (language.Type or language.Locale));
local column = (localeID == "zh_Hans_CN" or localeID == "zh_CN") and 1 or 2;
local probe = "LOC_CCB_RESEARCH_LIST";
local stale = Locale.Lookup(probe) == probe;

local function Lookup(tag, ...)
	-- 旧版也有页脚和铀矿效果，但内容已更新，旧效果含无法解析的机场图标。
	local outdated = stale and (tag == "LOC_CCB_RESEARCH_FOOTER_TEXT" or tag == "LOC_CCB_RESEARCH_EFFECT_URANIUM_ENRICH");
	if not outdated and (not Locale.HasTextKey or Locale.HasTextKey(tag)) then
		local value = Locale.Lookup(tag, ...);
		-- v3/v4 热载入保留旧标题时，使用当前语言文件生成的标题。
		if tag == "LOC_CCB_RESEARCH_PANEL_TITLE" and (value == "额外科文面板" or value == "Extra Science Panel") then
			return backup[tag][column];
		end;
		if value and value ~= "" and value ~= tag then return value; end;
	end;
	local pair = backup[tag];
	if not pair then
		Log("缺少词条 " .. tag);
		return "—";
	end;
	-- 保留图标与换行，只替换面板使用的数字占位符，如 {1_Have} / {2_Total}。
	local args = { ... };
	local value = string.gsub(pair[column], "{(%d+)_[%w_]+}", function(n)
		return tostring(args[tonumber(n)] or "—");
	end);
	return value;
end;

local function Text(key, ...)
	return Lookup("LOC_CCB_RESEARCH_" .. key, ...);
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
	return capital, scale;
end;

local function Quote(capital, scale, name)
	local probe = GameInfo.Buildings[name];
	local quote, estimate;
	if probe then
		local multiplier = tonumber(GlobalParameters.GOLD_PURCHASE_MULTIPLIER);
		-- 2026-12-23 实测修正：引擎 GetPurchaseCost 报建筑购买价时**不乘**游戏速度系数
		-- （联机速探针 1500 → 实际扣 3000 金），估算要与之一致 ⇒ 不再乘 scale。
		if multiplier then estimate = math.floor(probe.Cost * multiplier + 0.5); end;
	end;
	if capital and probe and GOLD then
		local ok, value = pcall(function()
			return capital:GetGold():GetPurchaseCost(GOLD.Index, probe.Hash);
		end);
		if ok and type(value) == "number" and value >= 100 and value <= 1000000 then quote = value; end;
	end;
	return { price = quote, estimate = estimate };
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
	state.city, state.scale = Costs(player);
	local quotes = {};
	if pending and pending.player ~= id then pending = nil; end;
	for index, def in ipairs(PROJECTS) do
		local data = GameInfo.Projects[def.project];
		local name = def.probe or DEFAULT_PROBE;
		quotes[name] = quotes[name] or Quote(state.city, state.scale, name);
		local entry = { data = data, paid = player:GetProperty(def.paid) == 1,
			price = quotes[name].price, estimate = quotes[name].estimate,
			complete = false, requirements = {}, count = 0 };
		if entry.paid and pending and pending.index == index then
			pending = nil;
			UI.PlaySound("Purchase_With_Gold");
			Log("立项已确认 " .. def.key);
		end;
		if entry.paid and data then
			local ok, n = pcall(function() return player:GetStats():GetNumProjectsAdvanced(data.Index); end);
			entry.complete = (ok and n ~= nil and n > 0)
				or (def.key == "FOUND_CITY_DEFENSE" and player:GetProperty("CCB_CITY_DEFENSE_DONE") == 1);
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
	if not item.price then return "UNAVAILABLE"; end;
	if state.gold < item.price then return "NO_GOLD"; end;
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
			row.Met:SetText(Text("MET"));
			row.Missing:SetText(Text("MISSING"));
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
	Controls.Effect:SetText(Lookup(PROJECTS[selected].effect));
	Controls.Effect:ReprocessAnchoring();
	Controls.Details:SetSizeY(effectY + 58 + math.max(48, Controls.Effect:GetSizeY()));
	Controls.DetailScroll:CalculateSize();
end;

local function Draw(state)
	if not state then return; end;
	dirty = false;
	lastPrice = state.projects[selected].price;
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
	local price = item.price and tostring(item.price) or (item.estimate and Text("ESTIMATE", item.estimate) or "—");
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
	Controls.Footer:SetText(Text(item.price and "FOOTER_TEXT" or "FOOTER_ESTIMATE"));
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
	card.titleText = data and Lookup(data.Name) or Text("STATE_UNAVAILABLE");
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
	if not state or Status(state, selected) ~= "READY" or state.projects[selected].price ~= lastPrice then
		-- 价格或资格在查看期间发生变化时先刷新，不能按玩家没看过的报价提交。
		Draw(state);
		return;
	end;
	local def = PROJECTS[selected];
	pending = { player = state.id, index = selected, elapsed = 0 };
	Draw(state);
	local ok, result = pcall(function()
		return UI.RequestPlayerOperation(state.id, PlayerOperations.EXECUTE_SCRIPT, {
			OnStart = "OnPlayerCommandSetObjectState", ccbResearch = def.key,
			playerID = state.id, gold = state.projects[selected].price, probe = def.probe or DEFAULT_PROBE,
		});
	end);
	if not ok or result == false then
		pending = nil;
		Log("立项请求发送失败 " .. def.key .. " " .. tostring(result));
	else
		Log("已发立项请求 " .. def.key .. " gold=" .. tostring(state.projects[selected].price));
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
		.. " gold=" .. tostring(state.projects[selected].price) .. " base=" .. tostring(state.projects[selected].estimate));
end;

-- 仅在可见且有事件或待确认请求时刷新。无须每帧重建列表，隐藏期间的确认在重开时读取。
local elapsed = 0;
local function Update(dt)
	if not visible or not (dirty or pending) then return; end;
	if pending then pending.elapsed = pending.elapsed + dt; end;
	elapsed = elapsed + dt;
	if elapsed < 0.15 then return; end;
	elapsed = 0;
	local player = LocalPlayer();
	local confirmed = player and pending and player:GetProperty(PROJECTS[pending.index].paid) == 1;
	-- 请求已送达但可能被拒绝。超时只重新读取权威状态，不再次发起扣款。
	if pending and not confirmed and pending.elapsed >= FUNDING_TIMEOUT then
		Log("立项请求未被确认，刷新报价 " .. PROJECTS[pending.index].key);
		pending = nil;
		dirty = true;
	end;
	if dirty or confirmed then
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
	Controls.PageTitle:SetText(Text("PANEL_TITLE"));
	Controls.ListTitle:SetText(Text("LIST"));
	Controls.PointsLabel:SetText(Text("POINTS_LABEL"));
	Controls.GoldLabel:SetText(Text("GOLD_LABEL"));
	Controls.ProductionLabel:SetText(Text("PRODUCTION_LABEL"));
	Controls.RequirementsTitle:SetText(Text("REQUIREMENTS"));
	Controls.EffectTitle:SetText(Text("EFFECT_LABEL"));
	Controls.Found:SetText(Text("BTN_FOUND_GENERIC"));
	Controls.Total:SetText(Text("TOTAL", #PROJECTS));
	Controls.Close:RegisterCallback(Mouse.eLClick, Close);
	Controls.Found:RegisterCallback(Mouse.eLClick, Found);
	ContextPtr:SetShutdown(Shutdown);
	Listen(LuaEvents.CCB_ResearchPanel_Toggle, Toggle);
	Listen(LuaEvents.CCB_SatelliteToggle, Close); -- 2026-12-21 共用左上角入口区域，避免两个面板重叠。
	ContextPtr:SetUpdate(Update);
	Listen(Events.UnitGreatPersonActivated, GreatPerson);
	Listen(Events.TurnBegin, TurnBegin);
	Listen(Events.TreasuryChanged, MarkDirty);
	Listen(Events.CivicCompleted, MarkDirty);
	Listen(Events.ResearchCompleted, MarkDirty);
	Listen(Events.CityAddedToMap, MarkDirty);
	Listen(Events.CityProductionCompleted, MarkDirty);
	Listen(Events.CityProjectCompleted, MarkDirty);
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
	Log("UI panel script loaded【v6 · 前沿科学技术研究】cards=" .. tostring(#cards)
		.. " locale=" .. tostring(localeID) .. " text=" .. (stale and "fallback" or "database")
		.. " list=" .. Text("LIST") .. " progress=" .. Text("PROGRESS", 0, 3));
end;

Initialize();
