--==============================================================================================
--******                ENGLAND                           ******
--==============================================================================================

-- 2026/08/07 移除特色港口为海军+1速（在对应领袖中用 REQSET 实现）

-- Harbor gives 1 housing [Lighthouse loses 1]
INSERT INTO DistrictModifiers (DistrictType, ModifierId) VALUES
    ('DISTRICT_ROYAL_NAVY_DOCKYARD', 'BBG_HARBOR_HOUSING');

-- Sea Dog available at Exploration now
UPDATE Units SET PrereqCivic='CIVIC_EXPLORATION' WHERE UnitType='UNIT_ENGLISH_SEADOG';

-- 2026/06/30 回调红衫军和灯塔的点数类型回提督
-- 2025/12/09 redcoast move to tech industrialization, strength nerfed to 65
-- UPDATE Units SET Combat=65, PrereqTech='TECH_INDUSTRIALIZATION' WHERE UnitType='UNIT_ENGLISH_REDCOAT';
-- 15/05/2021: redcoast ability to +5 (from +10)
UPDATE ModifierArguments SET Value='5' WHERE ModifierId='REDCOAT_FOREIGN_COMBAT' AND Name='Amount';

UPDATE District_GreatPersonPoints SET PointsPerTurn=1 WHERE DistrictType='DISTRICT_ROYAL_NAVY_DOCKYARD' AND GreatPersonClassType='GREAT_PERSON_CLASS_ADMIRAL';

-- Doesn't have lighthouse req, recreate
INSERT OR IGNORE INTO Requirements(RequirementId, RequirementType) VALUES
    ('REQUIRES_CITY_HAS_LIGHTHOUSE', 'REQUIREMENT_CITY_HAS_BUILDING');
INSERT OR IGNORE INTO RequirementArguments(RequirementId, Name, Value) VALUES
    ('REQUIRES_CITY_HAS_LIGHTHOUSE', 'BuildingType', 'BUILDING_LIGHTHOUSE');
INSERT OR IGNORE INTO RequirementSets(RequirementSetId, RequirementSetType) VALUES
    ('BUILDING_IS_LIGHTHOUSE', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements(RequirementSetId, RequirementId) VALUES
    ('BUILDING_IS_LIGHTHOUSE', 'REQUIRES_CITY_HAS_LIGHTHOUSE');

-- INSERT INTO Modifiers (ModifierId, ModifierType, OwnerRequirementSetId, SubjectRequirementSetId) VALUES
--     ('BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD_GIVER', 'MODIFIER_PLAYER_CITIES_ATTACH_MODIFIER', NULL, NULL),
--     ('BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD', 'MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT', NULL, 'BUILDING_IS_LIGHTHOUSE');

-- INSERT INTO ModifierArguments (ModifierId , Name , Value) VALUES
--     ('BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD_GIVER', 'ModifierId', 'BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD'),
--     ('BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD', 'GreatPersonClassType', 'GREAT_PERSON_CLASS_ADMIRAL'),
--     ('BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD', 'Amount', '1');

-- INSERT INTO TraitModifiers(TraitType, ModifierId) VALUES
--     ('TRAIT_LEADER_PAX_BRITANNICA', 'BBG_ADMIRAL_LIGHTHOUSE_DOCKYARD_GIVER');

INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES 
('TRAIT_LEADER_PAX_BRITANNICA', 'CCB_ADMIRAL_LIGHTHORSE_DOCKYARD_GIVER');

INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, NewOnly, OwnerRequirementSetId, SubjectRequirementSetId) VALUES 
('CCB_ADMIRAL_LIGHTHORSE_DOCKYARD_GIVER', 'MODIFIER_PLAYER_CITIES_ATTACH_MODIFIER', 0, 0, 0, NULL, 'CITY_HAS_LIGHTHOUSE_REQUIREMENTS');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES 
('CCB_ADMIRAL_LIGHTHORSE_DOCKYARD_GIVER', 'ModifierId', 'CCB_ADMIRAL_LIGHTHORSE_DOCKYARD');

INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, NewOnly, OwnerRequirementSetId, SubjectRequirementSetId) VALUES 
('CCB_ADMIRAL_LIGHTHORSE_DOCKYARD', 'MODIFIER_SINGLE_CITY_DISTRICTS_ADJUST_GREAT_PERSON_POINTS', 0, 0, 0, NULL, 'BBG_DISTRICT_IS_DISTRICT_ROYAL_NAVY_DOCKYARD_REQSET');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES 
('CCB_ADMIRAL_LIGHTHORSE_DOCKYARD', 'Amount', '1'), 
('CCB_ADMIRAL_LIGHTHORSE_DOCKYARD', 'GreatPersonClassType', 'GREAT_PERSON_CLASS_ADMIRAL');


-- 04/07/24 England rework
-- Production towards IZ building deleted from England (moved to Victoria AoS)
DELETE FROM TraitModifiers WHERE ModifierId='TRAIT_ADJUST_INDUSTRIAL_ZONE_BUILDINGS_PRODUCTION' AND TraitType='TRAIT_CIVILIZATION_INDUSTRIAL_REVOLUTION';

-- 04/07/24 Seadogs nerfed to 53CS (from 55)
UPDATE Units SET RangedCombat=53 WHERE UnitType='UNIT_ENGLISH_SEADOG';


-- 04/07/24 Victoria AoE rework
-- trader/melee unit removed on settle on new continent
DELETE FROM TraitModifiers WHERE ModifierId IN ('TRAIT_FOREIGN_CONTINENT_TRADE_ROUTE', 'TRAIT_FOREIGN_CONTINENT_MELEE_UNIT');

-- now gets 1 melee unit when settling 10+tiles from capital    
INSERT INTO Modifiers (ModifierId, ModifierType, Permanent, SubjectRequirementSetId) VALUES
    ('BBG_TRAIT_GRANT_FREE_MELEE_UNIT_ON_10_OR_TILES_NEW_CITY', 'MODIFIER_PLAYER_CITIES_GRANT_UNIT_BY_CLASS', 1, 'BBG_OBJECT_10_OR_MORE_TILES_FROM_CAPITAL_REQSET');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_TRAIT_GRANT_FREE_MELEE_UNIT_ON_10_OR_TILES_NEW_CITY', 'UnitPromotionClassType', 'PROMOTION_CLASS_MELEE');
INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES
    ('TRAIT_LEADER_PAX_BRITANNICA', 'BBG_TRAIT_GRANT_FREE_MELEE_UNIT_ON_10_OR_TILES_NEW_CITY');

-- 04/07/24 Melee naval units can escort civilian
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS', 'CLASS_NAVAL_MELEE');
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive) VALUES
    ('BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS', 'LOC_BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS_NAME', 'LOC_BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS_DESC', 1);
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS', 'ESCORT_MOBILITY_SHARED_MOVEMENT');
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
    ('BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS_GIVER', 'MODIFIER_PLAYER_UNITS_GRANT_ABILITY');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS_GIVER', 'AbilityType', 'BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS');
INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES
    ('TRAIT_LEADER_PAX_BRITANNICA', 'BBG_ABILITY_AOE_MELEE_NAVAL_ESCORT_CIVILIANS_GIVER');
--     

-- 2026/07/12 拥有港口的城市训练的海军+1速
UPDATE Modifiers SET OwnerRequirementSetId='BBG_PLAYER_IS_LEADER_VICTORIA_REQSET' WHERE ModifierId='ROYAL_NAVY_DOCKYARD_GRANT_MOVEMENT_BONUS';

INSERT INTO Types (Type, Kind) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS', 'CLASS_NAVAL_MELEE');
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS', 'LOC_CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS_NAME', 'LOC_CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS_DESC', 1);
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS', 'CCB_MODIFIER_AOE_NAVAL_MELEE_GRANT_EXTRA_SIGHT');
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
    ('CCB_MODIFIER_AOE_NAVAL_MELEE_GRANT_EXTRA_SIGHT', 'MODIFIER_PLAYER_UNIT_ADJUST_SIGHT');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('CCB_MODIFIER_AOE_NAVAL_MELEE_GRANT_EXTRA_SIGHT', 'Amount', '1');
-- INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES
--     ('TRAIT_LEADER_PAX_BRITANNICA', 'CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS_GIVER');
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS_GIVER', 'MODIFIER_PLAYER_UNITS_GRANT_ABILITY');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS_GIVER', 'AbilityType', 'CCB_ABILITY_AOE_NAVAL_MELEE_GRANT_BONUS');

-- INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES
--     ('TRAIT_LEADER_PAX_BRITANNICA', 'CCB_ABILITY_AOE_NAVAL_MELEE_PROMOTION_NO_END_TURN');
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_PROMOTION_NO_END_TURN', 'MODIFIER_PLAYER_UNITS_PROMOTE_NO_FINISH_MOVES', 'REQSET_CCB_UNIT_PROMOTION_IS_NAVAL_MELEE');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('CCB_ABILITY_AOE_NAVAL_MELEE_PROMOTION_NO_END_TURN', 'NoFinishMoves', '1');

INSERT OR IGNORE INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES 
('REQSET_CCB_UNIT_PROMOTION_IS_NAVAL_MELEE', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES 
('REQSET_CCB_UNIT_PROMOTION_IS_NAVAL_MELEE', 'REQ_CCB_UNIT_PROMOTION_IS_NAVAL_MELEE');
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType) VALUES 
('REQ_CCB_UNIT_PROMOTION_IS_NAVAL_MELEE', 'REQUIREMENT_UNIT_PROMOTION_CLASS_MATCHES');
INSERT OR IGNORE INTO RequirementArguments (RequirementId, Name, Value) VALUES 
('REQ_CCB_UNIT_PROMOTION_IS_NAVAL_MELEE', 'UnitPromotionClass', 'PROMOTION_CLASS_NAVAL_MELEE');

--==============================================================================================
-- 2026/12/05 用户需求：英国「工业革命」的「军事工程师 +2 建造次数」增加前置条件 —— 需完成「军事学」
--
--   原实现（原版数据）：TRAIT_CIVILIZATION_INDUSTRIAL_REVOLUTION
--     → TRAIT_ADJUST_MILITARY_ENGINEER_BUILDCHARGES
--         = MODIFIER_PLAYER_TRAINED_UNITS_ADJUST_BUILDER_CHARGES，Amount=2
--           SubjectRequirementSetId = UNIT_IS_MILITARY_ENGINEER
--
--   改法：给该修正器补 **OwnerRequirementSetId**（玩家级）=「玩家已完成军事学」。
--     · 这个 modifier 是 "TRAINED_UNITS ..." 型：在**训练单位的那一刻**求值并写进单位状态，
--       所以 owner 需求集正好在"训练时"生效 —— 完成军事学之前训练的军事工程师不带 +2，
--       完成之后训练的才带 +2，与文案「完成军事学科技后，军事工程师额外获得2点劳动力次数」一致。
--     · ⚠ 不要写成 SubjectRequirementSetId：subject 是**单位**，把玩家级需求混进 subject 集
--       会改变求值域（本工程在别处踩过同类坑），owner 集才是正确的"玩家条件"挂点。
--   文案：lang/chinese.xml + lang/english.xml 的 LOC_TRAIT_CIVILIZATION_INDUSTRIAL_REVOLUTION_DESCRIPTION。
--==============================================================================================
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType, Inverse) VALUES
    ('CCB_REQ_PLAYER_HAS_MILITARY_SCIENCE', 'REQUIREMENT_PLAYER_HAS_TECHNOLOGY', 0);
INSERT OR IGNORE INTO RequirementArguments (RequirementId, Name, Value) VALUES
    ('CCB_REQ_PLAYER_HAS_MILITARY_SCIENCE', 'TechnologyType', 'TECH_MILITARY_SCIENCE');
INSERT OR IGNORE INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('CCB_REQSET_PLAYER_HAS_MILITARY_SCIENCE', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('CCB_REQSET_PLAYER_HAS_MILITARY_SCIENCE', 'CCB_REQ_PLAYER_HAS_MILITARY_SCIENCE');

UPDATE Modifiers SET OwnerRequirementSetId = 'CCB_REQSET_PLAYER_HAS_MILITARY_SCIENCE'
    WHERE ModifierId = 'TRAIT_ADJUST_MILITARY_ENGINEER_BUILDCHARGES';