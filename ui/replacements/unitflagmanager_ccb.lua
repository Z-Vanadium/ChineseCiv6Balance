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
local FOCUS_LAYER_NAME = "Attack_Range"

-- 射程圈图层（原版 WorldInput.lua:96）
local PAINT_LAYER_NAME = "Hex_Coloring_Attack"

-- 标注方式①：逐格瞄准框（UILens.FocusHex）
-- ⚠ v0.25 实测：FocusHex 在这一层**不渲染**（画面无任何变化），
--   推测它是"鼠标悬停光标"专用的单点标记层，不支持多点绘制。默认关闭。
local ENABLE_MARK = false

-- 标注方式②：战略地图文本（v0.26）
--   原版在战略地图上写字的官方用法：
--     UnitFlagManager.lua:1575 / CityBannerManager.lua:2180 / GreatPeoplePopup.lua:969
--     UI.AddWorldViewText(EventSubTypes.PLOT, message, x, y, 0)
local ENABLE_TEXT_MARK = false

-- 调试样本：>0 时只在最前 N 个靶标格上写文本（三种写法各一个，探测哪种能显示），
-- 用于在没有防空的存档里验证机制。置 0 = 正式行为（只标「一定会被拦截」的格子）。
local DEBUG_TEXT_SAMPLE = 3
local DEBUG_TEXTS = { "X", "拦截", "!!" }

-- 正式行为时写在地块上的文本（DEBUG_TEXT_SAMPLE=0 时使用）
local TEXT_MARK = "X"

-- 飘字重写间隔：UI.AddWorldViewText 的文字会飘走/淡出，按这个间隔反复补写让它"常驻"
local TEXT_REFRESH_SECONDS = 0.9

-- ☆ 调试开关（v0.25，已证伪）：全部靶标格打瞄准框
local DEBUG_MARK_ALL = false

-- ☆ 实验开关（v0.24，结论：无效）：给变体表补 TintColor 参数。
--   实测结果 B —— 那圈红既没变色也没消失，说明攻击图层的 TintColor 是 artdef 烘焙值，
--   无法从 Lua 侧覆盖（参数表共 17 个：SplineTexture, Color, Color_Alpha,
--   MidFOWSaturation, MidFOWBrightness, SplineWidth, SplineSegmentLength,
--   SplineScrollSpeed, FOWStateAlpha_Hidden/Revealed/Visible, StaticTexture,
--   RotateToAlign, RectDims, GeomType, NumTiles, TintColor）。
--   保留代码与常量以便日后复用/再试别的编码方式，默认关闭。
-- ★ 三色绘制（v0.28）：使用本模组自带的 ArtDefs/Overlay.artdef 变体
--   绿 CCB_NukeSafe / 黄 CCB_NukeRisk 为本模组新增；红沿用原版 AttackRange_Target。
--   资产定义见 ArtDefs/Overlay.artdef，通过 CCB_NukeLensArt.dep + <UpdateArt> 合并进引擎。
local ENABLE_ART_PAINT = false
local ART_SAFE = "CCB_NukeSafe"
local ART_RISK = "CCB_NukeRisk"
local ART_BLOCKED = "AttackRange_Target"

-- ★★ v0.29 决定性实验：彩色图层 + 官方命名颜色
--   两个从未同时验证过的变量：
--   ① 图层：Hex_Coloring_Appeal_Level（原版用 SetLayerHexesColoredArea 给它上任意颜色）
--   ② 颜色来源：UI.GetColorValue("COLOR_GREEN") 这类**官方命名颜色**（Colors.xml 里有定义）；
--      之前一直用 UI.GetColorValueFromHexLiteral，可能根本不是引擎认可的颜色值。
--   写在我们手上唯一的已知「支持任意颜色」图层上；射程红圈那一层完全不碰。
local ENABLE_APPEAL_COLOR_TEST = true
-- 重涂间隔：原版魅力值镜头会反复重画这一层，需要持续补写以保持我们的颜色
local COLOR_REFRESH_SECONDS = 0.4
local APPEAL_LAYER_NAME = "Hex_Coloring_Appeal_Level"
local COLOR_NAME_SAFE = "COLOR_GREEN"
local COLOR_NAME_RISK = "COLOR_YELLOW"
local COLOR_NAME_BLOCKED = "COLOR_RED"
-- 不透明度：直接用命名颜色会把格线糊住（尤其战略视图），这里把 alpha 调低
local ALPHA_SAFE = 0x55      -- 能打：约 33%
local ALPHA_RISK = 0x66      -- 不确定：约 40%
local ALPHA_BLOCKED = 0x88   -- 被拦截：约 53%
-- 白色射程边框：用原版的 AttackBorder 覆盖层（BorderOverlay / RangedAttackBorder）
-- 注意：与「只留箭头」的写入是互斥的（SetLayerHexesArea 为替换语义），
--      true 时优先画边框，false 时回到「只留箭头」。
local ENABLE_BORDER_TEST = false
local BORDER_VARIANT = "CCB_NukeBorder"   -- 本模组自带变体：贴图 AOEBorder，只画边框不填充

local ENABLE_TINT_TEST = false
local TINT_GREEN  = 0xFF00D45A
local TINT_YELLOW = 0xFFFFC400
local TINT_RED    = 0xFFFF1B1B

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

-- 取官方命名颜色的 RGB，替换成指定 alpha（原版命名色都是不透明的）
local function TintedColor(name, alpha)
	local ok, color = pcall(UI.GetColorValue, name)
	if not ok or color == nil then
		return nil
	end
	local v = color
	if v < 0 then
		v = v + 4294967296
	end
	local rgb = v % 16777216
	return alpha * 16777216 + rgb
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
local m_layerPaint = nil
local m_layerAppeal = nil
do
	local ok, layer = pcall(UILens.CreateLensLayerHash, FOCUS_LAYER_NAME)
	if ok and layer ~= nil then
		m_layerFocus = layer
		Logf("标注图层哈希已在载入时建立：%s -> %s", FOCUS_LAYER_NAME, tostring(layer))
	else
		Logf("警告：载入时建立标注图层哈希失败（%s）", tostring(layer))
	end

	local ok2, layer2 = pcall(UILens.CreateLensLayerHash, PAINT_LAYER_NAME)
	if ok2 and layer2 ~= nil then
		m_layerPaint = layer2
		Logf("射程图层哈希已在载入时建立：%s -> %s", PAINT_LAYER_NAME, tostring(layer2))
	else
		Logf("警告：载入时建立射程图层哈希失败（%s）", tostring(layer2))
	end

	local ok3, layer3 = pcall(UILens.CreateLensLayerHash, APPEAL_LAYER_NAME)
	if ok3 and layer3 ~= nil then
		m_layerAppeal = layer3
		Logf("彩色图层哈希已在载入时建立：%s -> %s", APPEAL_LAYER_NAME, tostring(layer3))
	else
		Logf("警告：载入时建立彩色图层哈希失败（%s）", tostring(layer3))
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
local m_textPlots = {}            -- 需要显示文字的格子 {plotId=..., text=...}
local m_colorGroups = {}          -- 彩色图层重涂表 {ids=..., cname=...}
local m_colorTimer = 0.0          -- 重涂计时
local m_colorPlayer = -1          -- 重涂时用的玩家 ID
local m_colorLogged = false       -- 只打印一次重涂日志
local m_textTimer = 0.0           -- 距离下次重写文字的计时
local m_textLogged = false        -- 只打印一次重写日志

local function ClearLens()
	m_markedPlots = {}
	m_entryMarked = false
	m_textPlots = {}
	m_textTimer = 0.0
	m_textLogged = false
end

-- ---------------------------------------------------------------- 清理
-- 退出核打击视野时：
--   ① 把我们打过的瞄准框逐格撤掉（UILens.UnFocusHex）
--   ② v0.24 实验分支会在射程图层重画，这里也清一次（原版本应自己清，双保险）
local function CleanMarks()
	if #m_markedPlots > 0 then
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
	end
	if ENABLE_TINT_TEST and m_layerPaint ~= nil then
		local ok, err = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		Logf("清理射程图层：ok=%s（%s）", tostring(ok), tostring(err))
	end
	-- 彩色图层：先清内容再关图层（顺序反了会留残留）
	if ENABLE_APPEAL_COLOR_TEST and m_layerAppeal ~= nil then
		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)
		local okOn, isOn = pcall(function() return UILens.IsLayerOn(m_layerAppeal) end)
		local okOff = true
		if okOn and isOn == true then
			okOff = Try(function() UILens.ToggleLayerOff(m_layerAppeal) end)
		end
		m_colorGroups = {}
		m_colorTimer = 0.0
		m_colorLogged = false
		Logf("清理彩色图层：清空 ok=%s（%s） 关层 ok=%s 之前是开着=%s",
			tostring(okC), tostring(errC), tostring(okOff), tostring(isOn))
	end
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

	-- ================= ★★ v0.29 决定性实验分支 =================
	if ENABLE_APPEAL_COLOR_TEST then
		if m_entryMarked then
			return
		end
		m_entryMarked = true
		if m_layerAppeal == nil then
			Log("警告：彩色图层哈希不可用，跳过实验")
			return
		end

		-- ① 先打开图层：让原版 SetAppealHexes() 把它的配色画完
		local okOn, errOn = Try(function() UILens.ToggleLayerOn(m_layerAppeal) end)
		Logf("① 打开彩色图层：ok=%s（%s）", tostring(okOn), tostring(errOn))

		-- ② 清掉原版刚画的内容（这一层我们独占）
		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)
		Logf("② 清空彩色图层：ok=%s（%s）", tostring(okC), tostring(errC))

		-- ③ 用官方命名颜色上色
		local groups = {
			{ ids = bags.green, name = "能打", cname = COLOR_NAME_SAFE, alpha = ALPHA_SAFE },
			{ ids = bags.yellow, name = "不确定", cname = COLOR_NAME_RISK, alpha = ALPHA_RISK },
			{ ids = bags.red, name = "被拦截", cname = COLOR_NAME_BLOCKED, alpha = ALPHA_BLOCKED },
		}
		for _, g in ipairs(groups) do
			if #g.ids > 0 then
				local color = TintedColor(g.cname, g.alpha)
				Logf("③ %s：颜色名=%s alpha=0x%02X 值=%s", g.name, g.cname, g.alpha, tostring(color))
				if color ~= nil then
					local okP, errP = Try(function()
						UILens.SetLayerHexesColoredArea(m_layerAppeal, iPlayer, g.ids, color)
					end)
					Logf("③ %s：写入 %d 格 ok=%s（%s）", g.name, #g.ids, tostring(okP), tostring(errP))
				end
			end
		end

		-- ④ 去掉原版的红色底色，但保留弹道箭头/边框：
		--    原版 SelectedUnit.lua:144 的写法就是「空格子表 + 只给变体」——
		--    填充按格子表绘制，变体只负责附加美术，所以传 {} 就只剩箭头。
		local srcPlotIndex = -1
		do
			local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
			local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
			local function sane(v) return type(v) == "number" and v >= 0 and v <= 255 end
			if okX and okY and sane(x0) and sane(y0) then
				local okP, sp = pcall(function() return Map.GetPlot(x0, y0) end)
				if okP and sp ~= nil then
					srcPlotIndex = sp:GetIndex()
				end
			end
		end
		if srcPlotIndex < 0 and #entries > 0 then
			srcPlotIndex = entries[1].plotId
		end

		local kVars = {}
		for _, e in ipairs(entries) do
			table.insert(kVars, { "AttackRange_Target", srcPlotIndex, e.plotId })
		end
		local okC2, errC2 = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		if ENABLE_BORDER_TEST then
			-- 画白色射程边框：格子表 + AttackBorder 变体
			local borderPlots, kBorderVars = {}, {}
			for _, e in ipairs(entries) do
				table.insert(borderPlots, e.plotId)
				table.insert(kBorderVars, { BORDER_VARIANT, srcPlotIndex, e.plotId })
			end
			local okC2, errC2 = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
			Logf("④ 清掉原版红底：ok=%s（%s）", tostring(okC2), tostring(errC2))
			local okB, errB = Try(function()
				UILens.SetLayerHexesArea(m_layerPaint, iPlayer, borderPlots, kBorderVars)
			end)
			Logf("④ 画白色边框：%d 格 变体=%s ok=%s（%s）",
				#borderPlots, BORDER_VARIANT, tostring(okB), tostring(errB))
		else
			-- 回到「只留箭头」的写法（原版 SelectedUnit.lua:144：空格子表 + 只给变体）
			local kArrowVars = {}
			for _, e in ipairs(entries) do
				table.insert(kArrowVars, { "AttackRange_Target", srcPlotIndex, e.plotId })
			end
			local okC3, errC3 = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
			Logf("④ 清掉原版红底：ok=%s（%s）", tostring(okC3), tostring(errC3))
			local okV, errV = Try(function()
				UILens.SetLayerHexesArea(m_layerPaint, iPlayer, {}, kArrowVars)
			end)
			Logf("④ 只保留箭头（空格子表 + %d 个变体）：ok=%s（%s）", #kArrowVars, tostring(okV), tostring(errV))
		end

		Logf("v0.30：能打(绿)=%d 不确定(黄)=%d 被拦截(红)=%d（彩色图层 %s；原版红底已撤，箭头保留）",
			#bags.green, #bags.yellow, #bags.red, APPEAL_LAYER_NAME)

		-- 登记重涂表：这一层会被原版反复重画，必须定时补写
		m_colorGroups = {}
		for _, g in ipairs(groups) do
			if #g.ids > 0 then
				table.insert(m_colorGroups, { ids = g.ids, cname = g.cname, name = g.name, alpha = g.alpha })
			end
		end
		m_colorPlayer = iPlayer
		m_colorTimer = COLOR_REFRESH_SECONDS   -- 立刻补一次
		Logf("登记重涂：%d 组，每 %.2f 秒补写一次", #m_colorGroups, COLOR_REFRESH_SECONDS)
		return
	end
	-- ================= v0.29 实验分支结束 =================

-- ================= ★ v0.28：用自带美术变体实现三色 =================
	-- 原版这层的颜色是 artdef 烘焙值，Lua 改不了（v0.24 证伪）。
	-- 所以本模组自带一份 ArtDefs/Overlay.artdef，克隆原版 AttackRange_Target 得到两个新变体：
	--     CCB_NukeSafe = 绿 rgb(60,220,90)    能打进去
	--     CCB_NukeRisk = 黄 rgb(245,200,40)   视野不全，无法确定
	-- 红色（确定被拦截）沿用原版 AttackRange_Target。
	-- 写入方式与原版完全一致：SetLayerHexesArea(层, 玩家, 格表, {变体名, 源格, 格})。
	if ENABLE_ART_PAINT then
		if m_entryMarked then
			return
		end
		m_entryMarked = true
		if m_layerPaint == nil then
			Log("警告：射程图层哈希不可用，跳过三色绘制")
			return
		end

		local srcPlotIndex = -1
		do
			local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
			local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
			local function sane(v) return type(v) == "number" and v >= 0 and v <= 255 end
			if okX and okY and sane(x0) and sane(y0) then
				local okP, sp = pcall(function() return Map.GetPlot(x0, y0) end)
				if okP and sp ~= nil then
					srcPlotIndex = sp:GetIndex()
				end
			end
		end
		if srcPlotIndex < 0 and #entries > 0 then
			srcPlotIndex = entries[1].plotId
		end

		local bases = {
			{ ids = bags.green, art = ART_SAFE, name = "能打(绿)" },
			{ ids = bags.yellow, art = ART_RISK, name = "不确定(黄)" },
			{ ids = bags.red, art = ART_BLOCKED, name = "被拦截(红)" },
		}
		local plotList, variations = {}, {}
		for _, b in ipairs(bases) do
			if #b.ids > 0 then
				Logf("三色·%s：%d 格，变体=%s", b.name, #b.ids, b.art)
				for _, pid in ipairs(b.ids) do
					table.insert(plotList, pid)
					table.insert(variations, { b.art, srcPlotIndex, pid })
				end
			end
		end

		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		Logf("清空射程图层：ok=%s（%s）", tostring(okC), tostring(errC))

		local okP2, errP2 = Try(function()
			UILens.SetLayerHexesArea(m_layerPaint, iPlayer, plotList, variations)
		end)
		Logf("三色绘制完成：%d 格 ok=%s（%s）", #plotList, tostring(okP2), tostring(errP2))

		Logf("核打击视角 v0.28：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d（自带美术变体）",
			(mode == MODE_ICBM) and "ICBM(发射井)" or "WMD(单位投放)",
			nTargets, nSeenTiles, nGreen, nYellow, nRed)
		return
	end
	-- ================= 三色绘制分支结束 =================

	-- ================= ★ v0.24 实验分支：变体表补 TintColor =================
	-- 用原版自己的写入方式重画整个靶标列表，但给每个格子的变体表末位追加一个颜色数字：
	--     { "AttackRange_Target", 源格, 格, 颜色 }
	-- 若引擎按 artdef 参数表解析，这个颜色应能覆盖 TintColor(202,37,39) → 得到三色。
	-- 若无效 → 仍然是原版红（说明该参数无法从 Lua 侧覆盖）。
	-- 若崩溃 → 说明末位放数字是非法类型（本身也是有效结论）。
	if ENABLE_TINT_TEST then
		if m_entryMarked then
			return
		end
		m_entryMarked = true
		if m_layerPaint == nil then
			Log("警告：射程图层哈希不可用，跳过实验绘制")
			return
		end

		-- 源格（原版用它做弹道方向参数）
		local srcPlotIndex = -1
		do
			local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
			local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
			local function sane(v) return type(v) == "number" and v >= 0 and v <= 255 end
			if okX and okY and sane(x0) and sane(y0) then
				local okP, sp = pcall(function() return Map.GetPlot(x0, y0) end)
				if okP and sp ~= nil then
					srcPlotIndex = sp:GetIndex()
				end
			end
		end
		if srcPlotIndex < 0 and #entries > 0 then
			srcPlotIndex = entries[1].plotId
		end

		local allPlots = { bags.green, bags.yellow, bags.red }
		local tints = { TINT_GREEN, TINT_YELLOW, TINT_RED }
		local names = { "能打(绿)", "不确定(黄)", "被拦截(红)" }
		local plotList, variations = {}, {}
		for gi = 1, 3 do
			local ids = allPlots[gi]
			if #ids > 0 then
				Logf("变体颜色·%s：%d 格，末位颜色=0x%08X，变体样例={%q, %s, <格>, 0x%08X}",
					names[gi], #ids, tints[gi], "AttackRange_Target", tostring(srcPlotIndex), tints[gi])
				for _, pid in ipairs(ids) do
					table.insert(plotList, pid)
					table.insert(variations, { "AttackRange_Target", srcPlotIndex, pid, tints[gi] })
				end
			end
		end

		-- 先清空原版写入的那圈红，避免两层叠加
		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		Logf("清空射程图层：ok=%s（%s）", tostring(okC), tostring(errC))

		local okP2, errP2 = Try(function()
			UILens.SetLayerHexesArea(m_layerPaint, iPlayer, plotList, variations)
		end)
		Logf("重画射程图层（带 TintColor 参数）：%d 格 ok=%s（%s）", #plotList, tostring(okP2), tostring(errP2))

		Logf("核打击视角 v0.24 实验：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d",
			(mode == MODE_ICBM) and "ICBM(发射井)" or "WMD(单位投放)",
			nTargets, nSeenTiles, nGreen, nYellow, nRed)
		return
	end
	-- ================= 实验分支结束 =================

	if m_entryMarked then
		return
	end
	m_entryMarked = true
	pcall(ClearMarks)

	-- ---------------- 标注方式②：战略地图文本 ----------------
	if ENABLE_TEXT_MARK then
		local list, texts = nil, nil
		if DEBUG_TEXT_SAMPLE > 0 then
			-- 调试：优先挑**离发射井最近**的靶标格，方便一眼找到
			local ox, oy = nil, nil
			do
				local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
				local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
				local function sane(v) return type(v) == "number" and v >= 0 and v <= 255 end
				if okX and okY and sane(x0) and sane(y0) then
					ox, oy = x0, y0
				end
			end
			local cand = {}
			for _, e in ipairs(entries) do
				local plot = Map.GetPlotByIndex(e.plotId)
				if plot ~= nil then
					local px, py = plot:GetX(), plot:GetY()
					local dist = 0
					if ox ~= nil then
						local dx, dy = px - ox, py - oy
						dist = dx * dx + dy * dy
					end
					table.insert(cand, { plotId = e.plotId, dist = dist })
				end
			end
			table.sort(cand, function(a, b) return a.dist < b.dist end)
			list, texts = {}, {}
			for i = 1, math.min(#cand, DEBUG_TEXT_SAMPLE) do
				list[i] = cand[i].plotId
				texts[i] = DEBUG_TEXTS[((i - 1) % #DEBUG_TEXTS) + 1]
			end
			Logf("【调试】文本标注样本 %d 格（选离发射井最近的格子；不做「一定会被拦截」过滤，只为验证能否显示）", #list)
		else
			list = bags.red
		end

		if #list == 0 then
			Log("没有「一定会被拦截」的格子（无防空情报或无防空单位）→ 不写任何标注，原版滤镜保持原样")
			m_textPlots = {}
		else
			-- 记下来交给每帧回调「反复补字」，让文字看起来常驻（AddWorldViewText 本身是飘字）
			m_textPlots = {}
			for i, plotId in ipairs(list) do
				table.insert(m_textPlots, {
					plotId = plotId,
					text = (texts and texts[i]) or TEXT_MARK,
				})
			end
			m_textTimer = TEXT_REFRESH_SECONDS   -- 立即补一次
			Logf("文本标注：登记 %d 格，每 %.1f 秒重写一次以保持常驻", #m_textPlots, TEXT_REFRESH_SECONDS)
		end
	end

	-- ---------------- 标注方式①：瞄准框（v0.25 已证伪，默认关闭） ----------------
	if not ENABLE_MARK then
		Logf("核打击视角已更新：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d",
			(mode == MODE_ICBM) and "ICBM(发射井)" or "WMD(单位投放)",
			nTargets, nSeenTiles, nGreen, nYellow, nRed)
		return
	end

	if m_layerFocus == nil then
		Log("警告：标注图层哈希不可用，跳过瞄准框标注")
		return
	end

	-- 决定要标注哪些格子
	local markList = bags.red
	if DEBUG_MARK_ALL then
		markList = {}
		for _, group in ipairs({ bags.green, bags.yellow, bags.red }) do
			for _, pid in ipairs(group) do
				table.insert(markList, pid)
			end
		end
		Logf("【调试】DEBUG_MARK_ALL=true → 标注全部 %d 个靶标格（仅用于验证瞄准框能否渲染）", #markList)
	end

	if #markList == 0 then
		Log("没有「一定会被拦截」的格子（无防空情报或无防空单位）→ 不做任何标注，原版滤镜保持原样")
		return
	end

	Logf("[4/4] 开始标注：%d 个格子", #markList)
	local nOk = 0
	for _, plotId in ipairs(markList) do
		local ok = Try(function() UILens.FocusHex(m_layerFocus, plotId) end)
		if ok then
			table.insert(m_markedPlots, plotId)
			nOk = nOk + 1
		end
	end
	Logf("标注完成：成功 %d / %d 格", nOk, #markList)

	Logf("核打击视角已更新：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d（%s）",
		(mode == MODE_ICBM) and "ICBM(发射井)" or "WMD(单位投放)",
		nTargets, nSeenTiles, nGreen, nYellow, nRed,
		DEBUG_MARK_ALL and "调试：全标" or "只标必被拦截项")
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
		m_textPlots = {}
		m_textTimer = 0.0
		m_textLogged = false
		QueueClean(string.format("离开核打击视野 %s -> %s", tostring(eOldMode), tostring(eNewMode)))
	end
end

-- 每帧回调：① 把排队的动推迟到原版绘图完成之后执行；② 定时重写地块文字（保持常驻）
local function OnUpdateLens(dt)
	local delta = (type(dt) == "number" and dt > 0) and dt or 0

	-- ② 文字重写：UI.AddWorldViewText 是飘字，会飘走/淡出，按固定间隔补写
	if #m_textPlots > 0 then
		m_textTimer = m_textTimer + delta
		if m_textTimer >= TEXT_REFRESH_SECONDS then
			m_textTimer = 0.0
			local ePlot = (EventSubTypes ~= nil) and EventSubTypes.PLOT or nil
			if ePlot ~= nil then
				local nOk = 0
				for _, item in ipairs(m_textPlots) do
					local plot = Map.GetPlotByIndex(item.plotId)
					if plot ~= nil then
						local x, y = plot:GetX(), plot:GetY()
						local ok = Try(function() UI.AddWorldViewText(ePlot, item.text, x, y, 0) end)
						if ok then
							nOk = nOk + 1
						end
					end
				end
				if not m_textLogged then
					m_textLogged = true
					Logf("文字常驻重写：%d / %d 格（每 %.1f 秒一次）", nOk, #m_textPlots, TEXT_REFRESH_SECONDS)
				end
			end
		end
	end

	-- 彩色图层重涂（原版会反复重画这一层，不补写就会被覆盖）
	if #m_colorGroups > 0 then
		m_colorTimer = m_colorTimer + delta
		if m_colorTimer >= COLOR_REFRESH_SECONDS then
			m_colorTimer = 0.0
			local nWrote = 0
			-- ⚠ SetLayerHexesColoredArea 是**追加**不是替换：不清空就每 0.4 秒叠一层，
			--   几十秒后颜色越来越实，格线被糊掉（战略视图尤其明显）。
			Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)
			for _, g in ipairs(m_colorGroups) do
				local color = TintedColor(g.cname, g.alpha)
				if color ~= nil then
					local ok = Try(function()
						UILens.SetLayerHexesColoredArea(m_layerAppeal, m_colorPlayer, g.ids, color)
					end)
					if ok then
						nWrote = nWrote + 1
					end
				end
			end
			if not m_colorLogged then
				m_colorLogged = true
				Logf("重涂完成：%d / %d 组（每 %.2f 秒一次）", nWrote, #m_colorGroups, COLOR_REFRESH_SECONDS)
			end
		end
	end

	if m_pendingKind == PENDING_NONE then
		return
	end
	m_pendingFrames = m_pendingFrames + 1
	if delta > 0 then
		m_pendingElapsed = m_pendingElapsed + delta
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

	Logf("核打击视角 v0.38 已加载（Δ>13；事件=%s，WMD_STRIKE=%s，ICBM_STRIKE=%s，城市钩子=%s，彩色实验=%s，文本标注=%s）",
		tostring(Events.InterfaceModeChanged ~= nil), tostring(MODE_UNIT ~= nil), tostring(MODE_ICBM ~= nil),
		tostring(ENABLE_CITY_HOOK), tostring(ENABLE_APPEAL_COLOR_TEST), tostring(ENABLE_TEXT_MARK))
else
	Log("核打击视角已停用（CCB_NUKE_LENS_ENABLED=false，未注册任何事件）")
end
