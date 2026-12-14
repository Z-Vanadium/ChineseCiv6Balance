--===========================================================================
-- CCB · 防空导弹车「激光晋升」守卫脚本（2026-12-15）
--
-- 背景：科技类修正器（TechnologyModifiers）只在「完成该科技」那一刻挂给玩家。
--       如果存档载入时玩家**已经**完成了 TECH_LASERS，那条科技修正器就不会再触发，
--       于是老存档里防空导弹车永远停在 105。
-- 本脚本：每回合（以及每局开始）扫一遍所有玩家，凡是已掌握 TECH_LASERS 的，
--         用 AttachModifierByID 把「授晋升」修正器补挂上。
--
-- 修正器定义见 sql/Base/CCB_MobileSam.sql：
--   CCB_MOBILE_SAM_LASER_GRANT = MODIFIER_PLAYER_UNITS_GRANT_PROMOTION
--       Subject = 单位是 UNIT_MOBILE_SAM → PromotionType = PROMOTION_CCB_MOBILE_SAM_LASER_AA
--       → 该晋升带 MODIFIER_SINGLE_UNIT_ADJUST_ANTI_AIR_STRENGTH_MODIFIER（+20）
--
-- 幂等：同一玩家本局内只补挂一次；即便与科技修正器重复授予同一晋升也无副作用（晋升是二值的）。
--===========================================================================

local TAG = '[CCB-MobileSAM]'
local TECH_TYPE = 'TECH_LASERS'
local GRANT_MODIFIER = 'CCB_MOBILE_SAM_LASER_GRANT'

local m_done = {}

local function Log(msg)
	print(TAG .. ' ' .. tostring(msg))
end

local function TryGrant(playerID)
	local pPlayer = Players[playerID]
	if pPlayer == nil then
		return
	end
	local tech = GameInfo.Technologies[TECH_TYPE]
	if tech == nil then
		return
	end

	local okHas, has = pcall(function()
		return pPlayer:GetTechs():HasTech(tech.Index)
	end)
	if not okHas or not has then
		return
	end
	if m_done[playerID] then
		return
	end
	m_done[playerID] = true

	local ok, err = pcall(function()
		pPlayer:AttachModifierByID(GRANT_MODIFIER)
	end)
	Log(string.format('player %d 已掌握 %s → 补挂「授晋升」修正器 %s（ok=%s %s）',
		playerID, TECH_TYPE, GRANT_MODIFIER, tostring(ok),
		tostring(ok and '' or err)))
end

function OnPlayerTurnStarted(playerID)
	pcall(TryGrant, playerID)
end
GameEvents.PlayerTurnStarted.Add(OnPlayerTurnStarted)

function OnGameTurnStarted()
	local maxPlayers = GameDefines.MAX_PLAYERS or 64
	for i = 0, maxPlayers - 1 do
		pcall(TryGrant, i)
	end
end
GameEvents.OnGameTurnStarted.Add(OnGameTurnStarted)

Log('激光晋升守卫脚本已加载（科技 ' .. TECH_TYPE .. ' → 修正器 ' .. GRANT_MODIFIER .. '）')
