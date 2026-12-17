-- 2026-12-17 新增。挂在农场本身，所有者须完成封建主义，单格对象须命中两种资源之一。
-- _utils.sql 11600 建立市政条件。沿用 Egypt.sql 的单地块产出模式，独立于农场相邻加成。
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
    ('CCB_PLOT_IS_PUMPKIN', 'REQUIREMENT_PLOT_RESOURCE_TYPE_MATCHES'),
    ('CCB_PLOT_IS_POTATO',  'REQUIREMENT_PLOT_RESOURCE_TYPE_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
    ('CCB_PLOT_IS_PUMPKIN', 'ResourceType', 'RESOURCE_CCB_PUMPKIN'),
    ('CCB_PLOT_IS_POTATO',  'ResourceType', 'RESOURCE_CCB_POTATO');
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('CCB_CROP_FARM_PLOT', 'REQUIREMENTSET_TEST_ANY');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('CCB_CROP_FARM_PLOT', 'CCB_PLOT_IS_PUMPKIN'),
    ('CCB_CROP_FARM_PLOT', 'CCB_PLOT_IS_POTATO');
INSERT INTO Modifiers (ModifierId, ModifierType, OwnerRequirementSetId, SubjectRequirementSetId) VALUES
    ('CCB_CROP_FARM_FEUDALISM_FOOD', 'MODIFIER_SINGLE_PLOT_ADJUST_PLOT_YIELDS',
     'BBG_UTILS_PLAYER_HAS_CIVIC_FEUDALISM_REQSET', 'CCB_CROP_FARM_PLOT');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('CCB_CROP_FARM_FEUDALISM_FOOD', 'YieldType', 'YIELD_FOOD'),
    ('CCB_CROP_FARM_FEUDALISM_FOOD', 'Amount', 1);
INSERT INTO ImprovementModifiers (ImprovementType, ModifierId) VALUES
    ('IMPROVEMENT_FARM', 'CCB_CROP_FARM_FEUDALISM_FOOD');
