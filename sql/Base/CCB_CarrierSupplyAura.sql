--===========================================================================================
-- CCB · 航空母舰「补给光环」 —— 2026-10-16（用户需求）
--
-- 【需求】航母周围 1 格内的**己方 / 同盟**船只，回血被补足到「己方领土」水平；
--         **中立 / 敌方**玩家的单位不受益。
--
-- 【机制】完全复刻原版「医疗兵」那条链（本工程补给车队也用它，见 sql/Base/Units.sql L212）：
--   单位能力（挂 CLASS_NAVAL_CARRIER 标签 → 航母天生拥有，Inactive=0）
--     └─ UnitAbilityModifiers
--          └─ MODIFIER_PLAYER_UNITS_ADJUST_HEAL_PER_TURN
--               CollectionType = COLLECTION_PLAYER_UNITS（己方单位）
--               EffectType     = EFFECT_ADJUST_UNIT_HEALING_MODIFIERS
--               SubjectRequirementSetId = 本文件的三个需求集之一
--   同盟单位另开一个动态修正器类型（COLLECTION_ALLIANCE_UNITS）覆盖。
--   ⚠ 同队（team）是否也吃得到，取决于引擎对 ALLIANCE 集合的判定 —— 见 docs 测试清单待验项。
--
-- 【数值口径】本体回血基数假定为  己方领土 20 / 中立 10 / 敌方 0
--   → 补足到「己方领土水平」需要：中立水域 +10、敌方水域 +20（已在己方领土内不再叠加）
--   ★★ 若实测基数不是 20/10/0，只需改下面 ModifierArguments 里的 10 与 20 两个数字 ★★
--
-- 【为什么不用 CCB 自己的命名空间隔离】需求类型、集合类型都是原版枚举；只有 ability /
--   modifier 类型 / 需求（集）用 CCB_ 前缀，便于卸载与排查。
--===========================================================================================

--===========================================================================================
-- 1) 清理（本文件可重复执行；按外键依赖顺序从子到父删）
--===========================================================================================
DELETE FROM UnitAbilityModifiers     WHERE UnitAbilityType = 'CCB_ABILITY_CARRIER_SUPPLY_AURA';
DELETE FROM ModifierArguments        WHERE ModifierId LIKE 'CCB_CARRIER_AURA_%';
DELETE FROM Modifiers                WHERE ModifierId LIKE 'CCB_CARRIER_AURA_%';
DELETE FROM RequirementSetRequirements WHERE RequirementSetId IN ('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'CCB_REQSET_CARRIER_AURA_ENEMY');
DELETE FROM RequirementArguments     WHERE RequirementId LIKE 'CCB_REQ_CARRIER_AURA_%';
DELETE FROM Requirements             WHERE RequirementId LIKE 'CCB_REQ_CARRIER_AURA_%';
DELETE FROM RequirementSets          WHERE RequirementSetId IN ('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'CCB_REQSET_CARRIER_AURA_ENEMY');
DELETE FROM UnitAbilities            WHERE UnitAbilityType = 'CCB_ABILITY_CARRIER_SUPPLY_AURA';
DELETE FROM TypeTags                 WHERE Type = 'CCB_ABILITY_CARRIER_SUPPLY_AURA';
DELETE FROM DynamicModifiers         WHERE ModifierType = 'CCB_MODIFIER_ALLIANCE_UNITS_ADJUST_HEAL_PER_TURN';
DELETE FROM Types                    WHERE Type IN ('CCB_ABILITY_CARRIER_SUPPLY_AURA',
                                                     'CCB_MODIFIER_ALLIANCE_UNITS_ADJUST_HEAL_PER_TURN');

--===========================================================================================
-- 2) 能力类型 + 挂到「航母」标签 + 动态修正器类型（同盟集合）
--===========================================================================================
INSERT INTO Types (Type, Kind) VALUES
	('CCB_ABILITY_CARRIER_SUPPLY_AURA', 'KIND_ABILITY'),
	('CCB_MODIFIER_ALLIANCE_UNITS_ADJUST_HEAL_PER_TURN', 'KIND_MODIFIER');

-- 航母单位本身的标签：CLASS_NAVAL_CARRIER（原版 TypeTags 已有 UNIT_AIRCRAFT_CARRIER → CLASS_NAVAL_CARRIER）
INSERT INTO TypeTags (Type, Tag) VALUES
	('CCB_ABILITY_CARRIER_SUPPLY_AURA', 'CLASS_NAVAL_CARRIER');

-- 同盟单位也要能吃到光环：原版 MODIFIER_PLAYER_UNITS_ADJUST_HEAL_PER_TURN 固定 COLLECTION_PLAYER_UNITS，
-- 所以另开一个同效果、不同集合的动态修正器类型。
INSERT INTO DynamicModifiers (ModifierType, CollectionType, EffectType) VALUES
	('CCB_MODIFIER_ALLIANCE_UNITS_ADJUST_HEAL_PER_TURN', 'COLLECTION_ALLIANCE_UNITS', 'EFFECT_ADJUST_UNIT_HEALING_MODIFIERS');

-- Inactive=0 → 带该标签的单位**天生**拥有（与 ABILITY_MEDIC_HEAL 同款；不是卡片授予）
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive) VALUES
	('CCB_ABILITY_CARRIER_SUPPLY_AURA',
	 'LOC_ABILITY_CCB_CARRIER_SUPPLY_AURA_NAME',
	 'LOC_ABILITY_CCB_CARRIER_SUPPLY_AURA_DESCRIPTION',
	 0);

--===========================================================================================
-- 3) 需求：邻接航母 / 仅海上单位 / 按领土归属区分
--===========================================================================================
-- 3.1 主体必须是「海上单位」（船只；陆军/空军/平民不吃）
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_CARRIER_AURA_IS_SEA_UNIT', 'REQUIREMENT_UNIT_DOMAIN_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_CARRIER_AURA_IS_SEA_UNIT', 'UnitDomain', 'DOMAIN_SEA');

-- 3.2 主体所在格 1 环内有**己方/友方**航母（Great General 光环同款需求类型）
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_CARRIER_AURA_ADJACENT', 'REQUIREMENT_PLOT_ADJACENT_FRIENDLY_UNIT_TAG_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_CARRIER_AURA_ADJACENT', 'Tag', 'CLASS_NAVAL_CARRIER'),
	('CCB_REQ_CARRIER_AURA_ADJACENT', 'IncludeCenter', '0');

-- 3.3 领土归属：己方领土 → 不吃（本体已经按己方领土回血，避免叠加成 40）
INSERT INTO Requirements (RequirementId, RequirementType, Inverse) VALUES
	('CCB_REQ_CARRIER_AURA_NOT_OWN_TERRITORY', 'REQUIREMENT_UNIT_IN_OWNER_TERRITORY', 1),
	('CCB_REQ_CARRIER_AURA_NOT_ENEMY_TERRITORY', 'REQUIREMENT_UNIT_IN_ENEMY_TERRITORY', 1),
	('CCB_REQ_CARRIER_AURA_IN_ENEMY_TERRITORY', 'REQUIREMENT_UNIT_IN_ENEMY_TERRITORY', 0);

--===========================================================================================
-- 4) 需求集
--===========================================================================================
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'REQUIREMENTSET_TEST_ALL'),
	('CCB_REQSET_CARRIER_AURA_ENEMY',   'REQUIREMENTSET_TEST_ALL');

INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	-- 中立水域（未占水域 / 无主水域 / 友方水域以外）：补 +10
	('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'CCB_REQ_CARRIER_AURA_IS_SEA_UNIT'),
	('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'CCB_REQ_CARRIER_AURA_ADJACENT'),
	('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'CCB_REQ_CARRIER_AURA_NOT_OWN_TERRITORY'),
	('CCB_REQSET_CARRIER_AURA_NEUTRAL', 'CCB_REQ_CARRIER_AURA_NOT_ENEMY_TERRITORY'),
	-- 敌方水域：本体回血 0，补 +20
	('CCB_REQSET_CARRIER_AURA_ENEMY',   'CCB_REQ_CARRIER_AURA_IS_SEA_UNIT'),
	('CCB_REQSET_CARRIER_AURA_ENEMY',   'CCB_REQ_CARRIER_AURA_ADJACENT'),
	('CCB_REQSET_CARRIER_AURA_ENEMY',   'CCB_REQ_CARRIER_AURA_IN_ENEMY_TERRITORY');

--===========================================================================================
-- 5) 修正器（4 条：中立/敌方 × 己方/同盟）
--===========================================================================================
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_CARRIER_AURA_NEUTRAL_OWN',      'MODIFIER_PLAYER_UNITS_ADJUST_HEAL_PER_TURN',        'CCB_REQSET_CARRIER_AURA_NEUTRAL'),
	('CCB_CARRIER_AURA_ENEMY_OWN',        'MODIFIER_PLAYER_UNITS_ADJUST_HEAL_PER_TURN',        'CCB_REQSET_CARRIER_AURA_ENEMY'),
	('CCB_CARRIER_AURA_NEUTRAL_ALLIANCE', 'CCB_MODIFIER_ALLIANCE_UNITS_ADJUST_HEAL_PER_TURN',  'CCB_REQSET_CARRIER_AURA_NEUTRAL'),
	('CCB_CARRIER_AURA_ENEMY_ALLIANCE',   'CCB_MODIFIER_ALLIANCE_UNITS_ADJUST_HEAL_PER_TURN',  'CCB_REQSET_CARRIER_AURA_ENEMY');

-- ★★ 数值口径（唯一需要校准的两处）：中立 +10 / 敌方 +20 ⇒ 两者都被补到「己方领土 20」★★
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_CARRIER_AURA_NEUTRAL_OWN',      'Amount', '10'),
	('CCB_CARRIER_AURA_NEUTRAL_OWN',      'Type',   'ALL'),
	('CCB_CARRIER_AURA_ENEMY_OWN',        'Amount', '20'),
	('CCB_CARRIER_AURA_ENEMY_OWN',        'Type',   'ALL'),
	('CCB_CARRIER_AURA_NEUTRAL_ALLIANCE', 'Amount', '10'),
	('CCB_CARRIER_AURA_NEUTRAL_ALLIANCE', 'Type',   'ALL'),
	('CCB_CARRIER_AURA_ENEMY_ALLIANCE',   'Amount', '20'),
	('CCB_CARRIER_AURA_ENEMY_ALLIANCE',   'Type',   'ALL');

--===========================================================================================
-- 6) 把 4 条修正器挂到航母的能力上
--===========================================================================================
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
	('CCB_ABILITY_CARRIER_SUPPLY_AURA', 'CCB_CARRIER_AURA_NEUTRAL_OWN'),
	('CCB_ABILITY_CARRIER_SUPPLY_AURA', 'CCB_CARRIER_AURA_ENEMY_OWN'),
	('CCB_ABILITY_CARRIER_SUPPLY_AURA', 'CCB_CARRIER_AURA_NEUTRAL_ALLIANCE'),
	('CCB_ABILITY_CARRIER_SUPPLY_AURA', 'CCB_CARRIER_AURA_ENEMY_ALLIANCE');
