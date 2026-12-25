-- ============================================================================
-- CCB 1.9 · 额外科文面板 —— 研究次数 + 研究项目（第 1 号：高级制导）
-- ----------------------------------------------------------------------------
-- 文档：docs\额外科文面板_研究次数_待定方案.md（机制侦察 + 架构 + §7 开工记录）
--       docs\额外科文面板_研究项目设计.md（15 个项目的内容设计）
--
-- 用户 2026-12-15 拍板：次数消耗制 / 本轮只做「高级制导」/ 与「地球卫星 +3」可叠加 /
--   砍掉 ICBM 射程 12→18 / 1500 金随速度自动缩放 / 项目造价 900（联机速 450，**2026-12-22 已下调为 400 / 联机 200**）/
--   每玩家一次、任意城市可造 / 接受 AI 拿不到。入口 = 左上角 LaunchBar 常驻按钮 + 非致命窗口。
--
-- ★★ 2026-12-15 实机反馈后改的架构（重要）
--   原方案「立项 = 用标准金币购买命令买一座隐藏建筑」**实测走不通**：
--   日志 `[CCB-ResUI] … 金价=3000 金币=2886345 canBuy=false` —— 引擎的
--   `CityManager.CanStartCommand(city, CityCommandTypes.PURCHASE, …)` 直接拒绝
--   （`InternalOnly=1` + `PurchaseYield` 留空 + `MustPurchase=1` 的建筑不在"可购买"判定里；
--    原版唯一同款 BUILDING_LEU_ESTANCIA 其实也不是买来的）。
--   ⇒ 立项改成 **gameplay Lua 记账**（scripts/ccb_research.lua，同泰姬陵三选一那条已验证链路）：
--       UI 只发一次 `PlayerOperations.EXECUTE_SCRIPT` 请求；
--       gameplay 侧校验（次数≥1 + 三科技 + 金币够 + 未立项）→
--       `player:GetTreasury():ChangeGoldBalance(-金价)` + `player:AttachModifierByID(...)` + 扣 1 次次数。
--   ⇒ 项目放行改成 Lua 挂修正器（**不再**写 `GameModifiers`）；立项建筑降级成"价格探针"（见 §0）。
--      研究次数与金币的权威记账都在 gameplay（服务端）侧，多人/读档仍安全。
--   ⚠ 金价无法在 gameplay 侧重算：它受城市/政策/总督的购买折价影响（日志里 3000 与 2550 都出现过），
--     所以由 UI 用 `city:GetGold():GetPurchaseCost(YIELD_GOLD, hash)` 读出后随请求带给 gameplay，
--     gameplay 只做区间校验（>0、≤ 当前金币）+ 记录。
--
-- 机制依据（每条都查过库 / 游戏自带脚本）：
--   · Projects.UnlocksFromEffect=1 = 原版「由效果放行」的项目（永乐三个离宫项目、凯瑟琳宫廷节庆）；
--     MODIFIER_PLAYER_ALLOW_PROJECT_CHINA 的引擎效果 = EFFECT_ADD_PLAYER_PROJECT_AVAILABILITY
--     （COLLECTION_OWNER）→ 挂到玩家身上该项目才出现。
--     ⚠ 它支持 SubjectRequirementSetId（库里 MAGNIFICENCES_ALLOW_PROJECT 就是带需求集的），
--       所以"三个科技"这道门槛仍然由数据层把关（见下面 §2）。
--   · 「+3 进攻力」只能走 MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH（原版没有"仅攻击"的战斗力修正器，
--     攻防通用）；授予链照抄本工程已验证的 CCB_IDEOLOGY_WAR_OF_RELIGION_COMBAT_STRENGTH_GIVER。
--   · 覆盖四类用「一个类别一个能力 + TypeTags」，这是原版 ABILITY_GREAT_LIGHTHOUSE_MOVEMENT 的写法。
--     ⚠ 潜艇 / 核潜艇 / U 型潜艇同时带 CLASS_NAVAL_RANGED 与 CLASS_NAVAL_RAIDER
--       ⇒ 只挂 NAVAL_RANGED 就同时覆盖"海军远程 + 潜艇与核潜艇"，再挂 NAVAL_RAIDER 会变 +6。
-- ============================================================================

-- ────────────────────────────────────────────────────────────────
-- 0. 立项建筑的**唯一用途：价格探针**（2026-12-15 实机后降级）
--    立项本身已改由 gameplay Lua 记账（见文件头），所以这座建筑不再当"数据令牌"用，
--    也不需要被购买/被拥有。留着的理由只有一个：
--      面板要用 `city:GetGold():GetPurchaseCost(YIELD_GOLD, 建筑Hash)` 拿到**引擎自己算的**
--      立项价（随游戏速度、且受政策/总督的购买折价影响 —— 实测同一存档里 3000 与 2550 都出现过），
--      自己按表算会算错。
--    隐藏方式：InternalOnly=1 + MustPurchase=1 + **PurchaseYield 留空**
--      ⇒ 原版生产列表（ProductionPanel.lua:2037 要求 not MustPurchase）与
--        购买列表（:2084-2097 只认 PurchaseYield=YIELD_GOLD/YIELD_FAITH）都看不到它。
-- ────────────────────────────────────────────────────────────────
INSERT INTO Types (Type, Kind) VALUES
	('BUILDING_CCB_RESEARCH_ADV_GUIDANCE', 'KIND_BUILDING');

INSERT INTO Buildings
	(BuildingType, Name, Description, Cost, MaxPlayerInstances, MaxWorldInstances,
	 Capital, PrereqDistrict, RequiresPlacement, RequiresRiver,
	 Housing, Entertainment, EnabledByReligion, AllowsHolyCity,
	 MustPurchase, Maintenance, IsWonder, OuterDefenseStrength,
	 MustBeLake, MustNotBeLake, RegionalRange, AdjacentToMountain,
	 ObsoleteEra, RequiresReligion, GrantFortification, DefenseModifier,
	 InternalOnly, RequiresAdjacentRiver, MustBeAdjacentLand, AdjacentCapital,
	 UnlocksGovernmentPolicy)
VALUES
	('BUILDING_CCB_RESEARCH_ADV_GUIDANCE',
	 'LOC_BUILDING_CCB_RESEARCH_ADV_GUIDANCE_NAME',
	 'LOC_BUILDING_CCB_RESEARCH_ADV_GUIDANCE_DESCRIPTION',
	 750,    -- 2026-12-23 实测修正：引擎 GetPurchaseCost 不乘速度系数，金币 = Cost × GOLD_PURCHASE_MULTIPLIER(2)。
	         --   本探针 750 → 立项金币 1500（高级制导、铀矿浓缩共用）；原 1500 → 3000 金已下调
	 1, -1,
	 0, 'DISTRICT_CITY_CENTER', 0, 0,
	 0, 0, 0, 0,
	 1, 0, 0, 0,
	 0, 0, 0, 0,
	 'NO_ERA', 0, 0, 0,
	 1, 0, 0, 0,
	 0);

-- ────────────────────────────────────────────────────────────────
-- 1. 项目放行：三条科技齐 → 项目才在列表里出现
--    修正器本身由 gameplay Lua 在"立项"成功时 AttachModifierByID 挂到玩家身上
--    （所以**不写** GameModifiers：那是"对所有玩家无脑生效"的挂法）
-- ────────────────────────────────────────────────────────────────
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'REQUIREMENTSET_TEST_ALL');

INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_ADV_TECH_LASERS',    'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_ADV_TECH_GUIDANCE',  'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_ADV_TECH_ROCKETRY',  'REQUIREMENT_PLAYER_HAS_TECHNOLOGY');

INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_ADV_TECH_LASERS',   'TechnologyType', 'TECH_LASERS'),           -- 激光（信息时代）
	('CCB_REQ_ADV_TECH_GUIDANCE', 'TechnologyType', 'TECH_GUIDANCE_SYSTEMS'), -- 制导系统（原子能时代）
	('CCB_REQ_ADV_TECH_ROCKETRY', 'TechnologyType', 'TECH_ROCKETRY');         -- 火箭研究（原子能时代）

INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_TECH_LASERS'),
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_TECH_GUIDANCE'),
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_TECH_ROCKETRY');

INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_MOD_ALLOW_PROJECT_ADV_GUIDANCE',
	 'MODIFIER_PLAYER_ALLOW_PROJECT_CHINA',       -- 效果 = EFFECT_ADD_PLAYER_PROJECT_AVAILABILITY
	 'CCB_REQSET_ADV_GUIDANCE_ALLOW');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_ALLOW_PROJECT_ADV_GUIDANCE', 'ProjectType', 'PROJECT_CCB_ADV_GUIDANCE');

-- ────────────────────────────────────────────────────────────────
-- 2. 项目本体
--    UnlocksFromEffect=1 ⇒ 默认不出现，只有挂着上面那条修正器的玩家看得到
--    MaxPlayerInstances=1 ⇒ 每玩家只能做一次（做完就不再出现）
--    造价 400（联机速 200）。2026-12-22 用户调价，原 900（联机 450）；
--    NO_PROGRESSION_MODEL ⇒ 不随游戏进度涨价（太空竞赛几个项目也是它）
-- ────────────────────────────────────────────────────────────────
INSERT INTO Types (Type, Kind) VALUES
	('PROJECT_CCB_ADV_GUIDANCE', 'KIND_PROJECT');

INSERT INTO Projects
	(ProjectType, Name, ShortName, Description, Cost,
	 CostProgressionModel, CostProgressionParam1,
	 SpaceRace, OuterDefenseRepair, WMD, MaxPlayerInstances, UnlocksFromEffect)
VALUES
	('PROJECT_CCB_ADV_GUIDANCE',
	 'LOC_PROJECT_CCB_ADV_GUIDANCE_NAME',
	 'LOC_PROJECT_CCB_ADV_GUIDANCE_SHORT_NAME',
	 'LOC_PROJECT_CCB_ADV_GUIDANCE_DESCRIPTION',
	 400,
	 'NO_PROGRESSION_MODEL', 0,
	 0, 0, 0, 1, 1);

-- ────────────────────────────────────────────────────────────────
-- 3. 项目完成后的效果：陆军远程 / 攻城 / 海军远程（含潜艇与核潜艇）+3 战斗力
--    ⚠ 与「发射地球卫星 → 全体单位 +3」（CCB_PROJECT_COMPLETION_STRENGTH_BONUS）可叠加
--    ★ 限定方式 = 一个类别一个能力 + TypeTags + 无条件授予（原版大灯塔写法）
-- ────────────────────────────────────────────────────────────────
INSERT INTO Types (Type, Kind) VALUES
	('ABILITY_CCB_ADV_GUIDANCE_RANGED',       'KIND_ABILITY'),
	('ABILITY_CCB_ADV_GUIDANCE_SIEGE',        'KIND_ABILITY'),
	('ABILITY_CCB_ADV_GUIDANCE_NAVAL_RANGED', 'KIND_ABILITY');

-- Inactive=1：能力"先存在但不生效"，由项目完成时的授予修正器点亮
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive, Permanent) VALUES
	('ABILITY_CCB_ADV_GUIDANCE_RANGED',
	 'LOC_ABILITY_CCB_ADV_GUIDANCE_BONUS_NAME', 'LOC_ABILITY_CCB_ADV_GUIDANCE_BONUS_DESCRIPTION', 1, 0),
	('ABILITY_CCB_ADV_GUIDANCE_SIEGE',
	 'LOC_ABILITY_CCB_ADV_GUIDANCE_BONUS_NAME', 'LOC_ABILITY_CCB_ADV_GUIDANCE_BONUS_DESCRIPTION', 1, 0),
	('ABILITY_CCB_ADV_GUIDANCE_NAVAL_RANGED',
	 'LOC_ABILITY_CCB_ADV_GUIDANCE_BONUS_NAME', 'LOC_ABILITY_CCB_ADV_GUIDANCE_BONUS_DESCRIPTION', 1, 0);

-- 谁可以持有（引擎的持有名单；真正的开关在项目完成后的授予修正器）
INSERT INTO TypeTags (Type, Tag) VALUES
	('ABILITY_CCB_ADV_GUIDANCE_RANGED',       'CLASS_RANGED'),        -- 陆军远程（野战炮 / 机枪 / 弓箭…）
	('ABILITY_CCB_ADV_GUIDANCE_SIEGE',        'CLASS_SIEGE'),         -- 攻城（射石炮 / 大炮 / 火箭炮…）
	('ABILITY_CCB_ADV_GUIDANCE_NAVAL_RANGED', 'CLASS_NAVAL_RANGED');  -- 海军远程（含潜艇 / 核潜艇 / U 艇）

-- 三条能力共用同一个 +3
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('CCB_MOD_ADV_GUIDANCE_CS', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_ADV_GUIDANCE_CS', 'Amount', 3);

INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
	('ABILITY_CCB_ADV_GUIDANCE_RANGED',       'CCB_MOD_ADV_GUIDANCE_CS'),
	('ABILITY_CCB_ADV_GUIDANCE_SIEGE',        'CCB_MOD_ADV_GUIDANCE_CS'),
	('ABILITY_CCB_ADV_GUIDANCE_NAVAL_RANGED', 'CCB_MOD_ADV_GUIDANCE_CS');

-- 战斗预览 / 单位面板上那一行说明
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
	('CCB_MOD_ADV_GUIDANCE_CS', 'Preview', 'LOC_CCB_MOD_ADV_GUIDANCE_CS_PREVIEW');

-- 三个授予修正器（不给 SubjectRequirementSetId → 授予玩家全部单位，类别由 TypeTags 把关）
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('CCB_MOD_ADV_GUIDANCE_GRANT_RANGED',       'MODIFIER_PLAYER_UNITS_GRANT_ABILITY'),
	('CCB_MOD_ADV_GUIDANCE_GRANT_SIEGE',        'MODIFIER_PLAYER_UNITS_GRANT_ABILITY'),
	('CCB_MOD_ADV_GUIDANCE_GRANT_NAVAL_RANGED', 'MODIFIER_PLAYER_UNITS_GRANT_ABILITY');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_ADV_GUIDANCE_GRANT_RANGED',       'AbilityType', 'ABILITY_CCB_ADV_GUIDANCE_RANGED'),
	('CCB_MOD_ADV_GUIDANCE_GRANT_SIEGE',        'AbilityType', 'ABILITY_CCB_ADV_GUIDANCE_SIEGE'),
	('CCB_MOD_ADV_GUIDANCE_GRANT_NAVAL_RANGED', 'AbilityType', 'ABILITY_CCB_ADV_GUIDANCE_NAVAL_RANGED');

-- 项目完成 → 挂上三条授予修正器（本工程已有同构先例：地球卫星 → 全体 +3）
INSERT INTO ProjectCompletionModifiers (ProjectType, ModifierId) VALUES
	('PROJECT_CCB_ADV_GUIDANCE', 'CCB_MOD_ADV_GUIDANCE_GRANT_RANGED'),
	('PROJECT_CCB_ADV_GUIDANCE', 'CCB_MOD_ADV_GUIDANCE_GRANT_SIEGE'),
	('PROJECT_CCB_ADV_GUIDANCE', 'CCB_MOD_ADV_GUIDANCE_GRANT_NAVAL_RANGED');

-- ============================================================================
-- 研究次数 / 立项状态（数据层表达不了）→ scripts/ccb_research.lua 记在玩家属性里：
--   CCB_RESEARCH_CHARGES          当前可用次数（激活文艺复兴及以后的大科学家 +1）
--   CCB_ADV_GUIDANCE_CHARGE_PAID  = 1 表示「高级制导」已立项（扣过 1 次 + 挂过放行修正器）
-- 面板 ui/ccb_research_panel.lua 只读这两个属性做门槛校验，自己不改数。
-- ============================================================================

-- ============================================================================
-- 2026-12-18 P31：铀矿浓缩技术（用户定案）
--   前置：科技 核聚变 `TECH_NUCLEAR_FUSION` + 市政 全球化 `CIVIC_GLOBALIZATION`
--   点数成本：1 点（用户：所有项目统一 1 点）；金价 1500 / 造价 400（沿用高级制导，联机速 200；2026-12-22 由 900 下调）
--   完成效果（挂 ProjectCompletionModifiers）：
--     ① 每座「有已改良铀矿」的城市 **+2 铀/回合**
--     ② 每座有「机场 BUILDING_AIRPORT」的城市 **+1 铀/回合**
--        （⚠ BBG 已有的 `BBG_AIRPORT_EXTRA_URANIUM` 已给每个机场 +1 铀，本项目再加 1 ⇒ 机场共 +2）
--   说明：库里资源累积只有「加法」型效果，没有百分比 ⇒ 按用户定案走加法；
--         「每城」用城市级需求集限定（REQUIREMENT_CITY_HAS_RESOURCE_TYPE_IMPROVED / _CITY_HAS_BUILDING）。
-- ============================================================================
INSERT INTO Types (Type, Kind) VALUES
	('PROJECT_CCB_URANIUM_ENRICH', 'KIND_PROJECT');

INSERT INTO Projects
	(ProjectType, Name, ShortName, Description, Cost,
	 CostProgressionModel, CostProgressionParam1,
	 SpaceRace, OuterDefenseRepair, WMD, MaxPlayerInstances, UnlocksFromEffect)
VALUES
	('PROJECT_CCB_URANIUM_ENRICH',
	 'LOC_PROJECT_CCB_URANIUM_ENRICH_NAME',
	 'LOC_PROJECT_CCB_URANIUM_ENRICH_SHORT_NAME',
	 'LOC_PROJECT_CCB_URANIUM_ENRICH_DESCRIPTION',
	 400,
	 'NO_PROGRESSION_MODEL', 0,
	 0, 0, 0, 1, 1);

-- 放行：核聚变科技 + 全球化市政（需求集把关；修正器由 gameplay Lua 在立项成功时挂到玩家身上）
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_URANIUM_ENRICH_ALLOW', 'REQUIREMENTSET_TEST_ALL');

INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_URANIUM_TECH_FUSION',         'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_URANIUM_CIVIC_GLOBALIZATION', 'REQUIREMENT_PLAYER_HAS_CIVIC');

INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_URANIUM_TECH_FUSION',         'TechnologyType', 'TECH_NUCLEAR_FUSION'),
	('CCB_REQ_URANIUM_CIVIC_GLOBALIZATION', 'CivicType',      'CIVIC_GLOBALIZATION');

INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_REQSET_URANIUM_ENRICH_ALLOW', 'CCB_REQ_URANIUM_TECH_FUSION'),
	('CCB_REQSET_URANIUM_ENRICH_ALLOW', 'CCB_REQ_URANIUM_CIVIC_GLOBALIZATION');

INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_MOD_ALLOW_PROJECT_URANIUM_ENRICH',
	 'MODIFIER_PLAYER_ALLOW_PROJECT_CHINA',
	 'CCB_REQSET_URANIUM_ENRICH_ALLOW');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_ALLOW_PROJECT_URANIUM_ENRICH', 'ProjectType', 'PROJECT_CCB_URANIUM_ENRICH');

-- 完成效果：两条「按城市」的铀累积加成
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_CITY_HAS_URANIUM_MINE', 'REQUIREMENTSET_TEST_ALL'),
	('CCB_REQSET_CITY_HAS_AIRPORT',      'REQUIREMENTSET_TEST_ALL');

INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_CITY_HAS_URANIUM_MINE', 'REQUIREMENT_CITY_HAS_RESOURCE_TYPE_IMPROVED'),
	('CCB_REQ_CITY_HAS_AIRPORT',      'REQUIREMENT_CITY_HAS_BUILDING');

INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_CITY_HAS_URANIUM_MINE', 'ResourceType', 'RESOURCE_URANIUM'),
	('CCB_REQ_CITY_HAS_AIRPORT',      'BuildingType', 'BUILDING_AIRPORT');

INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_REQSET_CITY_HAS_URANIUM_MINE', 'CCB_REQ_CITY_HAS_URANIUM_MINE'),
	('CCB_REQSET_CITY_HAS_AIRPORT',      'CCB_REQ_CITY_HAS_AIRPORT');

INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_MOD_URANIUM_MINE_ACCUM',
	 'MODIFIER_PLAYER_CITIES_ADJUST_EXTRA_ACCUMULATION_SPECIFIC_RESOURCE',
	 'CCB_REQSET_CITY_HAS_URANIUM_MINE'),
	('CCB_MOD_URANIUM_AIRPORT_ACCUM',
	 'MODIFIER_PLAYER_CITIES_ADJUST_EXTRA_ACCUMULATION_SPECIFIC_RESOURCE',
	 'CCB_REQSET_CITY_HAS_AIRPORT');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_URANIUM_MINE_ACCUM',    'ResourceType', 'RESOURCE_URANIUM'),
	('CCB_MOD_URANIUM_MINE_ACCUM',    'Amount', 2),
	('CCB_MOD_URANIUM_AIRPORT_ACCUM', 'ResourceType', 'RESOURCE_URANIUM'),
	('CCB_MOD_URANIUM_AIRPORT_ACCUM', 'Amount', 1);

INSERT INTO ProjectCompletionModifiers (ProjectType, ModifierId) VALUES
	('PROJECT_CCB_URANIUM_ENRICH', 'CCB_MOD_URANIUM_MINE_ACCUM'),
	('PROJECT_CCB_URANIUM_ENRICH', 'CCB_MOD_URANIUM_AIRPORT_ACCUM');
