-- ===========================================================================
-- CCB 1.9 · S0 探针：核打击视角（Nuke Strike Lens）技术验证
-- ---------------------------------------------------------------------------
-- 只读诊断脚本：不修改任何游戏状态，仅在 Lua.log 输出以 [CCB-NukeLens] 开头的行。
-- 验证目标：
--   1) UILens.CreateLensLayerHash 能否使用自定义图层名（方案最大技术风险）
--   2) 涂色 API（SetLayerHexesColoredArea / ClearLayerHexes）与颜色对象构造方式
--   3) 引擎全局参数 COMBAT_BOMBARD_VS_UNIT_STRENGTH_MODIFIER 等能否在 UI 侧读取
--   4) 单位/城市核打击可打靶标 API（GetOperationTargets / GetCommandTargets）
--   5) CombatManager.SimulateAttackInto 返回表里是否含 WMD_STATUS / INTERCEPTOR /
--      ANTI_AIR / DAMAGE_TO（决定能否用引擎权威结果来判定命中）
--   6) CombatManager.GetBestInterceptor 是否存在及可用参数
--   7) 己方/敌方防空单位战斗力能否按视野读取（GetAntiAirCombat）
-- 退出测试：本文件验证完毕后整块删除即可。
-- ===========================================================================

local TAG = "[CCB-NukeLens]"

local g_bEnvDone = false      -- 环境/API 探测是否已做
local g_bDeepDone = false     -- 深探测（靶标+模拟）是否已做
local g_iDeepTurn = -1

-- ---------------------------------------------------------------- 小工具
local function Log(msg)
	print(TAG .. " " .. tostring(msg))
end

local function Logf(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	if ok then
		Log(s)
	else
		Log("format-error: " .. tostring(fmt))
	end
end

-- 安全调用：返回 ok, r1, r2, r3
local function Try(fn, ...)
	local ok, a, b, c = pcall(fn, ...)
	if ok then
		return true, a, b, c
	end
	return false, tostring(a)
end

local function Now()
	local ok, t = pcall(function() return os.clock() end)
	if ok and type(t) == "number" then
		return t
	end
	return 0
end

local function CountUnits(list)
	local n = 0
	local ok = pcall(function()
		for _ in list:Members() do
			n = n + 1
		end
	end)
	if ok then
		return n
	end
	return -1
end

-- 递归打印表（限制层级与条目数），用于观察模拟结果结构
local function DumpTable(t, maxDepth, maxItems, maxStrLen)
	maxDepth = maxDepth or 2
	maxItems = maxItems or 40
	maxStrLen = maxStrLen or 120

	local seen = 0
	local function walk(v, depth, path)
		if seen >= maxItems then
			return
		end
		local tv = type(v)
		if tv ~= "table" then
			local s = tostring(v)
			if #s > maxStrLen then
				s = s:sub(1, maxStrLen) .. "…"
			end
			seen = seen + 1
			Logf("      %s = %s (%s)", path, s, tv)
			return
		end
		if depth >= maxDepth then
			local n = 0
			pcall(function()
				for _ in pairs(v) do
					n = n + 1
				end
			end)
			seen = seen + 1
			Logf("      %s = <table n=%d>", path, n)
			return
		end
		-- 先排 key（数值优先），保证日志可读
		local keys = {}
		pcall(function()
			for k in pairs(v) do
				table.insert(keys, k)
			end
		end)
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, k in ipairs(keys) do
			walk(v[k], depth + 1, path .. "." .. tostring(k))
			if seen >= maxItems then
				return
			end
		end
	end
	walk(t, 0, "r")
end

local function LocalPlayer()
	local id = Game.GetLocalPlayer()
	if id == nil or id < 0 then
		return nil, nil
	end
	return Players[id], id
end

-- ---------------------------------------------------------------- 1. 环境
local function ProbeEnvironment()
	Log("===== S0 探针开始 =====")
	Logf("modVersion=1900 gameTurn=%d localPlayer=%d", Game.GetTurn(), Game.GetLocalPlayer())

	local pPlayer = LocalPlayer()
	if pPlayer ~= nil then
		local okEra, era = pcall(function() return pPlayer:GetEra() end)
		if okEra then
			Logf("era=%s", tostring(era))
		end
		local okCiv, civ = pcall(function() return pPlayer:GetCivilizationType() end)
		if okCiv then
			local row = GameInfo.Civilizations[civ]
			Logf("civ=%s", row and row.CivilizationType or tostring(civ))
		end
		local okUnits, units = pcall(function() return pPlayer:GetUnits() end)
		if okUnits and units ~= nil then
			Logf("localPlayerUnitCount=%d", CountUnits(units))
		end
	end
end

-- ---------------------------------------------------------------- 2. 全局参数
local function ProbeGlobalParameters()
	Log("---- [2] GlobalParameters 读取 ----")
	local ok, err = Try(function()
		local wanted = {
			COMBAT_BOMBARD_VS_UNIT_STRENGTH_MODIFIER = true,
			COMBAT_BASE_DAMAGE = true,
			COMBAT_DAMAGE_MULTIPLIER_MINIMUM = true,
			COMBAT_ANTI_AIR_SUPPORT_BONUS_MODIFIER = true,
			COMBAT_ARMY_ANTIAIR_STRENGTH_MODIFIER = true,
			COMBAT_CORPS_ANTIAIR_STRENGTH_MODIFIER = true,
		}
		local hit = {}
		for row in GameInfo.GlobalParameters() do
			local name = row.Name
			if wanted[name] then
				hit[name] = row.Value
				Logf("param %s = %s", name, tostring(row.Value))
			elseif type(name) == "string" and (name:find("BOMBARD") or name:find("ANTIAIR") or name:find("ANTI_AIR")) then
				Logf("param(other) %s = %s", name, tostring(row.Value))
			end
		end
		if not hit["COMBAT_BOMBARD_VS_UNIT_STRENGTH_MODIFIER"] then
			Log("param COMBAT_BOMBARD_VS_UNIT_STRENGTH_MODIFIER = <NOT FOUND>")
		end
	end)
	if not ok then
		Log("GlobalParameters 读取失败: " .. tostring(err))
	end
end

-- ---------------------------------------------------------------- 3. 镜头图层
local function ProbeLensLayer()
	Log("---- [3] 自定义镜头图层 ----")

	local okHash, layer = pcall(UILens.CreateLensLayerHash, "CCB_NukeLens")
	if not okHash then
		Log("CreateLensLayerHash 抛错: " .. tostring(layer))
		return nil
	end
	Logf("CreateLensLayerHash('CCB_NukeLens') ok value=%s type=%s", tostring(layer), type(layer))

	local okOn, isOn = Try(function() return UILens.IsLayerOn(layer) end)
	Logf("IsLayerOn ok=%s value=%s", tostring(okOn), tostring(isOn))

	-- 颜色对象构造的两条候选路径
	local okC1, c1 = pcall(UI.GetColorValue, "COLOR_GREEN")
	Logf("UI.GetColorValue('COLOR_GREEN') ok=%s value=%s type=%s", tostring(okC1), tostring(c1), type(c1))
	local okC2, c2 = pcall(UI.GetColorValueFromHexLiteral, 0x5500FF00)
	Logf("UI.GetColorValueFromHexLiteral ok=%s type=%s", tostring(okC2), type(c2))

	-- 找一个测试格（首都优先，其次选中单位所在格）
	local pPlayer, iPlayer = LocalPlayer()
	local testPlot = nil
	if pPlayer ~= nil then
		local okCap, cap = pcall(function() return pPlayer:GetCapitalCity() end)
		if okCap and cap ~= nil then
			local okPlot, pl = pcall(function() return Map.GetPlot(cap:GetX(), cap:GetY()) end)
			if okPlot then
				testPlot = pl
			end
		end
	end
	if testPlot == nil then
		local selPlotID = UI.GetCursorPlotID()
		if selPlotID ~= nil and Map.IsPlot(selPlotID) then
			testPlot = Map.GetPlotByIndex(selPlotID)
		end
	end
	if testPlot == nil then
		Log("涂色测试跳过：找不到测试格")
		return layer
	end

	local plots = { testPlot:GetIndex() }
	local color = (okC1 and c1) or (okC2 and c2) or nil
	local okPaint, paintErr = Try(function()
		UILens.SetLayerHexesColoredArea(layer, iPlayer, plots, color)
	end)
	Logf("SetLayerHexesColoredArea ok=%s err=%s", tostring(okPaint), tostring(paintErr))
	local okClear, clearErr = Try(function()
		UILens.ClearLayerHexes(layer)
	end)
	Logf("ClearLayerHexes ok=%s err=%s", tostring(okClear), tostring(clearErr))

	-- 不带颜色版本（原版射程高亮用的就是它）
	local okArea, areaErr = Try(function()
		UILens.SetLayerHexesArea(layer, iPlayer, plots, nil)
	end)
	Logf("SetLayerHexesArea(no color) ok=%s err=%s", tostring(okArea), tostring(areaErr))
	Try(function() UILens.ClearLayerHexes(layer) end)

	return layer
end

-- ---------------------------------------------------------------- 4. 核武库存
local function ProbeWmdInventory()
	Log("---- [4] 核武库存与 WMD 数据 ----")
	local pPlayer, iPlayer = LocalPlayer()
	if pPlayer == nil then
		return
	end
	local okW, wmds = pcall(function() return pPlayer:GetWMDs() end)
	if not okW or wmds == nil then
		Log("player:GetWMDs() 不可用: " .. tostring(wmds))
		return
	end
	for row in GameInfo.WMDs() do
		local okCnt, cnt = pcall(function() return wmds:GetWeaponCount(row.Index) end)
		Logf("wmd %s idx=%s blastRadius=%s icbmRange=%s count=%s",
			row.WeaponType, tostring(row.Index), tostring(row.BlastRadius),
			tostring(row.ICBMStrikeRange), tostring(okCnt and cnt or "ERR"))
	end
	local okDeploy, deploy = Try(function() return wmds:CanDeployWMD(0) end)
	Logf("CanDeployWMD(0) ok=%s value=%s", tostring(okDeploy), tostring(deploy))
end

-- ---------------------------------------------------------------- 5. 单位扫描
local function ProbeUnits()
	Log("---- [5] 单位战斗力 / 防空力读取 ----")
	local pPlayer = LocalPlayer()
	if pPlayer == nil then
		return
	end
	local okUnits, units = pcall(function() return pPlayer:GetUnits() end)
	if not okUnits or units == nil then
		Log("GetUnits() 不可用")
		return
	end

	local nTotal, nWmd, nAA = 0, 0, 0
	for _, unit in units:Members() do
		nTotal = nTotal + 1
		local okType, uType = pcall(function() return unit:GetUnitType() end)
		local row = okType and GameInfo.Units[uType] or nil
		local okAA, aa = pcall(function() return unit:GetAntiAirCombat() end)
		aa = (okAA and aa) or 0
		local isWmd = row ~= nil and row.WMDCapable
		if isWmd then
			nWmd = nWmd + 1
		end
		if aa and aa > 0 then
			nAA = nAA + 1
		end
		if isWmd or (aa and aa > 0) then
			local okB, bombard = pcall(function() return unit:GetBombardCombat() end)
			local okC, combat = pcall(function() return unit:GetCombat() end)
			local okD, dmg = pcall(function() return unit:GetDamage() end)
			local okX, x = pcall(function() return unit:GetX() end)
			local okY, y = pcall(function() return unit:GetY() end)
			Logf("unit %s id=%s (%s,%s) WMDCapable=%s Bombard=%s Combat=%s AntiAir=%s Damage=%s",
				row and row.UnitType or tostring(uType), tostring(unit:GetID()),
				tostring(okX and x or "?"), tostring(okY and y or "?"),
				tostring(isWmd), tostring(okB and bombard or "ERR"),
				tostring(okC and combat or "ERR"), tostring(aa),
				tostring(okD and dmg or "ERR"))
		end
	end
	Logf("unitScan total=%d wmdCapable=%d hasAntiAir=%d", nTotal, nWmd, nAA)
end

-- ---------------------------------------------------------------- 6. 周边防空扫描（视野内）
local function ProbeNearbyAntiAir()
	Log("---- [6] 周边防空单位（含视野判定）----")
	local pPlayer, iPlayer = LocalPlayer()
	if pPlayer == nil then
		return
	end
	local okUnits, units = pcall(function() return pPlayer:GetUnits() end)
	if not okUnits or units == nil then
		return
	end

	local visited = {}
	for _, unit in units:Members() do
		local okRow, row = pcall(function()
			return GameInfo.Units[unit:GetUnitType()]
		end)
		local isWmd = okRow and row ~= nil and row.WMDCapable
		if isWmd then
			local x, y = unit:GetX(), unit:GetY()
			for dx = -2, 2 do
				for dy = -2, 2 do
					local plot = Map.GetPlot(x + dx, y + dy)
					if plot ~= nil and not visited[plot:GetIndex()] then
						visited[plot:GetIndex()] = true
						local okList, list = pcall(function() return Units.GetUnitsInPlot(plot) end)
						if okList and list ~= nil then
							for _, other in ipairs(list) do
								local okAA, aa = pcall(function() return other:GetAntiAirCombat() end)
								if okAA and aa and aa > 0 then
									local okOwn, own = pcall(function() return other:GetOwner() end)
									local okORow, orow = pcall(function()
										return GameInfo.Units[other:GetUnitType()]
									end)
									Logf("nearAA plot=(%d,%d) owner=%s unit=%s AA=%s visible=%s revealed=%s samePlayer=%s",
										plot:GetX(), plot:GetY(), tostring(okOwn and own or "?"),
										tostring(okORow and orow and orow.UnitType or "?"), tostring(aa),
										tostring(plot:IsVisible()), tostring(plot:IsRevealed()),
										tostring(okOwn and own == iPlayer))
								end
							end
						end
					end
				end
			end
		end
	end
end

-- ---------------------------------------------------------------- 7. 靶标 API
local function ProbeUnitTargets()
	Log("---- [7] 单位核打击靶标（GetOperationTargets）----")
	local pPlayer, iPlayer = LocalPlayer()
	if pPlayer == nil then
		return nil, nil, nil
	end
	local okUnits, units = pcall(function() return pPlayer:GetUnits() end)
	if not okUnits or units == nil then
		return nil, nil, nil
	end

	local nukeIdx = nil
	for row in GameInfo.WMDs() do
		if row.WeaponType == "WMD_NUCLEAR_DEVICE" then
			nukeIdx = row.Index
		end
	end
	if nukeIdx == nil then
		Log("找不到 WMD_NUCLEAR_DEVICE 定义")
		return nil, nil, nil
	end

	local firstUnit, firstPlots = nil, nil
	for _, unit in units:Members() do
		local okRow, row = pcall(function() return GameInfo.Units[unit:GetUnitType()] end)
		if okRow and row ~= nil and row.WMDCapable then
			local params = {}
			params[UnitOperationTypes.PARAM_WMD_TYPE] = nukeIdx
			local t0 = Now()
			local okT, results = Try(function()
				return UnitManager.GetOperationTargets(unit, UnitOperationTypes.WMD_STRIKE, params)
			end)
			local dt = Now() - t0
			local plots = nil
			if okT and type(results) == "table" then
				plots = results[UnitOperationResults.PLOTS]
			end
			local n = 0
			if type(plots) == "table" then
				for _ in pairs(plots) do
					n = n + 1
				end
			end
			Logf("unitTargets unit=%s ok=%s plots=%d elapsed=%.4fs", row.UnitType, tostring(okT), n, dt)
			if n > 0 and firstPlots == nil then
				firstUnit, firstPlots = unit, plots
				local shown = 0
				for _, plotId in pairs(plots) do
					if Map.IsPlot(plotId) then
						local pl = Map.GetPlotByIndex(plotId)
						Logf("  target[%d]=(%d,%d) visible=%s", shown, pl:GetX(), pl:GetY(), tostring(pl:IsVisible()))
						shown = shown + 1
						if shown >= 5 then
							break
						end
					end
				end
			end
		end
	end
	return firstUnit, firstPlots, nukeIdx
end

local function ProbeCityTargets()
	Log("---- [8] 城市/发射井核打击靶标（GetCommandTargets）----")
	local pPlayer, iPlayer = LocalPlayer()
	if pPlayer == nil then
		return
	end
	local nukeIdx = nil
	for row in GameInfo.WMDs() do
		if row.WeaponType == "WMD_NUCLEAR_DEVICE" then
			nukeIdx = row.Index
		end
	end
	local okCities, cities = pcall(function() return pPlayer:GetCities() end)
	if not okCities or cities == nil then
		Log("GetCities() 不可用")
		return
	end
	local nCities = 0
	for _, city in cities:Members() do
		nCities = nCities + 1
		local params = {}
		params[CityCommandTypes.PARAM_WMD_TYPE] = nukeIdx
		params[CityCommandTypes.PARAM_X0] = city:GetX()
		params[CityCommandTypes.PARAM_Y0] = city:GetY()
		local t0 = Now()
		local okT, results = Try(function()
			return CityManager.GetCommandTargets(city, CityCommandTypes.WMD_STRIKE, params)
		end)
		local dt = Now() - t0
		local plots = nil
		if okT and type(results) == "table" then
			plots = results[CityCommandResults.PLOTS]
		end
		local n = 0
		if type(plots) == "table" then
			for _ in pairs(plots) do
				n = n + 1
			end
		end
		if n > 0 or nCities <= 3 then
			Logf("cityTargets city=%s ok=%s plots=%d elapsed=%.4fs", tostring(city:GetName()), tostring(okT), n, dt)
		end
	end
	Logf("cityScan total=%d", nCities)
end

-- ---------------------------------------------------------------- 9. 战斗模拟
local function ProbeSimulate(unit, plots)
	Log("---- [9] CombatManager.SimulateAttackInto 结构 ----")
	if unit == nil or type(plots) ~= "table" then
		Log("跳过：无可用的核打击平台或靶标")
		return
	end
	local okId, compId = pcall(function() return unit:GetComponentID() end)
	if not okId then
		Log("GetComponentID 不可用")
		return
	end

	local tried = 0
	local t0 = Now()
	for _, plotId in pairs(plots) do
		if Map.IsPlot(plotId) then
			local pl = Map.GetPlotByIndex(plotId)
			local x, y = pl:GetX(), pl:GetY()
			Logf("sim target=(%d,%d) visible=%s", x, y, tostring(pl:IsVisible()))

			-- A: combatType = nil（原版 WMD_STRIKE 模式下就是 nil）
			local okA, resA = Try(function() return CombatManager.SimulateAttackInto(compId, nil, x, y) end)
			Logf("  SimulateAttackInto(nil) ok=%s type=%s", tostring(okA), type(resA))
			if okA and type(resA) == "table" then
				local hasWmd = resA[CombatResultParameters.WMD_STATUS] ~= nil
				local hasInt = resA[CombatResultParameters.INTERCEPTOR] ~= nil
				local hasAA = resA[CombatResultParameters.ANTI_AIR] ~= nil
				Logf("  fields WMD_STATUS=%s INTERCEPTOR=%s ANTI_AIR=%s DEFENDER=%s DAMAGE_TO=%s",
					tostring(hasWmd), tostring(hasInt), tostring(hasAA),
					tostring(resA[CombatResultParameters.DEFENDER] ~= nil),
					tostring(resA[CombatResultParameters.DAMAGE_TO]))
				if tried == 0 then
					DumpTable(resA, 2, 30)
				end
			end

			-- B: combatType = CombatTypes.AIR（对照组）
			local okB, resB = Try(function() return CombatManager.SimulateAttackInto(compId, CombatTypes.AIR, x, y) end)
			if okB and type(resB) == "table" then
				Logf("  SimulateAttackInto(AIR) WMD_STATUS=%s INTERCEPTOR=%s ANTI_AIR=%s",
					tostring(resB[CombatResultParameters.WMD_STATUS]),
					tostring(resB[CombatResultParameters.INTERCEPTOR] ~= nil),
					tostring(resB[CombatResultParameters.ANTI_AIR] ~= nil))
			else
				Logf("  SimulateAttackInto(AIR) ok=%s", tostring(okB))
			end

			tried = tried + 1
			if tried >= 3 then
				break
			end
		end
	end
	Logf("simulate done n=%d elapsed=%.4fs (avg=%.4fs)", tried, Now() - t0,
		tried > 0 and (Now() - t0) / tried or 0)
end

-- ---------------------------------------------------------------- 10. 拦截机 API
local function ProbeInterceptorApi(unit)
	Log("---- [10] CombatManager.GetBestInterceptor 探测 ----")
	if unit == nil then
		Log("跳过：无核打击平台单位")
		return
	end
	local okId, compId = pcall(function() return unit:GetComponentID() end)
	if not okId then
		return
	end
	local x, y = unit:GetX(), unit:GetY()

	local variants = {
		{ name = "GetBestInterceptor(id,x,y)", fn = function() return CombatManager.GetBestInterceptor(compId, x, y) end },
		{ name = "GetBestInterceptor(x,y,id)", fn = function() return CombatManager.GetBestInterceptor(x, y, compId) end },
		{ name = "GetBestInterceptor(id)", fn = function() return CombatManager.GetBestInterceptor(compId) end },
	}
	for _, v in ipairs(variants) do
		local okC, res = Try(v.fn)
		Logf("%s ok=%s value=%s type=%s", v.name, tostring(okC), tostring(res), type(res))
	end
end

-- ---------------------------------------------------------------- 触发入口
local function RunEnvProbe()
	if g_bEnvDone then
		return
	end
	if Game.GetLocalPlayer() == nil or Game.GetLocalPlayer() < 0 then
		return
	end
	g_bEnvDone = true
	ProbeEnvironment()
	pcall(ProbeGlobalParameters)
	pcall(ProbeLensLayer)
	pcall(ProbeWmdInventory)
	pcall(ProbeUnits)
	pcall(ProbeNearbyAntiAir)
end

local function RunDeepProbe()
	if Game.GetLocalPlayer() == nil or Game.GetLocalPlayer() < 0 then
		return
	end
	local pPlayer = LocalPlayer()
	if pPlayer == nil then
		return
	end

	-- 只在玩家手里有核弹时才做靶标/模拟探测
	local hasNuke = false
	local okW, wmds = pcall(function() return pPlayer:GetWMDs() end)
	if okW and wmds ~= nil then
		for row in GameInfo.WMDs() do
			local okCnt, cnt = pcall(function() return wmds:GetWeaponCount(row.Index) end)
			if okCnt and cnt and cnt > 0 then
				hasNuke = true
			end
		end
	end
	if not hasNuke then
		if g_iDeepTurn ~= Game.GetTurn() then
			g_iDeepTurn = Game.GetTurn()
			Logf("deepProbe 跳过：本地玩家没有核弹（turn=%d）", Game.GetTurn())
		end
		return
	end
	if g_bDeepDone then
		return
	end
	g_bDeepDone = true

	Logf("deepProbe 开始（turn=%d）", Game.GetTurn())
	local unit, plots = ProbeUnitTargets()
	pcall(ProbeCityTargets)
	pcall(ProbeSimulate, unit, plots)
	pcall(ProbeInterceptorApi, unit)
	Log("===== S0 探针结束 =====")
end

local function OnLoadScreenClose()
	pcall(RunEnvProbe)
	pcall(RunDeepProbe)
end

local function OnLocalPlayerTurnBegin()
	pcall(RunEnvProbe)
	pcall(RunDeepProbe)
end

Events.LoadScreenClose.Add(OnLoadScreenClose)
Events.LocalPlayerTurnBegin.Add(OnLocalPlayerTurnBegin)

-- 若 UI 在载入画面结束后才加载，LoadScreenClose 不会补发，这里主动跑一次
pcall(OnLoadScreenClose)
