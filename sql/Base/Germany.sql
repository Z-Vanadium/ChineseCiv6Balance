-- Extra district comes at Guilds
INSERT OR IGNORE INTO RequirementSets (RequirementSetId , RequirementSetType)
    VALUES ('PLAYER_HAS_GUILDS_REQUIREMENTS' , 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType)
    VALUES ('REQUIRES_PLAYER_HAS_GUILDS' , 'REQUIREMENT_PLAYER_HAS_CIVIC');
INSERT OR IGNORE INTO RequirementArguments (RequirementId , Name , Value)
    VALUES ('REQUIRES_PLAYER_HAS_GUILDS' , 'CivicType' , 'CIVIC_GUILDS');
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId , RequirementId)
    VALUES ('PLAYER_HAS_GUILDS_REQUIREMENTS' , 'REQUIRES_PLAYER_HAS_GUILDS');
UPDATE Modifiers SET SubjectRequirementSetId='PLAYER_HAS_GUILDS_REQUIREMENTS' WHERE ModifierId='TRAIT_EXTRA_DISTRICT_EACH_CITY';

--10/03/2024 plat co culture bomb
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('BBG_HUB_CULTURE_BOMB', 'MODIFIER_PLAYER_ADD_CULTURE_BOMB_TRIGGER');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('BBG_HUB_CULTURE_BOMB', 'DistrictType', 'DISTRICT_COMMERCIAL_HUB'),
	('BBG_HUB_CULTURE_BOMB', 'CaptureOwnedTerritory', 0);
INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES
	('TRAIT_CIVILIZATION_DISTRICT_HANSA', 'BBG_HUB_CULTURE_BOMB');

-- 2026-12-15 德国 U 型潜水艇：解锁前置 电力(TECH_ELECTRICITY) → 蒸汽动力(TECH_STEAM_POWER)
--   仅改 PrereqTech 一列；U 型潜水艇无 Unit_BuildingPrereqs / Units_XP2 附加条件（已查 DB），无需连带处理
UPDATE Units SET PrereqTech = 'TECH_STEAM_POWER' WHERE UnitType = 'UNIT_GERMAN_UBOAT';