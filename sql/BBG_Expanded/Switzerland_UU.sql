--==============================================================================================
-- 瑞士特色单位 UNIT_CVS_SWITZERLAND_UU —— 职业兼容补丁（修复"不吃兵卡"）
------------------------------------------------------------------------------------------------
-- 【症状】
--   瑞士枪兵（取代 UNIT_PIKEMAN）拿不到反骑兵（ANTI_CAVALRY）该有的：
--     ① 生产兵卡：斯巴达教育 / 封建契约 / 大军团 / 军事优先（各 2 个时代的 +50% 生产）
--     ② 奇观：宙斯像的 +35% 反骑兵生产（CCB 版为 5 个时代各一条）
--     ③ XP2 攻城辅助：攻城槌给予的"可攻击城墙"、攻城塔给予的"绕过城墙"
--
-- 【根因】
--   上述效果全部用 REQUIREMENT / ModifierArgument 里的
--       UnitPromotionClass = PROMOTION_CLASS_ANTI_CAVALRY
--   （攻城辅助用的是 PromotionClass 参数名）来判定单位是否反骑兵。
--   而 CCB 文明拓展里的瑞士 UU 把 PromotionClass 换成了自定义职业
--       PROMOTION_CLASS_CVS_SWITZERLAND_UU（为了走自己的 7 个晋升）
--   → 引擎按"晋升职业"比对时永远匹配不上，判定失败。
--   注：以 TypeTag CLASS_ANTI_CAVALRY 判定的效果（ABILITY_ANTI_CAVALRY 的反骑加成、
--       军营/军械库训练经验、大军加成、寡头/法西斯/共产主义政体加成等）不受影响，
--       因为该 UU 通过 `INSERT INTO TypeTags SELECT ... FROM UNIT_PIKEMAN` 继承了全部 TypeTag。
--
-- 【方案】
--   把"以反骑职业为判定条件"的修饰器整份复制一份，只把职业参数换成
--   PROMOTION_CLASS_CVS_SWITZERLAND_UU，并同步复制挂载关系
--   （政策卡 / 建筑 / 单位能力 / 特性）。原版行一律不动，纯增量，可安全回滚。
--   该写法与 BBG 自己给"侦察类生产"复制 AGOGE_RECON_PRODUCTION 的做法一致
--   （见 sql\Base\Policies.sql L158-211）。
--
-- 【幂等】
--   复制出的 ID 一律以 _CVSUU 结尾，且全部使用 INSERT OR IGNORE，
--   重复加载（例如 WIP 与 Release 块同时满足）不会重复插入。
--==============================================================================================

------------------------------------------------------------------------------------------------
-- 1) 复制修饰器本体
------------------------------------------------------------------------------------------------
INSERT OR IGNORE INTO Modifiers
	(ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable,
	 OwnerRequirementSetId, SubjectRequirementSetId, OwnerStackLimit, SubjectStackLimit)
SELECT	m.ModifierId || '_CVSUU', m.ModifierType, m.RunOnce, m.NewOnly, m.Permanent, m.Repeatable,
		m.OwnerRequirementSetId, m.SubjectRequirementSetId, m.OwnerStackLimit, m.SubjectStackLimit
FROM	Modifiers m
WHERE	m.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM ModifierArguments a
				 WHERE a.ModifierId = m.ModifierId
				   AND a.Name IN ('UnitPromotionClass', 'PromotionClass')
				   AND a.Value = 'PROMOTION_CLASS_ANTI_CAVALRY')
	AND	EXISTS (SELECT 1 FROM UnitPromotionClasses upc
				 WHERE upc.PromotionClassType = 'PROMOTION_CLASS_CVS_SWITZERLAND_UU');

------------------------------------------------------------------------------------------------
-- 2) 复制参数（仅把职业值换掉，其余原样搬运，含 Type / Extra / SecondExtra）
------------------------------------------------------------------------------------------------
INSERT OR IGNORE INTO ModifierArguments (ModifierId, Name, Type, Value, Extra, SecondExtra)
SELECT	a.ModifierId || '_CVSUU', a.Name, a.Type,
		CASE WHEN a.Name IN ('UnitPromotionClass', 'PromotionClass')
			  AND a.Value = 'PROMOTION_CLASS_ANTI_CAVALRY'
			 THEN 'PROMOTION_CLASS_CVS_SWITZERLAND_UU'
			 ELSE a.Value
		END,
		a.Extra, a.SecondExtra
FROM	ModifierArguments a
WHERE	a.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM Modifiers m2 WHERE m2.ModifierId = a.ModifierId || '_CVSUU');

-- 修饰器说明文字也一并复制，避免 UI 里出现空提示
INSERT OR IGNORE INTO ModifierStrings (ModifierId, Context, Text)
SELECT	ms.ModifierId || '_CVSUU', ms.Context, ms.Text
FROM	ModifierStrings ms
WHERE	ms.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM Modifiers m2 WHERE m2.ModifierId = ms.ModifierId || '_CVSUU');

------------------------------------------------------------------------------------------------
-- 3) 复制挂载关系
------------------------------------------------------------------------------------------------
-- 3.1 政策卡（斯巴达教育 / 封建契约 / 大军团 / 军事优先）
INSERT OR IGNORE INTO PolicyModifiers (PolicyType, ModifierId)
SELECT	pm.PolicyType, pm.ModifierId || '_CVSUU'
FROM	PolicyModifiers pm
WHERE	pm.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM Modifiers m2 WHERE m2.ModifierId = pm.ModifierId || '_CVSUU');

-- 3.2 建筑（宙斯像的 CCB 五时代反骑生产）
INSERT OR IGNORE INTO BuildingModifiers (BuildingType, ModifierId)
SELECT	bm.BuildingType, bm.ModifierId || '_CVSUU'
FROM	BuildingModifiers bm
WHERE	bm.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM Modifiers m2 WHERE m2.ModifierId = bm.ModifierId || '_CVSUU');

-- 3.3 单位能力（XP2 攻城槌"可攻击城墙"、攻城塔"绕过城墙"）
INSERT OR IGNORE INTO UnitAbilityModifiers (UnitAbilityType, ModifierId)
SELECT	uam.UnitAbilityType, uam.ModifierId || '_CVSUU'
FROM	UnitAbilityModifiers uam
WHERE	uam.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM Modifiers m2 WHERE m2.ModifierId = uam.ModifierId || '_CVSUU');

-- 3.4 文明/领袖特性（若有以反骑职业判定的特性修饰器，一并补齐）
INSERT OR IGNORE INTO TraitModifiers (TraitType, ModifierId)
SELECT	tm.TraitType, tm.ModifierId || '_CVSUU'
FROM	TraitModifiers tm
WHERE	tm.ModifierId NOT LIKE '%CVSUU'
	AND	EXISTS (SELECT 1 FROM Modifiers m2 WHERE m2.ModifierId = tm.ModifierId || '_CVSUU');

--==============================================================================================
-- 已知未覆盖项（刻意不做，避免副作用）：
--   · REQUIREMENT_UNIT_PROMOTION_CLASS_MATCHES 的"对手视角"需求：
--       OPPONENT_ANTI_CAVALRY_REQUIREMENT（别人打我时把我算作反骑）
--       UNIT_IS_NOT_ANTICAV_REQUIREMENT（某些晋升"仅对非反骑生效"）
--     这两类是把"我方单位"当作判定对象，需要逐个改造需求集类型，影响面大，暂不处理。
--   · BARRACKS_UNIT_REQUIREMENTS（反骑/近战/远程的 TEST_ANY 集合）：核查后全库无任何
--     Modifier 引用它，属于原版遗留，无需处理。
--==============================================================================================
