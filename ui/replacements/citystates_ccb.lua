--==============================================================================================
-- CCB 1.9：城邦界面「外交干预」入口（用户 2026-12-16 需求 · S1）
--
-- 需求：在**城邦详情页**加入三个可交互按钮 —— 巩固防线 / 发展区域 / 组建军队，
--       且只有该城邦的**宗主国**才能交互。
--
-- 本文件只负责「什么时候该显示面板」：
--   ViewCityState(城邦) → LuaEvents.CCB_CSPanel_Show(csPlayerID)
--   ViewList / Close    → LuaEvents.CCB_CSPanel_Hide()
-- 面板本体（三个按钮 + 宗主国判定 + 点击发送命令）在 ui/ccb_cs_panel.lua（独立 UI 上下文）。
--
-- 落地方式（与 CCB_ProductionPanel / CCB_LaunchBar 同一套先例）：
--   · modinfo ReplaceUIScript：LuaContext=CityStates，LuaReplace=ui/replacements/citystates_ccb.lua，
--     LoadOrder 200003 压过 DLC 自己的 Expansion2_CityStates（它把该上下文换成 CityStates_Expansion2.lua）
--   · 顶层 include 原版链（Expansion2 → Expansion1 → CityStates），再覆盖全局 ViewCityState/ViewList/Close
--   ⚠ 2026-12-16 第一版曾整份覆盖 CityStates.xml 加按钮 → **失败且弄坏原版城邦界面**
--     （CityStates.xml 在 Base/Expansion1/Expansion2 各一份，同名覆盖压不过 DLC 版本；
--      日志：`[CCB-CS] ⚠ Controls 上没有 CCB_CS* 按钮` + 原版 CityStates.lua:877 kInst.QuestIcon nil）
--     ⇒ 现在完全不碰原版 XML。
--   ⚠ include 必须是顶层语句（docs\Civ6开发排坑实录.md §二十四）
--==============================================================================================

include("CityStates_Expansion2");

local CCB_CS_TAG = "[CCB-CS]";

-- 打开某城邦详情页 → 让面板显示
if ViewCityState ~= nil then
	local BASE_CCB_ViewCityState = ViewCityState;
	function ViewCityState(iPlayer:number)
		BASE_CCB_ViewCityState(iPlayer);
		-- 原版可能因为取不到该城邦数据而提前 return（那时不该显示我们的面板）
		local ok, pCS = pcall(function() return Players[iPlayer]; end );
		if ok and pCS ~= nil then
			LuaEvents.CCB_CSPanel_Show(iPlayer);
		else
			LuaEvents.CCB_CSPanel_Hide();
		end
	end
	print(CCB_CS_TAG .. " 已覆盖 ViewCityState（外交干预面板入口）");
else
	print(CCB_CS_TAG .. " ⚠ 未找到 ViewCityState（原版城邦界面脚本没被 include？）——本功能停用");
end

-- 回到列表视图 → 隐藏面板
if ViewList ~= nil then
	local BASE_CCB_ViewList = ViewList;
	function ViewList()
		BASE_CCB_ViewList();
		LuaEvents.CCB_CSPanel_Hide();
	end
end

-- 关闭城邦界面 → 隐藏面板
if Close ~= nil then
	local BASE_CCB_Close = Close;
	function Close()
		LuaEvents.CCB_CSPanel_Hide();
		BASE_CCB_Close();
	end
end
