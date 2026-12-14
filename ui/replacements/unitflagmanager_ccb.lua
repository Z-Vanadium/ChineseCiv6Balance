--==============================================================================================
-- CCB：单位旗帜管理（UnitFlagManager）覆盖
--   2026-10-14 建立（旗帜样式兜底）；2026-10-15 补「次数徽标」+「多单位错位」
--
-- 【为什么需要】原版 UnitFlagManager.lua 有两处对 FormationClass 的**硬编码 5 类**判断：
--   ① CreateUnitFlag()          —— 决定旗帜**样式**（LAND_COMBAT/AIR→军事旗；NAVAL→海军旗；
--                                  SUPPORT→支援旗；CIVILIAN→平民旗），**没有 else** →
--                                  任何未列出的类别**完全不创建旗帜**，单位在地图上等于没有图标、难以点选。
--   ② UpdateIconStack()         —— 多单位同格时的**旗帜错位**：未知类别落到 else → 偏移 (0,0)
--                                  = 格子正中，会被城市横幅 / 其它单位的旗帜压住 → 看起来像「旗标不见了」。
--   本 MOD 给军事工程师新开了队形类别 FORMATION_CLASS_CCB_MILITARY_ENGINEER
--   （sql/Base/CCB_ReinforcedFort.sql ⑥，目的是让它能与观测气球/补给车队/无人机同格）→ 两处都必须兜底。
--   （原版第 3 处硬编码在 ProductionPanel.lua PopulateUnits 的建造列表旗帜贴图，仅影响列表里的小旗样式。）
--
-- 【次数徽标】原版**不显示**建造次数（工人/工兵旗上看不到「还剩几次」，全库只有 MPT 的 BCT 模块用
--   UnitFlag.UpdatePromotions + Events.UnitChargesChanged 实现）。而 MPT 的 BCT 与本文件覆盖**同一个
--   LuaContext（UnitFlagManager）→ 只能有一个生效**（CCB LoadOrder 19999 > MPT 4000，CCB 胜）
--   → 装了 MPT 反而会丢掉 BCT 的次数显示。所以这里**自己实现一份**：不依赖 MPT，也不怕谁顶掉谁。
--
-- 【写法】include 原版文件拿到全部代码与事件注册，然后**只覆盖需要改的函数**
--   （这些都是全局函数；其它函数/事件回调在调用时才查全局名 → 覆盖有效）。
--   与工程内既有 ui/replacements/unitpanel_bbg.lua（include "UnitPanel_Expansion2" 后覆盖函数）同构。
-- ⚠ 覆盖函数里不能用原版的**文件级 local**（m_UnitFlagInstances / m_*InstanceManager），
--   所以「是否已有旗帜」改用原版提供的全局函数 GetUnitFlag()。
--   （m_FlagOffsets / m_LinkOffsets 原版就没写 local → 是全局表，可以直接用。）
-- ⚠ 覆盖 Subscribe/Unsubscribe **有效**：原版 Initialize() 只把 OnInit 注册给 ContextPtr，
--   而 OnInit 内部是**按名字**调用 Subscribe() 的 → 运行时取到我们这份。
--   **绝不能**在这里再调一次 Initialize()（会二次注册；原版是在自己文件末尾调的）。
--==============================================================================================

include "UnitFlagManager";

--==============================================================================================
-- ① 旗帜**样式**：新队形类别按「支援」画旗 + 补 else 兜底（原版这里没有 else → 会完全没有旗帜）
--==============================================================================================
function CreateUnitFlag( playerID: number, unitID : number, unitX : number, unitY : number )
	-- 已经有旗帜就直接返回（原版用文件级 local 表判断，这里改用全局函数）
	if (GetUnitFlag( playerID, unitID ) ~= nil) then
		return;
	end

	local pPlayer	:table = Players[playerID];
	local pUnit		:table = pPlayer:GetUnits():FindID(unitID);
	if pUnit ~= nil and pUnit:GetUnitType() ~= -1 then
		local formationClassType = GameInfo.Units[pUnit:GetUnitType()].FormationClass;
		if		(formationClassType == "FORMATION_CLASS_LAND_COMBAT" or formationClassType == "FORMATION_CLASS_AIR") then
			UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_MILITARY );
		elseif	(formationClassType == "FORMATION_CLASS_NAVAL") then
			UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_NAVAL );
		elseif	(formationClassType == "FORMATION_CLASS_CCB_MILITARY_ENGINEER" or formationClassType == "FORMATION_CLASS_SUPPORT") then
			-- ★ CCB 新增：军事工程师的队形类别按"支援"样式显示（它本来就是支援单位，只是堆叠格位不同）
			UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_SUPPORT );
		elseif	(formationClassType == "FORMATION_CLASS_CIVILIAN") then
			if	(GameInfo.Units[pUnit:GetUnitType()].MakeTradeRoute) then
				UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_TRADE );
			elseif (pUnit:GetReligiousStrength() > 0) then
				UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_RELIGION );
			else
				UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_CIVILIAN );
			end
		else
			-- ★ CCB 兜底：未知队形类别也给一面支援旗（原版这里没有 else → 会完全没有旗帜）
			UnitFlag:new( playerID, unitID, FLAGTYPE_UNIT, FLAGSTYLE_SUPPORT );
		end
	end
end

--==============================================================================================
-- ② 多单位同格时的**旗帜错位**：把新队形类别并入 CIVILIAN/SUPPORT 分支
--    整段**逐字取自原版** UnitFlagManager.lua L1250-1401，只有 ★★ 标记的 4 处是 CCB 改动
--    （1.7 时代工兵的类别还是 FORMATION_CLASS_SUPPORT，走的就是这条分支 → 本次等于恢复旧表现）
--==============================================================================================
function UpdateIconStack( plotX:number, plotY:number )
	local unitList:table = Units.GetUnitsInPlotLayerID( plotX, plotY, MapLayers.ANY );
	if unitList ~= nil then
		-- If a unit is going to die it shouldn't be counted 
		
		local numUnits:number = table.count(unitList);
		for i, pUnit in ipairs(unitList) do
			if pUnit:IsDelayedDeath() then
				numUnits = numUnits - 1; 
			elseif ShouldHideFlag(pUnit) then
				-- Don't count unit flags which will be hidden
				numUnits = numUnits - 1; 
			end
		end
		local multiSpacingX		:number = 32;
		local landCombatOffsetX	:number = 0;
		local civilianOffsetX	:number = 0;
		local formationIndex	:number = 0;
		local bHideLink			:boolean= false;
		local DuoFlag			:table;

		for _, pUnit in ipairs(unitList) do
			-- Cache commonly used values (optimization)
			local unitID:number = pUnit:GetID();
			local unitOwner:number = pUnit:GetOwner();
			local flag = GetUnitFlag( unitOwner, unitID );
			
			if ( flag ~= nil and flag.m_eVisibility == RevealedState.VISIBLE ) then
				local unitInfo:table = GameInfo.Units[pUnit:GetUnitType()];

				-- Check if we should hide this units flag
				flag.m_Instance.FlagRoot:SetHide(ShouldHideFlag(pUnit));

				-- If there's more than one unit in the hex, offset their flags so they don't overlap
				local formationClassString:string = unitInfo.FormationClass;
				local iFormationCount:number = pUnit:GetFormationUnitCount();
				if(iFormationCount > 1 or numUnits > 1) then
					if ( iFormationCount < 2 ) then					
						if (formationClassString == "FORMATION_CLASS_LAND_COMBAT") then
							flag.m_Instance.FlagRoot:SetOffsetVal(landCombatOffsetX + m_FlagOffsets[1][1], m_FlagOffsets[1][2] );
							landCombatOffsetX = landCombatOffsetX - multiSpacingX;
						-- ★★ CCB：新队形类别并入 CIVILIAN/SUPPORT 分支（它的堆叠格位与支援类不冲突，显示上就该按支援排位）
						elseif	(formationClassString == "FORMATION_CLASS_CIVILIAN" or formationClassString == "FORMATION_CLASS_SUPPORT" or formationClassString == "FORMATION_CLASS_CCB_MILITARY_ENGINEER") then
							flag.m_Instance.FlagRoot:SetOffsetVal(civilianOffsetX + m_FlagOffsets[2][1], m_FlagOffsets[2][2]);
							civilianOffsetX = civilianOffsetX + multiSpacingX;
						elseif	(formationClassString == "FORMATION_CLASS_NAVAL") then
							flag.m_Instance.FlagRoot:SetOffsetVal(m_FlagOffsets[3][1], m_FlagOffsets[3][2]);
						elseif	(formationClassString == "FORMATION_CLASS_AIR") then
							flag.m_Instance.FlagRoot:SetOffsetVal(m_FlagOffsets[3][1], m_FlagOffsets[3][2] * -1 );
						else -- ★★ CCB：未知队形类别也按「支援」排位（与 CreateUnitFlag 的 else 兜底口径一致）。
							--    原版这里是 (0,0) = 格子正中，多单位同格时会被城市横幅/其它旗帜整个压住
							flag.m_Instance.FlagRoot:SetOffsetVal(civilianOffsetX + m_FlagOffsets[2][1], m_FlagOffsets[2][2]);
							civilianOffsetX = civilianOffsetX + multiSpacingX;
						end

						flag.m_Instance.Formation2:SetHide(true);
						flag.m_Instance.Formation3:SetHide(true);
					else 
						if(formationClassString == "FORMATION_CLASS_CIVILIAN" or formationClassString == "FORMATION_CLASS_SUPPORT" or formationClassString == "FORMATION_CLASS_CCB_MILITARY_ENGINEER") then
							civilianOffsetX = civilianOffsetX + multiSpacingX;
						end
						if (iFormationCount < 3) then
							flag.m_Instance.Formation2:SetHide(true);
							flag.m_Instance.Formation3:SetHide(true);
							if formationClassString ~= "FORMATION_CLASS_LAND_COMBAT" then
								-- Only show formation links on the last flag
								if DuoFlag then
									DuoFlag.m_Instance.Formation2:SetHide(true);

									-- If the flags share the same parent, ensure the flag with the formation control renders below the DuoFlag
									local flagParent = flag.m_Instance.Anchor:GetParent();
									if flagParent == DuoFlag.m_Instance.Anchor:GetParent() then
										flagParent:AddChildAtIndex(flag.m_Instance.Anchor, 0);
									end
								end
								DuoFlag = flag;
								--Check if any unit in the formation has a hidden flag.
								for i, pUnit in ipairs(unitList) do
									local unitID	:number = pUnit:GetID();
									local unitOwner	:number = pUnit:GetOwner();
									local flag		:table  = GetUnitFlag( unitOwner, unitID );
									if flag ~= nil and flag.m_eVisibility == RevealedState.HIDDEN then
										bHideLink = true;
									end
								end
								--Hide the formation link if not local player and cloaking is active.
								flag.m_Instance.Formation2:SetHide(bHideLink and unitOwner ~= Game.GetLocalPlayer());
								flag.m_Instance.Formation2:SetOffsetVal(m_LinkOffsets[1][1], m_LinkOffsets[1][2]);
								flag.m_Instance.Formation2:SetSizeX(64);
							end	
							
						else
							flag.m_Instance.Formation2:SetHide(true);
							flag.m_Instance.Formation3:SetHide(true);
							if formationClassString == "FORMATION_CLASS_CIVILIAN" or formationClassString == "FORMATION_CLASS_SUPPORT" or formationClassString == "FORMATION_CLASS_CCB_MILITARY_ENGINEER" then
								-- Ensure the flag with Formation3 set to visible renders below the other flags
								local flagParent = flag.m_Instance.Anchor:GetParent();
								flagParent:AddChildAtIndex(flag.m_Instance.Anchor, 0);
								--Check if any unit in the formation has a hidden flag.
								for i, pUnit in ipairs(unitList) do
									local unitID	:number = pUnit:GetID();
									local unitOwner	:number = pUnit:GetOwner();
									local flag		:table  = GetUnitFlag( unitOwner, unitID );
									if flag ~= nil and flag.m_eVisibility == RevealedState.HIDDEN then
										bHideLink = true;
									end
								end
								--Hide the formation link if not local player and a unit in the formation has a hidden flag.
								flag.m_Instance.Formation3:SetHide(bHideLink and unitOwner ~= Game.GetLocalPlayer());
								flag.m_Instance.Formation3:SetOffsetVal(m_LinkOffsets[2][1], m_LinkOffsets[2][2]);
								flag.m_Instance.Formation3:SetSizeX(100);
								flag.m_Instance.Formation3:SetSizeY(80);
							end	
							
						end
						
						formationIndex = formationIndex + 1;
						flag.m_Instance.FlagRoot:SetOffsetVal(m_FlagOffsets[formationIndex][1], m_FlagOffsets[formationIndex][2] );
						--No offset if a unit in the formation has a hidden flag
						if (bHideLink and unitOwner ~= Game.GetLocalPlayer()) then 
							flag.m_Instance.FlagRoot:SetOffsetX(0);
							flag.m_Instance.FlagRoot:SetOffsetY(0);
						end
					end
				
				else
					-- If there is not more than one unit remove the offset and hide the formation indicator
					flag.m_Instance.FlagRoot:SetOffsetX(0);
					flag.m_Instance.FlagRoot:SetOffsetY(0);		
					flag.m_Instance.Formation2:SetHide(true);
					flag.m_Instance.Formation3:SetHide(true);
				end

				-- Avoid name changing (per frame) as there are lots of small string allocations that will occur.
				-- The only time the name would change is if the military formation has changed.
				local militaryFormation:number = pUnit:GetMilitaryFormation();
				if flag.m_cacheMilitaryFormation ~= militaryFormation then
					if militaryFormation == MilitaryFormationTypes.CORPS_FORMATION then
						flag.m_Instance.CorpsMarker:SetHide(false);
						flag.m_Instance.ArmyMarker:SetHide(true);
					elseif militaryFormation == MilitaryFormationTypes.ARMY_FORMATION then
						flag.m_Instance.CorpsMarker:SetHide(true);
						flag.m_Instance.ArmyMarker:SetHide(false);
					else
						flag.m_Instance.CorpsMarker:SetHide(true);
						flag.m_Instance.ArmyMarker:SetHide(true);
					end
					flag.m_cacheMilitaryFormation = militaryFormation;
					flag:UpdateName();
				end

			end
		end
	end
end


--==============================================================================================
-- ③ 建造次数徽标（= MPT/BCT「建造者次数」的功能，自带一份，不依赖 MPT）
--    实现要点：
--      · 只在徽标槽**没有晋升数字可显示**时抢用它（工人/工兵本来就不会有晋升；罗马军团、毛利托阿
--        这类「有次数但也有晋升」的单位仍按原版显示晋升数，不被本改动影响）
--      · 被征召的单位优先显示征召剩余回合（与原版一致，交给原版处理）
--      · 次数归零时**隐藏**徽标（MPT 版是 >0 才写、0 时直接 return，会留下上一次的数字）
--      · Events.UnitChargesChanged 负责「用掉一次」后立刻刷新
--==============================================================================================
local BASE_UpdatePromotions = UnitFlag.UpdatePromotions;
local BASE_Subscribe = Subscribe;
local BASE_Unsubscribe = Unsubscribe;

function CCB_OnUnitChargesChanged( playerID: number, unitID : number )
	local flagInstance = GetUnitFlag( playerID, unitID );
	if (flagInstance ~= nil) then
		flagInstance:UpdatePromotions();
	end
end

function UnitFlag.UpdatePromotions( self )
	local pUnit : table = self:GetUnit();
	if (pUnit ~= nil) then
		local kUnitInfo : table = GameInfo.Units[ pUnit:GetUnitType() ];
		-- ★ CCB：有建造次数（工人 3 / 工兵 / 军团 / 托阿 / 葡萄牙卡拉维尔 …）且未被征召
		if (kUnitInfo ~= nil and kUnitInfo.BuildCharges ~= nil and kUnitInfo.BuildCharges > 0
				and GetLevyTurnsRemaining( pUnit ) < 0) then
			local unitExperience : table = pUnit:GetExperience();
			local tPromotions : table = nil;
			if (unitExperience ~= nil) then
				tPromotions = unitExperience:GetPromotions();
			end
			if (tPromotions == nil or #tPromotions == 0) then
				local iCharges : number = pUnit:GetBuildCharges();
				if (iCharges ~= nil and iCharges > 0) then
					self.m_Instance.UnitNumPromotions:SetText( iCharges );
					self.m_Instance.Promotion_Flag:SetHide( false );
				else
					self.m_Instance.Promotion_Flag:SetHide( true );
				end
				return;
			end
		end
	end
	BASE_UpdatePromotions( self );
end

function Subscribe()
	BASE_Subscribe();
	if (Events.UnitChargesChanged ~= nil) then
		Events.UnitChargesChanged.Add( CCB_OnUnitChargesChanged );
	end
end

function Unsubscribe()
	BASE_Unsubscribe();
	if (Events.UnitChargesChanged ~= nil) then
		Events.UnitChargesChanged.Remove( CCB_OnUnitChargesChanged );
	end
end

--##############################################################################################
--# 以下为「核打击视角」功能，临时内联于此以便必定加载。
--# 之所以内联：Civ6 的 include 对 mod 自有文件会「假成功」（返回成功但顶层代码不执行），
--# 只有本上下文（ReplaceUIScript）自身的文件与引擎自带文件才真正执行。
--# 发布 1.9 正式版前，本段整体删除即可。
--##############################################################################################
-- 核打击视角（Nuke Strike Lens）—— v0.23
-- ===========================================================================
-- 覆盖两种核打击入口：
--   · InterfaceModeTypes.WMD_STRIKE  —— 单位投放（轰炸机 / 核潜艇 / 导弹巡洋舰）
--   · InterfaceModeTypes.ICBM_STRIKE —— 发射井/城市投放（原版走 CityCommandTypes.WMD_STRIKE）
--
-- 需求（2026-12-14 用户确认）：**只标"一定会被拦截"的格子**。
--   · 没有防空情报 / 没有防空单位  → 什么都不画，原版滤镜完全保持原样
--   · 有确定拦截格               → 用原版自己的"目标瞄准框"逐格标出
--
-- 判定规则（引擎权威参数）：
--   COMBAT_BOMBARD_VS_UNIT_STRENGTH_MODIFIER = 17，MARGIN = 13，
--   即 防守力 − 进攻力 > 13 → 一定被拦截。
--   同阵营多个防空单位各 +5（COMBAT_ANTI_AIR_SUPPORT_BONUS_MODIFIER）。
--
-- 关键实现事实（全部实测）：
--   ① 视野判定必须用 PlayersVisibility[localPlayer]:IsVisible(x,y)；
--      plot:IsVisible() 几乎恒为 false。
--   ② 标注用 UILens.FocusHex("Attack_Range", plotId)（原版悬停目标的瞄准框），
--      与射程红圈（Hex_Coloring_Attack）、弹道箭头互不干扰；
--      退出时 UILens.UnFocusHex 逐格撤除。我们**不写入任何着色图层**。
--   ③ UILens.CreateLensLayerHash 只能在**文件载入时**调用；运行时时调会让引擎
--      随后崩溃（EXCEPTION_ACCESS_VIOLATION，读地址 0x1）。见 v0.13/v0.15/v0.16。
--   ④ 本上下文没有 UI.GetInterfaceMode（调用抛 "function expected instead of nil"），
--      当前模式只能由 Events.InterfaceModeChanged 的参数自己记。
--   ⑤ 本机 UI 上下文里 _G 为 nil，只能用普通全局变量做幂等标记。
--   ⑥ 任何 UILens 动作都要等原版把射程圈画完（约 1 秒）再做，否则崩。
-- ===========================================================================

local TAG = "[CCB-NukeLens]"

-- 幂等保护（普通全局；Civ6 UI 上下文里 _G 为 nil）
if CCB_NUKE_LENS_LOADED then
	return
end
CCB_NUKE_LENS_LOADED = true

-- ---------------------------------------------------------------- 配置
local MARGIN = 13
local SUPPORT_BONUS = 5

-- 标注用图层：原版"目标瞄准框"所在层（WorldInput.lua:95）
--   g_AttackRange = UILens.CreateLensLayerHash("Attack_Range")
--   UILens.FocusHex(g_AttackRange, plotID)   ← 原版鼠标悬停可打击目标时打的那个瞄准框
-- 它和射程红圈（Hex_Coloring_Attack）是两层，所以我们**完全不碰红圈和弹道箭头**，
-- 只在这层上逐格加/减瞄准标记。
local FOCUS_LAYER_NAME = "Attack_Range"

-- 标注总开关
local ENABLE_MARK = true

-- 视角总开关：false = 完全不注册任何事件、不调用任何 UILens API。
local CCB_NUKE_LENS_ENABLED = true

-- 选中城市时是否重算（暂不开，见下方说明）
local ENABLE_CITY_HOOK = false

local MODE_UNIT = (InterfaceModeTypes and InterfaceModeTypes.WMD_STRIKE) or nil
local MODE_ICBM = (InterfaceModeTypes and InterfaceModeTypes.ICBM_STRIKE) or nil

-- 当前接口模式：本上下文没有 UI.GetInterfaceMode，只能自己记
local m_curMode = nil

-- 待执行的重算（由每帧回调消费，见 OnUpdateLens）
local m_pendingRebuild = nil
local m_pendingKind = 0        -- 0=无 1=涂色 2=清理（见 PENDING_* 常量）
local m_pendingFrames = 0
local m_pendingElapsed = 0.0

-- 延迟时长：进入核打击视野时，原版会在同一图层（Hex_Coloring_Attack）画射程红圈
-- 和弹道箭头。实测只要我们在那一两帧内碰这个图层，引擎随后就崩（读地址 0x1）。
-- 因此等原版画完、稳定下来之后再追加颜色。
local REBUILD_DELAY_SECONDS = 1.0
local REBUILD_DELAY_MAX_FRAMES = 90

-- ---------------------------------------------------------------- 小工具
local function Log(msg)
	print(TAG .. " " .. tostring(msg))
end

local function Logf(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	print(TAG .. " " .. (ok and s or tostring(fmt)))
end

local function Try(fn, ...)
	local ok, a, b = pcall(fn, ...)
	if ok then
		return true, a, b
	end
	return false, tostring(a)
end

local function LocalPlayer()
	local id = Game.GetLocalPlayer()
	if id == nil or id < 0 then
		return nil, -1
	end
	return Players[id], id
end

-- ---------------------------------------------------------------- 图层哈希（载入时建立）
-- ⚠ 关键：`UILens.CreateLensLayerHash` **绝不能**在运行时（事件回调 / 每帧回调）里调用。
--   实测（v0.13 / v0.15 / v0.16）：那时调用返回值正常，但引擎随后访问违例崩溃
--   （EXCEPTION_ACCESS_VIOLATION，读地址 0x1），日志停在返回值那一行之后。
--   原版的做法是**在文件载入那一刻**就建好哈希，运行时只用这个数字：
--     · Base/Assets/UI/WorldInput.lua:96   g_HexColoringAttack = UILens.CreateLensLayerHash("Hex_Coloring_Attack")
--     · Base/Assets/UI/UnitPanel.lua:93-96  同样在文件顶层建好若干图层哈希
--   本段就照抄这个做法。
local m_layerFocus = nil
do
	local ok, layer = pcall(UILens.CreateLensLayerHash, FOCUS_LAYER_NAME)
	if ok and layer ~= nil then
		m_layerFocus = layer
		Logf("标注图层哈希已在载入时建立：%s -> %s", FOCUS_LAYER_NAME, tostring(layer))
	else
		Logf("警告：载入时建立标注图层哈希失败（%s）", tostring(layer))
	end
end

-- ---------------------------------------------------------------- 视野
local m_visibility = nil

local function PlayerVisibility()
	if m_visibility ~= nil then
		return m_visibility
	end
	local id = Game.GetLocalPlayer()
	local ok, vis = pcall(function() return PlayersVisibility[id] end)
	if ok and vis ~= nil then
		m_visibility = vis
		return m_visibility
	end
	Logf("警告：取不到 PlayersVisibility[%s]", tostring(id))
	return nil
end

local function IsPlotVisible(plot)
	local vis = PlayerVisibility()
	if vis == nil then
		return false
	end
	local okX, x = pcall(function() return plot:GetX() end)
	local okY, y = pcall(function() return plot:GetY() end)
	if not (okX and okY) then
		return false
	end
	local ok, v = pcall(function() return vis:IsVisible(x, y) end)
	return (ok and v) or false
end

-- ---------------------------------------------------------------- 标注状态
local m_markedPlots = {}          -- 我们打过瞄准框的格子（退出时逐个撤掉）
local m_entryMarked = false       -- 本次进入视野是否已经算过

local function ClearLens()
	m_markedPlots = {}
	m_entryMarked = false
end

-- ---------------------------------------------------------------- 清理
-- 退出核打击视野时，把我们打过的瞄准框逐格撤掉（UILens.UnFocusHex）。
-- 原版自己的红圈/弹道箭头由原版自己清理，我们不碰。
local function CleanMarks()
	if #m_markedPlots == 0 then
		m_entryMarked = false
		return
	end
	local n, nOk = #m_markedPlots, 0
	if m_layerFocus ~= nil then
		for _, plotId in ipairs(m_markedPlots) do
			local ok = Try(function() UILens.UnFocusHex(m_layerFocus, plotId) end)
			if ok then
				nOk = nOk + 1
			end
		end
	end
	Logf("清理完成：撤掉瞄准框 %d / %d 格", nOk, n)
	m_markedPlots = {}
	m_entryMarked = false
end

-- ---------------------------------------------------------------- 邻居
local function Neighbor1(plot)
	local list = {}
	if plot == nil then
		return list
	end
	local okX, x = pcall(function() return plot:GetX() end)
	local okY, y = pcall(function() return plot:GetY() end)
	if not (okX and okY) then
		return list
	end
	table.insert(list, plot)
	for dx = -1, 1 do
		for dy = -1, 1 do
			if not (dx == 0 and dy == 0) then
				local ok, p = pcall(function() return Map.GetPlotXY(x, y, dx, dy, 1) end)
				if ok and p ~= nil then
					local dup = false
					for _, q in ipairs(list) do
						if q:GetIndex() == p:GetIndex() then
							dup = true
							break
						end
					end
					if not dup then
						table.insert(list, p)
					end
				end
			end
		end
	end
	return list
end

-- ---------------------------------------------------------------- 单位取数
local function UnitsInPlot(plot)
	local list = {}
	local ok, us = pcall(function() return Units.GetUnitsInPlot(plot) end)
	if ok and type(us) == "table" then
		for _, u in ipairs(us) do
			table.insert(list, u)
		end
		return list
	end
	local okOne, one = pcall(function() return plot:GetUnit() end)
	if okOne and one ~= nil then
		table.insert(list, one)
	end
	return list
end

local function UnitInfo(unit)
	local info = { aa = 0, combat = 0, ranged = 0, owner = -1, domain = nil, class = nil, row = nil, ok = false }
	local okType, uType = pcall(function() return unit:GetUnitType() end)
	if okType then
		local okRow, r = pcall(function() return GameInfo.Units[uType] end)
		info.row = okRow and r or nil
	end
	local okAA, aa = pcall(function() return unit:GetAntiAirCombat() end)
	local okC, c = pcall(function() return unit:GetCombat() end)
	local okR, r2 = pcall(function() return unit:GetRangedCombat() end)
	local okO, o = pcall(function() return unit:GetOwner() end)
	info.aa = (okAA and aa) or 0
	info.combat = (okC and c) or 0
	info.ranged = (okR and r2) or 0
	info.owner = (okO and o) or -1
	info.domain = info.row and info.row.Domain or nil
	info.class = info.row and info.row.PromotionClass or nil
	info.ok = true
	return info
end

-- ---------------------------------------------------------------- 防守力
-- 返回：已见防空最高力, 已见格数, 总格数
local function DefenseStrength(plot)
	local candidates = {}
	local known, total = 0, 0
	for _, p in ipairs(Neighbor1(plot)) do
		total = total + 1
		if IsPlotVisible(p) then
			known = known + 1
			for _, u in ipairs(UnitsInPlot(p)) do
				local info = UnitInfo(u)
				if info.ok and info.aa and info.aa > 0 and info.domain ~= "DOMAIN_AIR" then
					table.insert(candidates, { owner = info.owner, aa = info.aa, support = 0 })
				end
			end
		end
	end
	if #candidates == 0 then
		return 0, known, total
	end
	for i, c in ipairs(candidates) do
		local n = 0
		for j, c2 in ipairs(candidates) do
			if i ~= j and c2.owner == c.owner then
				n = n + 1
			end
		end
		c.support = n * SUPPORT_BONUS
	end
	local bestVal = -1
	for _, c in ipairs(candidates) do
		local v = c.aa + c.support
		if v > bestVal then
			bestVal = v
		end
	end
	return bestVal, known, total
end

-- ---------------------------------------------------------------- 进攻力（发射井）
local function CityRangedStrength(pPlayer)
	local best = 3
	local ok, units = pcall(function() return pPlayer:GetUnits() end)
	if ok and units ~= nil then
		pcall(function()
			for _, u in units:Members() do
				local info = UnitInfo(u)
				if info.ok and info.domain ~= "DOMAIN_AIR" then
					local isRanged = (info.class == "PROMOTION_CLASS_RANGED")
						or (info.class == "PROMOTION_CLASS_NAVAL_RANGED")
					if isRanged and info.ranged > best then
						best = info.ranged
					end
				end
			end
		end)
	end
	return best
end

-- ---------------------------------------------------------------- 收集靶标
local function CollectUnitTargets(pPlayer, wmdIndex)
	local out = {}
	local okUnits, units = pcall(function() return pPlayer:GetUnits() end)
	if not okUnits or units == nil then
		return out
	end
	pcall(function()
		for _, u in units:Members() do
			local info = UnitInfo(u)
			if info.ok and info.row ~= nil and info.row.WMDCapable then
				local params = {}
				params[UnitOperationTypes.PARAM_WMD_TYPE] = wmdIndex
				local ok, res = Try(function()
					return UnitManager.GetOperationTargets(u, UnitOperationTypes.WMD_STRIKE, params)
				end)
				if ok and type(res) == "table" then
					local plots = res[UnitOperationResults.PLOTS]
					if type(plots) == "table" then
						local label = tostring(info.row.UnitType) .. "#" .. tostring(u:GetID())
						for _, pid in ipairs(plots) do
							table.insert(out, { plotId = pid, attack = info.combat, label = label })
						end
					end
				end
			end
		end
	end)
	return out
end

local function CollectIcbmTargets(pPlayer, wmdIndex)
	local out = {}
	local okCity, city = pcall(function() return UI.GetHeadSelectedCity() end)
	if not okCity or city == nil then
		Log("ICBM 模式：未取得选中城市")
		return out
	end

	local params = {}
	params[CityCommandTypes.PARAM_WMD_TYPE] = wmdIndex
	local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
	local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
	-- 只接受合理的地图坐标（0..255），否则忽略（曾经取到过垃圾句柄）
	local function sane(v)
		return type(v) == "number" and v >= 0 and v <= 255
	end
	if okX and sane(x0) then
		params[CityCommandTypes.PARAM_X0] = x0
	end
	if okY and sane(y0) then
		params[CityCommandTypes.PARAM_Y0] = y0
	end
	Logf("ICBM 模式：城市=%s X0=%s Y0=%s", tostring(city:GetName()), tostring(x0), tostring(y0))

	local ok, res = Try(function()
		return CityManager.GetCommandTargets(city, CityCommandTypes.WMD_STRIKE, params)
	end)
	if not ok or type(res) ~= "table" then
		Logf("ICBM 模式：GetCommandTargets 失败（%s）", tostring(res))
		return out
	end
	local plots = res[CityCommandResults.PLOTS]
	if type(plots) ~= "table" then
		Log("ICBM 模式：返回中没有 PLOTS")
		return out
	end
	local attack = CityRangedStrength(pPlayer)
	Logf("ICBM 模式：进攻力(城市远程力)=%d 靶标=%d 格", attack, #plots)
	local label = "CITY:" .. tostring(city:GetName())
	for _, pid in ipairs(plots) do
		table.insert(out, { plotId = pid, attack = attack, label = label })
	end
	return out
end

-- ---------------------------------------------------------------- 主流程
local rankOf = { green = 3, yellow = 2, red = 1 }

local function RebuildLens(mode)
	Logf("RebuildLens 进入（mode=%s）", tostring(mode))
	local pPlayer, iPlayer = LocalPlayer()
	Logf("① LocalPlayer=%s id=%s", tostring(pPlayer ~= nil), tostring(iPlayer))
	if pPlayer == nil then
		return
	end
	Logf("② 标注图层=%s", tostring(m_layerFocus))
	if m_layerFocus == nil then
		Log("没有可用标注图层，跳过")
		return
	end

	Log("④ 解析 WMD 类型")
	local wmdIndex = nil
	local okA, vA = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_WMD_TYPE) end)
	local okB, vB = pcall(function() return UI.GetInterfaceModeParameter(UnitOperationTypes.PARAM_WMD_TYPE) end)
	wmdIndex = (okA and vA) or (okB and vB)
	Logf("⑤ 模式参数 okA=%s vA=%s okB=%s vB=%s", tostring(okA), tostring(vA), tostring(okB), tostring(vB))
	if wmdIndex == nil then
		local okW, wmds = pcall(function() return pPlayer:GetWMDs() end)
		if okW and wmds ~= nil then
			for row in GameInfo.WMDs() do
				local okCnt, cnt = pcall(function() return wmds:GetWeaponCount(row.Index) end)
				if okCnt and cnt and cnt > 0 then
					wmdIndex = row.Index
					break
				end
			end
		end
	end
	if wmdIndex == nil then
		Log("RebuildLens：找不到可用核弹类型，跳过")
		return
	end

	Log("[1/4] 准备取靶标")
	local entries
	if mode == MODE_ICBM then
		entries = CollectIcbmTargets(pPlayer, wmdIndex)
	else
		entries = CollectUnitTargets(pPlayer, wmdIndex)
	end
	Logf("[2/4] 靶标取回：%d 条", #entries)
	if #entries == 0 then
		Log("RebuildLens：没有拿到任何靶标，跳过涂色")
		return
	end

	local best = {}
	local nTargets, nGreen, nRed, nYellow, nSeenTiles = 0, 0, 0, 0, 0
	for _, e in ipairs(entries) do
		if Map.IsPlot(e.plotId) then
			nTargets = nTargets + 1
			local plot = Map.GetPlotByIndex(e.plotId)
			local def, known, total = DefenseStrength(plot)
			local atk = e.attack or 3
			local verdict
			if (def - atk) > MARGIN then
				verdict = "red"          -- 已见防空就能定红
				nRed = nRed + 1
			elseif known < total then
				verdict = "yellow"       -- 算得进，但一环有迷雾，可能藏防空
				nYellow = nYellow + 1
			else
				verdict = "green"
				nGreen = nGreen + 1
			end
			if known > 0 then
				nSeenTiles = nSeenTiles + 1
			end
			local cur = best[e.plotId]
			if cur == nil or rankOf[verdict] > rankOf[cur.rank] then
				best[e.plotId] = { rank = verdict }
			end
		end
	end

	-- ================= 设计（2026-12-14 最终定型）=================
	-- 需求：**只标"一定会被拦截"的格子**；没有防空情报/没有防空单位时什么都不画。
	-- 手段：原版自己的"目标瞄准框"
	--     UILens.FocusHex(m_layerFocus, plotId)   -- m_layerFocus = CreateLensLayerHash("Attack_Range")
	--   原版鼠标悬停到可打击目标上时打的就是这个框（WorldInput.lua:1625），
	--   它画在 Attack_Range 层，和射程红圈（Hex_Coloring_Attack）、弹道箭头互不干扰，
	--   退出时用 UILens.UnFocusHex 逐格撤掉即可。
	--   我们完全不写入任何彩色/攻击图层，因此不会破坏原版滤镜。
	-- ============================================================
	local bags = { green = {}, red = {}, yellow = {} }
	for plotId, info in pairs(best) do
		table.insert(bags[info.rank], plotId)
	end
	Logf("分类结果：能打=%d 不确定(视野不全)=%d 会被拦截=%d（靶标 %d）",
		#bags.green, #bags.yellow, #bags.red, nTargets)

	if not ENABLE_MARK then
		Log("标注已禁用（ENABLE_MARK=false）")
		return
	end
	if m_entryMarked then
		return
	end
	m_entryMarked = true

	-- 先把上一次遗留的标记撤掉（防御性）
	pcall(ClearMarks)

	if #bags.red == 0 then
		Log("没有「一定会被拦截」的格子（无防空情报或无防空单位）→ 不做任何标注，原版滤镜保持原样")
		return
	end
	if m_layerFocus == nil then
		Log("警告：标注图层哈希不可用，跳过标注")
		return
	end

	Logf("[4/4] 开始标注：%d 个「一定会被拦截」的格子", #bags.red)
	local nOk = 0
	for _, plotId in ipairs(bags.red) do
		local ok = Try(function() UILens.FocusHex(m_layerFocus, plotId) end)
		if ok then
			table.insert(m_markedPlots, plotId)
			nOk = nOk + 1
		end
	end
	Logf("标注完成：成功 %d / %d 格", nOk, #bags.red)

	Logf("核打击视角已更新：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d（只标必被拦截项，射程圈与弹道箭头由原版绘制）",
		(mode == MODE_ICBM) and "ICBM(发射井)" or "WMD(单位投放)",
		nTargets, nSeenTiles, nGreen, nYellow, nRed)
end

-- ---------------------------------------------------------------- 触发
-- 本上下文没有 UI.GetInterfaceMode（实测调用抛 "function expected instead of nil"），
-- 因此优先用 Events.InterfaceModeChanged 送进来的参数自己记。
local function CurrentMode()
	if m_curMode ~= nil then
		return m_curMode
	end
	local ok, m = pcall(function() return UI.GetInterfaceMode() end)
	if ok then
		return m
	end
	return nil
end

local function IsNukeMode(m)
	if m == nil then
		return false
	end
	if MODE_UNIT ~= nil and m == MODE_UNIT then
		return true
	end
	if MODE_ICBM ~= nil and m == MODE_ICBM then
		return true
	end
	return false
end

local PENDING_NONE, PENDING_PAINT, PENDING_CLEAN = 0, 1, 2
local CLEAN_DELAY_SECONDS = 0.25
local CLEAN_DELAY_MAX_FRAMES = 20

local function QueuePaint(mode, why)
	m_pendingKind = PENDING_PAINT
	m_pendingRebuild = mode
	m_pendingFrames = 0
	m_pendingElapsed = 0.0
	Logf("（%s）已排队涂色：等原版把图层画完（%.1f 秒 / %d 帧上限）",
		why, REBUILD_DELAY_SECONDS, REBUILD_DELAY_MAX_FRAMES)
end

local function QueueClean(why)
	if m_pendingKind == PENDING_CLEAN then
		return
	end
	m_pendingKind = PENDING_CLEAN
	m_pendingRebuild = nil
	m_pendingFrames = 0
	m_pendingElapsed = 0.0
	Logf("（%s）已排队清理", why)
end

local function OnInterfaceModeChanged(eOldMode, eNewMode)
	m_curMode = eNewMode
	if IsNukeMode(eNewMode) then
		-- ⚠ 只排队，**绝不**在这里做任何重算/涂色/原生 UI 调用。
		-- v0.13/v0.15 实测：不管在事件里还是下一帧里，只要我们在原版还在往
		-- Hex_Coloring_Attack 涂射程红圈的那几帧内碰 UILens，引擎随后就崩
		-- （访问违例，读地址 0x1）。
		m_entryPainted = false
		QueuePaint(eNewMode, string.format("模式切换 %s -> %s", tostring(eOldMode), tostring(eNewMode)))
	else
		QueueClean(string.format("离开核打击视野 %s -> %s", tostring(eOldMode), tostring(eNewMode)))
	end
end

-- 每帧回调：把排队好的动推迟到原版绘图完成之后执行
local function OnUpdateLens(dt)
	if m_pendingKind == PENDING_NONE then
		return
	end
	m_pendingFrames = m_pendingFrames + 1
	if type(dt) == "number" and dt > 0 then
		m_pendingElapsed = m_pendingElapsed + dt
	end

	local needSeconds = (m_pendingKind == PENDING_PAINT) and REBUILD_DELAY_SECONDS or CLEAN_DELAY_SECONDS
	local needFrames = (m_pendingKind == PENDING_PAINT) and REBUILD_DELAY_MAX_FRAMES or CLEAN_DELAY_MAX_FRAMES
	if m_pendingElapsed < needSeconds and m_pendingFrames < needFrames then
		return
	end

	local kind = m_pendingKind
	local mode = m_pendingRebuild
	local spentFrames = m_pendingFrames
	local spentSeconds = m_pendingElapsed
	m_pendingKind = PENDING_NONE
	m_pendingRebuild = nil
	m_pendingFrames = 0
	m_pendingElapsed = 0.0

	Logf("延迟到点（%d 帧 / %.2f 秒）→ 执行%s", spentFrames, spentSeconds,
		(kind == PENDING_PAINT) and "重算涂色" or "清理")
	if kind == PENDING_PAINT then
		pcall(RebuildLens, mode)
	else
		pcall(CleanMarks)
	end
end

local function OnTurnBegin()
	local m = CurrentMode()
	Logf("回合开始：模式=%s（%s）", tostring(m), IsNukeMode(m) and "核打击视野" or "普通视野")
	if IsNukeMode(m) then
		QueuePaint(m, "回合开始")
	else
		QueueClean("回合开始（不在核打击视野）")
	end
end

local function OnCitySelectionChanged()
	if ENABLE_CITY_HOOK and IsNukeMode(CurrentMode()) then
		pcall(RebuildLens, MODE_ICBM)
	end
end

if CCB_NUKE_LENS_ENABLED then
	pcall(function() Events.InterfaceModeChanged.Add(OnInterfaceModeChanged) end)
	pcall(function() Events.LocalPlayerTurnBegin.Add(OnTurnBegin) end)
	if ENABLE_CITY_HOOK then
		pcall(function() Events.CitySelectionChanged.Add(OnCitySelectionChanged) end)
	end

	-- 关键：每帧回调，用来把重算挪到事件派发之外（原版 MapSearchPanel 也是这么做的）
	local okUpdate = pcall(function() ContextPtr:SetUpdate(OnUpdateLens) end)
	Log("每帧回调注册: " .. tostring(okUpdate))

	Logf("核打击视角 v0.23 已加载（Δ>13；事件=%s，WMD_STRIKE=%s，ICBM_STRIKE=%s，城市钩子=%s，标注=%s）",
		tostring(Events.InterfaceModeChanged ~= nil), tostring(MODE_UNIT ~= nil), tostring(MODE_ICBM ~= nil),
		tostring(ENABLE_CITY_HOOK), tostring(ENABLE_MARK))
else
	Log("核打击视角已停用（CCB_NUKE_LENS_ENABLED=false，未注册任何事件）")
end
