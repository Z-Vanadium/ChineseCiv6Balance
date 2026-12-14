--===========================================================================================
-- CCB · 防空导弹车（UNIT_MOBILE_SAM）防空战斗力分两段 —— 2026-10-16（用户需求）
--                                        2026-12-15 改：走「晋升」路线（照原版 GDR 写法）
--
-- 【需求】研究「制导系统」解锁后，防空导弹车**只有 105 点防空战斗力**；再完成「激光」科技后
--         防空战斗力提升到 **125**（＝105 + 20）。
--
-- 【分工】
--   · 基础值（105）在 sql/Base/Units.sql 里改
--   · 本文件只负责「激光后 +20」这一段。
--
-- 【为什么改用晋升】（2026-12-15 用户建议 + 实测）
--   先前用「MODIFIER_PLAYER_UNITS_GRANT_ABILITY + 单位能力」：库里 6 项全都在
--   （TechnologyModifiers / Modifiers / ModifierArguments / UnitAbilities / UnitAbilityModifiers /
--     Requirements 均正确），但完成 TECH_LASERS 后防空力仍是 105。
--   改照**原版「巨人机器人 GDR」**的写法 —— 同样是「完成某科技 → 给该单位一个晋升」：
--     Expansion2_Technologies.xml：
--       <TechnologyType>TECH_ADVANCED_AI</TechnologyType>
--       <ModifierId>GDR_AA_DEFENSE_UPGRADE</ModifierId>            ← 挂在科技上
--         ModifierType = MODIFIER_PLAYER_UNITS_GRANT_PROMOTION
--         SubjectRequirementSet = 单位是 GDR
--         → 晋升 PROMOTION_GDR_AA_DEFENSE
--           └ MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（Amount +20）
--   本文件完全照抄这条链，只把单位换成 UNIT_MOBILE_SAM、科技换成 TECH_LASERS。
--   晋升建在防空导弹车自己的职业 PROMOTION_CLASS_SUPPORT 下（该职业原版没有任何晋升）。
--
--   ⚠ 另有一条兜底：scripts/ccb_mobilesam_guard.lua ——
--     若玩家在**载入存档时**就已经完成了 TECH_LASERS（科技类修正器只在「完成科技」那一刻挂上），
--     该脚本会用 AttachModifierByID 把授晋升修正器补挂上，保证老存档也能生效。
--===========================================================================================

--===========================================================================================
-- 1) 清理（本文件可重复执行；按外键依赖顺序从子到父删）
--===========================================================================================
-- 旧「单位能力」路线的残留
DELETE FROM UnitAbilityModifiers WHERE UnitAbilityType = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';
DELETE FROM UnitAbilities        WHERE UnitAbilityType = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';
DELETE FROM Types                WHERE Type = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';
-- 本文件的晋升 / 修饰符
DELETE FROM UnitPromotionModifiers WHERE UnitPromotionType = 'PROMOTION_CCB_MOBILE_SAM_LASER_AA';
DELETE FROM UnitPromotionPrereqs   WHERE UnitPromotion = 'PROMOTION_CCB_MOBILE_SAM_LASER_AA'
                                    OR PrereqUnitPromotion = 'PROMOTION_CCB_MOBILE_SAM_LASER_AA';
DELETE FROM UnitPromotions         WHERE UnitPromotionType = 'PROMOTION_CCB_MOBILE_SAM_LASER_AA';
DELETE FROM Types                  WHERE Type = 'PROMOTION_CCB_MOBILE_SAM_LASER_AA';
DELETE FROM ModifierArguments      WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM TechnologyModifiers    WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM GameModifiers          WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM Modifiers              WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM RequirementSetRequirements WHERE RequirementSetId IN ('CCB_REQSET_HAS_LASERS', 'CCB_REQSET_UNIT_IS_MOBILE_SAM');
DELETE FROM RequirementArguments   WHERE RequirementId IN ('CCB_REQ_HAS_LASERS', 'CCB_REQ_UNIT_IS_MOBILE_SAM');
DELETE FROM Requirements           WHERE RequirementId IN ('CCB_REQ_HAS_LASERS', 'CCB_REQ_UNIT_IS_MOBILE_SAM');
DELETE FROM RequirementSets        WHERE RequirementSetId IN ('CCB_REQSET_HAS_LASERS', 'CCB_REQSET_UNIT_IS_MOBILE_SAM');

--===========================================================================================
-- 2) 晋升：激光制导升级（+20 防空战斗力）
--    原版 GDR 的晋升行：Level=1 / Specialization=NULL / Column=0 / 无前置
--===========================================================================================
INSERT INTO Types (Type, Kind) VALUES
	('PROMOTION_CCB_MOBILE_SAM_LASER_AA', 'KIND_PROMOTION');

INSERT INTO UnitPromotions (UnitPromotionType, Name, Description, Level, PromotionClass, Column) VALUES
	('PROMOTION_CCB_MOBILE_SAM_LASER_AA',
	 'LOC_PROMOTION_CCB_MOBILE_SAM_LASER_AA_NAME',
	 'LOC_PROMOTION_CCB_MOBILE_SAM_LASER_AA_DESCRIPTION',
	 1, 'PROMOTION_CLASS_SUPPORT', 0);

-- 晋升承载的实际效果：防空战斗力 +20（原版唯一可用的防空战力效果，GDR 的 Drone Air Defense 同款）
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('CCB_MOBILE_SAM_LASER_AA_MOD', 'MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOBILE_SAM_LASER_AA_MOD', 'Amount', '20');

INSERT INTO UnitPromotionModifiers (UnitPromotionType, ModifierId) VALUES
	('PROMOTION_CCB_MOBILE_SAM_LASER_AA', 'CCB_MOBILE_SAM_LASER_AA_MOD');

--===========================================================================================
-- 3) 需求：主体单位是防空导弹车（Subject 需求集按**单位**求值）
--===========================================================================================
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_UNIT_IS_MOBILE_SAM', 'REQUIREMENT_UNIT_TYPE_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_UNIT_IS_MOBILE_SAM', 'UnitType', 'UNIT_MOBILE_SAM');

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_REQSET_UNIT_IS_MOBILE_SAM', 'REQUIREMENTSET_TEST_ALL');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_REQSET_UNIT_IS_MOBILE_SAM', 'CCB_REQ_UNIT_IS_MOBILE_SAM');

--===========================================================================================
-- 4) 授予链：完成 TECH_LASERS 的玩家 → 其防空导弹车 → 获得晋升
--===========================================================================================
-- 4.1 单位级：给该玩家的防空导弹车授予晋升（Subject 需求集按**单位**求值）
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId, Permanent) VALUES
	('CCB_MOBILE_SAM_LASER_GRANT', 'MODIFIER_PLAYER_UNITS_GRANT_PROMOTION', 'CCB_REQSET_UNIT_IS_MOBILE_SAM', 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOBILE_SAM_LASER_GRANT', 'PromotionType', 'PROMOTION_CCB_MOBILE_SAM_LASER_AA');

-- 4.2 科技级挂载：完成 TECH_LASERS 时把上面的授晋升修正器挂给该玩家
--     （原版 GDR 的 GDR_AA_DEFENSE_UPGRADE 就是这样挂在 TECH_ADVANCED_AI 上）
INSERT INTO TechnologyModifiers (TechnologyType, ModifierId) VALUES
	('TECH_LASERS', 'CCB_MOBILE_SAM_LASER_GRANT');
