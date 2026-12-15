--==============================================================================================
-- CCB 1.9：城邦外交干预（S2 / S3）—— 数据层
-- 2026-12-16 用户需求：宗主国可在城邦详情页干预城邦（巩固防线 / 发展区域 / 组建军队）。
--
--   ① CCB_MOD_CS_URBAN_DEFENSES —— 「钢铁城墙」：完全是照抄科技 STEEL 给的城市防御
--      游戏实时库原文：
--        TechnologyModifiers: TECH_STEEL → STEEL_UNLOCK_URBAN_DEFENSES
--        Modifiers:           ModifierType = MODIFIER_PLAYER_GRANT_CITIES_URBAN_DEFENSES
--        DynamicModifiers:    COLLECTION_OWNER + EFFECT_ADJUST_CITIES_HAS_URBAN_DEFENSES
--        ModifierArguments:   DefenseValue = 300
--      ⇒ 用户 2026-12-16 更正：「钢铁城墙」不是新建筑，就是完成钢铁后给的城市防御。
--        所以宗主国研究出钢铁、且城邦已有文艺复兴城墙（BUILDING_STAR_FORT）时，
--        直接把这个修正器挂到**城邦玩家**身上即可。
--
--   ② CCB_MOD_CS_FAVOR_COST   —— **保留作兜底**（S3 起主用 ChangeFavor，见下）
--      研发自 knowledge\城邦任务协商 的研究结论：
--        gameplay 侧其实有直接的 `pPlayer:GetDiplomacy():ChangeFavor(-N)`（NegotiableCityStateQuests_Script.lua 就在用）
--      ⇒ Lua 现在优先用 ChangeFavor 扣外交支持；只有它不可用时才回落到本修正器（Amount=-1）。
--
--   ③ GlobalParameters —— 可调数值（仿 knowledge\城邦任务协商 的 CQR_* 做法）
--      Lua 里直接 `GlobalParameters.CCB_CS_FAVOR_COST` 读；以后要调成本/冷却/额度只改这里的数字。
--==============================================================================================

INSERT OR REPLACE INTO Modifiers (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable, OwnerRequirementSetId, SubjectRequirementSetId)
VALUES ('CCB_MOD_CS_FAVOR_COST', 'MODIFIER_PLAYER_ADD_FAVOR', 1, 0, 0, 0, NULL, NULL);

INSERT OR REPLACE INTO ModifierArguments (ModifierId, Name, Value)
VALUES ('CCB_MOD_CS_FAVOR_COST', 'Amount', '-1');

INSERT OR REPLACE INTO Modifiers (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable, OwnerRequirementSetId, SubjectRequirementSetId)
VALUES ('CCB_MOD_CS_URBAN_DEFENSES', 'MODIFIER_PLAYER_GRANT_CITIES_URBAN_DEFENSES', 0, 0, 0, 0, NULL, NULL);

INSERT OR REPLACE INTO ModifierArguments (ModifierId, Name, Value)
VALUES ('CCB_MOD_CS_URBAN_DEFENSES', 'DefenseValue', '300');

-- 可调数值（用户：外交支持成本后续会加大；冷却 10 回合；发展区域每时代 1 次）
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('CCB_CS_FAVOR_COST',        '1');
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('CCB_CS_WALL_COOLDOWN',     '10');
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('CCB_CS_ARMY_COOLDOWN',     '10');
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('CCB_CS_DISTRICT_PER_ERA',  '1');
-- 城邦缺区域的科技/市政时怎么办：0 = 拒绝并记日志；1 = 照原版 WorldBuilder 的做法补给城邦后重试
-- 用户 2026-12-16 选定 **方案 B（=1）**：宗主国"技术援助"，把该区域缺的那个科技/市政直接补给城邦，
-- 然后立刻重试放置（否则早期城邦常因没研究出青铜器/书写等而完全点不动「发展区域」）。
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('CCB_CS_GRANT_DISTRICT_PREREQ', '1');
