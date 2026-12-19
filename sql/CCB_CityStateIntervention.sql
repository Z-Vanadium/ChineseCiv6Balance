-- 2026-12-19 CCB 城邦外交干预。钢铁防御自动挂载，收费由玩法脚本按余额直接扣返。
INSERT OR REPLACE INTO Modifiers (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable, OwnerRequirementSetId, SubjectRequirementSetId)
VALUES ('CCB_MOD_CS_URBAN_DEFENSES', 'MODIFIER_PLAYER_GRANT_CITIES_URBAN_DEFENSES', 0, 0, 0, 0, NULL, NULL);

INSERT OR REPLACE INTO ModifierArguments (ModifierId, Name, Value)
VALUES ('CCB_MOD_CS_URBAN_DEFENSES', 'DefenseValue', '300');

-- 两项冷却各记在城邦身上。发展区域以世界时代为键，每个城邦一次。
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES
('CCB_CS_FAVOR_COST', 1),
('CCB_CS_WALL_COOLDOWN', 10),
('CCB_CS_ARMY_COOLDOWN', 10),
('CCB_CS_RESOURCE_START_TURN', 31),
('CCB_CS_RESOURCE_AMOUNT', 2),
('CCB_CS_GRANT_DISTRICT_PREREQ', 1);
