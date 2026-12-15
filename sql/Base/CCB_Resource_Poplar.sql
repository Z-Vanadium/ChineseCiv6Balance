--==============================================================================================
-- CCB 胡杨木（奢侈资源）RESOURCE_CCB_POPLAR_WOOD（2026-12-16）
--
--   配套 FEATURE_CCB_POPLAR（胡杨林）—— 按用户要求「胡杨是沙漠树林」再长一个木料奢侈。
--   结构照抄 knowledge\C的资源扩展（HDResourceExpansion2）的 Base.sql，逐项对齐原版取值。
--
--   ★ 只长在胡杨林上：**只写 Resource_ValidFeatures，不写 Resource_ValidTerrains**
--     —— 这是原版 TRUFFLES / SPICES / BANANAS / COCOA / SUGAR / SILK 的写法
--     （查 DebugGameplay：这些资源的地形表是空的，只挂特征）→ 语义 = 只在该特征地块生成。
--   ⚠ 资源是**地图生成期**摆的，而胡杨林是我们自己的 Lua 在开局才种（见 scripts\ccb_poplar_mapgen.lua）
--     → 所以资源也由那个脚本补种（原版生成器那时还看不到胡杨林）。
--
--   数值口径（对照原版奢侈）：Happiness 4 / Frequency 2；产出 Production+1 / Gold+1
--==============================================================================================
INSERT OR IGNORE INTO Types (Type, Kind) VALUES ('RESOURCE_CCB_POPLAR_WOOD', 'KIND_RESOURCE');

-- 垄断/行业分类用（原版奢侈常见的两类：金 + 一条产能向）
INSERT OR IGNORE INTO TypeTags (Type, Tag) VALUES
	('RESOURCE_CCB_POPLAR_WOOD', 'CLASS_GOLD'),
	('RESOURCE_CCB_POPLAR_WOOD', 'CLASS_PRODUCTION');

INSERT OR IGNORE INTO Resources (ResourceType, Name, ResourceClassType, NoRiver, Happiness, Frequency)
VALUES ('RESOURCE_CCB_POPLAR_WOOD', 'LOC_RESOURCE_CCB_POPLAR_WOOD_NAME',
		'RESOURCECLASS_LUXURY', 0, 4, 2);

-- ★ 只挂特征（不写地形行）→ 只在胡杨林地块生成
INSERT OR IGNORE INTO Resource_ValidFeatures (ResourceType, FeatureType) VALUES
	('RESOURCE_CCB_POPLAR_WOOD', 'FEATURE_CCB_POPLAR');

INSERT OR IGNORE INTO Resource_YieldChanges (ResourceType, YieldType, YieldChange) VALUES
	('RESOURCE_CCB_POPLAR_WOOD', 'YIELD_PRODUCTION', 1),
	('RESOURCE_CCB_POPLAR_WOOD', 'YIELD_GOLD', 1);

-- 可建改良：林场（MustRemoveFeature=0 → 建林场不砍胡杨林）
INSERT OR IGNORE INTO Improvement_ValidResources (ImprovementType, ResourceType, MustRemoveFeature) VALUES
	('IMPROVEMENT_LUMBER_MILL', 'RESOURCE_CCB_POPLAR_WOOD', 0);

-- 收获（原版小麦 = 20，这里给 32）
INSERT OR IGNORE INTO Resource_Harvests (ResourceType, YieldType, Amount, PrereqTech) VALUES
	('RESOURCE_CCB_POPLAR_WOOD', 'YIELD_PRODUCTION', 32, 'TECH_MINING');
