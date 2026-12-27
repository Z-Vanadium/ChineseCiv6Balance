--==============================================================================================
-- CCB 人工林特征 FEATURE_CCB_PLANTED_FOREST（2026-09-19）
--   目标：让「玩家种植的森林」在视觉上与原始森林区分（Clutter 排列/大小不同，见 ArtDefs/）
--   规则层：整表复制森林——Forest=1 / Appeal=+1 / DefenseModifier=3 / MovementChange=1 /
--           SightThroughModifier=1 / Removable=1 / RemoveTech=TECH_MINING / AddCivic=CIVIC_CONSERVATION
--   本文件由脚本按 DebugGameplay 列顺序自动生成，避免手写漏列；
--   ⚠ 有独立主键的表（Adjacency_YieldChanges.ID）复制时必须改 ID，否则被 OR IGNORE 吞掉
--==============================================================================================
INSERT OR IGNORE INTO Types (Type, Kind) VALUES ('FEATURE_CCB_PLANTED_FOREST', 'KIND_FEATURE');
INSERT OR IGNORE INTO Features (FeatureType, Name, Description, Quote, Coast, NoCoast, NoRiver, NoAdjacentFeatures, RequiresRiver, MovementChange, SightThroughModifier, Impassable, NaturalWonder, RemoveTech, Removable, AddCivic, DefenseModifier, AddsFreshWater, Appeal, MinDistanceLand, MaxDistanceLand, NotNearFeature, Lake, Tiles, Adjacent, NoResource, DoubleAdjacentTerrainYield, NotCliff, MinDistanceNW, CustomPlacement, Forest, AntiquityPriority, QuoteAudio, Settlement, FollowRulesInWB, DangerValue)
SELECT 'FEATURE_CCB_PLANTED_FOREST', 'LOC_FEATURE_CCB_PLANTED_FOREST_NAME', Description, Quote, Coast, NoCoast, NoRiver, NoAdjacentFeatures, RequiresRiver, MovementChange, SightThroughModifier, Impassable, NaturalWonder, RemoveTech, Removable, AddCivic, DefenseModifier, AddsFreshWater, Appeal, MinDistanceLand, MaxDistanceLand, NotNearFeature, Lake, Tiles, Adjacent, NoResource, DoubleAdjacentTerrainYield, NotCliff, MinDistanceNW, CustomPlacement, Forest, AntiquityPriority, QuoteAudio, Settlement, FollowRulesInWB, DangerValue FROM Features WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Features_XP2 (FeatureType, Volcano, ValidWonderPlacement, ValidDistrictPlacement, Eruptable, ValidForReplacement)
SELECT 'FEATURE_CCB_PLANTED_FOREST', Volcano, ValidWonderPlacement, ValidDistrictPlacement, Eruptable, ValidForReplacement FROM Features_XP2 WHERE FeatureType = 'FEATURE_FOREST';

-- 关联表：逐表复制（唯一约束用 OR IGNORE 保证幂等）
INSERT OR IGNORE INTO Feature_ValidTerrains (FeatureType, TerrainType)
SELECT 'FEATURE_CCB_PLANTED_FOREST', TerrainType FROM Feature_ValidTerrains WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Feature_YieldChanges (FeatureType, YieldType, YieldChange)
SELECT 'FEATURE_CCB_PLANTED_FOREST', YieldType, YieldChange FROM Feature_YieldChanges WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Feature_Removes (FeatureType, YieldType, Yield)
SELECT 'FEATURE_CCB_PLANTED_FOREST', YieldType, Yield FROM Feature_Removes WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Improvement_ValidFeatures (ImprovementType, FeatureType, PrereqTech, PrereqCivic)
SELECT ImprovementType, 'FEATURE_CCB_PLANTED_FOREST', PrereqTech, PrereqCivic FROM Improvement_ValidFeatures WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO Building_RequiredFeatures (BuildingType, FeatureType)
SELECT BuildingType, 'FEATURE_CCB_PLANTED_FOREST' FROM Building_RequiredFeatures WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO District_RequiredFeatures (DistrictType, FeatureType)
SELECT DistrictType, 'FEATURE_CCB_PLANTED_FOREST' FROM District_RequiredFeatures WHERE FeatureType = 'FEATURE_FOREST';
INSERT OR IGNORE INTO RandomEvent_Features (RandomEventType, FeatureType)
SELECT RandomEventType, 'FEATURE_CCB_PLANTED_FOREST' FROM RandomEvent_Features WHERE FeatureType = 'FEATURE_FOREST';
-- 2026-12-27 林火只复制起火资格，重生目标和奖励由 new_bbg_disasters.sql 统一处理。
INSERT OR IGNORE INTO RandomEvent_Yields (RandomEventType, YieldType, FeatureType, Percentage, ReplaceFeature, Amount, Turn)
SELECT RandomEventType, YieldType, 'FEATURE_CCB_PLANTED_FOREST', Percentage, ReplaceFeature, Amount, Turn FROM RandomEvent_Yields
WHERE FeatureType = 'FEATURE_FOREST'
  AND RandomEventType NOT IN ('RANDOM_EVENT_FOREST_FIRE', 'RANDOM_EVENT_FOREST_FIRE_TRIGGERED');
INSERT OR IGNORE INTO Feature_AdjacentFeatures (FeatureType, FeatureTypeAdjacent)
SELECT FeatureType, 'FEATURE_CCB_PLANTED_FOREST' FROM Feature_AdjacentFeatures WHERE FeatureTypeAdjacent = 'FEATURE_FOREST';
-- 2026-12-20 相邻加成统一在 100200 定义后挂载，避免中途重建父行级联删除。

-- 说明：Resource_ValidFeatures / StartBiasFeatures 属地图生成期规则，人工林是游戏中途出现，无需复制
