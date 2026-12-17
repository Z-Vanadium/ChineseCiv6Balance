-- 2026-12-17 新增。11599 先于 _utils.sql 的加成资源扫描，独立于 RESOURCE_C_PUMPKIN。
INSERT INTO Types (Type, Kind) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'KIND_RESOURCE'),
    ('RESOURCE_CCB_POTATO',  'KIND_RESOURCE');

-- 频率是陆地资源池的权重，当前香蕉 4，南瓜 4，土豆 3。纬度由 ccb_crops.lua 校正。
INSERT INTO Resources (ResourceType, Name, ResourceClassType, Frequency, SeaFrequency, LakeEligible)
SELECT 'RESOURCE_CCB_PUMPKIN', 'LOC_RESOURCE_CCB_PUMPKIN_NAME', 'RESOURCECLASS_BONUS', Frequency, 0, 0
FROM Resources WHERE ResourceType = 'RESOURCE_BANANAS'
UNION ALL
SELECT 'RESOURCE_CCB_POTATO', 'LOC_RESOURCE_CCB_POTATO_NAME', 'RESOURCECLASS_BONUS', (Frequency * 3 + 2) / 4, 0, 0
FROM Resources WHERE ResourceType = 'RESOURCE_BANANAS';

INSERT INTO TypeTags (Type, Tag) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'CLASS_FOOD'),
    ('RESOURCE_CCB_POTATO',  'CLASS_FOOD');
INSERT INTO Resource_YieldChanges (ResourceType, YieldType, YieldChange) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'YIELD_FOOD', 1),
    ('RESOURCE_CCB_POTATO',  'YIELD_FOOD', 1);

-- 只允许裸地，不登记任何 Resource_ValidFeatures。土豆的平原专指 PLAINS。
INSERT INTO Resource_ValidTerrains (ResourceType, TerrainType) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'TERRAIN_GRASS_HILLS'),
    ('RESOURCE_CCB_PUMPKIN', 'TERRAIN_PLAINS_HILLS'),
    ('RESOURCE_CCB_PUMPKIN', 'TERRAIN_TUNDRA_HILLS'),
    ('RESOURCE_CCB_PUMPKIN', 'TERRAIN_DESERT_HILLS'),
    ('RESOURCE_CCB_POTATO',  'TERRAIN_PLAINS');

-- 走农场的资源白名单，不提前开放普通空丘陵。保留原版农场的住房、相邻和工人逻辑。
INSERT INTO Improvement_ValidResources (ImprovementType, ResourceType, MustRemoveFeature) VALUES
    ('IMPROVEMENT_FARM', 'RESOURCE_CCB_PUMPKIN', 1),
    ('IMPROVEMENT_FARM', 'RESOURCE_CCB_POTATO',  1);
INSERT INTO Resource_Harvests (ResourceType, YieldType, Amount, PrereqTech) VALUES
    ('RESOURCE_CCB_PUMPKIN', 'YIELD_FOOD', 20, 'TECH_POTTERY'),
    ('RESOURCE_CCB_POTATO',  'YIELD_FOOD', 20, 'TECH_POTTERY');
