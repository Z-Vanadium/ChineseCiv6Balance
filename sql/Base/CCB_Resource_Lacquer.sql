--==============================================================================================
-- CCB 生漆（奢侈资源）RESOURCE_CCB_LACQUER（2026-12-16）
--
--   需求：用户「借用『C的资源扩展』的美术材料改造出属于我们的素材」→ 新树种奢侈资源这一类。
--   树种：漆树 Toxicodendron vernicifluum（美术在 art\lacquer\：贴图借 HDResourceExpansion2 改色重绘）
--
--   ★ 生成规则（和胡杨木「只挂特征」不同）：**只写 Resource_ValidTerrains，不挂特征**
--     → 长在开阔的草原/平原（含丘陵），像原版 CITRUS / COTTON 那样按地形铺，
--       不需要我们自己写地图生成脚本（原版生成器直接就能摆）。
--     地形：草原 / 平原 / 草原丘陵 / 平原丘陵；不指定半球与气候（和原版奢侈一致）。
--
--   数值口径（对照原版奢侈）：Happiness 4 / Frequency 3（比胡杨木更常见一点，因为地形没有特征限制）
--   产出：Gold +2（奢侈里偏金）/ Production +1
--   改良：种植园 IMPROVEMENT_PLANTATION（漆树是割取树脂的作物，用种植园最贴切）
--   收获：Gold 20（TECH_IRRIGATION）
--==============================================================================================
INSERT OR IGNORE INTO Types (Type, Kind) VALUES ('RESOURCE_CCB_LACQUER', 'KIND_RESOURCE');

-- 垄断/行业分类：奢侈常见的「艺术/家居」向 —— 用原版已有的 tag
INSERT OR IGNORE INTO TypeTags (Type, Tag) VALUES
	('RESOURCE_CCB_LACQUER', 'CLASS_GOLD'),
	('RESOURCE_CCB_LACQUER', 'CLASS_PRODUCTION');

INSERT OR IGNORE INTO Resources (ResourceType, Name, ResourceClassType, NoRiver, Happiness, Frequency)
VALUES ('RESOURCE_CCB_LACQUER', 'LOC_RESOURCE_CCB_LACQUER_NAME',
		'RESOURCECLASS_LUXURY', 0, 4, 3);

-- ★ 只写地形（不写 Resource_ValidFeatures）→ 在开阔的草原/平原（含丘陵）生成
INSERT OR IGNORE INTO Resource_ValidTerrains (ResourceType, TerrainType) VALUES
	('RESOURCE_CCB_LACQUER', 'TERRAIN_GRASS'),
	('RESOURCE_CCB_LACQUER', 'TERRAIN_PLAINS'),
	('RESOURCE_CCB_LACQUER', 'TERRAIN_GRASS_HILLS'),
	('RESOURCE_CCB_LACQUER', 'TERRAIN_PLAINS_HILLS');

INSERT OR IGNORE INTO Resource_YieldChanges (ResourceType, YieldType, YieldChange) VALUES
	('RESOURCE_CCB_LACQUER', 'YIELD_GOLD', 2),
	('RESOURCE_CCB_LACQUER', 'YIELD_PRODUCTION', 1);

-- 可建改良：种植园（MustRemoveFeature=1：种植园本来就会清掉地块上的特征，这里没有特征可清）
INSERT OR IGNORE INTO Improvement_ValidResources (ImprovementType, ResourceType, MustRemoveFeature) VALUES
	('IMPROVEMENT_PLANTATION', 'RESOURCE_CCB_LACQUER', 1);

-- 收获（对照原版奢侈给我的中等值）
INSERT OR IGNORE INTO Resource_Harvests (ResourceType, YieldType, Amount, PrereqTech) VALUES
	('RESOURCE_CCB_LACQUER', 'YIELD_GOLD', 20, 'TECH_IRRIGATION');
