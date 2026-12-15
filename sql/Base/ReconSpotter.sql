-- ============================================================================
-- 2026/12/14 CCB 侦察兵火力引导（最终方案：Lua 驱动）
--
-- 设计口径（用户确认）：
--   · 游骑兵：己方攻城单位处在「已侦查的游骑兵」3 环内 → +2 战斗力
--   · 特种部队：己方攻城单位 / 全部飞机处在「已侦查的特种部队」4 环内 → +3 战斗力
--   · 只对本玩家生效；同种多个不叠加；两者重叠只取最大值（只吃 +3）
--   · 必须在单位面板执行「侦查」动作；执行后本回合结束；单位一移动就失效，需重新执行
--
-- ★ 为什么把光环判定从"声明式需求"改成"Lua 逐单位授予能力"：
--   第一版用 REQUIREMENT_PLOT_ADJACENT_FRIENDLY_UNIT_TAG_MATCHES 去认
--   TypeTags(ABILITY_CCB_SPOTTER_ACTIVE_3, CLASS_CCB_SPOTTER_3) 这个**运行时授予的能力标签**，
--   实测无效（按钮与命令都通了，但没有加成）。
--   两个可疑点都没法靠数据层证实：① 引擎判定"附近单位 tag"时可能只认单位类型的静态 tag；
--   ② 该 requirement 到底认 MinRange/MaxRange 还是 MinDistance/MaxDistance 也未知。
--   ⇒ 改成 Lua 算距离（Map.GetPlotDistance，gameplay 侧已验证可用）+ 用
--     pUnit:GetAbility():ChangeAbilityCount() 给范围内的单位挂/摘"接收能力"。
--     这两个 API 都已在本工程实测通过（命令回调里就在用）。
--
-- 数据层只剩一件事：两个「接收能力」= 纯 +战斗力修正器；谁在什么时候点亮，由 Lua 用
--   ChangeAbilityCount 控制 count（0 = 不生效，1 = 生效）。
-- ⚠ 这两个能力**必须**用 TypeTags 预挂到单位类别、并标 Inactive：
--   引擎不接受"给单位加一个它原本没有的能力"（实测 countAfter=0），只能"切换已有的"。
--   Inactive 保证默认不生效，否则所有攻城/飞机单位会永久 +2/+3。
-- ============================================================================

-- ── 1. 能力必须先登记进 Types（KIND_ABILITY），否则 UnitAbilities/TypeTags 外键失败、静默失效 ──
INSERT INTO Types (Type, Kind) VALUES
	('ABILITY_CCB_SPOTTER_RECEIVE_2', 'KIND_ABILITY'),
	('ABILITY_CCB_SPOTTER_RECEIVE_3', 'KIND_ABILITY');

-- Inactive = 1：能力"存在但默认不生效"，由 Lua 用 ChangeAbilityCount 点亮（0↔1）
--   ★ 2026-12-14 实测证明这一步不能省：不预挂的话 ChangeAbilityCount 对"单位本来没有的能力"是空操作
--     （日志：[CCB] aura unit=UNIT_BOMBARD ... want=ABILITY_CCB_SPOTTER_RECEIVE_2 countAfter=0）
--   原版同款写法：ABILITY_GREAT_GENERAL_STRENGTH 也是 Inactive="true" + TypeTags 到各战斗类别，
--   再由 MODIFIER_PLAYER_UNITS_GRANT_ABILITY 点亮。
INSERT INTO UnitAbilities (UnitAbilityType, Inactive) VALUES
	('ABILITY_CCB_SPOTTER_RECEIVE_2', 1),
	('ABILITY_CCB_SPOTTER_RECEIVE_3', 1);

-- 预挂类别：R2 只给攻城；R3 给攻城 + 全部飞机
--   （这里只是"允许谁拥有"，真正的开关在 Lua 的 count 0↔1）
INSERT INTO TypeTags (Type, Tag) VALUES
	('ABILITY_CCB_SPOTTER_RECEIVE_2', 'CLASS_SIEGE'),
	('ABILITY_CCB_SPOTTER_RECEIVE_3', 'CLASS_SIEGE'),
	('ABILITY_CCB_SPOTTER_RECEIVE_3', 'CLASS_AIRCRAFT');

-- ── 2. 修正器：通用战斗力（引擎没有「仅攻击」的战斗力修正器，故为攻防通用） ──
-- 不加 SubjectRequirementSetId：谁来享受由 Lua 授予能力决定，能力本身只管加数值
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
	('CCB_MOD_SPOTTER_2', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH'),
	('CCB_MOD_SPOTTER_3', 'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH');

INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
	('CCB_MOD_SPOTTER_2', 'Amount', 2),
	('CCB_MOD_SPOTTER_3', 'Amount', 3);

INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
	('ABILITY_CCB_SPOTTER_RECEIVE_2', 'CCB_MOD_SPOTTER_2'),
	('ABILITY_CCB_SPOTTER_RECEIVE_3', 'CCB_MOD_SPOTTER_3');

-- ── 3. 战斗预览/单位面板上的那一行说明 ──
INSERT INTO ModifierStrings (ModifierId, Context, Text) VALUES
	('CCB_MOD_SPOTTER_2', 'Preview', 'LOC_CCB_MOD_SPOTTER_2_DESC'),
	('CCB_MOD_SPOTTER_3', 'Preview', 'LOC_CCB_MOD_SPOTTER_3_DESC');
