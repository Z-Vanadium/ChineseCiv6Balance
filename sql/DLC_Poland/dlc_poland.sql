--==============================================================
--******			C I V I L I Z A T I O N S			  ******
--==============================================================

--==================
-- Poland
--==================
-- 19/05/2021, 05/09/2021: Poland's Winged Hussar
-- 2025/03/15 combat reduced to 60, revert with tech ballistics
-- 2026/09/08 基础力 60 -> 59；弹道学后加成 +4 -> +5（弹道学后净值维持 64）
UPDATE Units SET Combat=59, PrereqCivic='CIVIC_REFORMED_CHURCH' WHERE UnitType='UNIT_POLISH_HUSSAR';

INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES 
('TRAIT_CIVILIZATION_GOLDEN_LIBERTY', 'CCB_POLISH_HUSSAR_COMBAT_REVERT_GIVER');
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, NewOnly, OwnerRequirementSetId, SubjectRequirementSetId) VALUES 
('CCB_POLISH_HUSSAR_COMBAT_REVERT_GIVER', 'MODIFIER_PLAYER_UNITS_GRANT_ABILITY', 0, 0, 0, 'BBG_UTILS_PLAYER_HAS_TECH_BALLISTICS', NULL);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES 
('CCB_POLISH_HUSSAR_COMBAT_REVERT_GIVER', 'AbilityType', 'CCB_POLISH_HUSSAR_COMBAT_REVERT');

INSERT INTO Tags (Tag, Vocabulary) VALUES ('CLASS_POLISH_HUSSAR', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES ('CCB_POLISH_HUSSAR_COMBAT_REVERT', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES 
('UNIT_POLISH_HUSSAR', 'CLASS_POLISH_HUSSAR'),
('CCB_POLISH_HUSSAR_COMBAT_REVERT', 'CLASS_POLISH_HUSSAR');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive) VALUES
    ('CCB_POLISH_HUSSAR_COMBAT_REVERT', 'LOC_CCB_POLISH_HUSSAR_COMBAT_REVERT_NAME', 'LOC_CCB_POLISH_HUSSAR_COMBAT_REVERT_DESC', 1);
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES 
('CCB_POLISH_HUSSAR_COMBAT_REVERT', 'CCB_POLISH_HUSSAR_COMBAT_REVERT_MOD');
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, NewOnly, OwnerRequirementSetId, SubjectRequirementSetId) VALUES 
('CCB_POLISH_HUSSAR_COMBAT_REVERT_MOD', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 0, 0, 0, NULL, NULL);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES 
('CCB_POLISH_HUSSAR_COMBAT_REVERT_MOD', 'Amount', '5');
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
('CCB_POLISH_HUSSAR_COMBAT_REVERT_MOD', 'Preview', 'LOC_CCB_POLISH_HUSSAR_COMBAT_REVERT_MOD_DESC');

-- Poland gets a relic when founding and completeing a religion
--Grants Relic Upon Founding Religion
INSERT OR IGNORE INTO Modifiers (ModifierId , ModifierType , SubjectRequirementSetId , RunOnce , Permanent)
	VALUES ('TRAIT_LITHUANIANUNION_FOUND_RELIGION_RELIC_CPLMOD' , 'MODIFIER_PLAYER_GRANT_RELIC' , 'BBG_PLAYER_FOUNDED_RELIGION_REQSET' , 1 , 1);	
INSERT OR IGNORE INTO ModifierArguments (ModifierId , Name , Value)
	VALUES ('TRAIT_LITHUANIANUNION_FOUND_RELIGION_RELIC_CPLMOD' , 'Amount' , '1');
INSERT OR IGNORE INTO TraitModifiers (TraitType , ModifierId)
	VALUES ('TRAIT_LEADER_LITHUANIAN_UNION' , 'TRAIT_LITHUANIANUNION_FOUND_RELIGION_RELIC_CPLMOD');
--Grants Relic Upon completing Religion
INSERT OR IGNORE INTO Modifiers (ModifierId , ModifierType , SubjectRequirementSetId , RunOnce , Permanent)
	VALUES ('TRAIT_LITHUANIANUNION_COMPLETE_RELIGION_RELIC_CPLMOD' , 'MODIFIER_PLAYER_GRANT_RELIC' , 'REQUIRES_PLAYER_COMPLETED_RELIGION_RELIC_CPLMOD' , 1 , 1);
INSERT OR IGNORE INTO ModifierArguments (ModifierId , Name , Value)
	VALUES ('TRAIT_LITHUANIANUNION_COMPLETE_RELIGION_RELIC_CPLMOD' , 'Amount' , '1');
INSERT OR IGNORE INTO TraitModifiers (TraitType , ModifierId)
	VALUES ('TRAIT_LEADER_LITHUANIAN_UNION' , 'TRAIT_LITHUANIANUNION_COMPLETE_RELIGION_RELIC_CPLMOD');
