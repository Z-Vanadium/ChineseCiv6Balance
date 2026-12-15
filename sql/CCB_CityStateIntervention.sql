--==============================================================================================
-- CCB 1.9：城邦外交干预（S2）—— 数据层
-- 2026-12-16 用户需求：宗主国可在城邦详情页干预城邦（巩固防线 / 发展区域 / 组建军队）。
-- 本文件只提供两个「运行期由 Lua 挂到玩家身上」的修正器：
--
--   ① CCB_MOD_CS_FAVOR_COST   —— 扣外交支持（用户定稿：一次 1 点；后续会加大成本）
--      ModifierType = MODIFIER_PLAYER_ADD_FAVOR（COLLECTION_OWNER + EFFECT_ADD_PLAYER_FAVOR）
--      原版同类修正器（如 CIVIC_GRANT_FAVOR）就只带一个参数 Amount，这里取 -1 表示扣 1。
--      用法：pPlayer:AttachModifierByID('CCB_MOD_CS_FAVOR_COST')  ← 一次干预挂一次
--
--   ② CCB_MOD_CS_URBAN_DEFENSES —— 「钢铁城墙」：完全是照抄科技 STEEL 给的城市防御
--      游戏实时库原文：
--        TechnologyModifiers: TECH_STEEL → STEEL_UNLOCK_URBAN_DEFENSES
--        Modifiers:           ModifierType = MODIFIER_PLAYER_GRANT_CITIES_URBAN_DEFENSES
--        DynamicModifiers:    COLLECTION_OWNER + EFFECT_ADJUST_CITIES_HAS_URBAN_DEFENSES
--        ModifierArguments:   DefenseValue = 300
--      ⇒ 用户 2026-12-16 更正：「钢铁城墙」不是新建筑，就是完成钢铁后给的城市防御。
--        所以宗主国研究出钢铁、且城邦已有文艺复兴城墙（BUILDING_STAR_FORT）时，
--        直接把这个修正器挂到**城邦玩家**身上即可。
--==============================================================================================

INSERT OR REPLACE INTO Modifiers (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable, OwnerRequirementSetId, SubjectRequirementSetId)
VALUES ('CCB_MOD_CS_FAVOR_COST', 'MODIFIER_PLAYER_ADD_FAVOR', 1, 0, 0, 0, NULL, NULL);

INSERT OR REPLACE INTO ModifierArguments (ModifierId, Name, Value)
VALUES ('CCB_MOD_CS_FAVOR_COST', 'Amount', '-1');

INSERT OR REPLACE INTO Modifiers (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable, OwnerRequirementSetId, SubjectRequirementSetId)
VALUES ('CCB_MOD_CS_URBAN_DEFENSES', 'MODIFIER_PLAYER_GRANT_CITIES_URBAN_DEFENSES', 0, 0, 0, 0, NULL, NULL);

INSERT OR REPLACE INTO ModifierArguments (ModifierId, Name, Value)
VALUES ('CCB_MOD_CS_URBAN_DEFENSES', 'DefenseValue', '300');
