-- Alfred Nobel grants one diplo point
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
    ('BBG_GREATPERSON_1DIPLOPOINT', 'MODIFIER_PLAYER_ADJUST_DIPLOMATIC_VICTORY_POINTS');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_GREATPERSON_1DIPLOPOINT', 'Amount', '1');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_ALFRED_NOBEL', 'BBG_GREATPERSON_1DIPLOPOINT', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_PLAYER');

---- GREAT MERCHANTS
-- John Spilsbury
UPDATE ModifierArguments SET Value='2' WHERE ModifierId='GREATPERSON_GRANT_TOYS' AND Name='Amount';

-- Jamsetji Tata
UPDATE ModifierArguments SET Value='50' WHERE ModifierId='GREATPERSON_CAMPUS_TOURISM' AND Name='Amount';

-- Masary Ibuka
UPDATE ModifierArguments SET Value='50' WHERE ModifierId='GREATPERSON_INDUSTRIAL_ZONE_TOURISM' AND Name='Amount';

-- Raja Toda Mal
UPDATE ModifierArguments SET Value='1.0' WHERE ModifierId='GREATPERSON_DOMESTIC_ROUTE_GOLD_PER_SPECIALTY_DISTRICT' AND Name='Amount';

-- Sarah Breedlove
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_SARAH_BREEDLOVE', 'GREATPERSON_EXTRA_TRADE_ROUTE_CAPACITY', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE');
    
-- 21/08/22 Mendeleev also gives 50% bonus prod towards labs
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('BBG_GREATPERSON_LAB_BOOST', 'MODIFIER_PLAYER_CITIES_ADJUST_BUILDING_PRODUCTION');
INSERT INTO ModifierArguments(ModifierId, Name, Value) VALUES
	('BBG_GREATPERSON_LAB_BOOST', 'BuildingType', 'BUILDING_RESEARCH_LAB'),
	('BBG_GREATPERSON_LAB_BOOST', 'Amount', '50');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_DMITRI_MENDELEEV', 'BBG_GREATPERSON_LAB_BOOST', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_PLAYER');

--23/08/22 Turing also gives the tech if you already have eureka
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('BBG_GREAT_PERSON_INDIVIDUAL_BOOST_OR_GRANT_COMPUTERS', 'MODIFIER_PLAYER_GRANT_SPECIFIC_TECH_BOOST');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('BBG_GREAT_PERSON_INDIVIDUAL_BOOST_OR_GRANT_COMPUTERS', 'TechType', 'TECH_COMPUTERS'),
	('BBG_GREAT_PERSON_INDIVIDUAL_BOOST_OR_GRANT_COMPUTERS', 'GrantTechIfBoosted', '1');
DELETE FROM GreatPersonIndividualActionModifiers WHERE ModifierId='GREATPERSON_COMPUTERSTECHBOOST' AND GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_ALAN_TURING';
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
	('GREAT_PERSON_INDIVIDUAL_ALAN_TURING', 'BBG_GREAT_PERSON_INDIVIDUAL_BOOST_OR_GRANT_COMPUTERS', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE');

--23/08/22 Sinan give 1 housing and 1 amenity on city center (2 charges) instead of culture bomb on industrial zone
DELETE FROM GreatPersonIndividualActionModifiers WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_MIMAR_SINAN';
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_MIMAR_SINAN', 'GREATPERSON_CITY_HOUSING_SMALL', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE'),
    ('GREAT_PERSON_INDIVIDUAL_MIMAR_SINAN', 'GREATPERSON_CITY_AMENITIES_SMALL', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE');
UPDATE GreatPersonIndividuals SET ActionCharges=2 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_MIMAR_SINAN';

-- Boudica gives Military Engineer (instead of convert barbarian units)

--PLAYER_HAS_AT_LEAST_ONE_CITY_REQUIREMENTS was introduced in GS recreate
INSERT OR IGNORE INTO Requirements(RequirementId, RequirementType) VALUES
    ('REQUIRES_PLAYER_HAS_AT_LEAST_ONE_CITY', 'REQUIREMENT_PLAYER_HAS_AT_LEAST_NUMBER_CITIES');
INSERT OR IGNORE INTO RequirementArguments(RequirementId, Name, Value) VALUES
    ('REQUIRES_PLAYER_HAS_AT_LEAST_ONE_CITY', 'Amount', 1);
INSERT OR IGNORE INTO RequirementSets(RequirementSetId, RequirementSetType) VALUES
    ('PLAYER_HAS_AT_LEAST_ONE_CITY_REQUIREMENTS', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements(RequirementSetId, RequirementId) VALUES
    ('PLAYER_HAS_AT_LEAST_ONE_CITY_REQUIREMENTS', 'REQUIRES_PLAYER_HAS_AT_LEAST_ONE_CITY');

UPDATE Modifiers SET ModifierType='MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL' WHERE ModifierId='GREATPERSON_BOUDICA_ACTIVE';
UPDATE Modifiers SET SubjectRequirementSetId='PLAYER_HAS_AT_LEAST_ONE_CITY_REQUIREMENTS' WHERE ModifierId='GREATPERSON_BOUDICA_ACTIVE';
DELETE FROM ModifierArguments WHERE ModifierId='GREATPERSON_BOUDICA_ACTIVE';
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_BOUDICA_ACTIVE', 'UnitType', 'UNIT_MILITARY_ENGINEER'),
    ('GREATPERSON_BOUDICA_ACTIVE', 'Amount', '1');
UPDATE GreatPersonIndividuals SET ActionRequiresAdjacentBarbarianUnit=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_BOUDICA';
UPDATE GreatPersonIndividuals SET ActionEffectTileHighlighting=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_BOUDICA';
UPDATE GreatPersonIndividuals SET ActionRequiresNoMilitaryUnit=1 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_BOUDICA';

-- Aethelflaed gives trebuchet with experience (instead of +2 loyalty)
UPDATE Modifiers SET ModifierType='MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL' WHERE ModifierId='GREATPERSON_AETHELFLAED_ACTIVE';
DELETE FROM ModifierArguments WHERE ModifierId='GREATPERSON_AETHELFLAED_ACTIVE';
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_AETHELFLAED_ACTIVE', 'UnitType', 'UNIT_TREBUCHET'),
    ('GREATPERSON_AETHELFLAED_ACTIVE', 'Amount', '1'),
    ('GREATPERSON_AETHELFLAED_ACTIVE', 'AllowUniqueOverride', '1');
UPDATE GreatPersonIndividualActionModifiers SET AttachmentTargetType='GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_AETHELFLAED';
UPDATE GreatPersonIndividuals SET ActionRequiresCompletedDistrictType=NULL WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_AETHELFLAED';
UPDATE GreatPersonIndividuals SET ActionRequiresOwnedTile=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_AETHELFLAED';
UPDATE GreatPersonIndividuals SET ActionRequiresNoMilitaryUnit=1 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_AETHELFLAED';
UPDATE GreatPersonIndividuals SET ActionEffectTileHighlighting=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_AETHELFLAED';

-- Nzinga gives 2 free envoys (instead of 1)
UPDATE ModifierArguments SET Value='2' WHERE ModifierId='GREATPERSON_ANA_NZINGA_ACTIVE' AND Name='Amount';

-- Joan d'arc gives 2 relics (instead of 1)
-- UPDATE GreatPersonIndividuals SET ActionCharges=2 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_JOAN_OF_ARC';
-- 24/07/24 now become the army general
UPDATE Modifiers SET ModifierType='MODIFIER_PLAYER_UNIT_ADJUST_MILITARY_FORMATION' WHERE ModifierId='GREATPERSON_JOAN_OF_ARC_ACTIVE';
DELETE FROM ModifierArguments WHERE ModifierId='GREATPERSON_JOAN_OF_ARC_ACTIVE';
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_JOAN_OF_ARC_ACTIVE', 'MilitaryFormationType', 'ARMY_MILITARY_FORMATION');
UPDATE GreatPersonIndividualActionModifiers SET AttachmentTargetType='GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_DOMAIN_MILITARY_IN_TILE' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_JOAN_OF_ARC';
UPDATE GreatPersonIndividuals SET ActionRequiresPlayerRelicSlot=0, ActionRequiresMilitaryUnitDomain='DOMAIN_LAND', ActionRequiresUnitMilitaryFormation='STANDARD_MILITARY_FORMATION' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_JOAN_OF_ARC';

-- 24/07/24 Napoleon grant 1 baloon
UPDATE Modifiers SET ModifierType='MODIFIER_PLAYER_UNIT_GRANT_UNIT_WITH_EXPERIENCE' WHERE ModifierId='GREATPERSON_NAPOLEON_BONAPARTE_ACTIVE';
DELETE FROM ModifierArguments WHERE ModifierId='GREATPERSON_NAPOLEON_BONAPARTE_ACTIVE';
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_NAPOLEON_BONAPARTE_ACTIVE', 'UnitType', 'UNIT_OBSERVATION_BALLOON'),
    ('GREATPERSON_NAPOLEON_BONAPARTE_ACTIVE', 'Experience', '0'),
    ('GREATPERSON_NAPOLEON_BONAPARTE_ACTIVE', 'UniqueOverride', '1');
UPDATE GreatPersonIndividualActionModifiers SET AttachmentTargetType='GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_NAPOLEON_BONAPARTE';
UPDATE GreatPersonIndividuals SET ActionRequiresNoMilitaryUnit=1, ActionRequiresMilitaryUnitDomain=NULL, ActionRequiresUnitMilitaryFormation=NULL WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_NAPOLEON_BONAPARTE';


-- Lakshmibai gives an helicopter with experience (instead of a cavalry)
UPDATE ModifierArguments SET Value='UNIT_HELICOPTER' WHERE ModifierId='GREATPERSON_RANI_LAKSHMIBAI_ACTIVE' AND Name='UnitType';
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_RANI_LAKSHMIBAI', 'GREATPERSON_GRANT_1_OIL_PER_TURN', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON');

-- Tupac Amaru gives an infantry in each city (instead of a musket)
UPDATE ModifierArguments SET Value='UNIT_INFANTRY' WHERE ModifierId='GREAT_PERSON_INDIVIDUAL_TUPAC_AMARU_ACTIVE' AND Name='UnitType';

-- Eisenhower gives 15% production toward military units (instead of 5%)
UPDATE ModifierArguments SET Value='15' WHERE ModifierId='GREATPERSON_DWIGHT_EISENHOWER_ACTIVE' AND Name='Amount';

-- Jose de Sucre (aka Simon Bolivar) gives 2 oils per turn
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent) VALUES
    ('GREATPERSON_GRANT_2_OIL_PER_TURN', 'MODIFIER_PLAYER_ADJUST_FREE_RESOURCE_EXTRACTION', 1, 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_GRANT_2_OIL_PER_TURN', 'ResourceType', 'RESOURCE_OIL');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_GRANT_2_OIL_PER_TURN', 'Amount', '2');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_SIMON_BOLIVAR', 'GREATPERSON_GRANT_2_OIL_PER_TURN', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON');

-- Jose de Sucre (aka Simon Bolivar) gives tank with experience (instead of +4 loyalty)
UPDATE Modifiers SET ModifierType='MODIFIER_PLAYER_UNIT_GRANT_UNIT_WITH_EXPERIENCE' WHERE ModifierId='GREATPERSON_SIMON_BOLIVAR_ACTIVE';
DELETE FROM ModifierArguments WHERE ModifierId='GREATPERSON_SIMON_BOLIVAR_ACTIVE';
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_SIMON_BOLIVAR_ACTIVE', 'UnitType', 'UNIT_TANK'),
    ('GREATPERSON_SIMON_BOLIVAR_ACTIVE', 'Experience', '-1'),
    ('GREATPERSON_SIMON_BOLIVAR_ACTIVE', 'UniqueOverride', '1');
UPDATE GreatPersonIndividualActionModifiers SET AttachmentTargetType='GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_SIMON_BOLIVAR';
UPDATE GreatPersonIndividuals SET ActionRequiresCompletedDistrictType=NULL WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_SIMON_BOLIVAR';
UPDATE GreatPersonIndividuals SET ActionRequiresOwnedTile=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_SIMON_BOLIVAR';
UPDATE GreatPersonIndividuals SET ActionRequiresNoMilitaryUnit=1 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_SIMON_BOLIVAR';
UPDATE GreatPersonIndividuals SET ActionEffectTileHighlighting=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_SIMON_BOLIVAR';

-- Douglas MacArthur gives 2 Uranium per turn (and keep the free promoted tank) (and remove 1 oil per turn)
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent) VALUES
    ('GREATPERSON_GRANT_2_URANIUM_PER_TURN', 'MODIFIER_PLAYER_ADJUST_FREE_RESOURCE_EXTRACTION', 1, 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_GRANT_2_URANIUM_PER_TURN', 'ResourceType', 'RESOURCE_URANIUM');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_GRANT_2_URANIUM_PER_TURN', 'Amount', '2');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_DOUGLAS_MACARTHUR', 'GREATPERSON_GRANT_2_URANIUM_PER_TURN', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON');
DELETE FROM GreatPersonIndividualActionModifiers WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_DOUGLAS_MACARTHUR' AND ModifierId='GREATPERSON_GRANT_1_OIL_PER_TURN'; 

-- Sudirman gives 2 Aluminium per turn
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent) VALUES
    ('GREATPERSON_GRANT_2_ALUMINUM_PER_TURN', 'MODIFIER_PLAYER_ADJUST_FREE_RESOURCE_EXTRACTION', 1, 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_GRANT_2_ALUMINUM_PER_TURN', 'ResourceType', 'RESOURCE_ALUMINUM');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_GRANT_2_ALUMINUM_PER_TURN', 'Amount', '2');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_SUDIRMAN', 'GREATPERSON_GRANT_2_ALUMINUM_PER_TURN', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON');

-- Sudirman gives fighter with experience (instead of +6 loyalty)
UPDATE Modifiers SET ModifierType='MODIFIER_PLAYER_UNIT_GRANT_UNIT_WITH_EXPERIENCE' WHERE ModifierId='GREATPERSON_SUDIRMAN_ACTIVE';
DELETE FROM ModifierArguments WHERE ModifierId='GREATPERSON_SUDIRMAN_ACTIVE';
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREATPERSON_SUDIRMAN_ACTIVE', 'UnitType', 'UNIT_FIGHTER'),
    ('GREATPERSON_SUDIRMAN_ACTIVE', 'Experience', '-1'),
    ('GREATPERSON_SUDIRMAN_ACTIVE', 'UniqueOverride', '1');
UPDATE GreatPersonIndividualActionModifiers SET AttachmentTargetType='GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_SUDIRMAN';

--Alvaro Aalto add +2 gold per breathtaking tile in the city
--PLOT_BREATHTAKING_APPEAL doesn't exist recreate
INSERT OR IGNORE INTO RequirementSets(RequirementSetId, RequirementSetType) VALUES
    ('PLOT_BREATHTAKING_APPEAL', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements(RequirementSetId, RequirementId) VALUES
    ('PLOT_BREATHTAKING_APPEAL', 'REQUIRES_PLOT_BREATHTAKING_APPEAL');
INSERT OR IGNORE INTO Requirements(RequirementId, RequirementType) VALUES
    ('REQUIRES_PLOT_BREATHTAKING_APPEAL', 'REQUIREMENT_PLOT_IS_APPEAL_BETWEEN');
INSERT OR IGNORE INTO RequirementArguments(RequirementId, Name, Value) VALUES
    ('REQUIRES_PLOT_BREATHTAKING_APPEAL', 'MinimumAppeal', '4');

INSERT INTO Modifiers (ModifierId, ModifierType, Permanent, SubjectRequirementSetId) VALUES
    ('GREAT_PERSON_INDIVIDUAL_ALVARO_AALTO_ACTIVE', 'MODIFIER_CITY_PLOT_YIELDS_ADJUST_PLOT_YIELD', 1, 'PLOT_BREATHTAKING_APPEAL');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREAT_PERSON_INDIVIDUAL_ALVARO_AALTO_ACTIVE', 'YieldType', 'YIELD_GOLD');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('GREAT_PERSON_INDIVIDUAL_ALVARO_AALTO_ACTIVE', 'Amount', '2');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_ALVAR_AALTO', 'GREAT_PERSON_INDIVIDUAL_ALVARO_AALTO_ACTIVE', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE');

--16/04/23 exchange Rajendra and Drake bonus
UPDATE GreatPersonIndividualActionModifiers SET GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_RAJENDRA_CHOLA' WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_FERDINAND_MAGELLAN';
UPDATE GreatPersonIndividualActionModifiers SET GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_FERDINAND_MAGELLAN' WHERE ModifierId='GREATPERSON_RAJENDRA_CHOLA_ACTIVE';

INSERT INTO Modifiers (ModifierId, ModifierType, Permanent) VALUES
    ('BBG_GREATPERSON_DRAKE_NAVAL_RANGED', 'MODIFIER_PLAYER_CITIES_ADJUST_MILITARY_UNITS_PRODUCTION', 1),
    ('BBG_GREATPERSON_DRAKE_NAVAL_RAIDER', 'MODIFIER_PLAYER_CITIES_ADJUST_MILITARY_UNITS_PRODUCTION', 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_GREATPERSON_DRAKE_NAVAL_RANGED', 'Amount', 25),
    ('BBG_GREATPERSON_DRAKE_NAVAL_RANGED', 'PromotionClass', 'PROMOTION_CLASS_NAVAL_RANGED'),
    ('BBG_GREATPERSON_DRAKE_NAVAL_RAIDER', 'Amount', 25),
    ('BBG_GREATPERSON_DRAKE_NAVAL_RAIDER', 'PromotionClass', 'PROMOTION_CLASS_NAVAL_RAIDER');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
    ('GREAT_PERSON_INDIVIDUAL_FRANCIS_DRAKE', 'BBG_GREATPERSON_DRAKE_NAVAL_RANGED', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON'),
    ('GREAT_PERSON_INDIVIDUAL_FRANCIS_DRAKE', 'BBG_GREATPERSON_DRAKE_NAVAL_RAIDER', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_UNIT_GREATPERSON');

UPDATE GreatPersonIndividuals SET ActionRequiresVisibleLuxury=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_FERDINAND_MAGELLAN';
UPDATE GreatPersonIndividuals SET ActionEffectTileHighlighting=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_FERDINAND_MAGELLAN';
UPDATE GreatPersonIndividuals SET ActionRequiresVisibleLuxury=1 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_RAJENDRA_CHOLA';
UPDATE GreatPersonIndividuals SET ActionEffectTileHighlighting=1 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_RAJENDRA_CHOLA';

--10/03/2024 zhou dagan can be activated in hostile territory

UPDATE GreatPersonIndividuals SET ActionRequiresNonHostileTerritory=0 WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_ZHOU_DAGUAN';

-- 2026/12/14 Emilie du Chatelet 加强
--   ① 科技尤里卡收益 40% -> 45%（Amount 是百分点：TRAIT_TECHNOLOGY_BOOST=10 即 50%，故 5 即 45%）
--      ⚠ 只管科技，不含文化鼓舞：EFFECT_ADJUST_TECHNOLOGY_BOOST 与 EFFECT_ADJUST_CIVIC_BOOST 是两条独立效果，
--        原版中国「朝代循环」正是靠 TRAIT_TECHNOLOGY_BOOST + TRAIT_CIVIC_BOOST 两条叠加才同时抬升尤里卡与鼓舞。
--        这里只挂 TECHNOLOGY 那条，所以文化鼓舞保持 40% 不变（用户 2026-12-14 确认口径）。
--   ② 随机文艺复兴/工业时代科技尤里卡 3 -> 5 个（时代范围不变，仍为 ERA_RENAISSANCE..ERA_INDUSTRIAL）
--   ③ 顺序保证：先挂 +5%，再发尤里卡，否则这 5 个尤里卡会按旧的 40% 结算
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('CCB_GREATPERSON_CHATELET_BOOST_PLUS5', 'MODIFIER_PLAYER_ADJUST_TECHNOLOGY_BOOST');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_GREATPERSON_CHATELET_BOOST_PLUS5', 'Amount', '5');

UPDATE ModifierArguments SET Value='5' WHERE ModifierId='GREATPERSON_3RENAISSANCEINDUSTRIALTECHBOOSTS' AND Name='Amount';

-- DELETE + 重新插入：让 +5% 这一行拿到比尤里卡行更小的 rowid，从而被先结算
DELETE FROM GreatPersonIndividualActionModifiers WHERE GreatPersonIndividualType='GREAT_PERSON_INDIVIDUAL_EMILIE_DU_CHATELET';
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
	('GREAT_PERSON_INDIVIDUAL_EMILIE_DU_CHATELET', 'CCB_GREATPERSON_CHATELET_BOOST_PLUS5', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_PLAYER'),
	('GREAT_PERSON_INDIVIDUAL_EMILIE_DU_CHATELET', 'GREATPERSON_3RENAISSANCEINDUSTRIALTECHBOOSTS', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE');

-- 大科技能描述由 GetModifierText(ModifierId, "Summary") 逐条拼接，没有 ModifierStrings 行的 modifier 会被静默跳过；
-- 给 +5% 补一条 Summary 文本，否则界面上只看得到「5 个尤里卡」这一行
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
	('CCB_GREATPERSON_CHATELET_BOOST_PLUS5', 'Summary', 'LOC_CCB_GREATPERSON_CHATELET_BOOST_PLUS5');

-- 2026/12/14 Isaac Newton 加强
--   ① 所有大学 +2 科技 -> +3 科技（GREATPERSON_UNIVERSITIES_SMALL_SCIENCE 只有牛顿用）
--   ② 新增：每座大学额外 +1 大科学家点数
-- 注意：牛顿有 ActionEffectTextOverride=LOC_GREATPERSON_ISAAC_NEWTON_ACTIVE，技能描述是手写文本，
--       改数值不会自动更新文案，必须同步改 lang/chinese.xml + lang/english.xml
UPDATE ModifierArguments SET Value='3' WHERE ModifierId='GREATPERSON_UNIVERSITIES_SMALL_SCIENCE' AND Name='Amount';

-- 「城市拥有大学」需求链：自建而不复用 XP2 的 BUILDING_IS_UNIVERSITY，避免多环境差异
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType) VALUES
	('CCB_REQ_CITY_HAS_UNIVERSITY', 'REQUIREMENT_CITY_HAS_BUILDING');
INSERT OR IGNORE INTO RequirementArguments (RequirementId, Name, Value) VALUES
	('CCB_REQ_CITY_HAS_UNIVERSITY', 'BuildingType', 'BUILDING_UNIVERSITY');
INSERT OR IGNORE INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
	('CCB_CITY_HAS_UNIVERSITY_REQUIREMENTS', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('CCB_CITY_HAS_UNIVERSITY_REQUIREMENTS', 'CCB_REQ_CITY_HAS_UNIVERSITY');

-- 用原版基础修正器「城市有某建筑 -> +N 某类伟人点数」（俄罗斯神龛/寺庙同款）：
-- COLLECTION_PLAYER_CITIES + SubjectRequirementSetId 判定该城有没有大学，一座城最多一座大学 = 每座大学 +1
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, SubjectRequirementSetId) VALUES
	('CCB_GREATPERSON_NEWTON_UNIVERSITY_GSP', 'MODIFIER_PLAYER_CITIES_ADJUST_GREAT_PERSON_POINT_BASE', 0, 1, 'CCB_CITY_HAS_UNIVERSITY_REQUIREMENTS');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_GREATPERSON_NEWTON_UNIVERSITY_GSP', 'GreatPersonClassType', 'GREAT_PERSON_CLASS_SCIENTIST'),
	('CCB_GREATPERSON_NEWTON_UNIVERSITY_GSP', 'Amount', 1);
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
	('GREAT_PERSON_INDIVIDUAL_ISAAC_NEWTON', 'CCB_GREATPERSON_NEWTON_UNIVERSITY_GSP', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_PLAYER');

-- 2026/12/14 Galileo Galilei 加强：每相邻一格山脉 250 -> 350 科技
-- 原版按 5 种山脉地形各挂一条修正器（草地/平原/沙漠/苔原/雪地），必须 5 条一起改，否则只改到一种地形
-- 这 5 条只有伽利略用（达尔文用的是 GREATPERSON_ADJACENT_NATURALWONDER_SCIENCE）
UPDATE ModifierArguments SET Value='350' WHERE Name='Amount' AND ModifierId IN (
	'GREATPERSON_ADJACENT_GRASSMOUNTAIN_SCIENCE',
	'GREATPERSON_ADJACENT_PLAINSMOUNTAIN_SCIENCE',
	'GREATPERSON_ADJACENT_DESERTMOUNTAIN_SCIENCE',
	'GREATPERSON_ADJACENT_TUNDRAMOUNTAIN_SCIENCE',
	'GREATPERSON_ADJACENT_SNOWMOUNTAIN_SCIENCE');

-- 2026/12/14 Albert Einstein 加强
--   ① 每座研究实验室科技 +4 -> +5（实验室本体 +5 科技，故合计 +10；该修正器只有爱因斯坦用）
UPDATE ModifierArguments SET Value='5' WHERE ModifierId='GREATPERSON_RESEARCHLABS_BIG_SCIENCE' AND Name='Amount';

--   ② 新增：为「核裂变」科技启动尤里卡
--      口径备注：核裂变是临界后期科技（BoostClass=BOOST_TRIGGER_NONE_LATE_GAME_CRITICAL_TECH、触发方式=必须窃取），
--      正常玩法下它本来就无法被尤里卡覆盖，所以这条等于专门开一个口子；GS 下造价 1660，40% 尤里卡约省 664 科研。
--      只给尤里卡，不给科技（若要「已有尤里卡则直接获得科技」的图灵式效果，需再加 GrantTechIfBoosted=1）。
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent) VALUES
	('CCB_GREATPERSON_EINSTEIN_NUCLEARFISSIONBOOST', 'MODIFIER_PLAYER_GRANT_SPECIFIC_TECH_BOOST', 1, 1);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_GREATPERSON_EINSTEIN_NUCLEARFISSIONBOOST', 'TechType', 'TECH_NUCLEAR_FISSION');
INSERT INTO GreatPersonIndividualActionModifiers (GreatPersonIndividualType, ModifierId, AttachmentTargetType) VALUES
	('GREAT_PERSON_INDIVIDUAL_ALBERT_EINSTEIN', 'CCB_GREATPERSON_EINSTEIN_NUCLEARFISSIONBOOST', 'GREAT_PERSON_ACTION_ATTACHMENT_TARGET_DISTRICT_IN_TILE');

-- 爱因斯坦没有 ActionEffectTextOverride，技能描述靠 ModifierStrings 逐条拼接；不登记文本这条会被静默丢弃、界面上看不到
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
	('CCB_GREATPERSON_EINSTEIN_NUCLEARFISSIONBOOST', 'Summary', 'LOC_CCB_GREATPERSON_EINSTEIN_NUCLEARFISSIONBOOST');

-- ============================================================================
-- 2026/12/14 大将军赠兵：获得大将军时在首都赠送一个侦察类单位（按时代分档）
--   中世纪     1 个散兵
--   文艺复兴   2 个散兵
--   工业       2 个游骑兵
--   现代       2 个特种部队
--   原子能     2 个特种部队（军团 / CORPS）
--   信息       2 个特种部队（军队 / ARMY）
-- 口径：用户确认「允许越级提前赠送」——不检查前置科技，单位到手即可用。
--
-- 钩子选 GreatPersonIndividualBirthModifiers（=「获得/出生」时点，两列：GreatPersonIndividualType + ModifierId）。
--   原版大将军的战斗力/移动力光环就挂在这张表上（GreatPeople_Generals.xml L50-93），所以这是官方出生钩子，不需要 Lua。
-- 赠送用 MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL（COLLECTION_PLAYER_CAPITAL_CITY → EFFECT_GRANT_UNIT_IN_CITY），
--   参数 UnitType / Amount；工程内先例＝CCB 把布狄卡的激活效果改成这个类型送军事工程师。
-- 注意：BirthModifiers 上的原版修正器全是「持续光环」，没有「一次性赠送单位」的先例，属本机制唯一需实测点。
-- ============================================================================
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent) VALUES
	('CCB_GGIFT_MEDIEVAL_SKIRMISHER',        'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL', 1, 1),
	('CCB_GGIFT_RENAISSANCE_SKIRMISHERS',    'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL', 1, 1),
	('CCB_GGIFT_INDUSTRIAL_RANGERS',         'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL', 1, 1),
	('CCB_GGIFT_MODERN_SPECOPS',             'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL', 1, 1),
	('CCB_GGIFT_ATOMIC_SPECOPS_CORPS',       'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL', 1, 1),
	('CCB_GGIFT_INFORMATION_SPECOPS_ARMY',   'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL', 1, 1);

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_GGIFT_MEDIEVAL_SKIRMISHER',      'UnitType', 'UNIT_SKIRMISHER'),
	('CCB_GGIFT_MEDIEVAL_SKIRMISHER',      'Amount',   1),
	('CCB_GGIFT_RENAISSANCE_SKIRMISHERS',  'UnitType', 'UNIT_SKIRMISHER'),
	('CCB_GGIFT_RENAISSANCE_SKIRMISHERS',  'Amount',   2),
	('CCB_GGIFT_INDUSTRIAL_RANGERS',       'UnitType', 'UNIT_RANGER'),
	('CCB_GGIFT_INDUSTRIAL_RANGERS',       'Amount',   2),
	('CCB_GGIFT_MODERN_SPECOPS',           'UnitType', 'UNIT_SPEC_OPS'),
	('CCB_GGIFT_MODERN_SPECOPS',           'Amount',   2),
	('CCB_GGIFT_ATOMIC_SPECOPS_CORPS',     'UnitType', 'UNIT_SPEC_OPS'),
	('CCB_GGIFT_ATOMIC_SPECOPS_CORPS',     'Amount',   2),
	('CCB_GGIFT_INFORMATION_SPECOPS_ARMY', 'UnitType', 'UNIT_SPEC_OPS'),
	('CCB_GGIFT_INFORMATION_SPECOPS_ARMY', 'Amount',   2);

-- 军团 / 军队两档额外要求编队。注意：EFFECT_GRANT_UNIT_IN_CITY 是否有编队参数属未验证项
-- （全库只有 MODIFIER_PLAYER_UNIT_ADJUST_MILITARY_FORMATION 用到 MilitaryFormationType，且它作用于场上已有单位）。
-- 若引擎忽略此参数 → 只会送出 2 个普通特种部队，机制不崩；兜底方案见 docs\平衡\大将军赠兵机制_可行性评估.md
-- （引擎确实支持 pUnit:SetMilitaryFormation(...)，WarMachineScenario.lua L189-191 在用）。
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_GGIFT_ATOMIC_SPECOPS_CORPS',     'MilitaryFormationType', 'CORPS_MILITARY_FORMATION'),
	('CCB_GGIFT_INFORMATION_SPECOPS_ARMY', 'MilitaryFormationType', 'ARMY_MILITARY_FORMATION');

-- 按时代挂到所有大将军身上（用 SELECT，自动覆盖任何 DLC/资料片新增的大将军，不用硬编码名单）
INSERT INTO GreatPersonIndividualBirthModifiers (GreatPersonIndividualType, ModifierId)
	SELECT GreatPersonIndividualType, 'CCB_GGIFT_MEDIEVAL_SKIRMISHER'
	FROM GreatPersonIndividuals
	WHERE GreatPersonClassType = 'GREAT_PERSON_CLASS_GENERAL' AND EraType = 'ERA_MEDIEVAL';
INSERT INTO GreatPersonIndividualBirthModifiers (GreatPersonIndividualType, ModifierId)
	SELECT GreatPersonIndividualType, 'CCB_GGIFT_RENAISSANCE_SKIRMISHERS'
	FROM GreatPersonIndividuals
	WHERE GreatPersonClassType = 'GREAT_PERSON_CLASS_GENERAL' AND EraType = 'ERA_RENAISSANCE';
INSERT INTO GreatPersonIndividualBirthModifiers (GreatPersonIndividualType, ModifierId)
	SELECT GreatPersonIndividualType, 'CCB_GGIFT_INDUSTRIAL_RANGERS'
	FROM GreatPersonIndividuals
	WHERE GreatPersonClassType = 'GREAT_PERSON_CLASS_GENERAL' AND EraType = 'ERA_INDUSTRIAL';
INSERT INTO GreatPersonIndividualBirthModifiers (GreatPersonIndividualType, ModifierId)
	SELECT GreatPersonIndividualType, 'CCB_GGIFT_MODERN_SPECOPS'
	FROM GreatPersonIndividuals
	WHERE GreatPersonClassType = 'GREAT_PERSON_CLASS_GENERAL' AND EraType = 'ERA_MODERN';
INSERT INTO GreatPersonIndividualBirthModifiers (GreatPersonIndividualType, ModifierId)
	SELECT GreatPersonIndividualType, 'CCB_GGIFT_ATOMIC_SPECOPS_CORPS'
	FROM GreatPersonIndividuals
	WHERE GreatPersonClassType = 'GREAT_PERSON_CLASS_GENERAL' AND EraType = 'ERA_ATOMIC';
INSERT INTO GreatPersonIndividualBirthModifiers (GreatPersonIndividualType, ModifierId)
	SELECT GreatPersonIndividualType, 'CCB_GGIFT_INFORMATION_SPECOPS_ARMY'
	FROM GreatPersonIndividuals
	WHERE GreatPersonClassType = 'GREAT_PERSON_CLASS_GENERAL' AND EraType = 'ERA_INFORMATION';

-- 大将军的「被动能力」文本同样由 GetModifierText(ModifierId,"Summary") 拼接，不登记就不显示
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
	('CCB_GGIFT_MEDIEVAL_SKIRMISHER',      'Summary', 'LOC_CCB_GGIFT_MEDIEVAL_SKIRMISHER'),
	('CCB_GGIFT_RENAISSANCE_SKIRMISHERS',  'Summary', 'LOC_CCB_GGIFT_RENAISSANCE_SKIRMISHERS'),
	('CCB_GGIFT_INDUSTRIAL_RANGERS',       'Summary', 'LOC_CCB_GGIFT_INDUSTRIAL_RANGERS'),
	('CCB_GGIFT_MODERN_SPECOPS',           'Summary', 'LOC_CCB_GGIFT_MODERN_SPECOPS'),
	('CCB_GGIFT_ATOMIC_SPECOPS_CORPS',     'Summary', 'LOC_CCB_GGIFT_ATOMIC_SPECOPS_CORPS'),
	('CCB_GGIFT_INFORMATION_SPECOPS_ARMY', 'Summary', 'LOC_CCB_GGIFT_INFORMATION_SPECOPS_ARMY');

-- The Information Era naval aura grants an ability, just like earlier admirals.
UPDATE OR IGNORE ModifierArguments SET Name='AbilityType'
WHERE ModifierId='GREATPERSON_MOVEMENT_AOE_INFORMATION_SEA'
  AND Name='ModifierId' AND Value='ABILITY_GREAT_ADMIRAL_MOVEMENT';
