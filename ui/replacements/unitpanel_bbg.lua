include "UnitPanel_Expansion2"

-- ===========================================================================
-- 2026-12-14：UnitPanel 这个 LuaContext 是"整文件替换、LoadOrder 大者通吃"。
-- MPT（Multiplayer Toolkits）把 UnitPanel 换到了 LoadOrder=200000
--   （InGame/InstantFoundCity/UnitPanel_MPT.lua，"建立城市免确认"），
-- 而 CCB 原为 19999 ⇒ **CCB 这份文件整份都不执行**，此前加的「侦查」按钮自然不出现。
-- 解法：modinfo 里把 CCB 的 UnitPanel LoadOrder 提到 200001 反超。
--
-- ⚠⚠ 血的教训：加载器只认**顶层**的 include 语句，绝不能包在 if / function / pcall 里。
--   我曾把 include 包进一个匿名函数再用 pcall 兜底、失败才走 else 分支，
--   结果一条都不生效，UnitPanel 上下文拿不到任何基础函数，
--   **整个单位面板直接消失**（点单位后没有任何动作按钮、面板不渲染）。
--   ！注意：连注释里都不要写 include 的调用字面量，避免被文本级扫描误抓。
--   所以这里老老实实保持原版那一行，不做链式合并。
--
-- 代价：CCB 现在赢下 UnitPanel，MPT 的「建立城市免确认」不会生效（同一 context 只能有一个赢家）。
-- 若要两者共存，只能由 MPT 侧把 LoadOrder 降到 200001 以下、或改用不抢 context 的实现方式。
-- ===========================================================================

-- Corrects Amani owner only trade route bonuses to show on Trade Select and Trade Overview panels
function TradeUnitView( viewData:table )
	if viewData.IsTradeUnit then
		local hideTradeYields:boolean = true;
		local IsAmaniCase:boolean = false;
		local addAmount = 0;
		local isCityState:boolean = false;
		local has_promo:boolean = false;
		local originPlayer:table = Players[Game.GetLocalPlayer()];
		local originCities:table = originPlayer:GetCities();
		for _, city in originCities:Members() do
			local outgoingRoutes:table = city:GetTrade():GetOutgoingRoutes();
			for i,route in ipairs(outgoingRoutes) do
				if viewData.UnitID == route.TraderUnitID then
					-- Add Origin Yields
					Controls.TradeResourceList:DestroyAllChildren();
					-- get trade route destinationCities
					local destinationPlayer:table = Players[route.DestinationCityPlayer];
					local destinationCities:table = destinationPlayer:GetCities();
					local destinationCity:table = destinationCities:FindID(route.DestinationCityID);
					local gov = destinationCity:GetAllAssignedGovernors();
					if #gov > 0 then
					    playerId = Game.GetLocalPlayer();
					    for i, j in ipairs(gov) do
                            if j:GetOwner() == playerId then
                                -- print('CS Amani Governor belongs to player');
                                -- check its a city state
                                for i, pCityState in ipairs(PlayerManager.GetAliveMinors()) do
		                            if pCityState:GetID() == destinationCity:GetOwner() then
			                            isCityState = true;
			                            break;
		                            end
	                            end
                                -- need this check to make sure its not Ibrahim (Ottoman governor)
                                if j:GetName() == 'LOC_GOVERNOR_THE_AMBASSADOR_NAME' and j:IsEstablished() and isCityState then
                                    -- print('Amani fully established, flag set to add Messenger promo yields.')
                                    IsAmaniCase = true;
                                    -- has_promo = j:HasPromotion(DB.MakeHash('GOVERNOR_PROMOTION_AMBASSADOR_FOREIGN_INVESTOR'));
                                    -- print('Amani Promotion recognised, flag set to add Foreign Investor yields')
                                end
                            end
                        end
                    end
					for j,yieldInfo in pairs(route.OriginYields) do
					    addAmount = 0;
					    if IsAmaniCase and j < 4 then
					    	if j < 3 then
					    	    addAmount = 2;
					    	    -- print('Added Amani Messenger +2 Prod/Food (should appear twice)')
					    	end
					    	--[[if has_promo then
					    	    if j == 3 then
					    		    addAmount = addAmount + 3;
					    		    -- print('Added Amani Foreign Investor +3 Gold')
					    		else
					    		    addAmount = addAmount + 1;
					    		    -- print('Added Amani Foreign Investor +1 Prod/Food (should appear twice)')
					    		end
					    	end --]]
					    end
						if yieldInfo.Amount > 0 or addAmount > 0 then
							local yieldDetails:table = GameInfo.Yields[yieldInfo.YieldIndex];
							AddTradeResourceEntry(yieldDetails, Round(yieldInfo.Amount + addAmount,1));
							hideTradeYields = false;
						end
					end
				end
			end
		end

		Controls.TradeYieldGrid:SetHide(hideTradeYields);
		Controls.TradeUnitContainer:SetHide(false);
	else
		Controls.TradeUnitContainer:SetHide(true);
	end
end
--[[ Commented out as currently unused in modinfo and needed file for amani display
print("Unitpanel Replacement for BBG")
--Hungary Huszar Display Override: 

function GetCombatModifierList(combatantHash:number)
	if (m_combatResults == nil) then
		return;
	end

	local baseStrengthValue = 0;
	local combatantResults = m_combatResults[combatantHash];

	baseStrengthValue = combatantResults[CombatResultParameters.COMBAT_STRENGTH];
	
	local baseStrengthText = baseStrengthValue .. " " .. Locale.Lookup("LOC_COMBAT_PREVIEW_BASE_STRENGTH");
	local interceptorModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_INTERCEPTOR];
	local antiAirModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_ANTI_AIR];
	local healthModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_HEALTH];
	local terrainModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_TERRAIN];
	local opponentModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_OPPONENT];
	local modifierModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_MODIFIER];
	local flankingModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_ASSIST];
	local promotionModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_PROMOTION];
	local defenseModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_DEFENSES];
	local resourceModifierText = combatantResults[CombatResultParameters.PREVIEW_TEXT_RESOURCES];

	local modifierList:table = {};
	local modifierListSize:number = 0;
	if ( baseStrengthText ~= nil) then
		modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, baseStrengthText, "ICON_STRENGTH");
	end
	if (interceptorModifierText ~= nil) then
		for i, item in ipairs(interceptorModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_STATS_INTERCEPTOR");
		end
	end
	if (antiAirModifierText ~= nil) then
		for i, item in ipairs(antiAirModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_STATS_ANTIAIR");
		end
	end
	if (healthModifierText ~= nil) then
		for i, item in ipairs(healthModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_DAMAGE");
		end
	end
	if (terrainModifierText ~= nil) then
		for i, item in ipairs(terrainModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_STATS_TERRAIN");
		end
	end
	if (opponentModifierText ~= nil) then
		for i, item in ipairs(opponentModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_STRENGTH", combatantHash);
		end
	end
	if (modifierModifierText ~= nil) then
		for i, item in ipairs(modifierModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_STRENGTH", combatantHash);
		end
	end
	if (flankingModifierText ~= nil) then
		for i, item in ipairs(flankingModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_POSITION");
		end
	end
	if (promotionModifierText ~= nil) then
		for i, item in ipairs(promotionModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_PROMOTION");
		end
	end
	if (defenseModifierText ~= nil) then
		for i, item in ipairs(defenseModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_DEFENSE");
		end
	end
	if (resourceModifierText ~= nil) then
		for i, item in ipairs(resourceModifierText) do
			modifierList, modifierListSize = AddModifierToList(modifierList, modifierListSize, Locale.Lookup(item), "ICON_RESOURCES");
		end
	end

	return modifierList, modifierListSize;
end

function AddModifierToList(modifierList, modifierListSize, text, icon, combatantHash: number)
	combatantHash = nil or combatantHash
	local modifierEntry:table = {}
	if text ~= Locale.Lookup("LOC_BBG_HUSZAR_DISPLAY_MODIFIER") then
		modifierEntry["text"] = text;
	else
		--print("pass1")
		local combatantResults = m_combatResults[combatantHash]
		local combatantID = combatantResults[CombatResultParameters.ID]
		--print(combatantID)
		local combatantPlayer = Players[combatantID.player]
		--print(combatantPlayer)
		if combatantPlayer~=nil then
			--print("pass2")
			local value = 0
			local suzstring = ""
			local middlestring = "LOC_BBG_HUSZAR_DISPLAY_MODIFIER"
			for i = 0, 60 do
				local pPlayer = Players[i]
				if pPlayer~=nil then
					if not pPlayer:IsMajor() and pPlayer:IsAlive() then
						--print("pass 3")
						if pPlayer:GetInfluence():GetSuzerain()==combatantID.player then
							--print("pass 4")
							value = value + 1
							local civType = PlayerConfigurations[i]:GetCivilizationTypeID()
							--print(civType)
							local suzname = Locale.Lookup(GameInfo.Civilizations[civType].Name)
							if suzstring == "" or suzstring == nil then
								suzstring = suzname
							else
								suzstring = suzstring..", "..suzname
							end
							--print(suzname)
						end
					end
				end
			end
			--print("suzstring", suzstring)
			if suzstring == "" or suzstring == nil then
				--print("Pass No Suz")
				suzstring = Locale.Lookup("LOC_BBG_HUSZAR_NO_CITY_STATE")
			end
			local text = "+"..tostring(2*value).." "..Locale.Lookup("LOC_BBG_HUSZAR_DISPLAY_MODIFIER")..suzstring
			--print("Set text", text)
			modifierEntry["text"] = text
		end
	end
	--print(modifierEntry["text"])
	modifierEntry["icon"] = icon;
	modifierListSize = modifierListSize + 1;
	modifierList[modifierListSize] = modifierEntry;

	return modifierList, modifierListSize;
end

function GetCombatResults ( attacker, locX, locY )

	-- We have to ask Game Core to do an evaluation, is it busy?
	if (UI.IsGameCoreBusy() == true) then
		return;
	end

	if ( attacker == m_attackerUnit and locX == m_locX and locY == m_locY) then
		return;
	end

	m_attackerUnit	= attacker;
	m_locX = locX;
	m_locY = locY;

	if (locX ~= nil and locY ~= nil) then
		local eCombatType = nil;
		if (UI.GetInterfaceMode() == InterfaceModeTypes.RANGE_ATTACK) then
			local pPlayer:table	= Players[Game.GetLocalPlayer()];
			local pUnit = UnitManager.GetUnit(attacker.player, attacker.id);
			local pDistrict:table = pPlayer:GetDistricts():FindID( attacker );
			if (pUnit ~= nil) then
				eCombatType = CombatTypes.RANGED;
				if (pUnit:GetBombardCombat() > pUnit:GetRangedCombat()) then
					eCombatType = CombatTypes.BOMBARD;
				end
			elseif (pDistrict ~= nil) then
				eCombatType = CombatTypes.RANGED;
			end
		end

		local interfaceMode = UI.GetInterfaceMode();
		if( interfaceMode == InterfaceModeTypes.PRIORITY_TARGET ) then
			m_combatResults	= CombatManager.SimulatePriorityAttackInto( attacker, eCombatType, locX, locY );
		else
			m_combatResults	= CombatManager.SimulateAttackInto( attacker, eCombatType, locX, locY );
		end
	end
end
--]]

-- ===========================================================================
--	2026-12-14 CCB 侦察兵火力引导：单位面板新增「侦查」动作
--
--	做法照抄 Firaxis 自己的场景实现（DLC\BlackDeathScenario\UI\Replacements\
--	UnitPanel_BlackDeathScenario.lua）：
--	  · 缓存原版 GetUnitActionsTable → 覆盖它 → 把自定义命令插进动作表
--	  · 点击时不走引擎命令，而是发 UNITCOMMAND_EXECUTE_SCRIPT，带一个自定义事件名
--	  · gameplay 侧用 GameEvents.<事件名>.Add(handler) 接收（见 scripts\bbg_script.lua）
--
--	只有「游骑兵 / 特种部队」且本回合还有行动力时才显示。
--	⚠ 本文件是 <ReplaceUIScript> 替换型脚本：改完必须**完全退出游戏再启动**才生效，
--	  只读档不会重新加载 UI 脚本。
-- ===========================================================================
local CCB_RECON_EVENT_NAME = "CCB_Command_ReconSpot";
-- 用来在 AddActionButton 里认出"这是我们的按钮"（通过 AddActionToTable 的 callbackVoid1 传下去）
local CCB_RECON_TAG = "CCB_RECON_SPOT";
-- 侦查按钮外观：2026-12-14 改为**自绘图标**（放大镜，见 tools\icons\gen_recon_icon.py）
-- 底板不再染色（纯靠图标区分）；如需再加底色，把下面常量填成颜色名即可
--   可用：COLOR_YELLOW / COLOR_PLAYER_LIGHT_YELLOW / COLOR_PLAYER_LIGHT_GREEN / COLOR_GREEN
local CCB_RECON_BUTTON_COLOR = "";

-- 2026-12-14 扩档：散兵也获得「侦查」动作，且**自动覆盖其独特替代单位**（走 UnitReplaces，不硬编码名单）：
--   散兵 UNIT_SKIRMISHER / 印加 瓦拉卡 UNIT_INCA_WARAKAQ  → R3 档
--   游骑兵 UNIT_RANGER / 苏格兰高地兵 UNIT_SCOTTISH_HIGHLANDER → R3 档
--   特种部队 UNIT_SPEC_OPS → R4 档
-- （R3/R4 只是档位标签；+2/+3 与半径在 scripts\bbg_script.lua 里决定，两边用同一套判定）
local CCB_RECON_TIER_BY_BASE = {
	UNIT_SKIRMISHER = "R3",
	UNIT_RANGER     = "R3",
	UNIT_SPEC_OPS   = "R4",
};
local CCB_RECON_SPOTTERS = nil;	-- 懒加载的 { [UnitType] = true }

local function CCB_BuildSpotterSet()
	local tSet = {};
	for sBase in pairs(CCB_RECON_TIER_BY_BASE) do
		tSet[sBase] = true;
	end
	pcall(function()
		for row in GameInfo.UnitReplaces() do
			if CCB_RECON_TIER_BY_BASE[row.ReplacesUnitType] ~= nil then
				tSet[row.CivUniqueUnitType] = true;
			end
		end
	end);
	return tSet;
end

local function CCB_IsReconSpotter(pUnit)
	if pUnit == nil then
		return false;
	end
	local pUnitInfo = GameInfo.Units[pUnit:GetType()];
	if pUnitInfo == nil then
		return false;
	end
	if CCB_RECON_SPOTTERS == nil then
		CCB_RECON_SPOTTERS = CCB_BuildSpotterSet();
	end
	return CCB_RECON_SPOTTERS[pUnitInfo.UnitType] == true;
end

local function CCB_AddReconSpotAction(tActions, pUnit)
	if tActions == nil or pUnit == nil then
		return;
	end
	if not CCB_IsReconSpotter(pUnit) then
		return;
	end
	-- 没行动力时不显示（与本动作"执行即结束回合"的语义一致）
	if pUnit:GetMovesRemaining() <= 0 then
		return;
	end

	local kCommand = {
		CategoryInUI = "INPLACE",	-- 与「驻扎 / 警戒」同一排
		-- 图标：CCB 自绘的放大镜（data\icons\CCB_UnitCommand_ReconSpot@*.dds，
		-- 由 tools\icons\gen_recon_icon.py 生成，注册在 data\new_bbg_icons.xml 的 ICON_ATLAS_CCB_RECONSPOT）
		Icon = "ICON_CCB_UNITCOMMAND_RECONSPOT",
	};

	local sToolTip = Locale.Lookup("LOC_CCB_UNITCOMMAND_RECONSPOT_NAME")
		.. "[NEWLINE][NEWLINE]" .. Locale.Lookup("LOC_CCB_UNITCOMMAND_RECONSPOT_DESC");

	local pCallback = function()
		local pSelectedUnit = UI.GetHeadSelectedUnit();
		if pSelectedUnit == nil or not CCB_IsReconSpotter(pSelectedUnit) then
			return;
		end
		local tParameters = {};
		tParameters[UnitCommandTypes.PARAM_NAME] = CCB_RECON_EVENT_NAME;
		UnitManager.RequestCommand(pSelectedUnit, UnitCommandTypes.EXECUTE_SCRIPT, tParameters);
	end

	AddActionToTable(tActions, kCommand, false, sToolTip, UnitCommandTypes.EXECUTE_SCRIPT, pCallback, CCB_RECON_TAG);
end

-- 2026-12-14：给「侦查」按钮的底板换成绿色（默认动作用的是偏蓝的 UnitPanel_ActionButton 底板）
-- 做法：包一层 AddActionButton，渲染完后如果发现是我们那条（靠 CallbackVoid1 标记认出来），
--       就对按钮控件 SetColor 染色。整个染色失败也不影响按钮功能。
if AddActionButton ~= nil then
	local BASE_CCB_AddActionButton = AddActionButton;
	function AddActionButton(instance, action)
		BASE_CCB_AddActionButton(instance, action);
		if action ~= nil and action.CallbackVoid1 == CCB_RECON_TAG
			and CCB_RECON_BUTTON_COLOR ~= nil and CCB_RECON_BUTTON_COLOR ~= "" then
			pcall(function()
				local kColor = UI.GetColorValue(CCB_RECON_BUTTON_COLOR);
				if kColor ~= nil and instance.UnitActionButton ~= nil then
					instance.UnitActionButton:SetColor(kColor);
				end
			end);
		end
	end
else
	print("[CCB] recon-spot: AddActionButton is nil, button tint skipped");
end

-- 2026-12-21 P32。界面只预检，命令由 gameplay 复核完工资格、行动力和蓄力状态。
local function CCB_CanChargeGdr(unit)
	if not unit or unit:GetOwner() ~= Game.GetLocalPlayer() then return false end
	local robot = GameInfo.Units["UNIT_GIANT_DEATH_ROBOT"]
	if not robot or unit:GetUnitType() ~= robot.Index or unit:GetMovesRemaining() < 3 then return false end
	if unit:GetProperty("CCB_GDR_CHARGED") == 1 then return false end
	local player = Players[unit:GetOwner()]
	local project = GameInfo.Projects["PROJECT_CCB_PARTICLE_CANNON"]
	if not project or not player or player:GetProperty("CCB_PARTICLE_CANNON_PAID") ~= 1 then return false end
	return (player:GetStats():GetNumProjectsAdvanced(project.Index) or 0) > 0
end

local function CCB_AddGdrChargeAction(actions, unit)
	if not actions or not CCB_CanChargeGdr(unit) then return end
	local owner, id = unit:GetOwner(), unit:GetID()
	local function charge()
		local selected = UI.GetHeadSelectedUnit()
		if selected and selected:GetID() == id and selected:GetOwner() == owner and CCB_CanChargeGdr(selected) then
			UnitManager.RequestCommand(selected, UnitCommandTypes.EXECUTE_SCRIPT,
				{ [UnitCommandTypes.PARAM_NAME] = "CCB_Command_GdrCharge" })
		end
	end
	local tip = Locale.Lookup("LOC_CCB_UNITCOMMAND_GDRCHARGE_NAME")
		.. "[NEWLINE][NEWLINE]" .. Locale.Lookup("LOC_CCB_UNITCOMMAND_GDRCHARGE_DESC")
	AddActionToTable(actions, { CategoryInUI = "INPLACE", Icon = "ICON_CCB_UNITCOMMAND_GDRCHARGE" },
		false, tip, UnitCommandTypes.EXECUTE_SCRIPT, charge, "CCB_GDR_CHARGE")
end

if GetUnitActionsTable ~= nil then
	local BASE_CCB_GetUnitActionsTable = GetUnitActionsTable;
	function GetUnitActionsTable(pUnit)
		local tActions = BASE_CCB_GetUnitActionsTable(pUnit);
		-- 用 pcall 兜住：万一这里出错，也不能连累整个动作表（否则整个单位面板会失去所有按钮）
		local chargeOK, chargeError = pcall(CCB_AddGdrChargeAction, tActions, pUnit);
		if not chargeOK then print("[CCB-GDRUI] 蓄力动作失败", chargeError); end
		local bOk = pcall(CCB_AddReconSpotAction, tActions, pUnit);
		if not bOk then
			print("[CCB] recon-spot action add failed");
		end
		return tActions;
	end
	print("[CCB] recon-spot UnitPanel hook loaded");
else
	print("[CCB] recon-spot hook skipped: GetUnitActionsTable is nil");
end

-- ===========================================================================
-- 2026-12-14 建立城市免确认（CCB 自带实现）
--
-- 背景：CCB 把 UnitPanel 这个 LuaContext 提到 LoadOrder 200001 之后，MPT
--   （Multiplayer Toolkits）的同名替换（200000）就不再执行，它的「建立城市免确认」也就失效。
--   这里按工程既有做法（§21 对 MPT 的建造次数徽标那样）**自带实现一份**，不依赖 MPT。
--
-- 原版 OnUnitActionClicked_FoundCity(kResults) 会在 kResults 非空时弹
--   FoundCityAt 确认框（含「将移除地貌」提示）；这里去掉弹窗，直接坐城。
--   回调是用**全局函数名**在点击时解析的，所以在 include 完成后重定义即可生效。
--
-- ⚠ m_HexColoringWaterAvail 在原版 UnitPanel.lua L95 是 local（跨 include 不可见），
--   直接引用会得到 nil → 坐城后"可坐城水域"高亮层不关闭。这里按原版同名引擎参数自建
--   （原版拼写 "Availablity" 是引擎字符串如此，不能改）。
-- ===========================================================================
local CCB_HexColoringWaterAvail = UILens.CreateLensLayerHash("Hex_Coloring_Water_Availablity");

function OnUnitActionClicked_FoundCity(kResults)
	if (g_isOkayToProcess) then
		local pSelectedUnit = UI.GetHeadSelectedUnit();
		if (pSelectedUnit ~= nil) then
			-- 免确认：直接请求坐城（原版的 PopupDialogInGame:new("FoundCityAt") 分支已移除）
			UnitManager.RequestOperation(pSelectedUnit, UnitOperationTypes.FOUND_CITY);
		end
	end
	if CCB_HexColoringWaterAvail ~= nil and UILens.IsLayerOn(CCB_HexColoringWaterAvail) then
		UILens.ToggleLayerOff(CCB_HexColoringWaterAvail);
	end
	UILens.SetActive("Default");
end
print("[CCB] instant found city hook loaded");