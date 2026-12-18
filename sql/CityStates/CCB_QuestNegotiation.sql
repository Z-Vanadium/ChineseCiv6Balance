-- NegotiableCityStateQuests_Data
-- Author: Konomi
-- DateCreated: 5/19/2026 19:51:14
--------------------------------------------------------------

CREATE TABLE IF NOT EXISTS CQR_QuestWeights (
	MinorCivBonusType		TEXT	NOT NULL,
	QuestType				TEXT	NOT NULL,
	--Param2Kind				TEXT	NOT NULL DEFAULT 'NONE',
	Param2Type				TEXT,
	Weight					INTEGER	NOT NULL DEFAULT 8,
	-- SortIndex				INTEGER	NOT NULL DEFAULT 0,
	-- Enabled					INTEGER	NOT NULL DEFAULT 1,
	-- Description				TEXT,
	PRIMARY KEY (MinorCivBonusType, QuestType, Param2Type)
);

INSERT INTO CQR_QuestWeights
		(MinorCivBonusType,					QuestType,								Param2Type,							Weight)
VALUES
	-- Religious theme
	('MINOR_CIV_BONUS_RELIGIOUS',			'QUEST_CONVERT_CAPITAL_TO_RELIGION',	'NONE',								4),
	('MINOR_CIV_BONUS_RELIGIOUS',			'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_PROPHET',		4),
	('MINOR_CIV_BONUS_RELIGIOUS',			'QUEST_ZONE_DISTRICT_TYPE',				'DISTRICT_HOLY_SITE',				4),

	-- Cultural theme
	('MINOR_CIV_BONUS_CULTURAL',			'QUEST_TRIGGER_CIVIC_BOOST',			'ANY',								4),
	('MINOR_CIV_BONUS_CULTURAL',			'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_WRITER',		4),
	('MINOR_CIV_BONUS_CULTURAL',			'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_ARTIST',		4),
	('MINOR_CIV_BONUS_CULTURAL',			'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_MUSICIAN',		4),
	('MINOR_CIV_BONUS_CULTURAL',			'QUEST_ZONE_DISTRICT_TYPE',				'DISTRICT_THEATER',					4),

	-- Scientific theme
	('MINOR_CIV_BONUS_SCIENTIFIC',			'QUEST_TRIGGER_TECH_BOOST',				'ANY',								4),
	('MINOR_CIV_BONUS_SCIENTIFIC',			'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_SCIENTIST',		4),
	('MINOR_CIV_BONUS_SCIENTIFIC',			'QUEST_ZONE_DISTRICT_TYPE',				'DISTRICT_CAMPUS',					4),

	-- Trade theme
	('MINOR_CIV_BONUS_TRADE',				'QUEST_SEND_TRADE_ROUTE',				'NONE',								4),
	('MINOR_CIV_BONUS_TRADE',				'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_MERCHANT',		4),
	('MINOR_CIV_BONUS_TRADE',				'QUEST_ZONE_DISTRICT_TYPE',				'DISTRICT_COMMERCIAL_HUB',			4),

	-- Military theme
	('MINOR_CIV_BONUS_MILITARISTIC',		'QUEST_CLEAR_BARBARIAN_CAMP',			'NONE',								4),
	('MINOR_CIV_BONUS_MILITARISTIC',		'QUEST_TRAIN_UNIT_TYPE',				'ANY',								4),
	('MINOR_CIV_BONUS_MILITARISTIC',		'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_GENERAL',		4),
	('MINOR_CIV_BONUS_MILITARISTIC',		'QUEST_ZONE_DISTRICT_TYPE',				'DISTRICT_ENCAMPMENT',				4),

	-- Industrial theme
	('MINOR_CIV_BONUS_INDUSTRIAL',			'QUEST_ZONE_DISTRICT_TYPE',				'ANY',								2),
	('MINOR_CIV_BONUS_INDUSTRIAL',			'QUEST_ZONE_DISTRICT_TYPE',				'DISTRICT_INDUSTRIAL_ZONE',			4),
	('MINOR_CIV_BONUS_INDUSTRIAL',			'QUEST_RECRUIT_GREAT_PERSON_CLASS',		'GREAT_PERSON_CLASS_ENGINEER',		4);

-- 2026-12-19 CCB 新增。只允许宗主国协商，保留原作的权重和费用。
-- 每次费用 = floor(世界时代序号 × 对应基价 × 速度倍率)，远古为 1，联机为 0.5。
-- REROLL 刷新单个候选，RENEGOTIATE 替换现有任务，INQUIRE 为任务取消后重新索取。
INSERT INTO GlobalParameters
		(Name,								Value)
VALUES
		('CQR_CHOICE_COUNT',				3),		-- Normal number of quest options when changing quest
		('CQR_CHOICE_COUNT_SUZERAIN',		4),		-- Number of options when local player is suzerain
		('CQR_RENEGOTIATE_FAVOR_COST',		5),		-- Diplomatic favor cost to launch a renegotiation (to change quest)
		('CQR_REROLL_FAVOR_COST',			2),	-- Diplomatic favor cost to reroll one option slot
		('CQR_INQUIRE_QUEST_FAVOR_COST',	25),	-- Favor cost to ask a city-state for a new quest (when the previous quest in this era was canceled)
		('CQR_REROLL_LIMIT_PER_ERA',		1),		-- Max rerolls per option slot per era per city-state
		('CQR_DEFAULT_QUEST_WEIGHT',		1),		-- Default weight
		('CQR_PREFER_QUEST_WEIGHT',			4);		-- Suggested weight for prefered quests
