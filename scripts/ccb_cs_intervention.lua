--==============================================================================================
-- CCB 1.9：城邦外交干预 —— 玩法层（gameplay）接收端 · S1 阶段
--
-- 链路（照 CCB 泰姬陵三选一的已验证写法）：
--   UI（城邦详情页三个按钮）
--     → UI.RequestPlayerOperation(本地玩家, PlayerOperations.EXECUTE_SCRIPT,
--           { OnStart='OnPlayerCommandSetObjectState', ccbCSCommand=…, csPlayerID=…, playerID=… })
--     → 本文件 GameEvents.OnPlayerCommandSetObjectState
--
-- S1 阶段只做「校验 + 打日志」，**不改任何游戏状态**。
-- 命令：'DEFENSE'（巩固防线）/ 'DISTRICT'（发展区域）/ 'ARMY'（组建军队）
--
-- 校验顺序（S2 起会在此基础上加扣费与执行）：
--   1. 参数完整（ccbCSCommand / csPlayerID）
--   2. 发起者 == params.playerID（防止伪造）
--   3. 目标确实是城邦玩家、城邦有城市
--   4. **请求者必须是该城邦的宗主国**（Players[cs]:GetInfluence():GetSuzerain() == ePlayer）
--      —— S0 探针已实测该 API 在 gameplay 侧可读
--==============================================================================================

local CCB_CS_TAG = "[CCB-CS]";

-- 城邦是否拥有城市 / 首都（S2 起会用到的公共小工具）
local function CCB_GetCityStateCapital(csPlayerID)
	local ok, pCS = pcall(function() return Players[csPlayerID]; end );
	if not ok or pCS == nil then
		return nil, nil;
	end
	local okC, pCities = pcall(function() return pCS:GetCities(); end );
	if not okC or pCities == nil then
		return pCS, nil;
	end
	local okCap, cap = pcall(function() return pCities:GetCapitalCity(); end );
	if not okCap then
		return pCS, nil;
	end
	return pCS, cap;
end

local function CCB_GetSuzerain(csPlayerID)
	local ok, pCS = pcall(function() return Players[csPlayerID]; end );
	if not ok or pCS == nil then
		return nil;
	end
	local okS, suz = pcall(function() return pCS:GetInfluence():GetSuzerain(); end );
	if not okS then
		return nil;
	end
	return suz;
end

local function OnCCBCSCommand(ePlayer, params)
	if params == nil or params.ccbCSCommand == nil then
		return;   -- 不是我们的命令（OnPlayerCommandSetObjectState 是共用事件）
	end

	local command  = params.ccbCSCommand;
	local csPlayerID = params.csPlayerID;
	local turn = "?";
	pcall(function() turn = Game.GetCurrentGameTurn(); end );

	if csPlayerID == nil then
		print(string.format("%s 拒绝：缺少 csPlayerID（命令=%s 发起者=%s 回合=%s）",
			CCB_CS_TAG, tostring(command), tostring(ePlayer), tostring(turn)));
		return;
	end

	-- 2. 发起者校验
	if params.playerID ~= nil and params.playerID ~= ePlayer then
		print(string.format("%s 拒绝：playerID 不匹配（ePlayer=%s params.playerID=%s 命令=%s）",
			CCB_CS_TAG, tostring(ePlayer), tostring(params.playerID), tostring(command)));
		return;
	end

	-- 3. 目标校验
	local pCS, cap = CCB_GetCityStateCapital(csPlayerID);
	if pCS == nil then
		print(string.format("%s 拒绝：城邦玩家不存在 cs=%s 命令=%s",
			CCB_CS_TAG, tostring(csPlayerID), tostring(command)));
		return;
	end

	-- 4. 宗主国校验（服务端权威）
	local suz = CCB_GetSuzerain(csPlayerID);
	local isSuzerain = (suz ~= nil and suz == ePlayer);

	print(string.format("%s 收到命令 %s | 城邦=%s 城市=%s 宗主=%s 请求者=%s 是否宗主国=%s 回合=%s",
		CCB_CS_TAG, tostring(command), tostring(csPlayerID),
		tostring(cap ~= nil and cap:GetName() or "无首都"),
		tostring(suz), tostring(ePlayer), tostring(isSuzerain), tostring(turn)));

	if not isSuzerain then
		print(string.format("%s 拒绝：请求者不是该城邦的宗主国（命令=%s 城邦=%s）",
			CCB_CS_TAG, tostring(command), tostring(csPlayerID)));
		return;
	end

	-- S1：校验通过，只记录，不执行
	print(string.format("%s ✅ 校验通过（S1 阶段只记录不执行）命令=%s 城邦=%s",
		CCB_CS_TAG, tostring(command), tostring(csPlayerID)));
end

GameEvents.OnPlayerCommandSetObjectState.Add(OnCCBCSCommand);

print(CCB_CS_TAG .. " 城邦外交干预（S1：校验 + 日志）已注册 OnPlayerCommandSetObjectState");
