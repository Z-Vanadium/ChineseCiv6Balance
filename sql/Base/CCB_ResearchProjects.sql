-- ============================================================================
-- CCB 1.9 · 额外科文面板 —— 研究次数 + 研究项目（第 1 号：高级制导）
-- ----------------------------------------------------------------------------
-- 文档：docs\额外科文面板_研究次数_待定方案.md（机制侦察 + 架构）
--       docs\额外科文面板_研究项目设计.md（15 个项目的内容设计；本轮只做 P 系列第 1 个「高级制导」）
--
-- 用户 2026-12-15 拍板（本文件按此实现）：
--   ① 次数**消耗制**：立项即扣 1 次研究次数
--   ② 每玩家一次、立项后**任意城市可造**该项目
--   ③ 砍掉「导弹发射井射程 12→18」（WMDs.ICBMStrikeRange 是静态列、没有按玩家的变体，
--      写进库里就是全球生效 → 1V1 里等于无人获益）
--   ④ 接受「人类专属」：AI 不会买立项建筑 → 拿不到；换来的是一切走引擎标准命令（多人/读档安全）
--   ⑤ 1500 金**随游戏速度自动缩放**：GOLD_PURCHASE_MULTIPLIER=2 ⇒ 立项建筑 Cost=1500
--      ⇒ 联机速 750×2 = 1500 金、标准速 1500×2 = 3000 金
--   ⑥ 本轮只做「高级制导」一个项目（数据表按可扩展写，加 P2~P15 只需追加行）
--   ⑦ 项目造价 900（联机速 450，与 PROJECT_LAUNCH_EARTH_SATELLITE 同价）
--   ⑧ 与「发射地球卫星 → 全体单位 +3 战斗力」**允许叠加** ⇒ 四类远程最高可到 +6
--
-- 机制依据（每条都查过库 / 游戏自带脚本，见待定方案 §二）：
--   · Projects.UnlocksFromEffect=1 = 原版「由效果放行」的项目（永乐三个离宫项目、
--     凯瑟琳宫廷节庆都是它），配合 MODIFIER_PLAYER_ALLOW_PROJECT_CHINA
--     （引擎效果 = EFFECT_ADD_PLAYER_PROJECT_AVAILABILITY，COLLECTION_OWNER）逐个玩家解锁。
--     ⚠ 库里 MAGNIFICENCES_ALLOW_PROJECT 这条就带 SubjectRequirementSetId（BBG/CCB 改的）
--       ⇒ 该修正器**支持需求集**，这是本方案的关键证据。
--   · 立项 = 买一座隐藏建筑（金币由引擎扣，不由 Lua 改金库）：
--     CityManager.RequestCommand(city, CityCommandTypes.PURCHASE,
--       {PARAM_BUILDING_TYPE=建筑Hash, PARAM_YIELD_TYPE=YIELD_GOLD})
--     写法同原版 ProductionPanel.lua:468-479。
--     ⚠ 故意**不写 PurchaseYield**：写了 YIELD_GOLD/YIELD_FAITH 它就会出现在原版城市的
--       购买列表里，玩家可以不花次数直接买立项（绕过「次数是硬指标」这条设计）。
--       不写 + InternalOnly=1 + MustPurchase=1 ⇒ 原版两个列表都看不到它（ProductionPanel.lua:2084-2097
--       的购买分支只认 PurchaseYield，生产分支要求 not row.MustPurchase）。
--   · 「+3 进攻力」只能走 MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH（原版没有"仅攻击"的战斗力
--     修正器，攻防通用 —— 与本工程 CCB_MOD_SPOTTER_2/3 同一条结论）。
--     授予方式照抄本工程已验证链路 CCB_IDEOLOGY_WAR_OF_RELIGION_COMBAT_STRENGTH_GIVER：
--     MODIFIER_PLAYER_UNITS_GRANT_ABILITY（Subject=单位级需求集）→ 能力 → 修正器。
--   · 覆盖四类：用 REQUIREMENT_UNIT_TAG_MATCHES（参数名 Tag）分别判
--     CLASS_RANGED / CLASS_SIEGE / CLASS_NAVAL_RANGED。
--     ⚠ 潜艇、核潜艇、U 型潜艇、私掠船、海狗**都自带 CLASS_NAVAL_RANGED**
--       （同时也带 CLASS_NAVAL_RAIDER）⇒ 只挂 NAVAL_RANGED 就同时覆盖了
--       「海军远程 + 潜艇与核潜艇」，而且**不会双重计入**（若再加 NAVAL_RAIDER，
--       潜艇会吃两次 +3 = +6）。
--     ⚠ 附带：私掠船 / 海狗 / 巴巴里海盗也带 NAVAL_RANGED → 同样 +3；
--       本项目的三个前置科技都是原子能/信息时代，那时这些船早已退役，实际无影响。
-- ============================================================================

-- ────────────────────────────────────────────────────────────────
-- 1. 立项建筑（隐藏，只能被本模组的「立项」按钮用标准金币购买命令买下）
--    Hidden「立项」建筑：InternalOnly=1 + MustPurchase=1 + PurchaseYield 留空
--    MaxPlayerInstances=1 ⇒ 每玩家一次（也顺手堵住"买两次"）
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
	 1500,   -- 联机速 750 × GOLD_PURCHASE_MULTIPLIER(2) = 1500 金；标准速 3000 金
	 1, -1,
	 0, 'DISTRICT_CITY_CENTER', 0, 0,
	 0, 0, 0, 0,
	 1, 0, 0, 0,
	 0, 0, 0, 0,
	 'NO_ERA', 0, 0, 0,
	 1, 0, 0, 0,
	 0);

-- ────────────────────────────────────────────────────────────────
-- 2. 项目放行：三个科技 + 拥有立项建筑 → 才在项目列表里看得到「高级制导」
--    GameModifiers 挂载 = 对所有玩家生效、按需求集逐玩家求值
-- ────────────────────────────────────────────────────────────────
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'REQUIREMENTSET_TEST_ALL');

INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_ADV_TECH_LASERS',    'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_ADV_TECH_GUIDANCE',  'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_ADV_TECH_ROCKETRY',  'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_ADV_FOUNDED',        'REQUIREMENT_PLAYER_HAS_BUILDING');

INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_ADV_TECH_LASERS',   'TechnologyType', 'TECH_LASERS'),           -- 激光（信息时代）
	('CCB_REQ_ADV_TECH_GUIDANCE', 'TechnologyType', 'TECH_GUIDANCE_SYSTEMS'), -- 制导系统（原子能时代）
	('CCB_REQ_ADV_TECH_ROCKETRY', 'TechnologyType', 'TECH_ROCKETRY'),         -- 火箭研究（原子能时代）
	('CCB_REQ_ADV_FOUNDED',       'BuildingType',   'BUILDING_CCB_RESEARCH_ADV_GUIDANCE');

INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_TECH_LASERS'),
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_TECH_GUIDANCE'),
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_TECH_ROCKETRY'),
	('CCB_REQSET_ADV_GUIDANCE_ALLOW', 'CCB_REQ_ADV_FOUNDED');

INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_MOD_ALLOW_PROJECT_ADV_GUIDANCE',
	 'MODIFIER_PLAYER_ALLOW_PROJECT_CHINA',       -- 效果 = EFFECT_ADD_PLAYER_PROJECT_AVAILABILITY
	 'CCB_REQSET_ADV_GUIDANCE_ALLOW');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_ALLOW_PROJECT_ADV_GUIDANCE', 'ProjectType', 'PROJECT_CCB_ADV_GUIDANCE');

INSERT INTO GameModifiers (ModifierId) VALUES
	('CCB_MOD_ALLOW_PROJECT_ADV_GUIDANCE');

-- ────────────────────────────────────────────────────────────────
-- 3. 项目本体
--    UnlocksFromEffect=1 ⇒ 默认不出现，只有上面那条修正器放行的玩家看得到
--    MaxPlayerInstances=1 ⇒ 每玩家只能做一次（做完就不再出现）
--    造价 900（联机速 450）= 与 PROJECT_LAUNCH_EARTH_SATELLITE 同价；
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
	 900,
	 'NO_PROGRESSION_MODEL', 0,
	 0, 0, 0, 1, 1);

-- ────────────────────────────────────────────────────────────────
-- 4. 项目完成后的效果：陆军远程 / 攻城 / 海军远程（含潜艇与核潜艇）+3 战斗力
--    ⚠ 与「发射地球卫星 → 全体单位 +3」（CCB_PROJECT_COMPLETION_STRENGTH_BONUS）可叠加
--    ★ 限定方式用「一个类别一个能力 + TypeTags + 无条件授予」——这是原版的写法：
--      ABILITY_GREAT_LIGHTHOUSE_MOVEMENT 就是「MODIFIER_PLAYER_UNITS_GRANT_ABILITY 不给需求集」
--      + TypeTags 只挂 4 个海军类别（COLLECTION_PLAYER_UNITS，SubjectRequirementSetId=None）。
--      TypeTags 就是引擎认的「哪些单位可以持有这个能力」名单（ReconSpotter 里踩过的同一条规则）。
--      这样不必去赌 REQUIREMENT_UNIT_TAG_MATCHES 能不能当单位级 modifier 的 subject。
--      ⚠ 三个能力各自只挂一个类别：潜艇同时带 NAVAL_RANGED 和 NAVAL_RAIDER，
--        我们只用 NAVAL_RANGED → 潜艇只吃一次 +3（再挂 NAVAL_RAIDER 就会变 +6）。
-- ────────────────────────────────────────────────────────────────
INSERT INTO Types (Type, Kind) VALUES
	('ABILITY_CCB_ADV_GUIDANCE_RANGED',       'KIND_ABILITY'),
	('ABILITY_CCB_ADV_GUIDANCE_SIEGE',        'KIND_ABILITY'),
	('ABILITY_CCB_ADV_GUIDANCE_NAVAL_RANGED', 'KIND_ABILITY');

-- Inactive=1：能力"先存在但不生效"，由项目完成时的授予修正器点亮
--   （照抄本工程已验证的 CCB_ABILITY_WAR_OF_RELIGION_IDEOLOGY_ABILITY 写法）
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

-- 三条修正器共用同一个 +3（各自挂到一个能力上）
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

-- 项目完成 → 挂上三条授予修正器（ProjectCompletionModifiers 全库 20 条在用；
--   本工程已有同构先例：PROJECT_LAUNCH_EARTH_SATELLITE → CCB_PROJECT_COMPLETION_STRENGTH_BONUS）
INSERT INTO ProjectCompletionModifiers (ProjectType, ModifierId) VALUES
	('PROJECT_CCB_ADV_GUIDANCE', 'CCB_MOD_ADV_GUIDANCE_GRANT_RANGED'),
	('PROJECT_CCB_ADV_GUIDANCE', 'CCB_MOD_ADV_GUIDANCE_GRANT_SIEGE'),
	('PROJECT_CCB_ADV_GUIDANCE', 'CCB_MOD_ADV_GUIDANCE_GRANT_NAVAL_RANGED');

-- ============================================================================
-- 研究次数（不是数据能表达的东西）→ 由 scripts/ccb_research.lua 记在玩家属性里：
--   CCB_RESEARCH_CHARGES     当前可用次数（激活文艺复兴及以后的大科学家 +1）
--   CCB_ADV_GUIDANCE_CHARGE_PAID = 1 表示已为「高级制导」扣过 1 次（幂等标记）
-- 面板 ui/ccb_research_panel.lua 只读这两个属性做门槛校验。
-- ============================================================================
