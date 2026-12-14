--===========================================================================================
-- CCB · 防空导弹车（UNIT_MOBILE_SAM）防空战斗力分两段 —— 2026-10-16（用户需求）
--                                        2026-12-15 修：改用 TechnologyModifiers 挂载
--
-- 【需求】研究「制导系统」解锁后，防空导弹车**只有 105 点防空战斗力**；再完成「激光」科技后
--         防空战斗力提升到 **125**（＝105 + 20）。
--
-- 【分工】
--   · 基础值（105）在 sql/Base/Units.sql 里改（原 CCB 是 125，原版本体是 100）
--   · 本文件只负责「激光后 +20」这一段：
--       ① 需求：主体单位是 UNIT_MOBILE_SAM（REQUIREMENT_UNIT_TYPE_MATCHES）
--       ② 科技级挂载：TECH_LASERS → MODIFIER_PLAYER_UNITS_GRANT_ABILITY（主体需求集＝是防空导弹车）
--       ③ 单位能力 CCB_ABILITY_MOBILE_SAM_LASER_AA
--            └ MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（Amount=+20）
--
-- 【为什么这么绕】原版唯一能改防空战斗力的效果是 EFFECT_ADJUST_UNIT_ANTI_AIR_STRENGTH，
--   它只绑定在 MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（集合 COLLECTION_OWNER＝
--   「拥有该修正器的单位」）⇒ 必须先把修正器挂到**单位**上，而「单位级挂载」只有
--   UnitAbilityModifiers 一条路；能力又要按科技条件授予 ⇒ 于是走上面这条授予链。
--
-- 【2026-12-15 修正记录】
--   原写法： GameModifiers → MODIFIER_ALL_PLAYERS_ATTACH_MODIFIER（Subject = 玩家已完成 TECH_LASERS）
--                     → MODIFIER_PLAYER_UNITS_GRANT_ABILITY（Subject = 单位是防空导弹车）
--   实测：完成 TECH_LASERS 后防空力仍是 105（没 +20）。
--   原因：**GameModifiers 在开局对所有玩家求值一次**，开局没人有激光 → 整条链从未挂上；
--         之后科技完成也不会重新求值。
--   正确写法（原版「巨人机器人 GDR 激光后防空 130」同款，见 Expansion2_Technologies.xml）：
--     <TechnologyType>TECH_ADVANCED_POWER_CELLS</TechnologyType>
--     <ModifierId>GDR_AA_DEFENSE_UPGRADE</ModifierId>        ← 挂在**科技**上
--       → MODIFIER_PLAYER_UNITS_GRANT_PROMOTION（Subject = 单位是 GDR）
--       → 晋升 → MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（Amount=40）
--   即：**科技解锁的增益要挂到 TechnologyModifiers**，由「完成该科技」把修正器挂给该玩家。
--   （本模组其它科技解锁项也都用 TechnologyModifiers；只有本文件与 CCB_ReinforcedFort 用了
--     GameModifiers + 科技需求 的写法 —— 后者若也依赖「科技完成/未完成」动态求值，同样可疑。）
--
--   ⚠ 另：授能修正器加 Permanent=1（原版兵马俑 TERRACOTTA_ARMY_ARCHAEOLOGIST_OPEN_BORDERS 同款），
--     避免被重新求值时撤销授能。
--===========================================================================================

--===========================================================================================
-- 1) 清理（本文件可重复执行；按外键依赖顺序从子到父删）
--===========================================================================================
DELETE FROM UnitAbilityModifiers WHERE UnitAbilityType = 'CCB_ABILITY_MOBILE_SAM_LASER_AA';
DELETE FROM ModifierArguments    WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM TechnologyModifiers  WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM GameModifiers        WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
DELETE FROM Modifiers            WHERE ModifierId LIKE 'CCB_MOBILE_SAM_LASER_%';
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
-- 4) 授予链：完成 TECH_LASERS 的玩家 → 其防空导弹车 → 获得能力
--===========================================================================================
-- 4.1 单位级：给该玩家的防空导弹车授予能力（Subject 需求集按**单位**求值）
--     Permanent=1：原版兵马俑 TERRACOTTA_ARMY_ARCHAEOLOGIST_OPEN_BORDERS 同款写法。
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId, Permanent) VALUES
	('CCB_MOBILE_SAM_LASER_GRANT', 'MODIFIER_PLAYER_UNITS_GRANT_ABILITY', 'CCB_REQSET_UNIT_IS_MOBILE_SAM', 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOBILE_SAM_LASER_GRANT', 'AbilityType', 'CCB_ABILITY_MOBILE_SAM_LASER_AA');

-- 4.2 科技级挂载（★ 2026-12-15 改）：完成 TECH_LASERS 时把上面的授能修正器挂给该玩家
--     原版 GDR「激光后防空 130」就是用 TechnologyModifiers 挂 GRANT_* 的。
INSERT INTO TechnologyModifiers (TechnologyType, ModifierId) VALUES
	('TECH_LASERS', 'CCB_MOBILE_SAM_LASER_GRANT');
