--==================
-- Sweden
--==================
-- open air museum moved to diplo service
UPDATE Improvements SET PrereqCivic='CIVIC_DIPLOMATIC_SERVICE' WHERE ImprovementType='IMPROVEMENT_OPEN_AIR_MUSEUM';

-- +50% prod towards libraries, universities, workshops, and factories
-- 2025/12/12 removed
-- INSERT OR IGNORE INTO TraitModifiers (TraitType, ModifierId) VALUES
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'NOBEL_PRIZE_UNIVERISTY_BOOST'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'NOBEL_PRIZE_LIBRARY_BOOST'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'NOBEL_PRIZE_WORKSHOP_BOOST'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'NOBEL_PRIZE_FACTORY_BOOST');
-- INSERT OR IGNORE INTO Modifiers (ModifierId, ModifierType) VALUES
--     ('NOBEL_PRIZE_LIBRARY_BOOST', 'MODIFIER_PLAYER_CITIES_ADJUST_BUILDING_PRODUCTION'),
--     ('NOBEL_PRIZE_UNIVERISTY_BOOST', 'MODIFIER_PLAYER_CITIES_ADJUST_BUILDING_PRODUCTION'),
--     ('NOBEL_PRIZE_WORKSHOP_BOOST', 'MODIFIER_PLAYER_CITIES_ADJUST_BUILDING_PRODUCTION'),
--     ('NOBEL_PRIZE_FACTORY_BOOST', 'MODIFIER_PLAYER_CITIES_ADJUST_BUILDING_PRODUCTION');
-- INSERT OR IGNORE INTO ModifierArguments (ModifierId, Name, Value) VALUES 
--     ('NOBEL_PRIZE_LIBRARY_BOOST', 'BuildingType', 'BUILDING_LIBRARY'),
--     ('NOBEL_PRIZE_LIBRARY_BOOST', 'Amount', '50'),
--     ('NOBEL_PRIZE_UNIVERISTY_BOOST', 'BuildingType', 'BUILDING_UNIVERSITY'),
--     ('NOBEL_PRIZE_UNIVERISTY_BOOST', 'Amount', '50'),
--     ('NOBEL_PRIZE_WORKSHOP_BOOST', 'BuildingType', 'BUILDING_WORKSHOP'),
--     ('NOBEL_PRIZE_WORKSHOP_BOOST', 'Amount', '50'),
--     ('NOBEL_PRIZE_FACTORY_BOOST', 'BuildingType', 'BUILDING_FACTORY'),
--     ('NOBEL_PRIZE_FACTORY_BOOST', 'Amount', '50');

-- Queens Bibliotheque can be build with other t2 gouv
DELETE FROM MutuallyExclusiveBuildings WHERE Building='BUILDING_QUEENS_BIBLIOTHEQUE' OR MutuallyExclusiveBuilding='BUILDING_QUEENS_BIBLIOTHEQUE';

-- 2025/12/12 Queen Biblioteque move to t1 gouv, need pre civic recorded history
DELETE FROM BuildingPrereqs
      WHERE Building = 'BUILDING_QUEENS_BIBLIOTHEQUE' AND
            PrereqBuilding IN ('BUILDING_GOV_CONQUEST', 'BUILDING_GOV_TALL', 'BUILDING_GOV_WIDE');
UPDATE Buildings SET PrereqCivic='CIVIC_RECORDED_HISTORY', GovernmentTierRequirement='Tier1' WHERE BuildingType='BUILDING_QUEENS_BIBLIOTHEQUE';

-- 29/08/2021: +50% Production toward Gov plaza buildings
INSERT INTO Modifiers(ModifierId, ModifierType) VALUES
    ('BBG_SWEDEN_GOV_BUILDINGS_PRODUCTION', 'MODIFIER_PLAYER_CITIES_ADJUST_BUILDING_PRODUCTION');
INSERT INTO ModifierArguments(ModifierId, Name, Value) VALUES
    ('BBG_SWEDEN_GOV_BUILDINGS_PRODUCTION', 'DistrictType', 'DISTRICT_GOVERNMENT'),
    ('BBG_SWEDEN_GOV_BUILDINGS_PRODUCTION', 'Amount', 50);
INSERT INTO TraitModifiers(TraitType, ModifierId) VALUES
    ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_GOV_BUILDINGS_PRODUCTION');

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('BBG_TILE_IS_DESERT_TUNDRA_SNOW', 'REQUIREMENTSET_TEST_ANY');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('BBG_TILE_IS_DESERT_TUNDRA_SNOW', 'REQUIRES_PLOT_HAS_DESERT'),
    ('BBG_TILE_IS_DESERT_TUNDRA_SNOW', 'REQUIRES_PLOT_HAS_TUNDRA'),
    ('BBG_TILE_IS_DESERT_TUNDRA_SNOW', 'REQUIRES_PLOT_HAS_SNOW');


-- 24/04/23 extra +2 food/prod when settling non capital city on desert/toundra/snow
-- 11/09/23 Removed
-- 23/07/24 +1 at political
-- 30/03/25 Removed
-- INSERT INTO Modifiers (ModifierId, ModifierType, OwnerRequirementSetId, SubjectRequirementSetId) VALUES
--     ('BBG_SWEDEN_FOODPROD_ON_DESERT_CITY_CENTER', 'MODIFIER_PLAYER_ADJUST_PLOT_YIELD', 'BBG_UTILS_PLAYER_HAS_CIVIC_POLITICAL_PHILOSOPHY_REQSET', 'BBG_DESERT_CITY_CENTER'),
--     ('BBG_SWEDEN_FOODPROD_ON_TOUNDRA_CITY_CENTER', 'MODIFIER_PLAYER_ADJUST_PLOT_YIELD', 'BBG_UTILS_PLAYER_HAS_CIVIC_POLITICAL_PHILOSOPHY_REQSET', 'BBG_SNOW_CITY_CENTER'),
--     ('BBG_SWEDEN_FOODPROD_ON_SNOW_CITY_CENTER', 'MODIFIER_PLAYER_ADJUST_PLOT_YIELD', 'BBG_UTILS_PLAYER_HAS_CIVIC_POLITICAL_PHILOSOPHY_REQSET', 'BBG_TOUNDRA_CITY_CENTER'),
--     ('BBG_SWEDEN_FOODPROD_ON_DESERT_HILLS_CITY_CENTER', 'MODIFIER_PLAYER_ADJUST_PLOT_YIELD', 'BBG_UTILS_PLAYER_HAS_CIVIC_POLITICAL_PHILOSOPHY_REQSET', 'BBG_DESERT_HILLS_CITY_CENTER'),
--     ('BBG_SWEDEN_FOODPROD_ON_TOUNDRA_HILLS_CITY_CENTER', 'MODIFIER_PLAYER_ADJUST_PLOT_YIELD', 'BBG_UTILS_PLAYER_HAS_CIVIC_POLITICAL_PHILOSOPHY_REQSET', 'BBG_SNOW_HILLS_CITY_CENTER'),
--     ('BBG_SWEDEN_FOODPROD_ON_SNOW_HILLS_CITY_CENTER', 'MODIFIER_PLAYER_ADJUST_PLOT_YIELD', 'BBG_UTILS_PLAYER_HAS_CIVIC_POLITICAL_PHILOSOPHY_REQSET', 'BBG_TOUNDRA_HILLS_CITY_CENTER');
-- INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
--     ('BBG_SWEDEN_FOODPROD_ON_DESERT_CITY_CENTER', 'YieldType', 'YIELD_FOOD, YIELD_PRODUCTION'),
--     ('BBG_SWEDEN_FOODPROD_ON_DESERT_CITY_CENTER', 'Amount', '1, 1'),
--     ('BBG_SWEDEN_FOODPROD_ON_TOUNDRA_CITY_CENTER', 'YieldType', 'YIELD_FOOD, YIELD_PRODUCTION'),
--     ('BBG_SWEDEN_FOODPROD_ON_TOUNDRA_CITY_CENTER', 'Amount', '1, 1'),
--     ('BBG_SWEDEN_FOODPROD_ON_SNOW_CITY_CENTER', 'YieldType', 'YIELD_FOOD, YIELD_PRODUCTION'),
--     ('BBG_SWEDEN_FOODPROD_ON_SNOW_CITY_CENTER', 'Amount', '1, 1'),
--     ('BBG_SWEDEN_FOODPROD_ON_DESERT_HILLS_CITY_CENTER', 'YieldType', 'YIELD_FOOD, YIELD_PRODUCTION'),
--     ('BBG_SWEDEN_FOODPROD_ON_DESERT_HILLS_CITY_CENTER', 'Amount', '1, 1'),
--     ('BBG_SWEDEN_FOODPROD_ON_TOUNDRA_HILLS_CITY_CENTER', 'YieldType', 'YIELD_FOOD, YIELD_PRODUCTION'),
--     ('BBG_SWEDEN_FOODPROD_ON_TOUNDRA_HILLS_CITY_CENTER', 'Amount', '1, 1'),
--     ('BBG_SWEDEN_FOODPROD_ON_SNOW_HILLS_CITY_CENTER', 'YieldType', 'YIELD_FOOD, YIELD_PRODUCTION'),
--     ('BBG_SWEDEN_FOODPROD_ON_SNOW_HILLS_CITY_CENTER', 'Amount', '1, 1');
-- INSERT INTO TraitModifiers(TraitType, ModifierId) VALUES
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_FOODPROD_ON_DESERT_CITY_CENTER'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_FOODPROD_ON_TOUNDRA_CITY_CENTER'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_FOODPROD_ON_SNOW_CITY_CENTER'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_FOODPROD_ON_DESERT_HILLS_CITY_CENTER'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_FOODPROD_ON_TOUNDRA_HILLS_CITY_CENTER'),
--     ('TRAIT_CIVILIZATION_NOBEL_PRIZE', 'BBG_SWEDEN_FOODPROD_ON_SNOW_HILLS_CITY_CENTER');

-- INSERT OR IGNORE INTO Requirements(RequirementId, RequirementType) VALUES
--     ('REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL','REQUIREMENT_PLOT_NEAR_CAPITAL');
-- INSERT OR IGNORE INTO RequirementArguments(RequirementId, Name, Value) VALUES
--     ('REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL', 'MinDistance', '1');

-- INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
--     ('BBG_DESERT_CITY_CENTER', 'REQUIREMENTSET_TEST_ALL'),
--     ('BBG_SNOW_CITY_CENTER', 'REQUIREMENTSET_TEST_ALL'),
--     ('BBG_TOUNDRA_CITY_CENTER', 'REQUIREMENTSET_TEST_ALL'),
--     ('BBG_DESERT_HILLS_CITY_CENTER', 'REQUIREMENTSET_TEST_ALL'),
--     ('BBG_SNOW_HILLS_CITY_CENTER', 'REQUIREMENTSET_TEST_ALL'),
--     ('BBG_TOUNDRA_HILLS_CITY_CENTER', 'REQUIREMENTSET_TEST_ALL');
-- INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
--     ('BBG_DESERT_CITY_CENTER', 'REQUIRES_PLOT_HAS_DESERT'),
--     ('BBG_DESERT_CITY_CENTER', 'BBG_REQUIRES_PLOT_IS_CITY_CENTER'),
--     ('BBG_DESERT_CITY_CENTER', 'REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL'),
--     ('BBG_SNOW_CITY_CENTER', 'REQUIRES_PLOT_HAS_SNOW'),
--     ('BBG_SNOW_CITY_CENTER', 'BBG_REQUIRES_PLOT_IS_CITY_CENTER'),
--     ('BBG_SNOW_CITY_CENTER', 'REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL'),
--     ('BBG_TOUNDRA_CITY_CENTER', 'REQUIRES_PLOT_HAS_TUNDRA'),
--     ('BBG_TOUNDRA_CITY_CENTER', 'BBG_REQUIRES_PLOT_IS_CITY_CENTER'),
--     ('BBG_TOUNDRA_CITY_CENTER', 'REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL'),
--     ('BBG_DESERT_HILLS_CITY_CENTER', 'REQUIRES_PLOT_HAS_DESERT_HILLS'),
--     ('BBG_DESERT_HILLS_CITY_CENTER', 'BBG_REQUIRES_PLOT_IS_CITY_CENTER'),
--     ('BBG_DESERT_HILLS_CITY_CENTER', 'REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL'),
--     ('BBG_SNOW_HILLS_CITY_CENTER', 'BBG_REQUIRES_PLOT_HAS_SNOW_HILLS'),
--     ('BBG_SNOW_HILLS_CITY_CENTER', 'BBG_REQUIRES_PLOT_IS_CITY_CENTER'),
--     ('BBG_SNOW_HILLS_CITY_CENTER', 'REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL'),
--     ('BBG_TOUNDRA_HILLS_CITY_CENTER', 'REQUIRES_PLOT_HAS_TUNDRA_HILLS'),
--     ('BBG_TOUNDRA_HILLS_CITY_CENTER', 'BBG_REQUIRES_PLOT_IS_CITY_CENTER'),
--     ('BBG_TOUNDRA_HILLS_CITY_CENTER', 'REQUIRES_OBJECT_1_OR_MORE_TILES_FROM_CAPITAL');
    
-- INSERT INTO Requirements (RequirementId, RequirementType, Inverse) VALUES
--     ('BBG_REQUIRES_PLOT_HAS_SNOW_HILLS', 'REQUIREMENT_PLOT_TERRAIN_TYPE_MATCHES', 0);
--     -- ('BBG_REQUIRES_CITY_IS_NOT_CAPITAL', 'REQUIREMENT_COLLECTION_COUNT_ATLEAST', 1);
-- INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
--     ('BBG_REQUIRES_PLOT_HAS_SNOW_HILLS', 'TerrainType', 'TERRAIN_SNOW_HILLS');
--     -- ('BBG_REQUIRES_CITY_IS_NOT_CAPITAL', 'CollectionType', 'COLLECTION_PLAYER_CAPITAL_CITY'),
--     -- ('BBG_REQUIRES_CITY_IS_NOT_CAPITAL', 'Count', '1');

-- 30/03/25 favor per gp nerfed to 5 (10 normal speed)
-- 08/04 to 10
UPDATE ModifierArguments SET Value=20 WHERE ModifierId='TRAIT_GREATPERSON_FAVOR_MODIFIER';


INSERT INTO Requirements (RequirementId, RequirementType)
    SELECT 'BBG_CITY_HAS_' || BuildingType || '_REQUIREMENT', 'REQUIREMENT_CITY_HAS_BUILDING' FROM Buildings WHERE PrereqDistrict='DISTRICT_GOVERNMENT';
INSERT INTO RequirementArguments (RequirementId, Name, Value)
    SELECT 'BBG_CITY_HAS_' || BuildingType || '_REQUIREMENT', 'BuildingType', BuildingType FROM Buildings WHERE PrereqDistrict='DISTRICT_GOVERNMENT';
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('BBG_CITY_HAS_T1_BUILDING', 'REQUIREMENTSET_TEST_ANY'),
    ('BBG_CITY_HAS_T2_BUILDING', 'REQUIREMENTSET_TEST_ANY'),
    ('BBG_CITY_HAS_T3_BUILDING', 'REQUIREMENTSET_TEST_ANY');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId)
    SELECT 'BBG_CITY_HAS_T1_BUILDING', 'BBG_CITY_HAS_' || BuildingType || '_REQUIREMENT' FROM Buildings WHERE GovernmentTierRequirement='Tier1';
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId)
    SELECT 'BBG_CITY_HAS_T2_BUILDING', 'BBG_CITY_HAS_' || BuildingType || '_REQUIREMENT' FROM Buildings WHERE GovernmentTierRequirement='Tier2';
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId)
    SELECT 'BBG_CITY_HAS_T3_BUILDING', 'BBG_CITY_HAS_' || BuildingType || '_REQUIREMENT' FROM Buildings WHERE GovernmentTierRequirement='Tier3';

-- 30/03/25 t1 plaza give 2 writers points, t2 2 artists, t3 2 musicians
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
    ('BBG_KRISTINA_WRITERS_GIVER', 'MODIFIER_PLAYER_CITIES_ATTACH_MODIFIER', 'BBG_CITY_HAS_T1_BUILDING'),
    ('BBG_KRISTINA_WRITERS', 'MODIFIER_SINGLE_CITY_DISTRICTS_ADJUST_GREAT_PERSON_POINTS', 'BBG_DISTRICT_IS_DISTRICT_CITY_CENTER_REQSET'),
    ('BBG_KRISTINA_ARTISTS_GIVER', 'MODIFIER_PLAYER_CITIES_ATTACH_MODIFIER', 'BBG_CITY_HAS_T2_BUILDING'),
    ('BBG_KRISTINA_ARTISTS', 'MODIFIER_SINGLE_CITY_DISTRICTS_ADJUST_GREAT_PERSON_POINTS', 'BBG_DISTRICT_IS_DISTRICT_CITY_CENTER_REQSET'), 
    ('BBG_KRISTINA_MUSICIANS_GIVER', 'MODIFIER_PLAYER_CITIES_ATTACH_MODIFIER', 'BBG_CITY_HAS_T3_BUILDING'),
    ('BBG_KRISTINA_MUSICIANS', 'MODIFIER_SINGLE_CITY_DISTRICTS_ADJUST_GREAT_PERSON_POINTS', 'BBG_DISTRICT_IS_DISTRICT_CITY_CENTER_REQSET');  
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_KRISTINA_WRITERS_GIVER', 'ModifierId', 'BBG_KRISTINA_WRITERS'),
    ('BBG_KRISTINA_WRITERS', 'GreatPersonClassType', 'GREAT_PERSON_CLASS_WRITER'),
    ('BBG_KRISTINA_WRITERS', 'Amount', 2),
    ('BBG_KRISTINA_ARTISTS_GIVER', 'ModifierId', 'BBG_KRISTINA_ARTISTS'),
    ('BBG_KRISTINA_ARTISTS', 'GreatPersonClassType', 'GREAT_PERSON_CLASS_ARTIST'),
    ('BBG_KRISTINA_ARTISTS', 'Amount', 2),
    ('BBG_KRISTINA_MUSICIANS_GIVER', 'ModifierId', 'BBG_KRISTINA_MUSICIANS'),
    ('BBG_KRISTINA_MUSICIANS', 'GreatPersonClassType', 'GREAT_PERSON_CLASS_MUSICIAN'),
    ('BBG_KRISTINA_MUSICIANS', 'Amount', 2);

INSERT INTO TraitModifiers (TraitType, ModifierId) VALUES
    ('TRAIT_LEADER_BUILDING_QUEENS_BIBLIOTHEQUE', 'BBG_KRISTINA_WRITERS_GIVER'),
    ('TRAIT_LEADER_BUILDING_QUEENS_BIBLIOTHEQUE', 'BBG_KRISTINA_ARTISTS_GIVER'),
    ('TRAIT_LEADER_BUILDING_QUEENS_BIBLIOTHEQUE', 'BBG_KRISTINA_MUSICIANS_GIVER');

-- 30/03/25 queens bibli gets 6 all arts slot
-- 2025/12/12 removed
-- DELETE FROM Building_GreatWorks WHERE BuildingType='BUILDING_QUEENS_BIBLIOTHEQUE';
-- INSERT INTO Building_GreatWorks (BuildingType, GreatWorkSlotType, NumSlots) VALUES
--     ('BUILDING_QUEENS_BIBLIOTHEQUE', 'GREATWORKSLOT_PALACE', 6);

-- 20/06/25 Nobel Prize Competition starts renaissance era instead of indus
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
    ('BBG_REQUIRES_GAME_ERA_AFTER_MEDIEVAL', 'REQUIREMENT_GAME_ERA_ATLEAST_EXPANSION');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
    ('BBG_REQUIRES_GAME_ERA_AFTER_MEDIEVAL', 'EraType', 'ERA_RENAISSANCE');
DELETE FROM RequirementSetRequirements WHERE RequirementSetId='NOBEL_PRIZE_TARGET_REQUIREMENTS' AND RequirementId='REQUIRES_GAME_ERA_AFTER_RENAISSANCE';
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('NOBEL_PRIZE_TARGET_REQUIREMENTS', 'BBG_REQUIRES_GAME_ERA_AFTER_MEDIEVAL');

--==============================================================================================
-- 2026-12-14 用户需求：女王图书馆的巨作产出与主题化
--
-- 【问题】两件艺术画**同作者**时，第二件不提供任何文化/旅游（实测 6+4=10，而非 6+4+4=14）。
--   根因在 `Building_GreatWorks` 的两个字段：
--       NonUniquePersonYield / NonUniquePersonTourism = "该巨作的作者在本建筑里已出现过"时的取值
--   女王图书馆原版填的是 3/2，而本建筑又没有主题化加成（ThemingYieldMultiplier=0）
--   → 引擎按"非唯一作者"分支处理，同作者的第二件实际结算为 0（不是 3）。
--
-- 【用户定稿规则】
--   ① 艺术槽：**不管是不是同作者，一件巨作都按本体给 4 文化 + 4 旅游**；
--   ② 主题化：**2 著作 + 2 艺术 + 2 音乐 六个槽位全部填满**后，文化/旅游**翻倍**。
--
-- 【实现 v2 · 2026-12-15 标定】
--   ① 艺术槽 NonUniquePerson* 改成与巨作本体一致的 4/4（著作/音乐槽保持原版，不动）；
--   ② 主题化乘数**只写在艺术槽这一行**（100/100），写作/音乐两行保持 0。
--      v1 把三条行都写 100/100 → 实测文化 152（期望 76），正好多乘了一次 2×，
--      说明引擎是"**每个带主题化的槽位行各对整栋建筑乘一次**"（写作行 ×2、艺术行 ×2 → 总共 ×4）。
--      故只保留一行 = 整栋 ×2，正好对应"六格填满 → 文化/旅游翻倍"。
--   ⚠ 待实测：若只填满 2 画（写作/音乐空）就翻倍 → 说明是"行级判定"，需要 Lua 补判六格全满。
-- ==============================================================================================
-- 【已排除的错误假设】v1 曾想把 NonUniquePersonYield 当作"同作者第二件"的补偿开关，
--   但实际上原版露天剧场/大图书馆的写作槽就是 0/0，而同作者两件著作玩家一直照放
--   → 该字段并非"同作者惩罚"的开关，改成 4/4 后实测同作者仍只 +4（无变化），保留无害但不起作用。
--==============================================================================================
UPDATE Building_GreatWorks
   SET NonUniquePersonYield = 4, NonUniquePersonTourism = 4
 WHERE BuildingType = 'BUILDING_QUEENS_BIBLIOTHEQUE' AND GreatWorkSlotType = 'GREATWORKSLOT_ART';

UPDATE Building_GreatWorks
   SET ThemingUniquePerson = 0,
       ThemingSameObjectType = 0,
       ThemingUniqueCivs = 0,
       ThemingSameEras = 0,
       ThemingYieldMultiplier = 0,
       ThemingTourismMultiplier = 0,
       ThemingBonusDescription = NULL
 WHERE BuildingType = 'BUILDING_QUEENS_BIBLIOTHEQUE';

-- 只保留艺术槽这一行的主题化乘数（见段首说明：每行会各乘一次整栋建筑）
UPDATE Building_GreatWorks
   SET ThemingYieldMultiplier = 100,
       ThemingTourismMultiplier = 100,
       ThemingBonusDescription = 'LOC_CCB_QUEENS_BIBLIOTHEQUE_THEMING'
 WHERE BuildingType = 'BUILDING_QUEENS_BIBLIOTHEQUE'
   AND GreatWorkSlotType = 'GREATWORKSLOT_ART';

--==============================================================================================
-- 【v3 · 方案 C · 2026-12-15】把"艺术槽"换成 CCB 自建的专用槽位类型，绕开引擎的同作者抑制
--
-- 【动机 · 探针实测（`ui/ccb_gw_probe.lua` 读 `CityBuildings:GetBuildingYieldFromGreatWorks`）】
--   · 只放 2 件**同作者**艺术画（伦勃朗×2）→ 引擎给 **文化 4**（第二件 0）
--   · 换成 2 件**不同作者**（伦勃朗 + 多纳泰罗）→ 引擎给 **文化 8** ✓
--   · 六格填满（且三对全是同作者重复）→ **文化 76**、已主题化 true ✓（主题化时重复件按全额计）
--   同局对照：露天剧场同作者 2 著作 = 6（都算）；宫殿槽建筑同作者 2 件也都算
--   ⇒ 抑制只发生在**原版艺术槽（GREATWORKSLOT_ART）且未主题化**的情形。
--
-- 【做法】新建槽位类型 `CCB_GREATWORKSLOT_ART`，在 `GreatWork_ValidSubTypes` 里只开放原版艺术槽
--   那 4 种对象（风景/肖像/宗教/雕塑）——对玩家表现仍然"只能放艺术画"，但槽位类型不再是原版艺术槽。
--   ⚠ 若实测发现（a）同作者第二件仍为 0，或（b）UI 里这两个槽位不能拖放/图标异常/主题化失效 →
--     回退本段即可（把 DELETE 掉新类型 + 把槽位类型改回 GREATWORKSLOT_ART）。
--==============================================================================================
INSERT OR IGNORE INTO GreatWorkSlotTypes (GreatWorkSlotType)
    VALUES ('CCB_GREATWORKSLOT_ART');

INSERT OR IGNORE INTO GreatWork_ValidSubTypes (GreatWorkSlotType, GreatWorkObjectType) VALUES
    ('CCB_GREATWORKSLOT_ART', 'GREATWORKOBJECT_LANDSCAPE'),
    ('CCB_GREATWORKSLOT_ART', 'GREATWORKOBJECT_PORTRAIT'),
    ('CCB_GREATWORKSLOT_ART', 'GREATWORKOBJECT_RELIGIOUS'),
    ('CCB_GREATWORKSLOT_ART', 'GREATWORKOBJECT_SCULPTURE');

UPDATE Building_GreatWorks
   SET GreatWorkSlotType = 'CCB_GREATWORKSLOT_ART'
 WHERE BuildingType = 'BUILDING_QUEENS_BIBLIOTHEQUE'
   AND GreatWorkSlotType = 'GREATWORKSLOT_ART';
    