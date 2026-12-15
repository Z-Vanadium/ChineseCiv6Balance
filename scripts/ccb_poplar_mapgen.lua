--==============================================================================================
-- CCB 胡杨林（FEATURE_CCB_POPLAR）· 局内摆放（2026-12-16）
--
--   需求（用户）：「胡杨是沙漠树林，只伴随沙漠丘陵、沙漠平原生成，不在其它地貌中生成」
--   做法：仿 knowledge\Mangrove\Script\Oph_MangroveGenerator.lua 的结构 ——
--         **候选打乱 + 邻接加权 + 百分比封顶**，在沙漠地块上直接 TerrainBuilder.SetFeatureType。
--         **不覆写官方 FeatureGenerator.lua** → 不和任何地图类 mod 抢同名文件
--         （同 LuaContext 抢文件会整份不跑，见 docs\Civ6开发排坑实录）。
--
--   ⚠ 这是 AddGameplayScripts（GameCore 上下文）：
--       · 载入时 `Map` 可能还没就绪 → 用 pcall 试一次；没成就在第 1 回合再试（OnGameTurnStarted）。
--       · `GetAdjacentFeatureCount` 在 GameCore 里可能没有 → 包 pcall，缺了只是不加权。
--       · 只种一次：`Game:GetProperty` 会随存档保存；**旧存档读进来会补种一次**（正好方便验证）。
--   ⚠ 特征本身的可放置地形（Feature_ValidTerrains）已经限定为沙漠平原/沙漠丘陵，
--     所以别的 MOD 也不可能把它放到草原上；这里再挡一次保证不误伤。
--==============================================================================================
local PROP_DONE = "CCB_Poplar_Spawned_v2"
-- ⚠ 标记名带版本号：上一版（只有胡杨林、没有资源那步）已经把 CCB_Poplar_Spawned 写进存档了，
--   不换名字的话旧存档读进来会直接 return、根本走不到「补种胡杨木资源」那一步。
--   重跑是安全的：摆特征前查 GetFeatureType()==-1、摆资源前查 GetResourceType()==-1。

-- 可调旋钮 -------------------------------------------------------------------------------------
local POPLAR_PERCENT = 35      -- 沙漠地块里被胡杨林覆盖的比例（%）
local RESOURCE_PERCENT = 35    -- 胡杨林地块里长出「胡杨木」奢侈资源（RESOURCE_CCB_POPLAR_WOOD）的比例（%）
-- ----------------------------------------------------------------------------------------------

local g_POPLAR = nil
local g_DESERT, g_DESERT_HILLS = nil, nil
local g_RESOURCE = nil          -- RESOURCE_CCB_POPLAR_WOOD 的 Index（没装就该资源时为 nil）

local function InitIndexes()
	if g_POPLAR == nil then
		local row = GameInfo.Features["FEATURE_CCB_POPLAR"]
		if row == nil then return false end
		g_POPLAR = row.Index
	end
	if g_DESERT == nil then
		local t1 = GameInfo.Terrains["TERRAIN_DESERT"]
		local t2 = GameInfo.Terrains["TERRAIN_DESERT_HILLS"]
		if t1 == nil or t2 == nil then return false end
		g_DESERT, g_DESERT_HILLS = t1.Index, t2.Index
	end
	if g_RESOURCE == nil then
		local rrow = GameInfo.Resources["RESOURCE_CCB_POPLAR_WOOD"]
		if rrow ~= nil then g_RESOURCE = rrow.Index end
	end
	return true
end

local function CanHavePoplar(plot)
	if plot == nil then return false end
	local terrain = plot:GetTerrainType()
	if terrain ~= g_DESERT and terrain ~= g_DESERT_HILLS then return false end
	if plot:GetFeatureType() ~= -1 then return false end          -- 已有特征（绿洲等）不动
	local ok, can = pcall(function() return TerrainBuilder.CanHaveFeature(plot, g_POPLAR) end)
	if not ok then return false end
	if can == false then return false end
	return true
end

local function AdjacentPoplarCount(plot)
	local ok, n = pcall(function() return TerrainBuilder.GetAdjacentFeatureCount(plot, g_POPLAR) end)
	if ok and type(n) == "number" then return n end
	return 0
end

-- 放资源：先试 ResourceBuilder（地图脚本上下文的写法，见 knowledge\Mangrove 的 Suk_ResourceGenerator），
-- 没有就试 plot:SetResource（GameCore 的写法）。两边都包 pcall —— 失败只是种不上，不影响胡杨林。
local function SetResourceSafe(plot, resIdx)
	local ok1, r1 = pcall(function() ResourceBuilder.SetResourceType(plot, resIdx, 1) end)
	if ok1 and r1 ~= false then return true end
	local ok2 = pcall(function() plot:SetResource(resIdx, 1) end)
	return ok2
end

local function PlacePoplarForest()
	if not InitIndexes() then
		print("[CCB-Poplar] 数据库里没有 FEATURE_CCB_POPLAR（SQL 没跑到？）——跳过")
		return false
	end

	-- 1) 收集沙漠候选地块
	local candidates = {}
	local total = Map.GetPlotCount()
	for i = 0, total - 1 do
		local plot = Map.GetPlotByIndex(i)
		if CanHavePoplar(plot) then
			candidates[#candidates + 1] = plot
		end
	end

	local nCand = #candidates
	if nCand == 0 then
		print("[CCB-Poplar] 这张图没有可种的沙漠地块")
		return true
	end

	-- 2) 打乱（GetRandomNumber 返回 0..max-1）
	for i = nCand, 2, -1 do
		local j = TerrainBuilder.GetRandomNumber(i, "Shuffle CCB Poplar") + 1
		if j < 1 then j = 1 elseif j > i then j = i end
		candidates[i], candidates[j] = candidates[j], candidates[i]
	end

	-- 3) 放置：邻接加权（成片成林，而不是棋盘格）+ 比例封顶
	local placed = 0
	local placedPlots = {}
	for k = 1, nCand do
		if (placed * 100) / nCand >= POPLAR_PERCENT then break end
		local plot = candidates[k]
		if plot:GetFeatureType() == -1 then
			local adj = AdjacentPoplarCount(plot)
			local score
			if adj == 0 then
				score = 45          -- 第一棵难一点
			elseif adj == 1 then
				score = 88
			elseif adj == 2 then
				score = 95
			else
				score = 25          -- 别长成一大坨
			end
			if TerrainBuilder.GetRandomNumber(100, "CCB Poplar Placement") < score then
				local ok, done = pcall(function() return TerrainBuilder.SetFeatureType(plot, g_POPLAR) end)
				if ok and done then
					placed = placed + 1
					placedPlots[#placedPlots + 1] = plot
				end
			end
		end
	end

	print(string.format("[CCB-Poplar] 沙漠候选 %d 块 → 种下胡杨林 %d 块（%.1f%%）",
		nCand, placed, (placed * 100.0) / nCand))

	-- 4) 「胡杨木」奢侈资源（RESOURCE_CCB_POPLAR_WOOD）：只在刚种好的胡杨林地块上补种一部分
	--    （原版资源是地图生成期摆的，那会儿还没有胡杨林 → 只能这里种）
	if g_RESOURCE ~= nil and placed > 0 then
		local nRes = 0
		for k = 1, #placedPlots do
			if (nRes * 100) / placed >= RESOURCE_PERCENT then break end
			local plot = placedPlots[k]
			if plot:GetResourceType() == -1 then
				if SetResourceSafe(plot, g_RESOURCE) then
					nRes = nRes + 1
				end
			end
		end
		print(string.format("[CCB-Poplar] 胡杨木资源：%d / %d 块胡杨林（%.1f%%）",
			nRes, placed, (nRes * 100.0) / math.max(placed, 1)))
	end
	return true
end

-- 入口：先试一次（载入时 Map 一般已就绪）；没成就在第 1 回合再来 ------------------------------
local function TryPlace()
	if Game == nil then return false end
	local ok, has = pcall(function() return Game:GetProperty(PROP_DONE) end)
	if ok and has then return true end
	if Map == nil or TerrainBuilder == nil then return false end

	local placedOk, result = pcall(PlacePoplarForest)
	if not placedOk then
		print("[CCB-Poplar] 摆放抛异常：" .. tostring(result))
		return false
	end
	if result then
		pcall(function() Game:SetProperty(PROP_DONE, true) end)
		return true
	end
	return false
end

if not TryPlace() then
	if GameEvents ~= nil and GameEvents.OnGameTurnStarted ~= nil then
		GameEvents.OnGameTurnStarted.Add(function(turn)
			if TryPlace() then
				print("[CCB-Poplar] 已在第 " .. tostring(turn + 1) .. " 回合补种")
			end
		end)
	end
end
