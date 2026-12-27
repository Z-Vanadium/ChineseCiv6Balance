--==============================================================================================
-- CCB 胡杨林特征 FEATURE_CCB_POPLAR（2026-12-16）
--   需求（用户）：「胡杨是沙漠树林，只伴随沙漠丘陵、沙漠平原生成，不在其它地貌中生成」
--
--   做法：**整表复制 FEATURE_FOREST**（规则与普通树林完全一致：可砍伐 / 林场 / 魅力 / 防御 / 移动 …），
--         只把「可放置地形」换成沙漠那一对 —— 这跟 knowledge\Savannah、knowledge\Mangrove
--         两个「新增树种」mod 的结构一致（它们也是新特征 + Feature_ValidTerrains 限定）。
--
--   ⚠ 原版树林的合法地形是 草原/草原丘陵/平原/平原丘陵/冻土/冻土丘陵 —— **不含沙漠**，
--     所以这里**不能**克隆 Feature_ValidTerrains，只能自己写这两行（否则胡杨会长到草原上）。
--   ⚠ 生成（摆放）在脚本里做：`scripts/ccb_poplar_mapgen.lua`（仿 Mangrove 的 Oph_MangroveGenerator），
--     **不覆写官方 FeatureGenerator.lua** → 不和地图类 mod 抢文件。
--   美术：ArtDefs/Clutter.artdef 的 CLUTTER_CCB_POPLAR + ArtDefs/Features.artdef 的 FEATURE_CCB_POPLAR
--         → 指向 BLP 包 environment/clutter 里的 CCB_Poplar_01（见 art\poplar\）
--==============================================================================================
INSERT OR IGNORE INTO Types (Type, Kind) VALUES ('FEATURE_CCB_POPLAR', 'KIND_FEATURE');

-- ---------------------------------------------------------------------------------------------
-- Features 主表：逐列复制 FEATURE_FOREST（列清单与 CCB 人工林那份保持一致）
-- ---------------------------------------------------------------------------------------------
INSERT OR IGNORE INTO Features (FeatureType, Name, Description, Quote, Coast, NoCoast, NoRiver, NoAdjacentFeatures, RequiresRiver, MovementChange, SightThroughModifier, Impassable, NaturalWonder, RemoveTech, Removable, AddCivic, DefenseModifier, AddsFreshWater, Appeal, MinDistanceLand, MaxDistanceLand, NotNearFeature, Lake, Tiles, Adjacent, NoResource, DoubleAdjacentTerrainYield, NotCliff, MinDistanceNW, CustomPlacement, Forest, AntiquityPriority, QuoteAudio, Settlement, FollowRulesInWB, DangerValue)
SELECT 'FEATURE_CCB_POPLAR', 'LOC_FEATURE_CCB_POPLAR_NAME', Description, Quote, Coast, NoCoast, NoRiver, NoAdjacentFeatures, RequiresRiver, MovementChange, SightThroughModifier, Impassable, NaturalWonder, RemoveTech, Removable, AddCivic, DefenseModifier, AddsFreshWater, Appeal, MinDistanceLand, MaxDistanceLand, NotNearFeature, Lake, Tiles, Adjacent, NoResource, DoubleAdjacentTerrainYield, NotCliff, MinDistanceNW, CustomPlacement, Forest, AntiquityPriority, QuoteAudio, Settlement, FollowRulesInWB, DangerValue FROM Features WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Features_XP2 (FeatureType, Volcano, ValidWonderPlacement, ValidDistrictPlacement, Eruptable, ValidForReplacement)
SELECT 'FEATURE_CCB_POPLAR', Volcano, ValidWonderPlacement, ValidDistrictPlacement, Eruptable, ValidForReplacement FROM Features_XP2 WHERE FeatureType = 'FEATURE_FOREST';

-- ---------------------------------------------------------------------------------------------
-- 2026-12-22 用户定案：**胡杨林不能与任何资源同格**（沙漠 / 沙漠丘陵上的加成、奢侈品、战略资源一律不共存）
--   ① 数据层（这里）：NoResource=1 ⇒ 该特征格不放资源、资源格上也不放该特征
--      （原版唯一使用者是自然奇观 FEATURE_TORRES_DEL_PAINE，语义即"不与资源同格"）
--   ② 脚本层：scripts/ccb_poplar_mapgen.lua 选候选时按 plot:GetResourceType() ~= -1 直接排除
--   若发现 NoResource=1 带来意外副作用，把它 UPDATE 回 0 即可，脚本层的过滤仍然生效。
-- ---------------------------------------------------------------------------------------------
UPDATE Features SET NoResource=1 WHERE FeatureType='FEATURE_CCB_POPLAR';

-- ---------------------------------------------------------------------------------------------
-- 可放置地形：**只此两行** —— 沙漠平原、沙漠丘陵
-- ---------------------------------------------------------------------------------------------
INSERT OR IGNORE INTO Feature_ValidTerrains (FeatureType, TerrainType) VALUES
	('FEATURE_CCB_POPLAR', 'TERRAIN_DESERT'),
	('FEATURE_CCB_POPLAR', 'TERRAIN_DESERT_HILLS');

-- ---------------------------------------------------------------------------------------------
-- 关联表：逐表复制（与 CCB_PlantedForest.sql 同一套；唯一约束用 OR IGNORE 保幂等）
-- ---------------------------------------------------------------------------------------------
INSERT OR IGNORE INTO Feature_YieldChanges (FeatureType, YieldType, YieldChange)
SELECT 'FEATURE_CCB_POPLAR', YieldType, YieldChange FROM Feature_YieldChanges WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Feature_Removes (FeatureType, YieldType, Yield)
SELECT 'FEATURE_CCB_POPLAR', YieldType, Yield FROM Feature_Removes WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Improvement_ValidFeatures (ImprovementType, FeatureType, PrereqTech, PrereqCivic)
SELECT ImprovementType, 'FEATURE_CCB_POPLAR', PrereqTech, PrereqCivic FROM Improvement_ValidFeatures WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Building_RequiredFeatures (BuildingType, FeatureType)
SELECT BuildingType, 'FEATURE_CCB_POPLAR' FROM Building_RequiredFeatures WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO District_RequiredFeatures (DistrictType, FeatureType)
SELECT DistrictType, 'FEATURE_CCB_POPLAR' FROM District_RequiredFeatures WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO RandomEvent_Features (RandomEventType, FeatureType)
SELECT RandomEventType, 'FEATURE_CCB_POPLAR' FROM RandomEvent_Features WHERE FeatureType = 'FEATURE_FOREST';
-- 2026-12-27 林火只复制起火资格，重生目标和奖励由 new_bbg_disasters.sql 统一处理。
INSERT OR IGNORE INTO RandomEvent_Yields (RandomEventType, YieldType, FeatureType, Percentage, ReplaceFeature, Amount, Turn)
SELECT RandomEventType, YieldType, 'FEATURE_CCB_POPLAR', Percentage, ReplaceFeature, Amount, Turn FROM RandomEvent_Yields
WHERE FeatureType = 'FEATURE_FOREST'
  AND RandomEventType NOT IN ('RANDOM_EVENT_FOREST_FIRE', 'RANDOM_EVENT_FOREST_FIRE_TRIGGERED');
INSERT OR IGNORE INTO Feature_AdjacentFeatures (FeatureType, FeatureTypeAdjacent)
SELECT FeatureType, 'FEATURE_CCB_POPLAR' FROM Feature_AdjacentFeatures WHERE FeatureTypeAdjacent = 'FEATURE_FOREST';
-- 相邻加成表主键是独立 ID → 必须改写，否则被 OR IGNORE 吞掉
INSERT OR IGNORE INTO Adjacency_YieldChanges (ID, Description, YieldType, YieldChange, TilesRequired, OtherDistrictAdjacent, AdjacentSeaResource, AdjacentTerrain, AdjacentFeature, AdjacentRiver, AdjacentWonder, AdjacentNaturalWonder, AdjacentImprovement, AdjacentDistrict, PrereqCivic, PrereqTech, ObsoleteCivic, ObsoleteTech, AdjacentResource, AdjacentResourceClass, Self)
SELECT 'CCBPL_' || ID, Description, YieldType, YieldChange, TilesRequired, OtherDistrictAdjacent, AdjacentSeaResource, AdjacentTerrain, 'FEATURE_CCB_POPLAR', AdjacentRiver, AdjacentWonder, AdjacentNaturalWonder, AdjacentImprovement, AdjacentDistrict, PrereqCivic, PrereqTech, ObsoleteCivic, ObsoleteTech, AdjacentResource, AdjacentResourceClass, Self FROM Adjacency_YieldChanges WHERE AdjacentFeature = 'FEATURE_FOREST';

-- ---------------------------------------------------------------------------------------------
-- 2026-12-27 胡杨沿用树林的火场。只允许燃烧与焦木这两个中间阶段出现在胡杨合法地形。
-- 普通树林与人工林的地形表不变，重生时由 ccb_planted_forest.lua 恢复胡杨。
INSERT OR IGNORE INTO Feature_ValidTerrains (FeatureType, TerrainType)
SELECT f.FeatureType, t.TerrainType
FROM Features f CROSS JOIN Feature_ValidTerrains t
WHERE f.FeatureType IN ('FEATURE_BURNING_FOREST', 'FEATURE_BURNT_FOREST')
  AND t.FeatureType='FEATURE_CCB_POPLAR' AND t.TerrainType IN ('TERRAIN_DESERT', 'TERRAIN_DESERT_HILLS');

-- ---------------------------------------------------------------------------------------------
-- 规则别名：让「地块是树林」的判定也认胡杨 —— 与人工林共用 CCB_CLASS_TREES 这条类别 tag
--   （写法照 CCB_PlantedForestRules.sql L31-35：Tags 用 Vocabulary='FEATURE_CLASS'，挂载走 TypeTags）
--   → 15 个需求集自动生效，不用再复制需求。
-- ---------------------------------------------------------------------------------------------
INSERT OR IGNORE INTO Tags (Tag, Vocabulary) VALUES ('CCB_CLASS_TREES', 'FEATURE_CLASS');
INSERT OR IGNORE INTO TypeTags (Type, Tag) VALUES ('FEATURE_CCB_POPLAR', 'CCB_CLASS_TREES');
