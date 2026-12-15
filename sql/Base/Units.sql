------------------------------------------------------------------------------
--	FILE:	 new_bbg_base_units.sql
--	AUTHOR:  iElden, D. / Jack The Narrator
--	PURPOSE: Database leader related modifications by new BBG
------------------------------------------------------------------------------
--==============================================================================================
--******						STANDARD UNITS FROM VANILLA GAME							******
--==============================================================================================
-- Old Codenaugh's Unit change
UPDATE UnitCommands SET VisibleInUI=0 WHERE CommandType='UNITCOMMAND_PRIORITY_TARGET';
UPDATE Units SET BaseMoves=3 WHERE UnitType='UNIT_MILITARY_ENGINEER';
UPDATE Units SET Cost=310 WHERE UnitType='UNIT_CAVALRY';
UPDATE Units SET PrereqCivic='CIVIC_EXPLORATION' WHERE UnitType='UNIT_PRIVATEER';
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
	('GRAPE_SHOT_REQUIREMENTS',	'PLAYER_IS_ATTACKER_REQUIREMENTS'),
	('SHRAPNEL_REQUIREMENTS', 'PLAYER_IS_ATTACKER_REQUIREMENTS');

-- 09/03/24 Buff military engineers +1 charge
UPDATE Units SET BuildCharges=3 WHERE UnitType='UNIT_MILITARY_ENGINEER';

-- Melee changes
UPDATE Units SET Combat=46, PrereqTech='TECH_MILITARY_TACTICS' WHERE UnitType='UNIT_MAN_AT_ARMS';
UPDATE Units SET Combat=36 WHERE UnitType='UNIT_SWORDSMAN';
-- Melee vs Anticav +10 instead of +5
UPDATE ModifierArguments SET Value='10' WHERE ModifierId='ANTI_SPEAR' AND Name='Amount';
-- Anticav promote to +10
UPDATE ModifierArguments SET Value='10' WHERE ModifierId='THRUST_BONUS_VS_MELEE' AND Name='Amount';

-- Jack the Ripper proposal (31/12/2020) to boost Naval Movement
-- Base is 3, Resource cost / Maintenance is 1 in GS
UPDATE Units SET BaseMoves=4 WHERE UnitType='UNIT_SUBMARINE';
-- 2026-12-15 德国 U 型潜水艇基础移速再 +1（4 → 5，比同代潜艇的 4 快一格）
UPDATE Units SET BaseMoves=5 WHERE UnitType='UNIT_GERMAN_UBOAT';
-- Base is 4
UPDATE Units SET BaseMoves=6 WHERE UnitType='UNIT_DESTROYER';
-- Base is 3
UPDATE Units SET BaseMoves=5 WHERE UnitType='UNIT_AIRCRAFT_CARRIER';


-- Missile Cruiser range from 3 to 4
UPDATE Units SET Range=4 WHERE UnitType='UNIT_MISSILE_CRUISER';

-- 31/07/2021 Late Game Unit rework
-- 2025/12/08 at_crew and modern at +1 movement
UPDATE Units SET Combat=80, BaseMoves=3 WHERE UnitType='UNIT_AT_CREW';
UPDATE Units SET Combat=80, BaseMoves=3 WHERE UnitType='UNIT_INFANTRY';
UPDATE Units SET Combat=65, RangedCombat=75 WHERE UnitType='UNIT_BATTLESHIP';
-- 03/10/22: movement from 6 to 5
UPDATE Units SET BaseMoves=5 WHERE UnitType='UNIT_HELICOPTER';
-- 20/12/23 movement from 2 to 3 machine gun
UPDATE Units SET BaseMoves=3 WHERE UnitType='UNIT_MACHINE_GUN';

-- 02/07/24 UNIT_AIRCRAFT_CARRIER CS to 80 from 70
UPDATE Units SET Combat=80 WHERE UnitType='UNIT_AIRCRAFT_CARRIER';
UPDATE Units SET Combat=90 WHERE UnitType='UNIT_DESTROYER';
-- UPDATE Units SET Combat=75 WHERE UnitType='UNIT_ROCKET_ARTILLERY';
UPDATE Units SET Combat=90 WHERE UnitType='UNIT_MECHANIZED_INFANTRY';
-- 2026/09/10 核潜艇远程 95 → 90
UPDATE Units SET Combat=85, RangedCombat=90 WHERE UnitType='UNIT_NUCLEAR_SUBMARINE';
-- 2026/09/10 导弹巡洋舰近战 75 → 80（远程保持 90；本行原为注释掉的历史提案 Combat=80/RangedCombat=95，现只取近战部分）
UPDATE Units SET Combat=80 WHERE UnitType='UNIT_MISSILE_CRUISER';
UPDATE Units SET Combat=140, AntiAirCombat=120 WHERE UnitType='UNIT_GIANT_DEATH_ROBOT';
UPDATE ModifierArguments SET Value='20' WHERE ModifierId='GDR_AA_DEFENSE' AND Name='Amount';

-- 29/03/25 GDR can't be gold bought
-- 08/04/25 Reverted
-- UPDATE Units SET PurchaseYield=NULL WHERE UnitType='UNIT_GIANT_DEATH_ROBOT';


-- === RECON UNITS ===--
-- 1 sight after ranger
UPDATE Units SET BaseSightRange=3 WHERE UnitType IN ('UNIT_RANGER', 'UNIT_SPEC_OPS');
-- Upgrade ReconUnit strengh
-- 08/04/25 +5 melee
UPDATE Units SET Combat=30, RangedCombat=35 WHERE UnitType='UNIT_SKIRMISHER'; -- +5/+5
UPDATE Units SET Combat=60, RangedCombat=65 WHERE UnitType='UNIT_RANGER'; -- +10/+5
UPDATE Units SET Combat=70, RangedCombat=75 WHERE UnitType='UNIT_SPEC_OPS'; -- +10/+10
-- Reduce Ambush Strength to 15 (from 20)
UPDATE ModifierArguments SET Value='15' WHERE ModifierId='AMBUSH_INCREASED_COMBAT_STRENGTH';
-- Merge SpyGlass and Sentry promotion
UPDATE UnitPromotionModifiers SET UnitPromotionType='PROMOTION_SENTRY' WHERE ModifierId='SPYGLASS_BONUS_SIGHT';
-- Create new Promotion : Endurance, +2 PM
INSERT INTO Modifiers(ModifierId, ModifierType) VALUES
    ('BBG_PROMOTION_ENDURANCE', 'MODIFIER_PLAYER_UNIT_ADJUST_MOVEMENT');
INSERT INTO ModifierArguments(ModifierId, Name, Value) VALUES
    ('BBG_PROMOTION_ENDURANCE', 'Amount', '2');
INSERT INTO UnitPromotionModifiers(UnitPromotionType, ModifierId) VALUES
    ('PROMOTION_SPYGLASS', 'BBG_PROMOTION_ENDURANCE');

-- 2026/04/23: sepc ops gets L1, R1 and L2
INSERT INTO Tags (Tag, Vocabulary) VALUES ('CLASS_CCB_SPEC_OPS', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_ABILITY_SPEC_OPS_L1', 'KIND_ABILITY'),
    ('BBG_ABILITY_SPEC_OPS_R1', 'KIND_ABILITY'),
    ('BBG_ABILITY_SPEC_OPS_L2', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES 
    ('UNIT_SPEC_OPS', 'CLASS_CCB_SPEC_OPS'),
    ('BBG_ABILITY_SPEC_OPS_L1', 'CLASS_CCB_SPEC_OPS'),
    ('BBG_ABILITY_SPEC_OPS_R1', 'CLASS_CCB_SPEC_OPS'),
    ('BBG_ABILITY_SPEC_OPS_L2', 'CLASS_CCB_SPEC_OPS');
INSERT INTO UnitAbilities(UnitAbilityType, Name, Description, Inactive) VALUES
    ('BBG_ABILITY_SPEC_OPS_L1', 'LOC_BBG_ABILITY_SPEC_OPS_L1_NAME', 'LOC_BBG_ABILITY_SPEC_OPS_L1_DESC', 0),
    ('BBG_ABILITY_SPEC_OPS_R1', 'LOC_BBG_ABILITY_SPEC_OPS_R1_NAME', 'LOC_BBG_ABILITY_SPEC_OPS_R1_DESC', 0),
    ('BBG_ABILITY_SPEC_OPS_L2', 'LOC_BBG_ABILITY_SPEC_OPS_L2_NAME', 'LOC_BBG_ABILITY_SPEC_OPS_L2_DESC', 0);
INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_SPEC_OPS_L1', 'RANGER_IGNORE_FOREST_MOVEMENT_PENALTY'),
    ('BBG_ABILITY_SPEC_OPS_R1', 'ALPINE_IGNORE_HILLS_MOVEMENT_PENALTY'),
    ('BBG_ABILITY_SPEC_OPS_L2', 'SENTRY_SEE_THROUGH_FEATURES');

-- 05/09/2021: Ranged unit don't get support bonus
INSERT INTO Types(Type, Kind) VALUES
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'KIND_ABILITY');
INSERT INTO TypeTags(Type, Tag) VALUES
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'CLASS_NAVAL_RAIDER'),
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'CLASS_NAVAL_RANGED'),
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'CLASS_RANGED'),
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'CLASS_RANGED_CAVALRY'),
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'CLASS_SIEGE');

INSERT INTO UnitAbilities(UnitAbilityType, Name, Description) VALUES
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'LOC_BBG_ABILITY_NO_SUPPORT_BONUS_NAME', 'LOC_BBG_ABILITY_NO_SUPPORT_BONUS_DESC');
INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'BBG_NO_SUPPORT_BONUS_MODIFIER');
INSERT INTO Modifiers(ModifierId, ModifierType) VALUES
    ('BBG_NO_SUPPORT_BONUS_MODIFIER', 'MODIFIER_PLAYER_UNIT_ADJUST_SUPPORT_BONUS_MODIFIER');
INSERT INTO ModifierArguments(ModifierId, Name, Value) VALUES
    ('BBG_NO_SUPPORT_BONUS_MODIFIER', 'Percent', '-100');

-- 2026/07/12: 远程单位驻军升级：修改为占据堡垒或区域提供 +7 战斗力（而不是 +10）
UPDATE ModifierArguments SET Value='7' WHERE ModifierId='GARRISON_BONUS_DISTRICTS' AND Name='Amount';

-- Battlecry description is Missleading, in base it works on mele/anticav and ranged.
-- BBG5.0 Changes it to work on Monks as well, here I also let the promo work on recon.
-- So than it works on all land non-cavalary units
-- Monks: Affected by Battlecry
INSERT INTO Requirements(RequirementId, RequirementType) VALUES
    ('BBG_OPPONENT_IS_RECON','REQUIREMENT_OPPONENT_UNIT_PROMOTION_CLASS_MATCHES'),
    ('BBG_OPPONENT_IS_NIHANG', 'REQUIREMENT_OPPONENT_UNIT_PROMOTION_CLASS_MATCHES');

INSERT INTO RequirementArguments(RequirementId, Name, Value) VALUES
    ('BBG_OPPONENT_IS_RECON','UnitPromotionClass','PROMOTION_CLASS_RECON'),
    ('BBG_OPPONENT_IS_NIHANG','UnitPromotionClass','PROMOTION_CLASS_NIHANG');

INSERT INTO RequirementSetRequirements(RequirementSetId, RequirementId) VALUES 
    ('BATTLECRY_OPPONENT_REQUIREMENTS', 'BBG_OPPONENT_IS_RECON'),
    ('BATTLECRY_OPPONENT_REQUIREMENTS', 'BBG_OPPONENT_IS_NIHANG');

-- 16/12/23 Mobile SAM buff 110 anti air
-- 29/03/25 5 movement (from 3)
-- 30/06/25 SAM 125 anti air (stop all nukes)
-- 2026/10/16 用户需求：解锁制导系统时只有 105 防空；完成「激光」后再 +20 = 125
--   （+20 那一段见 sql/Base/CCB_MobileSam.sql，不要把这里改回去）
UPDATE Units SET AntiAirCombat=105, BaseMoves=5 WHERE UnitType='UNIT_MOBILE_SAM';

-- 2026/08/07 战舰防空降低至 85（从90）
UPDATE Units SET AntiAirCombat=85 WHERE UnitType='UNIT_BATTLESHIP';

-- 16/12/22 Obsolescence
-- 15/10/23 Added Varus
-- 30/03/25 Units are now obsolete when the next tech is unlocked 05/04/25 reverted
-- 2026/07/12 抗骑兵及其UU不再过时；野战加农炮不再过时
UPDATE Units SET MandatoryObsoleteTech=NULL WHERE UnitType='UNIT_FIELD_CANNON';
UPDATE Units SET MandatoryObsoleteTech=NULL WHERE UnitType IN ('UNIT_SPEARMAN', 'UNIT_GREEK_HOPLITE', 'UNIT_PIKEMAN', 'UNIT_CVS_SWITZERLAND_UU', 'UNIT_ZULU_IMPI', 'UNIT_PIKE_AND_SHOT', 'UNIT_SWEDEN_CAROLEAN');
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_TACTICS' WHERE UnitType='UNIT_WARRIOR';
UPDATE Units SET MandatoryObsoleteTech='TECH_BALLISTICS' WHERE UnitType='UNIT_HEAVY_CHARIOT';
UPDATE Units SET MandatoryObsoleteTech='TECH_GUNPOWDER' WHERE UnitType='UNIT_SWORDSMAN';
UPDATE Units SET MandatoryObsoleteTech='TECH_GUNPOWDER' WHERE UnitType='UNIT_ROMAN_LEGION';
UPDATE Units SET MandatoryObsoleteTech='TECH_GUNPOWDER' WHERE UnitType='UNIT_KONGO_SHIELD_BEARER';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_SCIENCE' WHERE UnitType='UNIT_JAPANESE_SAMURAI';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_SCIENCE' WHERE UnitType='UNIT_NORWEGIAN_BERSERKER';
UPDATE Units SET MandatoryObsoleteTech='TECH_COMBUSTION' WHERE UnitType='UNIT_KNIGHT';
UPDATE Units SET MandatoryObsoleteTech='TECH_COMBUSTION' WHERE UnitType='UNIT_ARABIAN_MAMLUK';
UPDATE Units SET MandatoryObsoleteTech='TECH_REPLACEABLE_PARTS' WHERE UnitType='UNIT_MUSKETMAN';
UPDATE Units SET MandatoryObsoleteTech='TECH_REPLACEABLE_PARTS' WHERE UnitType='UNIT_SPANISH_CONQUISTADOR';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_SCIENCE' WHERE UnitType='UNIT_MAN_AT_ARMS';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_TACTICS' WHERE UnitType='UNIT_AZTEC_EAGLE_WARRIOR';
UPDATE Units SET MandatoryObsoleteTech='TECH_STEEL' WHERE UnitType='UNIT_KHMER_DOMREY';
UPDATE Units SET MandatoryObsoleteTech='TECH_GUNPOWDER' WHERE UnitType='UNIT_MACEDONIAN_HYPASPIST';
UPDATE Units SET MandatoryObsoleteTech='TECH_BALLISTICS' WHERE UnitType='UNIT_INDIAN_VARU';
UPDATE Units SET MandatoryObsoleteTech='TECH_BALLISTICS' WHERE UnitType='UNIT_MACEDONIAN_HETAIROI';
UPDATE Units SET MandatoryObsoleteTech='TECH_GUNPOWDER' WHERE UnitType='UNIT_PERSIAN_IMMORTAL';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_SCIENCE' WHERE UnitType='UNIT_GEORGIAN_KHEVSURETI';
UPDATE Units SET MandatoryObsoleteTech='TECH_COMBUSTION' WHERE UnitType='UNIT_MALI_MANDEKALU_CAVALRY';
UPDATE Units SET MandatoryObsoleteTech='TECH_GUNPOWDER' WHERE UnitType='UNIT_MAORI_TOA';
UPDATE Units SET MandatoryObsoleteTech='TECH_REPLACEABLE_PARTS' WHERE UnitType='UNIT_SULEIMAN_JANISSARY';
UPDATE Units SET MandatoryObsoleteTech='TECH_COMBUSTION' WHERE UnitType='UNIT_BYZANTINE_TAGMA';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_TACTICS' WHERE UnitType='UNIT_GAUL_GAESATAE';
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_TACTICS' WHERE UnitType='UNIT_BABYLONIAN_SABUM_KIBITTUM';


--5.2.5 Musketman/Line infantry buff
UPDATE Units SET Cost=220 WHERE UnitType='UNIT_MUSKETMAN';
UPDATE Units SET Cost=330 WHERE UnitType='UNIT_LINE_INFANTRY';

--08/06/23 Pikemen cost from 180 to 200
UPDATE Units SET Cost=200 WHERE UnitType='UNIT_PIKEMAN';
--08/06/23 Pike & Shot cost from 250 to 290
UPDATE Units SET Cost=290 WHERE UnitType='UNIT_PIKE_AND_SHOT';

--18/12/23 Medic to military science + reduction cost
-- 2026/10/14 医疗兵（用户需求）：解锁科技 **军事学**（当天先改到卫生设备、随后用户改回军事学）；造价 300 不变
UPDATE Units SET PrereqTech='TECH_MILITARY_SCIENCE' WHERE UnitType='UNIT_MEDIC';
UPDATE Units SET Cost=300 WHERE UnitType='UNIT_MEDIC';
-- 2026/10/14 补给车队（用户需求）：解锁科技 内燃机 → **联合作战**；造价 450 不变
UPDATE Units SET PrereqTech='TECH_COMBINED_ARMS' WHERE UnitType='UNIT_SUPPLY_CONVOY';
-- 2026/10/14 攻城塔（用户需求）：升级对象 医疗兵 → **观察气球**（医疗兵不再能由攻城塔升级而来）
--   ⚠ `UnitUpgrades` 只有 (Unit, UpgradeUnit) 两列，PK 即这两列 → 直接 UPDATE 该行；攻城锤→攻城塔 那条不动。
UPDATE UnitUpgrades SET UpgradeUnit='UNIT_OBSERVATION_BALLOON' WHERE Unit='UNIT_SIEGE_TOWER';

--19/12/23 Medic gives movement point to melee ranged and anticav
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY', 'CLASS_MEDIC'),
    ('ABILITY_MEDIC_HEAL', 'CLASS_LOGISTIC_MOVEMENT');
DELETE FROM TypeTags WHERE Type='UNIT_SUPPLY_CONVOY' AND Tag='CLASS_MEDIC';

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('BBG_MEDIC_MOVEMENT_MELEE_REQSET', 'REQUIREMENTSET_TEST_ALL'),
    ('BBG_MEDIC_MOVEMENT_RANGED_REQSET', 'REQUIREMENTSET_TEST_ALL'),
    ('BBG_MEDIC_MOVEMENT_ANTICAV_REQSET', 'REQUIREMENTSET_TEST_ALL');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('BBG_MEDIC_MOVEMENT_MELEE_REQSET', 'ADJACENT_UNIT_REQUIREMENT'),
    ('BBG_MEDIC_MOVEMENT_MELEE_REQSET', 'REQUIREMENT_UNIT_IS_MELEE'),
    ('BBG_MEDIC_MOVEMENT_RANGED_REQSET', 'ADJACENT_UNIT_REQUIREMENT'),
    ('BBG_MEDIC_MOVEMENT_RANGED_REQSET', 'REQUIREMENT_UNIT_IS_RANGED'),
    ('BBG_MEDIC_MOVEMENT_ANTICAV_REQSET', 'ADJACENT_UNIT_REQUIREMENT'),
    ('BBG_MEDIC_MOVEMENT_ANTICAV_REQSET', 'REQUIREMENT_UNIT_IS_ANTI_CAV');
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
    ('BBG_MEDIC_MELEE_MOVEMENT', 'MODIFIER_PLAYER_UNITS_ADJUST_MOVEMENT', 'BBG_MEDIC_MOVEMENT_MELEE_REQSET'),
    ('BBG_MEDIC_RANGED_MOVEMENT', 'MODIFIER_PLAYER_UNITS_ADJUST_MOVEMENT', 'BBG_MEDIC_MOVEMENT_RANGED_REQSET'),
    ('BBG_MEDIC_ANTICAV_MOVEMENT', 'MODIFIER_PLAYER_UNITS_ADJUST_MOVEMENT', 'BBG_MEDIC_MOVEMENT_ANTICAV_REQSET');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_MEDIC_MELEE_MOVEMENT', 'Amount', 1),
    ('BBG_MEDIC_RANGED_MOVEMENT', 'Amount', 1),
    ('BBG_MEDIC_ANTICAV_MOVEMENT', 'Amount', 1);

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY', 'LOC_BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY_NAME', 'LOC_BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY_DESC');
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
    ('BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY', 'BBG_MEDIC_MELEE_MOVEMENT'),
    ('BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY', 'BBG_MEDIC_RANGED_MOVEMENT'),
    ('BBG_MEDIC_MOVEMENT_AOE_MELEE_ANTICAV_RANGE_ABILITY', 'BBG_MEDIC_ANTICAV_MOVEMENT');

-- 2025/09/23 medic cannot grants movement bonus to units multiply
UPDATE Modifiers SET SubjectStackLimit=1 WHERE ModifierId IN ('BBG_MEDIC_MELEE_MOVEMENT', 'BBG_MEDIC_RANGED_MOVEMENT', 'BBG_MEDIC_ANTICAV_MOVEMENT');

-- 19/12/23 Ram and tower obsolete at military science
UPDATE Units SET MandatoryObsoleteTech='TECH_MILITARY_SCIENCE' WHERE UnitType IN ('UNIT_BATTERING_RAM', 'UNIT_SIEGE_TOWER');
UPDATE Units SET ObsoleteCivic=NULL WHERE UnitType IN ('UNIT_BATTERING_RAM', 'UNIT_SIEGE_TOWER');


--19/12/23 Naval support only from naval units
INSERT INTO Types(Type, Kind) VALUES
    ('BBG_ABILITY_SUPPORT_NAVAL_MELEE', 'KIND_ABILITY');
INSERT INTO TypeTags(Type, Tag) VALUES
    ('BBG_ABILITY_SUPPORT_NAVAL_MELEE', 'CLASS_NAVAL_MELEE'),
    ('BBG_ABILITY_NO_SUPPORT_BONUS', 'CLASS_NAVAL_MELEE');
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('BBG_UNIT_IS_DEFENDER_IN_MELEE', 'REQUIREMENTSET_TEST_ALL');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('BBG_UNIT_IS_DEFENDER_IN_MELEE', 'PLAYER_IS_DEFENDER_REQUIREMENTS'),
    ('BBG_UNIT_IS_DEFENDER_IN_MELEE', 'MELEE_COMBAT_REQUIREMENTS');
INSERT INTO UnitAbilities(UnitAbilityType, Name, Description) VALUES
    ('BBG_ABILITY_SUPPORT_NAVAL_MELEE', 'LOC_BBG_ABILITY_SUPPORT_NAVAL_MELEE_NAME', 'LOC_BBG_ABILITY_SUPPORT_NAVAL_MELEE_DESC');

INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) SELECT
    'BBG_ABILITY_SUPPORT_NAVAL_MELEE', 'BBG_ABILITY_SUPPORT_NAVAL_MELEE_' || Units.UnitType || '_MODIFIER' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO Modifiers(ModifierId, ModifierType, OwnerRequirementSetId, SubjectRequirementSetId) SELECT
    'BBG_ABILITY_SUPPORT_NAVAL_MELEE_' || Units.UnitType || '_MODIFIER', 'GRANT_STRENGTH_PER_ADJACENT_UNIT_TYPE', 'BBG_' || Units.UnitType || '_IS_ADJACENT_AND_MILITARY_TRADITION_REQSET', 'BBG_UNIT_IS_DEFENDER_IN_MELEE' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO ModifierArguments(ModifierId, Name, Value) SELECT
    'BBG_ABILITY_SUPPORT_NAVAL_MELEE_' || Units.UnitType || '_MODIFIER', 'Amount', 2 FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO ModifierArguments(ModifierId, Name, Value) SELECT
    'BBG_ABILITY_SUPPORT_NAVAL_MELEE_' || Units.UnitType || '_MODIFIER', 'UnitType', Units.UnitType FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO ModifierStrings(ModifierId, Context, Text) SELECT
    'BBG_ABILITY_SUPPORT_NAVAL_MELEE_' || Units.UnitType || '_MODIFIER', 'Preview', '{'||Units.Name||'} : +{CalculatedAmount}' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO Requirements (RequirementId, RequirementType) SELECT
    'BBG_' || Units.UnitType || '_IS_ADJACENT_REQ', 'REQUIREMENT_PLOT_ADJACENT_FRIENDLY_UNIT_TYPE_MATCHES' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO RequirementArguments (RequirementId, Name, Value) SELECT
    'BBG_' || Units.UnitType || '_IS_ADJACENT_REQ', 'UnitType', Units.UnitType FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) SELECT
    'BBG_' || Units.UnitType || '_IS_ADJACENT_AND_MILITARY_TRADITION_REQSET', 'REQUIREMENTSET_TEST_ALL' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) SELECT
    'BBG_' || Units.UnitType || '_IS_ADJACENT_AND_MILITARY_TRADITION_REQSET', 'BBG_' || Units.UnitType || '_IS_ADJACENT_REQ' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) SELECT
    'BBG_' || Units.UnitType || '_IS_ADJACENT_AND_MILITARY_TRADITION_REQSET', 'BBG_UTILS_PLAYER_HAS_CIVIC_MILITARY_TRADITION_REQUIREMENT' FROM Units WHERE FormationClass='FORMATION_CLASS_NAVAL';



-- 02/07/24 Naval first promote (melee and ranged) reduced to +5 from +7 
UPDATE ModifierArguments SET Value=5 WHERE ModifierId='EMBOLON_BONUS_VS_NAVAL';
UPDATE ModifierArguments SET Value=5 WHERE ModifierId='LINE_OF_BATTLE_BONUS_VS_NAVAL';

-- 02/07/24 Recon Units get +1 sight (except scouts/oki)
UPDATE Units SET BaseSightRange=BaseSightRange+1 WHERE PromotionClass='PROMOTION_CLASS_RECON' AND UnitType NOT IN ('UNIT_SCOUT', 'UNIT_CREE_OKIHTCITAW');

-- 30/11/24 Ancient unit gets -5 agaisnt city center
    -- UNIT_WARRIOR
    -- UNIT_AZTEC_EAGLE_WARRIOR
    -- UNIT_GAUL_GAESATAE
    -- UNIT_SCOUT
    -- UNIT_CREE_OKIHTCITAW
    -- UNIT_SUMERIAN_WAR_CART
    -- UNIT_GALLEY
    -- UNIT_NORWEGIAN_LONGSHIP
    -- UNIT_PHOENICIA_BIREME
    -- UNIT_BABYLONIAN_SABUM_KIBITTUM
    -- UNIT_HEAVY_CHARIOT
    -- UNIT_ARCHER
    -- UNIT_EGYPTIAN_CHARIOT_ARCHER
    -- UNIT_NUBIAN_PITATI
    -- UNIT_MAYAN_HULCHE
    -- UU are in corresponding file

INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_MALUS_CITY_CENTER', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('UNIT_WARRIOR', 'CLASS_MALUS_CITY_CENTER'),
    ('UNIT_SCOUT', 'CLASS_MALUS_CITY_CENTER'),
    ('UNIT_GALLEY', 'CLASS_MALUS_CITY_CENTER'),
    ('UNIT_ARCHER', 'CLASS_MALUS_CITY_CENTER'),
    ('UNIT_HEAVY_CHARIOT', 'CLASS_MALUS_CITY_CENTER'),
    ('BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL', 'CLASS_MALUS_CITY_CENTER');

INSERT INTO UnitAbilities(UnitAbilityType, Name, Description) VALUES
    ('BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL', 'LOC_BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL_NAME', 'LOC_BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL_DESC');
INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL', 'BBG_UNITS_MINUS_AGAINST_CITY_BEFORE_CLASSICAL');
INSERT INTO Modifiers (ModifierId, ModifierType, OwnerRequirementSetId, SubjectRequirementSetId) VALUES
    ('BBG_UNITS_MINUS_AGAINST_CITY_BEFORE_CLASSICAL', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 'BBG_PLAYER_IS_NOT_IN_ERA_CLASSICAL_REQSET', 'UNIT_ATTACKING_DISTRICT_REQUIREMENTS');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_UNITS_MINUS_AGAINST_CITY_BEFORE_CLASSICAL', 'Amount', -5);
INSERT INTO ModifierStrings (ModifierId , Context , Text) VALUES
    ('BBG_UNITS_MINUS_AGAINST_CITY_BEFORE_CLASSICAL', 'Preview', 'LOC_BBG_ABILITY_UNITS_MALUS_AGAINST_CITY_BEFORE_CLASSICAL_DESC');


-- 03/03/25 Modern Armor : Gets +1 movement.  
UPDATE Units SET BaseMoves=5 WHERE UnitType='UNIT_MODERN_ARMOR';
-- 2025/9/14 Modern Armor : Cost 680 -> 700.
UPDATE Units SET Cost=700 WHERE UnitType='UNIT_MODERN_ARMOR';
-- +5 when defending inside friendly territory and +5 when attacking outside of friendly territory
INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('BBG_UNIT_IS_DEFENDER_IN_FRIENDLY_REQSET', 'REQUIREMENTSET_TEST_ALL'),
    ('BBG_UNIT_IS_ATTACKER_NOT_IN_FRIENDLY_REQSET', 'REQUIREMENTSET_TEST_ALL');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('BBG_UNIT_IS_DEFENDER_IN_FRIENDLY_REQSET', 'PLAYER_IS_DEFENDER_REQUIREMENTS'),
    ('BBG_UNIT_IS_DEFENDER_IN_FRIENDLY_REQSET', 'IS_FRIENDLY_TERRITORY_REQUIREMENT'),
    ('BBG_UNIT_IS_ATTACKER_NOT_IN_FRIENDLY_REQSET', 'PLAYER_IS_ATTACKER_REQUIREMENTS'),
    ('BBG_UNIT_IS_ATTACKER_NOT_IN_FRIENDLY_REQSET', 'REQUIRES_UNIT_NOT_IN_OWNER_TERRITORY');

-- Mandatory if the player doesn't have Australian DLC
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType, Inverse) VALUES
    ('REQUIRES_UNIT_NOT_IN_OWNER_TERRITORY', 'REQUIREMENT_UNIT_IN_OWNER_TERRITORY', 1);

INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_MODERN_ARMOR', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY', 'KIND_ABILITY'),
    ('BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('UNIT_MODERN_ARMOR', 'CLASS_MODERN_ARMOR'),
    ('BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY', 'CLASS_MODERN_ARMOR'),
    ('BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY', 'CLASS_MODERN_ARMOR');
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY', 'LOC_BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY_NAME', 'LOC_BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY_DESC'),
    ('BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY', 'LOC_BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY_NAME', 'LOC_BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY_DESC');
INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY', 'BBG_STRENGTH_DEFENDING_FRIENDLY'),
    ('BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY', 'BBG_STRENGTH_ATTACKING_UNFRIENDLY');
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
    ('BBG_STRENGTH_DEFENDING_FRIENDLY', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 'BBG_UNIT_IS_DEFENDER_IN_FRIENDLY_REQSET'),
    ('BBG_STRENGTH_ATTACKING_UNFRIENDLY', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 'BBG_UNIT_IS_ATTACKER_NOT_IN_FRIENDLY_REQSET');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_STRENGTH_DEFENDING_FRIENDLY', 'Amount', 5),
    ('BBG_STRENGTH_ATTACKING_UNFRIENDLY', 'Amount', 5);
INSERT INTO ModifierStrings (ModifierId , Context , Text) VALUES
    ('BBG_STRENGTH_DEFENDING_FRIENDLY', 'Preview', 'LOC_BBG_ABILITY_STRENGTH_DEFENDING_FRIENDLY_DESC'),
    ('BBG_STRENGTH_ATTACKING_UNFRIENDLY', 'Preview', 'LOC_BBG_ABILITY_STRENGTH_ATTACKING_UNFRIENDLY_DESC');

-- 03/03/25 UNIT_MECHANIZED_INFANTRY 5 mov and ignores zoc
-- 2025/12/09 mechanized infantry: basemove nerf to 4; unlock with tech lases; +5 strength when adj to tank or modern armor
UPDATE Units SET BaseMoves=4, PrereqTech='TECH_LASERS' WHERE UnitType='UNIT_MECHANIZED_INFANTRY';
INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_MECHANIZED_INFANTRY', 'ABILITY_CLASS');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('UNIT_MECHANIZED_INFANTRY', 'CLASS_MECHANIZED_INFANTRY'),
    ('ABILITY_IGNORE_ZOC', 'CLASS_MECHANIZED_INFANTRY');

INSERT INTO Types (Type, Kind) VALUES
    ('CCB_ABL_MI_BONUS_ADJ_TO_TANKS', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('CCB_ABL_MI_BONUS_ADJ_TO_TANKS', 'CLASS_MECHANIZED_INFANTRY');
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('CCB_ABL_MI_BONUS_ADJ_TO_TANKS', 'LOC_CCB_ABL_MI_BONUS_ADJ_TO_TANKS_NAME', 'LOC_CCB_ABL_MI_BONUS_ADJ_TO_TANKS_DESC');
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES 
('CCB_ABL_MI_BONUS_ADJ_TO_TANKS', 'CCB_MI_BONUS_ADJ_TO_TANKS_MOD');
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, NewOnly, OwnerRequirementSetId, SubjectRequirementSetId) VALUES 
('CCB_MI_BONUS_ADJ_TO_TANKS_MOD', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 0, 0, 0, NULL, 'REQSET_CCB_UNIT_ADJ_TO_TANKS');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES 
('CCB_MI_BONUS_ADJ_TO_TANKS_MOD', 'Amount', '5');
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
('CCB_MI_BONUS_ADJ_TO_TANKS_MOD', 'Preview', 'LOC_CCB_ABL_MI_BONUS_ADJ_TO_TANKS_DESC');

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES 
('REQSET_CCB_UNIT_ADJ_TO_TANKS', 'REQUIREMENTSET_TEST_ANY');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES 
('REQSET_CCB_UNIT_ADJ_TO_TANKS', 'REQ_CCB_UNIT_ADJ_TO_TANK'), 
('REQSET_CCB_UNIT_ADJ_TO_TANKS', 'REQ_CCB_UNIT_ADJ_TO_MODERN_ARMOR');

INSERT INTO Requirements (RequirementId, RequirementType) VALUES 
('REQ_CCB_UNIT_ADJ_TO_TANK', 'REQUIREMENT_PLOT_ADJACENT_UNIT_TYPE_MATCHES'), 
('REQ_CCB_UNIT_ADJ_TO_MODERN_ARMOR', 'REQUIREMENT_PLOT_ADJACENT_UNIT_TYPE_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES 
('REQ_CCB_UNIT_ADJ_TO_TANK', 'MaxRange', '1'), 
('REQ_CCB_UNIT_ADJ_TO_TANK', 'MinRange', '0'), 
('REQ_CCB_UNIT_ADJ_TO_TANK', 'UnitType', 'UNIT_TANK'), 
('REQ_CCB_UNIT_ADJ_TO_MODERN_ARMOR', 'MaxRange', '1'), 
('REQ_CCB_UNIT_ADJ_TO_MODERN_ARMOR', 'MinRange', '0'), 
('REQ_CCB_UNIT_ADJ_TO_MODERN_ARMOR', 'UnitType', 'UNIT_MODERN_ARMOR');

-- 03/03/25 Aircraft carrier +25 def against planes when next to aa unit
INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_HAS_ANTI_AIR', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) SELECT
    UnitType, 'CLASS_HAS_ANTI_AIR' FROM Units WHERE FormationClass='FORMATION_CLASS_AIR' OR AntiAirCombat IS NOT 0;
INSERT INTO TypeTags (Type, Tag) VALUES
    ('BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR', 'CLASS_NAVAL_CARRIER');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR', 'LOC_BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR_NAME', 'LOC_BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR_DESC');
INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR', 'BBG_STRENGTH_NEXT_TO_ANTI_AIR');
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
    ('BBG_STRENGTH_NEXT_TO_ANTI_AIR', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 'BBG_UNIT_IS_DEFENDER_AGAINST_PLANES_NEXT_TO_ANTI_AIR_REQSET');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_STRENGTH_NEXT_TO_ANTI_AIR', 'Amount', 25);
INSERT INTO ModifierStrings (ModifierId , Context , Text) VALUES
    ('BBG_STRENGTH_NEXT_TO_ANTI_AIR', 'Preview', 'LOC_BBG_ABILITY_STRENGTH_NEXT_TO_ANTI_AIR_DESC');

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType) VALUES
    ('BBG_UNIT_IS_DEFENDER_AGAINST_PLANES_NEXT_TO_ANTI_AIR_REQSET', 'REQUIREMENTSET_TEST_ALL');
INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId) VALUES
    ('BBG_UNIT_IS_DEFENDER_AGAINST_PLANES_NEXT_TO_ANTI_AIR_REQSET', 'PLAYER_IS_DEFENDER_REQUIREMENTS'),
    ('BBG_UNIT_IS_DEFENDER_AGAINST_PLANES_NEXT_TO_ANTI_AIR_REQSET', 'OPPONENT_IS_AIR_UNIT_REQUIREMENTS'),
    ('BBG_UNIT_IS_DEFENDER_AGAINST_PLANES_NEXT_TO_ANTI_AIR_REQSET', 'BBG_ADJACENT_UNIT_HAS_ANTI_AIR');
INSERT INTO Requirements (RequirementId, RequirementType) VALUES
    ('BBG_ADJACENT_UNIT_HAS_ANTI_AIR', 'REQUIREMENT_PLOT_ADJACENT_FRIENDLY_UNIT_TAG_MATCHES');
INSERT INTO RequirementArguments (RequirementId, Name, Value) VALUES
    ('BBG_ADJACENT_UNIT_HAS_ANTI_AIR', 'Tag', 'CLASS_HAS_ANTI_AIR');



-- 30/06/25 Artillery & Rocket Artillery : +5 combat strength against city center.
INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_ARTILLERY', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('UNIT_ARTILLERY', 'CLASS_ARTILLERY'),
    ('UNIT_ROCKET_ARTILLERY', 'CLASS_ARTILLERY'),
    ('BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS', 'CLASS_ARTILLERY');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS', 'LOC_BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS_NAME', 'LOC_BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS_DESC');
INSERT INTO UnitAbilityModifiers(UnitAbilityType, ModifierId) VALUES
    ('BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS', 'BBG_ARTILLERY_DEFENSIBLE_DISTRICTS');
INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId) VALUES
    ('BBG_ARTILLERY_DEFENSIBLE_DISTRICTS', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH', 'UNIT_ATTACKING_DISTRICT_REQUIREMENTS');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
    ('BBG_ARTILLERY_DEFENSIBLE_DISTRICTS', 'Amount', 5);
INSERT INTO ModifierStrings (ModifierId, Context , Text) VALUES
    ('BBG_ARTILLERY_DEFENSIBLE_DISTRICTS', 'Preview', 'LOC_BBG_ABILITY_ARTILLERY_DEFENSIBLE_DISTRICTS_DESC');

-- 2026/08/07 火箭炮（调整）  前置到“火箭研究”解锁（原：制导系统），变为原子能单位，基础力：65,90（原：70,100），3射程，3移速，生产力：600锤（原：680）。完成制导系统后，基础力+5提升为70,95。
-- 2026/10/14 火箭炮（二次调整 · 用户需求）：解锁科技改为“制导系统”，基础力 65 → 70（把原来“完成制导系统后 +5”并入基础值），
--   并删除「完成制导系统后 +5 战斗力」的整条能力链路（Tags/TypeTags/UnitAbilities/UnitAbilityModifiers/Modifiers/ModifierArguments/ModifierStrings）
--   与对应文本（lang 里的 LOC_ABILITY_CCB_ROCKET_ARTILLERY_STRENGTH_LATE_*）。
--   ⚠ 数据库每次全量重建（见排坑实录 §1.4），删掉 INSERT 即等于删除该数据，无需写 DELETE。
UPDATE Units SET Combat=70, Bombard=90, Cost=600, PrereqTech='TECH_GUIDANCE_SYSTEMS', Maintenance=7 WHERE UnitType='UNIT_ROCKET_ARTILLERY';

-- 2026/10/14 无人机（用户需求）：基础移速 3 → 4；新增词条「该单位移动时无视地形影响」
--   链路照原版直升机：ABILITY_IGNORE_TERRAIN_COST → UnitAbilityModifiers → MOD_IGNORE_TERRAIN_COST
--   （MODIFIER_PLAYER_UNIT_ADJUST_IGNORE_TERRAIN_COST，参数 Ignore=1 / Type=ALL）。
--   ⚠ 复用原版修正器 MOD_IGNORE_TERRAIN_COST，但**不写 ModifierStrings**：那是按 ModifierId 唯一的，
--     再插一行会与直升机的预览文案冲突（(ModifierId, Context) 主键），且语义相同无需改。
--   ⚠ 用独立标签 CLASS_CCB_DRONE 而不是把它塞进 CLASS_HELICOPTER：后者会连带授予直升机的
--     远程防护 / 无视渡河消耗等能力。本标签只挂 UNIT_DRONE（原版 CLASS_DRONE 还被一个能力共用，故不复用）。
UPDATE Units SET BaseMoves=4 WHERE UnitType='UNIT_DRONE';

INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_CCB_DRONE', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('ABILITY_CCB_DRONE_IGNORE_TERRAIN_COST', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('UNIT_DRONE', 'CLASS_CCB_DRONE'),
    ('ABILITY_CCB_DRONE_IGNORE_TERRAIN_COST', 'CLASS_CCB_DRONE');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('ABILITY_CCB_DRONE_IGNORE_TERRAIN_COST', 'LOC_ABILITY_CCB_DRONE_IGNORE_TERRAIN_COST_NAME', 'LOC_ABILITY_CCB_DRONE_IGNORE_TERRAIN_COST_DESC');
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
    ('ABILITY_CCB_DRONE_IGNORE_TERRAIN_COST', 'MOD_IGNORE_TERRAIN_COST');

-- 2026/08/07 现代反坦克组（调整）  前置到“合成材料”解锁（原：复合材料），变为原子能单位，基础力：86（原：90），3移速，520锤（原：580锤）
UPDATE Units SET Combat=86, BaseMoves=3, Cost=520, PrereqTech='TECH_SYNTHETIC_MATERIALS', Maintenance=7 WHERE UnitType='UNIT_MODERN_AT';

-- 2026/08/07 机枪（调整）  基础造价上调至570锤（原540锤）（5%↑），3移速（不变）。完成制导系统后，攻击距离+1。
UPDATE Units SET Cost=570 WHERE UnitType='UNIT_MACHINE_GUN';

INSERT INTO Tags (Tag, Vocabulary) VALUES
    ('CLASS_MACHINE_GUN', 'ABILITY_CLASS');
INSERT INTO Types (Type, Kind) VALUES
    ('ABILITY_CCB_MACHINE_GUN_RANGE_LATE', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
    ('UNIT_MACHINE_GUN', 'CLASS_MACHINE_GUN'),
    ('ABILITY_CCB_MACHINE_GUN_RANGE_LATE', 'CLASS_MACHINE_GUN');

INSERT INTO UnitAbilities (UnitAbilityType, Name, Description) VALUES
    ('ABILITY_CCB_MACHINE_GUN_RANGE_LATE', 'LOC_ABILITY_CCB_MACHINE_GUN_RANGE_LATE_NAME', 'LOC_ABILITY_CCB_MACHINE_GUN_RANGE_LATE_DESC');
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES 
('ABILITY_CCB_MACHINE_GUN_RANGE_LATE', 'CCB_MACHINE_GUN_RANGE_LATE');
INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, NewOnly, OwnerRequirementSetId, SubjectRequirementSetId) VALUES 
('CCB_MACHINE_GUN_RANGE_LATE', 'MODIFIER_UNIT_ADJUST_ATTACK_RANGE', 0, 0, 0, 'BBG_UTILS_PLAYER_HAS_TECH_GUIDANCE_SYSTEMS', NULL);
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES 
('CCB_MACHINE_GUN_RANGE_LATE', 'Amount', '1');

--=======================================================================
--******                        Spy                                ******
--=======================================================================
--Creating Spy Capacity Modifier (lua attaches it)
INSERT INTO Modifiers(ModifierId, ModifierType) VALUES
    ('MODIFIER_CAPTURED_ADD_SPY_CAPACITY_BBG', 'MODIFIER_PLAYER_GRANT_SPY');
INSERT INTO ModifierArguments(ModifierId, Name, Value) VALUES
    ('MODIFIER_CAPTURED_ADD_SPY_CAPACITY_BBG', 'Amount', '1');

-- 15/12/24 spy progression cost change (based on the % of techs/civics)
UPDATE Units SET CostProgressionModel='COST_PROGRESSION_GAME_PROGRESS', CostProgressionParam1=500, Cost=120 WHERE UnitType='UNIT_SPY';

-- 15/12/24 Spy can stack so Wu can faith buy spies when there is one opponent in they city 
UPDATE Units SET Stackable=1 WHERE UnitType='UNIT_SPY';

--=======================================================================
--******                       Other                               ******
--=======================================================================
-- naturist and archaeologist may transport between cities
INSERT OR IGNORE INTO TypeProperties (Type, Name, Value) VALUES
    ('UNIT_NATURALIST', 'CAN_TELEPORT_TO_CITY', 1),
    ('UNIT_ARCHAEOLOGIST', 'CAN_TELEPORT_TO_CITY', 1);