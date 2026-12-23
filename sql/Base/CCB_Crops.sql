-- 2026-12-17 新增。11599 先于 _utils.sql 的加成资源扫描，独立于 RESOURCE_C_PUMPKIN。
INSERT INTO Types (Type, Kind) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'KIND_RESOURCE'),
    ('RESOURCE_CCB_POTATO',  'KIND_RESOURCE');

-- 2026-12-18 覆盖旧权重。南瓜、土豆固定为 8、6，不再跟随香蕉。
-- 保留小麦全图 Frequency 10，ccb_crops.lua 按中高纬 3、低纬 7 分配现有小麦。
INSERT INTO Resources (ResourceType, Name, ResourceClassType, Frequency, SeaFrequency, LakeEligible) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'LOC_RESOURCE_CCB_PUMPKIN_NAME', 'RESOURCECLASS_BONUS', 8, 0, 0),
    ('RESOURCE_CCB_POTATO',  'LOC_RESOURCE_CCB_POTATO_NAME',  'RESOURCECLASS_BONUS', 6, 0, 0);

INSERT INTO TypeTags (Type, Tag) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'CLASS_FOOD'),
    ('RESOURCE_CCB_POTATO',  'CLASS_FOOD');
INSERT INTO Resource_YieldChanges (ResourceType, YieldType, YieldChange) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'YIELD_FOOD', 1),
    ('RESOURCE_CCB_POTATO',  'YIELD_FOOD', 1);

-- 只允许裸地，不登记任何 Resource_ValidFeatures。土豆的平原专指 PLAINS。
-- 2026-12-22 用户定案：南瓜**不再**在冻土丘陵出生（删掉 TERRAIN_TUNDRA_HILLS 行，裸冻土平原本来就没登记过）。
--            草原丘陵 / 平原丘陵不变。scripts/ccb_crops.lua 的允许地形表要同步（否则迁移逻辑仍把冻土丘陵当合法）。
INSERT INTO Resource_ValidTerrains (ResourceType, TerrainType) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'TERRAIN_GRASS_HILLS'),
    ('RESOURCE_CCB_PUMPKIN', 'TERRAIN_PLAINS_HILLS'),
    ('RESOURCE_CCB_POTATO',  'TERRAIN_PLAINS');

-- 走农场的资源白名单，不提前开放普通空丘陵。保留原版农场的住房、相邻和工人逻辑。
INSERT INTO Improvement_ValidResources (ImprovementType, ResourceType, MustRemoveFeature) VALUES
    ('IMPROVEMENT_FARM', 'RESOURCE_CCB_PUMPKIN', 1),
    ('IMPROVEMENT_FARM', 'RESOURCE_CCB_POTATO',  1);
INSERT INTO Resource_Harvests (ResourceType, YieldType, Amount, PrereqTech) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'YIELD_FOOD', 20, 'TECH_POTTERY'),
    ('RESOURCE_CCB_POTATO',  'YIELD_FOOD', 20, 'TECH_POTTERY');
