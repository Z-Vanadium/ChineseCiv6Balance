--===========================================================================================
-- CCB · 防空导弹车（UNIT_MOBILE_SAM）防空战斗力分两段 —— 2026-10-16（用户需求）
--
-- 【需求】研究「制导系统」解锁后，防空导弹车**只有 105 点防空战斗力**；再完成「激光」科技后
--         防空战斗力提升到 **125**（＝105 + 20）。
--
-- 【分工】
--   · 基础值（105）在 sql/Base/Units.sql 里改（原 CCB 是 125，原版本体是 100）
--   · 本文件只负责「激光后 +20」这一段：
--       ① 需求：玩家已完成 TECH_LASERS（REQUIREMENT_PLAYER_HAS_TECHNOLOGY）
--       ② 需求：主体单位是 UNIT_MOBILE_SAM（REQUIREMENT_UNIT_TYPE_MATCHES）
--       ③ 授予链（本工程既有写法，同 CCB_ReinforcedFort.sql 的授权链）：
--            GameModifiers → MODIFIER_ALL_PLAYERS_ATTACH_MODIFIER（Subject=玩家级：有激光）
--              └ MODIFIER_PLAYER_UNITS_GRANT_ABILITY（Subject=单位级：是防空导弹车）
--                   └ 单位能力 CCB_ABILITY_MOBILE_SAM_LASER_AA
--                        └ MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（Amount=+20）
--
-- 【为什么这么绕】原版唯一能改防空战斗力的效果是 EFFECT_ADJUST_UNIT_ANTI_AIR_STRENGTH，
--   它只绑定在 MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（集合 COLLECTION_OWNER＝
--   「拥有该修正器的单位」）⇒ 必须先把修正器挂到**单位**上，而「单位级挂载」只有
--   UnitAbilityModifiers 一条路；能力又要按科技条件授予 ⇒ 于是走上面这条授予链。
--   ⚠ 本体从未用过这个效果类型（全库仅类型定义）→ 首次实测要重点确认「激光后确实 +20」。
--===========================================================================================

--===========================================================================================
-- 1) 清理（本文件可重复执行；按外键依赖顺序从子到父删）
--===========================================================================================
DELETE FROM UnitAbilityModifiers WHERE UnitAbilityType = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';
DELETE FROM ModifierArguments    WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM Modifiers            WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM GameModifiers        WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM RequirementSetRequirements WHERE RequirementSetId IN ('CCB_REQSET_HAS_LASERS', 'CCB_REQSET_UNIT_IS_MOBILE_SAM');
DELETE FROM RequirementArguments WHERE RequirementId IN ('CCB_REQ_HAS_LASERS', 'CCB_REQ_UNIT_IS_MOBILE_SAM');
DELETE FROM Requirements         WHERE RequirementId IN ('CCB_REQ_HAS_LASERS', 'CCB_REQ_UNIT_IS_MOBILE_SAM');
DELETE FROM RequirementSets      WHERE RequirementSetId IN ('CCB_REQSET_HAS_LASERS', 'CCB_REQSET_UNIT_IS_MOBILE_SAM');
DELETE FROM UnitAbilities        WHERE UnitAbilityType = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';
DELETE FROM Types                WHERE Type = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';

--===========================================================================================
-- 2) 单位能力（不靠标签天生授予；由下面的授予链按科技条件给）
--===========================================================================================
INSERT INTO Types (Type, Kind) VALUES
	('CCB_ABILITY_MOBILE_SAM_LASER_AA', 'KIND_ABILITY');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive) VALUES
	('CCB_ABILITY_MOBILE_SAM_LASER_AA',
	 'LOC_ABILITY_CCB_MOBILE_SAM_LASER_AA_NAME',
	 'LOC_ABILITY_CCB_MOBILE_SAM_LASER_AA_DESCRIPTION',
	 1);

-- 能力承载的实际效果：防空战斗力 +20（原版唯一可用的防空战斗力效果）
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('CCB_MOBILE_SAM_LASER_AA_MOD', 'MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOBILE_SAM_LASER_AA_MOD', 'Amount', '20');

INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
	('CCB_ABILITY_MOBILE_SAM_LASER_AA', 'CCB_MOBILE_SAM_LASER_AA_MOD');

--===========================================================================================
-- 3) 需求：玩家完成「激光」 / 主体是防空导弹车
--===========================================================================================
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_HAS_LASERS', 'REQUIREMENT_PLAYER_HAS_TECHNOLOGY'),
	('CCB_REQ_UNIT_IS_MOBILE_SAM', 'REQUIREMENT_UNIT_TYPE_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_HAS_LASERS', 'TechnologyType', 'TECH_LASERS'),
	('CCB_REQ_UNIT_IS_MOBILE_SAM', 'UnitType', 'UNIT_MOBILE_SAM');

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_HAS_LASERS', 'REQUIREMENTSET_TEST_ALL'),
	('CCB_REQSET_UNIT_IS_MOBILE_SAM', 'REQUIREMENTSET_TEST_ALL');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_REQSET_HAS_LASERS', 'CCB_REQ_HAS_LASERS'),
	('CCB_REQSET_UNIT_IS_MOBILE_SAM', 'CCB_REQ_UNIT_IS_MOBILE_SAM');

--===========================================================================================
-- 4) 授予链：有激光的玩家 → 其防空导弹车 → 获得能力
--===========================================================================================
-- 4.1 单位级：给该玩家的防空导弹车授予能力（Subject 需求集按**单位**求值）
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_MOBILE_SAM_LASER_GRANT', 'MODIFIER_PLAYER_UNITS_GRANT_ABILITY', 'CCB_REQSET_UNIT_IS_MOBILE_SAM');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOBILE_SAM_LASER_GRANT', 'AbilityType', 'CCB_ABILITY_MOBILE_SAM_LASER_AA');

-- 4.2 玩家级：只把上面那条挂给「已完成激光」的玩家（Subject 需求集按**玩家**求值）
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
	('CCB_MOBILE_SAM_LASER_PARENT', 'MODIFIER_ALL_PLAYERS_ATTACH_MODIFIER', 'CCB_REQSET_HAS_LASERS');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOBILE_SAM_LASER_PARENT', 'ModifierId', 'CCB_MOBILE_SAM_LASER_GRANT');

-- 4.3 全局挂载（GameModifiers = 对所有玩家生效的入口）
INSERT INTO GameModifiers (ModifierId) VALUES
	('CCB_MOBILE_SAM_LASER_PARENT');
