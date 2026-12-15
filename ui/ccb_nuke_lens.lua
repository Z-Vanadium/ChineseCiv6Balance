-- ===========================================================================
-- CCB 1.9 · 核打击视角（Nuke Strike Lens）
-- ---------------------------------------------------------------------------
-- 本文件是 **CCB 自己的 UI 上下文**（ui/ccb_nuke_lens.xml 提供空的 <Context />，
-- modinfo 用 <AddUserInterfaces> 注册，Context=InGame）。
--
-- 为什么不再内联进 unitflagmanager_ccb.lua：
--   工坊模组 MultiplayerToolkits（3830792693）用 LuaReplace 抢占了 UnitFlagManager 上下文，
--   内联在那里会被它的替换文件覆盖 → 整个滤镜不执行（2026-12-15 实测：日志里没有 [CCB-NukeLens]）。
--   独立的 AddUserInterfaces 上下文没有竞争对手（同 ccb_gw_probe 的做法）。
-- ===========================================================================

-- 核打击视角（Nuke Strike Lens）—— v0.59
--
--   ★ v0.59：修一处字符串拼接笔误 —— II 类兜底分支里把 .. 写成了 +：
--     src = "兜底：基础力 " + tostring(atk) .. ... → 一走兜底就报
--     operator + is not supported for string + string，核潜艇整段涂色消失。
--
--   ★ v0.58：修 v0.57 的前向引用 —— DefenderModifierSum 里调用 SimulateStrike，
--     但 SimulateStrike 是后定义的 local（当时解析成 nil）→ 发射井路径整段报错、
--     滤镜完全不生效（回到原版红色）。已把 DefenderModifierSum 挪到它后面。
--
--   ★ v0.57：防守方的加力也纳入 II 类比力
--     · 单位级防空修正（末日机甲 +20、本模组防空导弹车 +20）本就在 GetAntiAirCombat() 里
--     · 政策卡 / 文明领袖这类通用战斗力修正不在里面 → 用模拟的 DEFENDER 修正之和取
--       （取不到就反过来让这台防空单位自己模拟一次，读它的 ATTACKER 修正）
--     · 维克托「防空计划」= MODIFIER_CITY_ADJUST_AIR_DEFENSE_BONUS（城市级对空防御 +25），
--       只作用于 I 类（飞机），不在单位防空战斗力里 → II 类不会误加（用户 2026-12-15 确认）
--
--   ★ v0.56：核潜艇的进攻力改为「对防空主体所在格跑引擎模拟」
--     · 核潜艇与飞机同属军事单位，政策卡 / 文明领袖 / 晋升加力都要计入（用户 2026-12-15）
--     · 但加力必须按**防空主体**取，不能按打击格取（v0.54 的教训）→
--       同一台防空主体在整个视角里只算一次（按单位 ID 缓存），中心格与周围一环必然同结果
--     · 模拟不可用时退回「基础力 + 晋升表」
--
--   ★ v0.55：核潜艇的「对海军 +10」等加力改为**先验证晋升**、再按**防空主体的域**判定
--     （用户 2026-12-15：0 级核潜艇不该拿到该加力；而一旦拥有该晋升，
--       只要比力对象是海军单位，打船所在格与打船旁一格都同样 +10）
--     PROMOTION_HOMING_TORPEDOES（R2 自导鱼雷）+10 vs DOMAIN_SEA，取自 DB 实查。
--
--   ★ v0.54：核潜艇（II 类空袭）不再按格子做引擎模拟
--     根因：模拟是「对该格做一次远程攻击」，进攻力随目标类型变化（对海军单位的加力
--     只在打到舰船时生效）→ 防空单位「自己那格」与「周围一环」算出两个进攻力
--     → 周围一环判被拦截、它自己那格却判能打（用户 2026-12-15 实测）。
--     II 类进攻力是平台定值（发射井=城市远程力、核潜艇=基础战斗力），直接用 e.attack。
--
--   ★ v0.53：防空单位**自己那一格**的航空核打击判定改按「飞机近战力 vs 防空战斗力」
--     （引擎模拟在目标本身就是防空单位时用的是轰炸力 115，会把这一格判成「能打」；
--       用户实测该格是拦得住的 → 对该类格子另按 5.1 公式用近战力算一遍，取更坏的那个）
--
--   ★ v0.52：修「魅力值滤镜无法使用」（用户 2026-12-15 报障：还是无法使用）
--     根因：三色画在原版**魅力值滤镜的公共图层** Hex_Coloring_Appeal_Level 上
--     （MinimapPanel.lua:55/287/453/627），而老版本在**每次**「离开核打击视野」时
--     无条件 ClearLayerHexes + ToggleLayerOff 这一层。玩家一按魅力值滤镜按钮，
--     界面模式就变成 VIEW_MODAL_LENS → 触发 InterfaceModeChanged 的非核打击分支 →
--     CleanMarks 把我们（玩家）刚画出的魅力配色清空并关层，滤镜按钮却仍是选中态 →
--     「点了没反应 / 一片空白」。日志证据（本轮 Lua.log 反复出现）：
--       「清理彩色图层：清空 ok=true 关层 ok=true 之前是开着=true（进入前=false）」
--     修法：给这一层加**占用权**（m_colorOwned）——只有本模组自己占用时才有权清理；
--     一旦发现是玩家/别的模组打开的（LensLayerOn 不是我们触发的，或 IsLensActive("Appeal")
--     为真、模式是 VIEW_MODAL_LENS），立刻撒手，并用引擎官方 API（SetActive("Default")
--     → SetActive("Appeal")）让原版 SetAppealHexes() 把 5 档魅力配色重画回来。
--
--   ★ v0.51：修「喷气式轰炸机/核潜艇进视角仍是原版红」——根因是 WMD 类型参数读错
--     实机日志：单位投放 vA=-1480090105（CityCommandTypes 那个键，实际没用） / vB=0（真值）
--     UI.GetInterfaceModeParameter(不存在的键) 会把键原样返回而不是 nil，老代码先读错的键就短路了。
--     现在按模式读对应的键 + 校验取值必须是 GameInfo.WMDs 里存在的行号。
--
--   ★ v0.50：单位投放排障加固（用户报：喷气式轰炸机进视角仍是原版红）
--     · 载入时打印「常量检查」：UnitOperationTypes / WMD_STRIKE / PARAM_WMD_TYPE /
--       UnitOperationResults.PLOTS / CombatManager.SimulateAttackInto … 是否都在
--     · 所有 pcall(RebuildLens/CleanMarks) 改成 SafeCall：出错会把错误原文写进日志
--       （原来 pcall 把错误吞了，表现就是「滤镜静默不生效」）
--     · CollectUnitTargets 常量全部防御，缺哪个直接说明；取靶标整段再包 pcall
--
--   ★ v0.49：判定模型改为《文明VI选修一 空袭攻防机制的解析与实战运用》的实测口径
--     · I 类空袭（轰炸机 / 喷气轰炸机投核）：结算后**飞机剩余血量 ≥ 50** → 能打，< 50 → 被拦截；
--       加减力因素（晋升/政策卡/文明能力/维克托/防空支援/拦截机…）用引擎自己的
--       CombatManager.SimulateAttackInto 取伤害，不再手算
--     · II 类空袭（发射井 / 核潜艇）：防空方高于进攻方 13 力以上才拦得住，**无视防空支援**；
--       发射井进攻力 = 城市远程力（市中心 District:GetAttackStrength()）
--     · 多玩家防空「不分敌我」：只有自己不算，**队友的防空照样会拦你的核弹**
--
--   ★ v0.47：投放方式覆盖全了
--     · 发射井（城市 ICBM_STRIKE，参数里有 PARAM_X0/Y0，进攻力取本方最强远程单位）
--     · 单位投放（WMD_STRIKE：喷气式轰炸机 / 轰炸机 / 核潜艇）
--       参数里只有 PARAM_WMD_TYPE → 发射平台 = UI.GetHeadSelectedUnit()，
--       弹道箭头源格同样取选中单位坐标（原先会退化成第一个靶标格）
--   ★ v0.48：单位投放的「进攻力」取法按用户口径纠正 —— 比的是投放平台自己的那个属性：
--     · 飞机（轰炸机 / 喷气轰炸机）用**近战（防守）力**：80 / 85
--     · 核潜艇用**远程攻击力**：90
--     （v0.47 曾按界面取攻击力的习惯取 BombardCombat 105 / 115，作废）
-- ===========================================================================
-- 覆盖两种核打击入口：
--   · InterfaceModeTypes.WMD_STRIKE  —— 单位投放（轰炸机 / 核潜艇 / 导弹巡洋舰）
--   · InterfaceModeTypes.ICBM_STRIKE —— 发射井/城市投放（原版走 CityCommandTypes.WMD_STRIKE）
--
-- 当前呈现（v0.33 定稿，v0.39 只是换了宿主上下文）：
--   · 原版 Hex_Coloring_Attack 的红色底色 → 撤掉（SetLayerHexesArea 传空格子表 + 只给变体）
--   · 原版红色弹道箭头              → 保留（原版自己画在别的层上，我们不碰）
--   · 三色命中关系                  → 画在彩色图层 Hex_Coloring_Appeal_Level 上：
--        能打 = COLOR_GREEN / 视野不全 = COLOR_YELLOW / 一定被拦截 = COLOR_RED
--        半透明（0x55/0x66/0x88）以便看清格线；每 0.4 秒「先清后写」一次防被原版重画
--   · 退出核打击视野               → ClearLayerHexes + ToggleLayerOff
--
-- 判定规则（引擎权威参数）：
--   COMBAT_BOMBARD_VS_UNIT_STRENGTH_MODIFIER = 17，MARGIN = 13，
--   即 防守力 − 进攻力 > 13 → 一定被拦截。
--   同阵营多个防空单位互相支援，每个 +5（COMBAT_ANTI_AIR_SUPPORT_BONUS_MODIFIER）。
--
-- 关键实现事实（全部实测，踩过的坑见 docs/核打击视角_开发纪实与结论.md）：
--   ① 视野判定必须用 PlayersVisibility[localPlayer]:IsVisible(x,y)；plot:IsVisible() 几乎恒为 false。
--   ② 颜色值必须用 UI.GetColorValue("COLOR_XXX")；UI.GetColorValueFromHexLiteral 会被静默忽略。
--   ③ SetLayerHexesColoredArea 是**追加**语义，重涂前必须先 ClearLayerHexes，否则越来越实、糊住格线。
--   ④ 攻击图层的填充色是图层自带美术，变体只负责附加美术（箭头），所以换变体改不了填充色。
--   ⑤ UILens.CreateLensLayerHash 只能在**文件载入时**调用；运行时调用会让引擎随后崩溃（读地址 0x1）。
--   ⑥ 本上下文没有 UI.GetInterfaceMode（调用抛 "function expected instead of nil"），
--      当前模式只能由 Events.InterfaceModeChanged 的参数自己记。
--   ⑦ 本机 UI 上下文里 _G 为 nil，只能用普通全局变量做幂等标记。
--   ⑧ 任何 UILens 动作都要等原版把射程圈画完（约 1 秒）再做。
--
-- 已证伪、默认关闭的方案（代码保留）：FocusHex 瞄准框（不渲染）、战略地图飘字（可用但不美观）、
-- 自带 artdef 变体（本环境不生效）、变体表传 TintColor（被忽略）、白边框（无法与填充分离）。
-- ===========================================================================

local TAG = "[CCB-NukeLens]"

-- 幂等保护（普通全局；Civ6 UI 上下文里 _G 为 nil）
if CCB_NUKE_LENS_LOADED then
	return
end
CCB_NUKE_LENS_LOADED = true

-- ---------------------------------------------------------------- 配置
local MARGIN = 13
local SUPPORT_BONUS = 5

-- ★ v0.49：I 类空袭（飞机投核）的命中判定常量 —— 出自《文明VI选修一 空袭攻防机制的解析与实战运用》
--   5.1 力差&伤害值（BBG/CCB 已去掉随机数，取中值）：伤害 = ceil(29.5 * e^(0.04 * 力差))
--   8.1 使用轰炸机核打击：结算后**飞机剩余血量 ≥ 50** → 投弹成功；< 50 → 被拦截
--   （力差取 13 时伤害正好 50，这就是 MARGIN=13 的来源）
local HP_THRESHOLD = 50
local DAMAGE_BASE_LOW = 24
local DAMAGE_BASE_HIGH = 35
local DAMAGE_EXP_K = 0.04

-- 标注用图层：原版"目标瞄准框"所在层（WorldInput.lua:95）
--   g_AttackRange = UILens.CreateLensLayerHash("Attack_Range")
--   UILens.FocusHex(g_AttackRange, plotID)   ← 原版鼠标悬停可打击目标时打的那个瞄准框
local FOCUS_LAYER_NAME = "Attack_Range"

-- 射程圈图层（原版 WorldInput.lua:96）
local PAINT_LAYER_NAME = "Hex_Coloring_Attack"

-- 标注方式①：逐格瞄准框（UILens.FocusHex）
-- ⚠ v0.25 实测：FocusHex 在这一层**不渲染**（画面无任何变化），
--   推测它是"鼠标悬停光标"专用的单点标记层，不支持多点绘制。默认关闭。
local ENABLE_MARK = false

-- 标注方式②：战略地图文本（v0.26）
--   原版在战略地图上写字的官方用法：
--     UnitFlagManager.lua:1575 / CityBannerManager.lua:2180 / GreatPeoplePopup.lua:969
--     UI.AddWorldViewText(EventSubTypes.PLOT, message, x, y, 0)
local ENABLE_TEXT_MARK = false

-- 调试样本：>0 时只在最前 N 个靶标格上写文本（三种写法各一个，探测哪种能显示），
-- 用于在没有防空的存档里验证机制。置 0 = 正式行为（只标「一定会被拦截」的格子）。
local DEBUG_TEXT_SAMPLE = 3
local DEBUG_TEXTS = { "X", "拦截", "!!" }

-- 正式行为时写在地块上的文本（DEBUG_TEXT_SAMPLE=0 时使用）
local TEXT_MARK = "X"

-- 飘字重写间隔：UI.AddWorldViewText 的文字会飘走/淡出，按这个间隔反复补写让它"常驻"
local TEXT_REFRESH_SECONDS = 0.9

-- ☆ 调试开关（v0.25，已证伪）：全部靶标格打瞄准框
local DEBUG_MARK_ALL = false

-- ☆ 实验开关（v0.24，结论：无效）：给变体表补 TintColor 参数。
--   实测结果 B —— 那圈红既没变色也没消失，说明攻击图层的 TintColor 是 artdef 烘焙值，
--   无法从 Lua 侧覆盖（参数表共 17 个：SplineTexture, Color, Color_Alpha,
--   MidFOWSaturation, MidFOWBrightness, SplineWidth, SplineSegmentLength,
--   SplineScrollSpeed, FOWStateAlpha_Hidden/Revealed/Visible, StaticTexture,
--   RotateToAlign, RectDims, GeomType, NumTiles, TintColor）。
--   保留代码与常量以便日后复用/再试别的编码方式，默认关闭。
-- ★ 三色绘制（v0.28）：使用本模组自带的 ArtDefs/Overlay.artdef 变体
--   绿 CCB_NukeSafe / 黄 CCB_NukeRisk 为本模组新增；红沿用原版 AttackRange_Target。
--   资产定义见 ArtDefs/Overlay.artdef，通过 CCB_NukeLensArt.dep + <UpdateArt> 合并进引擎。
local ENABLE_ART_PAINT = false
local ART_SAFE = "CCB_NukeSafe"
local ART_RISK = "CCB_NukeRisk"
local ART_BLOCKED = "AttackRange_Target"

-- ★★ v0.29 决定性实验：彩色图层 + 官方命名颜色
--   两个从未同时验证过的变量：
--   ① 图层：Hex_Coloring_Appeal_Level（原版用 SetLayerHexesColoredArea 给它上任意颜色）
--   ② 颜色来源：UI.GetColorValue("COLOR_GREEN") 这类**官方命名颜色**（Colors.xml 里有定义）；
--      之前一直用 UI.GetColorValueFromHexLiteral，可能根本不是引擎认可的颜色值。
--   写在我们手上唯一的已知「支持任意颜色」图层上；射程红圈那一层完全不碰。
local ENABLE_APPEAL_COLOR_TEST = true
-- 重涂间隔：原版魅力值镜头会反复重画这一层，需要持续补写以保持我们的颜色
local COLOR_REFRESH_SECONDS = 0.4
local APPEAL_LAYER_NAME = "Hex_Coloring_Appeal_Level"
-- ★ v0.45 定稿配色（用户 2026-12-15 指定）：能打=青 / 不确定=白 / 被拦截=品红
--   ⚠ 必须用调色板里现成的命名颜色（UI.GetColorValue 原样传入）。
--      v0.44 判别实验证明：自定 RGB 或改过 RGB 的数值会被引擎忽略
--      （三组会退化成同一种默认色 → 看起来「只有一种颜色」）。
local COLOR_NAME_SAFE = "COLOR_CYAN"       -- 能打：青（v0.45 定稿）
local COLOR_NAME_RISK = "COLOR_WHITE"      -- 不确定（一环有迷雾）：白
local COLOR_NAME_BLOCKED = "COLOR_MAGENTA" -- 被拦截：品红

-- ★ v0.42：改用**自定 RGB**（不再直接用命名色）。
--   实测 Colors.xml 的真实数值：COLOR_RED = rgb(202,20,21) 偏暗、
--   COLOR_GREEN = rgb(97,191,34)（在草原/平原上几乎认不出）、COLOR_YELLOW = rgb(247,216,1)。
--   打包格式与 UI.GetColorValue 的返回值同构（0xAARRGGBB），此前只改 alpha 已被证明可行。
-- ★★ v0.44 判别实验：true = 三组改用「纯命名颜色」（不改 alpha / RGB），
--   挑魅力值调色板里绝不会出现的品红/青/白，用来判断我们的写入有没有进画面。
--   验证完把 DEBUG_NAMED_ONLY 置回 false 即可恢复自定 RGB。
local DEBUG_NAMED_ONLY = true
local DEBUG_NAME_SAFE = COLOR_NAME_SAFE
local DEBUG_NAME_RISK = COLOR_NAME_RISK
local DEBUG_NAME_BLOCKED = COLOR_NAME_BLOCKED
local RGB_SAFE    = { r = 0,   g = 255, b = 140 }   -- 亮青绿：与草地明显区分
local RGB_RISK    = { r = 255, g = 225, b = 0   }   -- 亮黄
local RGB_BLOCKED = { r = 255, g = 45,  b = 45  }   -- 亮红（沙漠背景上也能看清）
-- 不透明度：直接用命名颜色会把格线糊住（尤其战略视图），这里把 alpha 调低
local ALPHA_SAFE = 0xA8      -- 能打：约 66%（v0.42 由 0x55 提高，草地背景上更清楚）
local ALPHA_RISK = 0xB8      -- 不确定：约 72%
local ALPHA_BLOCKED = 0xD8   -- 被拦截：约 85%（红必须一眼可见）
-- 白色射程边框：用原版的 AttackBorder 覆盖层（BorderOverlay / RangedAttackBorder）
-- 注意：与「只留箭头」的写入是互斥的（SetLayerHexesArea 为替换语义），
--      true 时优先画边框，false 时回到「只留箭头」。
local ENABLE_BORDER_TEST = false
local BORDER_VARIANT = "CCB_NukeBorder"   -- 本模组自带变体：贴图 AOEBorder，只画边框不填充

local ENABLE_TINT_TEST = false
local TINT_GREEN  = 0xFF00D45A
local TINT_YELLOW = 0xFFFFC400
local TINT_RED    = 0xFFFF1B1B

-- 视角总开关：false = 完全不注册任何事件、不调用任何 UILens API。
local CCB_NUKE_LENS_ENABLED = true

-- 选中城市时是否重算（暂不开，见下方说明）
local ENABLE_CITY_HOOK = false

local MODE_UNIT = (InterfaceModeTypes and InterfaceModeTypes.WMD_STRIKE) or nil
local MODE_ICBM = (InterfaceModeTypes and InterfaceModeTypes.ICBM_STRIKE) or nil

-- 当前接口模式：本上下文没有 UI.GetInterfaceMode，只能自己记
local m_curMode = nil

-- 待执行的重算（由每帧回调消费，见 OnUpdateLens）
local m_pendingRebuild = nil
local m_pendingKind = 0        -- 0=无 1=涂色 2=清理（见 PENDING_* 常量）
local m_pendingFrames = 0
local m_pendingElapsed = 0.0

-- 延迟时长：进入核打击视野时，原版会在同一图层（Hex_Coloring_Attack）画射程红圈
-- 和弹道箭头。实测只要我们在那一两帧内碰这个图层，引擎随后就崩（读地址 0x1）。
-- 因此等原版画完、稳定下来之后再追加颜色。
local REBUILD_DELAY_SECONDS = 1.0
local REBUILD_DELAY_MAX_FRAMES = 90

-- ---------------------------------------------------------------- 小工具
local function Log(msg)
	print(TAG .. " " .. tostring(msg))
end

local function Logf(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	print(TAG .. " " .. (ok and s or tostring(fmt)))
end

local function Try(fn, ...)
	local ok, a, b = pcall(fn, ...)
	if ok then
		return true, a, b
	end
	return false, tostring(a)
end

-- 取官方命名颜色的 RGB，替换成指定 alpha（原版命名色都是不透明的）
local function TintedColor(name, alpha, rgbOverride)
	if DEBUG_NAMED_ONLY then
		-- 判别实验：原样返回命名颜色值（不修改 alpha / RGB）
		local okN, rawColor = pcall(UI.GetColorValue, name)
		if okN and rawColor ~= nil then
			return rawColor
		end
		return nil
	end
	if rgbOverride ~= nil then
		-- 自定 RGB：打包成引擎格式 —— ⚠ 是 0xAABBGGRR（ABGR），不是 ARGB！
		-- 证据：COLOR_YELLOW(=rgb 247,216,1) 由 UI.GetColorValue 返回 0x6601D8F7
		--       ⇒ 字节序为 A|B|G|R；原版 StagingRoom.lua:156-157 亦把 0xFF00FF00 记为绿色、
		--       0xFF0000FF 记为红色。v0.42 按 ARGB 拼导致红蓝对调（黄→青、红→紫）。
		return alpha * 16777216 + (rgbOverride.b * 65536 + rgbOverride.g * 256 + rgbOverride.r)
	end
	local ok, color = pcall(UI.GetColorValue, name)
	if not ok or color == nil then
		return nil
	end
	local v = color
	if v < 0 then
		v = v + 4294967296
	end
	local rgb = v % 16777216
	return alpha * 16777216 + rgb
end

local function LocalPlayer()
	local id = Game.GetLocalPlayer()
	if id == nil or id < 0 then
		return nil, -1
	end
	return Players[id], id
end

-- ---------------------------------------------------------------- 图层哈希（载入时建立）
-- ⚠ 关键：`UILens.CreateLensLayerHash` **绝不能**在运行时（事件回调 / 每帧回调）里调用。
--   实测（v0.13 / v0.15 / v0.16）：那时调用返回值正常，但引擎随后访问违例崩溃
--   （EXCEPTION_ACCESS_VIOLATION，读地址 0x1），日志停在返回值那一行之后。
--   原版的做法是**在文件载入那一刻**就建好哈希，运行时只用这个数字：
--     · Base/Assets/UI/WorldInput.lua:96   g_HexColoringAttack = UILens.CreateLensLayerHash("Hex_Coloring_Attack")
--     · Base/Assets/UI/UnitPanel.lua:93-96  同样在文件顶层建好若干图层哈希
--   本段就照抄这个做法。
local m_layerFocus = nil
local m_layerPaint = nil
local m_layerAppeal = nil
do
	local ok, layer = pcall(UILens.CreateLensLayerHash, FOCUS_LAYER_NAME)
	if ok and layer ~= nil then
		m_layerFocus = layer
		Logf("标注图层哈希已在载入时建立：%s -> %s", FOCUS_LAYER_NAME, tostring(layer))
	else
		Logf("警告：载入时建立标注图层哈希失败（%s）", tostring(layer))
	end

	local ok2, layer2 = pcall(UILens.CreateLensLayerHash, PAINT_LAYER_NAME)
	if ok2 and layer2 ~= nil then
		m_layerPaint = layer2
		Logf("射程图层哈希已在载入时建立：%s -> %s", PAINT_LAYER_NAME, tostring(layer2))
	else
		Logf("警告：载入时建立射程图层哈希失败（%s）", tostring(layer2))
	end

	local ok3, layer3 = pcall(UILens.CreateLensLayerHash, APPEAL_LAYER_NAME)
	if ok3 and layer3 ~= nil then
		m_layerAppeal = layer3
		Logf("彩色图层哈希已在载入时建立：%s -> %s", APPEAL_LAYER_NAME, tostring(layer3))
	else
		Logf("警告：载入时建立彩色图层哈希失败（%s）", tostring(layer3))
	end
end

-- ---------------------------------------------------------------- 视野
local m_visibility = nil
local m_visibilityId = nil

-- ⚠ 热座（hotseat）里 Game.GetLocalPlayer() 会换人 → 缓存必须跟着失效，
--   否则上一位玩家的视野会被用来判定当前玩家的靶标（表现为「串台」）。
local function PlayerVisibility()
	local id = Game.GetLocalPlayer()
	if id == nil or id < 0 then
		return nil
	end
	if m_visibility ~= nil and m_visibilityId == id then
		return m_visibility
	end
	local ok, vis = pcall(function() return PlayersVisibility[id] end)
	if ok and vis ~= nil then
		m_visibility = vis
		m_visibilityId = id
		return m_visibility
	end
	Logf("警告：取不到 PlayersVisibility[%s]", tostring(id))
	return nil
end

-- ---------------------------------------------------------------- 己方判定
-- ★ v0.49：《空袭攻防》7.5「不分敌我」——多玩家的防空单位同时参与防空时不分敌我，
--   只有**自己**的单位不会打自己的核弹；**队友（盟友）的防空照样会拦截**。
--   用户 2026-12-15 口径：「只有敌方和友方（盟友）的防空单位需要纳入比力计算」。
--   （v0.46 曾把同队也一起跳过，是错的）
local function LocalPlayerId()
	local id = Game.GetLocalPlayer()
	if id == nil or id < 0 then
		return -1
	end
	return id
end

local function TeamOf(ownerId)
	if ownerId == nil or ownerId < 0 then
		return nil
	end
	local ok, team = pcall(function() return Players[ownerId]:GetTeam() end)
	if ok then
		return team
	end
	return nil
end

local function IsOwnUnit(ownerId, myId)
	if ownerId == nil or ownerId < 0 then
		return false
	end
	-- 只有本地玩家自己的单位不算（队友的防空会拦你的核弹）
	return ownerId == myId
end

local function IsPlotVisible(plot)
	local vis = PlayerVisibility()
	if vis == nil then
		return false
	end
	local okX, x = pcall(function() return plot:GetX() end)
	local okY, y = pcall(function() return plot:GetY() end)
	if not (okX and okY) then
		return false
	end
	local ok, v = pcall(function() return vis:IsVisible(x, y) end)
	return (ok and v) or false
end

-- ---------------------------------------------------------------- 标注状态
local m_markedPlots = {}          -- 我们打过瞄准框的格子（退出时逐个撤掉）
local m_entryMarked = false       -- 本次进入视野是否已经算过
local m_textPlots = {}            -- 需要显示文字的格子 {plotId=..., text=...}
local m_colorGroups = {}          -- 彩色图层重涂表 {ids=..., cname=...}
local m_colorTimer = 0.0          -- 重涂计时
local m_colorPlayer = -1          -- 重涂时用的玩家 ID
local m_colorLogged = false       -- 只打印一次重涂日志
local m_lensWasOn = false         -- 进入核打击视野前，魅力值图层本来是否已打开（用于退出时还原）
local m_textTimer = 0.0           -- 距离下次重写文字的计时
local m_textLogged = false        -- 只打印一次重写日志
-- ★ v0.52：这一层是**原版魅力值滤镜的公共图层**（MinimapPanel.lua:55/287/453/627），
--   本模组只有在「自己占用着」时才有权清理/关层。见 docs/核打击视角_开发纪实与结论.md
local m_colorOwned = false        -- 彩色图层当前是否由本模组占用
local m_selfLensOn = 0            -- 本模组自己触发的 LensLayerOn 还有几次没被事件回调消费
local m_colorSawLensActive = nil  -- 诊断：进入视野时 UILens.IsLensActive("Appeal") 的值（只打印一次）

local function ClearLens()
	m_markedPlots = {}
	m_entryMarked = false
	m_textPlots = {}
	m_textTimer = 0.0
	m_textLogged = false
end

-- ---------------------------------------------------------------- 交还魅力值图层（★ v0.52）
-- 原版「魅力值滤镜」用的就是这一层，证据（游戏自带脚本）：
--   MinimapPanel.lua:55   m_HexColoringAppeal = UILens.CreateLensLayerHash("Hex_Coloring_Appeal_Level")
--   MinimapPanel.lua:287  ToggleAppealLens() → UILens.SetActive("Appeal")
--   MinimapPanel.lua:453  OnLensLayerOn(此层) → SetAppealHexes()（627-659 行画 5 档魅力配色）
--   拧滤镜按钮 → 界面模式变 VIEW_MODAL_LENS（MinimapPanel.RefreshInterfaceMode:442）
-- 所以：玩家开着魅力值滤镜时，我们**绝不能** ClearLayerHexes / ToggleLayerOff 这一层。
-- 老版本在每次「离开核打击视野」都无条件清空+关层 → 玩家一按魅力值滤镜按钮，
-- 界面模式一变就被我们清掉，滤镜变成「点了没反应 / 一片空白」（2026-12-15 报障的根因）。
local function AppealLensIsActive()
	local ok, v = pcall(function() return UILens.IsLensActive("Appeal") end)
	return (ok and v == true)
end

local function SurrenderAppealLayer(why)
	-- 判断玩家的魅力值滤镜是否正激活：IsLensActive 是我们唯一能问引擎的权威口径
	local lensOn = AppealLensIsActive()
	local wasOn = m_lensWasOn
	if m_colorOwned and m_layerAppeal ~= nil then
		Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)   -- 清掉我们的三色
	end
	m_colorOwned = false
	m_colorGroups = {}
	m_colorTimer = 0.0
	m_colorLogged = false
	m_selfLensOn = 0
	m_lensWasOn = false
	if lensOn or wasOn then
		-- 玩家的滤镜开着（或进入前就开着）→ 用引擎官方 API 关一次再开一次 →
		-- LensLayerOn 重放 → 原版 MinimapPanel.SetAppealHexes() 把 5 档魅力配色画回来。
		-- ⚠ 不能用 ToggleLayerOn 直接补开：那会绕过滤镜系统，留下「层开着但一格没画」的空白层。
		local okD = Try(function() UILens.SetActive("Default") end)
		local okA = Try(function() UILens.SetActive("Appeal") end)
		Logf("交还魅力值图层（%s）：关滤镜=%s 开滤镜=%s（原版会重画 5 档魅力配色）",
			tostring(why), tostring(okD), tostring(okA))
	else
		-- 没有滤镜在用这一层 → 直接把我们打开的层关掉
		local okOn, isOn = pcall(function() return UILens.IsLayerOn(m_layerAppeal) end)
		local okOff = true
		if okOn and isOn == true then
			okOff = Try(function() UILens.ToggleLayerOff(m_layerAppeal) end)
		end
		Logf("释放魅力值图层（%s）：关层=%s 之前是开着=%s", tostring(why), tostring(okOff), tostring(isOn))
	end
end

-- ---------------------------------------------------------------- 清理
-- 退出核打击视野时：
--   ① 把我们打过的瞄准框逐格撤掉（UILens.UnFocusHex）
--   ② v0.24 实验分支会在射程图层重画，这里也清一次（原版本应自己清，双保险）
local function CleanMarks()
	if #m_markedPlots > 0 then
		local n, nOk = #m_markedPlots, 0
		if m_layerFocus ~= nil then
			for _, plotId in ipairs(m_markedPlots) do
				local ok = Try(function() UILens.UnFocusHex(m_layerFocus, plotId) end)
				if ok then
					nOk = nOk + 1
				end
			end
		end
		Logf("清理完成：撤掉瞄准框 %d / %d 格", nOk, n)
	end
	if ENABLE_TINT_TEST and m_layerPaint ~= nil then
		local ok, err = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		Logf("清理射程图层：ok=%s（%s）", tostring(ok), tostring(err))
	end
	-- 彩色图层：★ v0.52 只在**本模组自己占用着**这一层时才清理。
	--   这一层是原版魅力值滤镜的公共图层（MinimapPanel 的 Hex_Coloring_Appeal_Level），
	--   老版本无条件「清空 + 关层」→ 玩家一按魅力值滤镜按钮（界面模式变为 VIEW_MODAL_LENS，
	--   会走到本函数的「离开核打击视野」分支）就被我们清掉，滤镜变成一片空白。
	if ENABLE_APPEAL_COLOR_TEST and m_layerAppeal ~= nil and m_colorOwned then
		local playerLensOn = AppealLensIsActive()
			or (m_curMode ~= nil and InterfaceModeTypes ~= nil
				and m_curMode == InterfaceModeTypes.VIEW_MODAL_LENS)
		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)
		local wasLensOn = m_lensWasOn
		m_colorOwned = false
		m_colorGroups = {}
		m_colorTimer = 0.0
		m_colorLogged = false
		m_lensWasOn = false
		if playerLensOn or wasLensOn then
			-- 玩家自己开着（或本来开着）魅力值滤镜 → 交还原版重画，不能留下空白层
			SurrenderAppealLayer("退出核打击视野")
		else
			local okOn, isOn = pcall(function() return UILens.IsLayerOn(m_layerAppeal) end)
			local okOff = true
			if okOn and isOn == true then
				okOff = Try(function() UILens.ToggleLayerOff(m_layerAppeal) end)
			end
			Logf("清理彩色图层：清空 ok=%s（%s） 关层 ok=%s 之前是开着=%s",
				tostring(okC), tostring(errC), tostring(okOff), tostring(isOn))
		end
	end
	m_markedPlots = {}
	m_entryMarked = false
end

-- ---------------------------------------------------------------- 邻居
local function Neighbor1(plot)
	local list = {}
	if plot == nil then
		return list
	end
	local okX, x = pcall(function() return plot:GetX() end)
	local okY, y = pcall(function() return plot:GetY() end)
	if not (okX and okY) then
		return list
	end
	table.insert(list, plot)

	-- ★ v0.42：改用原版 6 方向邻接。
	--   旧写法用 Map.GetPlotXY(x, y, dx, dy, 1) 遍历 8 个方向偏移 ——
	--   第 5 个参数是 ripple（地图回绕），不是"范围"。六边形地图上 4 个斜向偏移只有 2 个是相邻格，
	--   另外 2 个落在**距离 2 格**的位置 → "未知(迷雾)判定"被放大了整圈，黄色格因此明显偏多。
	--   一环的正确取法：目标格 + 6 邻 = 7 格（正好与「防空只影响周围一环」一致）。
	local dirs = nil
	if DirectionTypes ~= nil then
		dirs = {
			DirectionTypes.DIRECTION_NORTHEAST,
			DirectionTypes.DIRECTION_EAST,
			DirectionTypes.DIRECTION_SOUTHEAST,
			DirectionTypes.DIRECTION_SOUTHWEST,
			DirectionTypes.DIRECTION_WEST,
			DirectionTypes.DIRECTION_NORTHWEST,
		}
	end

	if dirs ~= nil then
		for _, d in ipairs(dirs) do
			if d ~= nil then
				local ok, p = pcall(function() return Map.GetAdjacentPlot(x, y, d) end)
				if ok and p ~= nil then
					local dup = false
					for _, q in ipairs(list) do
						if q:GetIndex() == p:GetIndex() then
							dup = true
							break
						end
					end
					if not dup then
						table.insert(list, p)
					end
				end
			end
		end
	else
		-- 兜底：DirectionTypes 不可用时退回旧写法
		for dx = -1, 1 do
			for dy = -1, 1 do
				if not (dx == 0 and dy == 0) then
					local ok, p = pcall(function() return Map.GetPlotXY(x, y, dx, dy, 1) end)
					if ok and p ~= nil then
						local dup = false
						for _, q in ipairs(list) do
							if q:GetIndex() == p:GetIndex() then
								dup = true
								break
							end
						end
						if not dup then
							table.insert(list, p)
						end
					end
				end
			end
		end
	end
	return list
end

-- ---------------------------------------------------------------- 单位取数
local function UnitsInPlot(plot)
	local list = {}
	local ok, us = pcall(function() return Units.GetUnitsInPlot(plot) end)
	if ok and type(us) == "table" then
		for _, u in ipairs(us) do
			table.insert(list, u)
		end
		return list
	end
	local okOne, one = pcall(function() return plot:GetUnit() end)
	if okOne and one ~= nil then
		table.insert(list, one)
	end
	return list
end

local function UnitInfo(unit)
	local info = { aa = 0, combat = 0, ranged = 0, bombard = 0, owner = -1, domain = nil, class = nil, row = nil, ok = false }
	local okType, uType = pcall(function() return unit:GetUnitType() end)
	if okType then
		local okRow, r = pcall(function() return GameInfo.Units[uType] end)
		info.row = okRow and r or nil
	end
	local okAA, aa = pcall(function() return unit:GetAntiAirCombat() end)
	local okC, c = pcall(function() return unit:GetCombat() end)
	local okR, r2 = pcall(function() return unit:GetRangedCombat() end)
	-- v0.47：轰炸力（轰炸机 105 / 喷气轰炸机 115）—— ⚠ 自 v0.48 起不参与比力，只写进日志对照
	local okB, bz = pcall(function() return unit:GetBombardCombat() end)
	local okO, o = pcall(function() return unit:GetOwner() end)
	info.aa = (okAA and aa) or 0
	info.combat = (okC and c) or 0
	info.ranged = (okR and r2) or 0
	info.bombard = (okB and bz) or 0
	info.owner = (okO and o) or -1
	info.domain = info.row and info.row.Domain or nil
	info.class = info.row and info.row.PromotionClass or nil
	info.ok = true
	return info
end

-- ---------------------------------------------------------------- 进攻力（单位投放）
-- ★ v0.48（用户口径纠正 v0.47 的取法）：
--   单位投放时拿去和敌方防空战斗力比拼的，是**投放平台自己的那个属性**，按平台类型分两种：
--     · 飞机（轰炸机 / 喷气轰炸机，DOMAIN_AIR）→ 用**近战（防守）力** GetCombat()
--         轰炸机 80、喷气轰炸机 85
--     · 核潜艇（DOMAIN_SEA）→ 用**远程攻击力** GetRangedCombat() → 90
--   v0.47 误按界面取攻击力的习惯取了 BombardCombat（105 / 115），已作废。
--   注意：BombardCombat 仍然记在 info.bombard 里，只用于日志对照，不参与比力。
-- ★ v0.49：《空袭攻防》5.2 / 8.1 印证了这一口径 ——
--   「飞机被防空单位反击时，比较飞机的近战力与对方的防空战斗力」；
--   「II 类空袭中核导弹的进攻力 = 核潜艇基础战斗力 + 加力因素」。
-- ⚠ 文章写「核潜艇的基础战斗力是 85」是它测试时的较早版本数据；
--   用户 2026-12-15 确认：**以当前实际数据为准** → 核潜艇取远程攻击力 90。
local function AttackStrengthOfUnit(info)
	if info == nil then
		return 3
	end
	local v = 0
	if info.domain == "DOMAIN_AIR" then
		-- 飞机：近战/防守力
		v = info.combat or 0
	else
		-- 核潜艇等水面/水下平台：远程攻击力（没有远程力时才退回近战）
		v = info.ranged or 0
		if v <= 0 then
			v = info.combat or 0
		end
	end
	if v < 3 then
		v = 3
	end
	return v
end

-- ---------------------------------------------------------------- 剩余血量 / 空袭模拟
-- 返回：剩余血量(= 最大血量 − 已受伤), 最大血量, 已受伤
local function UnitHitPoints(unit)
	local maxHP, dmg = 100, 0
	if unit ~= nil then
		local okM, mx = pcall(function() return unit:GetMaxDamage() end)
		if okM and type(mx) == "number" and mx > 0 then
			maxHP = mx
		end
		local okD, d = pcall(function() return unit:GetDamage() end)
		if okD and type(d) == "number" then
			dmg = d
		end
	end
	return maxHP - dmg, maxHP, dmg
end

-- ★ v0.49：用引擎自己的空袭模拟取「进攻方将要受到的伤害」。
--   原版 UnitPanel.lua:3902 就是这么预览的：
--     CombatManager.SimulateAttackInto( pUnit:GetComponentID(), eCombatType, locX, locY )
--   返回表里有 ATTACKER / DEFENDER / INTERCEPTOR / ANTI_AIR 四组，
--   每组带 COMBAT_STRENGTH(基础力) / STRENGTH_MODIFIER(加减力之和) / DAMAGE_TO(受到的伤害)。
--   这是唯一能把「一系列加减力因素」全部算进去的办法：政策卡、晋升、文明能力、
--   总督维克托防空计划、防空支援、拦截机…… 都由 GameCore 一次算完。
local function SimulateStrike(unit, plot, combatType)
	if unit == nil or plot == nil then
		return nil, "缺少单位或格子"
	end
	if CombatResultParameters == nil or CombatManager == nil then
		return nil, "本上下文没有 CombatResultParameters / CombatManager"
	end
	local okBusy, busy = pcall(function() return UI.IsGameCoreBusy() end)
	if okBusy and busy == true then
		return nil, "GameCore 正忙"
	end
	local ok, res = Try(function()
		return CombatManager.SimulateAttackInto(unit:GetComponentID(), combatType, plot:GetX(), plot:GetY())
	end)
	if not ok or type(res) ~= "table" then
		return nil, "SimulateAttackInto 失败：" .. tostring(res)
	end
	-- 取数全程 pcall：引擎结果表的字段万一缺失也不能把整个重算打断
	local okParse, parsed = pcall(function()
		local function num(t, k)
			if t == nil then
				return nil
			end
			local v = t[k]
			if type(v) == "number" then
				return v
			end
			return nil
		end
		local A = res[CombatResultParameters.ATTACKER]
		local D = res[CombatResultParameters.DEFENDER]
		local I = res[CombatResultParameters.INTERCEPTOR]
		local AA = res[CombatResultParameters.ANTI_AIR]
		local total = num(A, CombatResultParameters.DAMAGE_TO)
		local interDmg = num(I, CombatResultParameters.DAMAGE_TO) or 0
		local aaDmg = num(AA, CombatResultParameters.DAMAGE_TO) or 0
		if total == nil then
			total = interDmg + aaDmg
		end
		return {
			total = total,
			interceptorDamage = interDmg,
			antiairDamage = aaDmg,
			attackerStrength = num(A, CombatResultParameters.COMBAT_STRENGTH),
			attackerMod = num(A, CombatResultParameters.STRENGTH_MODIFIER),
			defenderStrength = num(D, CombatResultParameters.COMBAT_STRENGTH),
			defenderMod = num(D, CombatResultParameters.STRENGTH_MODIFIER),
		}
	end)
	if not okParse or type(parsed) ~= "table" then
		return nil, "结果解析失败：" .. tostring(parsed)
	end
	-- 结果表里连 ATTACKER 分组都没有 → 视为模拟无效（否则会误判成「0 伤害」）
	if parsed.attackerStrength == nil and parsed.attackerMod == nil and (parsed.total or 0) <= 0 then
		return nil, "结果里没有 ATTACKER 数据"
	end
	return parsed
end

-- 兜底（引擎模拟不可用时）：按《空袭攻防》5.1 的手工公式算伤害
local function DamageFromDifference(defense, attack)
	local x = (defense or 0) - (attack or 0)
	local base = (DAMAGE_BASE_LOW + DAMAGE_BASE_HIGH) / 2
	return math.ceil(base * math.exp(x * DAMAGE_EXP_K))
end

-- ★ v0.57：防守方的「通用战斗力修正」之和（政策卡 / 文明领袖那类）
--   GetAntiAirCombat() 只含「单位级防空修正」（GDR_AA_DEFENSE +20、CCB 防空导弹车 +20 等），
--   通用战斗力修正不在里面（GetCombat() 同样不含——日志 攻=85+5 里 85 才是 GetCombat）。
--   取法：① 进攻方模拟结果里顺带给出的 DEFENDER 修正之和；
--        ② 取不到就反过来，让这台防空单位自己打一次，读它的 ATTACKER 修正。
--   ⚠ 维克托「防空计划」是 MODIFIER_CITY_ADJUST_AIR_DEFENSE_BONUS（城市级对空防御），
--     只作用于 I 类（飞机），不在单位防空战斗力里，所以这里不会误加。
local function DefenderModifierSum(defenderUnit, simResult)
	if simResult ~= nil and type(simResult.defenderMod) == "number"
		and math.abs(simResult.defenderMod) <= 60 then
		return simResult.defenderMod, "模拟-防守方修正"
	end
	if defenderUnit ~= nil then
		local okP, dplot = pcall(function()
			return Map.GetPlot(defenderUnit:GetX(), defenderUnit:GetY())
		end)
		if okP and dplot ~= nil then
			local sim2 = SimulateStrike(defenderUnit, dplot,
				(CombatTypes ~= nil) and CombatTypes.RANGED or nil)
			if sim2 ~= nil and type(sim2.attackerMod) == "number"
				and math.abs(sim2.attackerMod) <= 60 then
				return sim2.attackerMod, "自身进攻模拟修正"
			end
		end
	end
	return 0, "取不到"
end


-- ---------------------------------------------------------------- 晋升 / 条件加力（★ v0.55）
-- 原版取法：unit:GetExperience():GetPromotions() → 晋升 Type 字符串数组
-- （UnitPanel.lua:2285 就是这么读的）
local function UnitPromotionSet(unit)
	local set = {}
	if unit == nil then
		return set
	end
	local ok, list = pcall(function()
		local exp = unit:GetExperience()
		if exp == nil then
			return nil
		end
		return exp:GetPromotions()
	end)
	if ok and type(list) == "table" then
		for _, p in ipairs(list) do
			if type(p) == "string" then
				set[p] = true
			end
		end
	end
	return set
end

-- 有条件的加力词条：**必须该单位真的拥有这个晋升**才生效，条件看的是「防空主体的域」，
-- 而不是「打击格是否与对方同格」。
-- DB 实查（DebugGameplay.sqlite）：
--   PROMOTION_HOMING_TORPEDOES（海军袭击者 2 级 R2「自导鱼雷」）
--     → HOMING_TORPEDOES_BONUS_VS_NAVAL = MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH, Amount = 10
--     → HOMING_TORPEDOES_REQUIREMENTS = REQUIREMENT_OPPONENT_UNIT_DOMAIN_MATCHES : DOMAIN_SEA
-- 需要新词条就往这张表里加一行。
local PROMO_DOMAIN_BONUS = {
	PROMOTION_HOMING_TORPEDOES = { amount = 10, domain = "DOMAIN_SEA", label = "自导鱼雷 R2（对海军单位 +10）" },
}

local function PromotionBonusVs(promoSet, defenderDomain)
	local bonus, label = 0, nil
	if promoSet == nil or defenderDomain == nil then
		return 0, nil
	end
	for promo, def in pairs(PROMO_DOMAIN_BONUS) do
		if promoSet[promo] == true and def.domain == defenderDomain then
			bonus = bonus + def.amount
			label = def.label
		end
	end
	return bonus, label
end

-- ---------------------------------------------------------------- 防守力（防空）
-- 返回：已见防空最高力, 已见格数, 总格数
-- ★ v0.49 三处修正（依据《空袭攻防》7.3 / 7.5 / 8.3）：
--   · 只有**自己**的防空被跳过（队友的防空照样会拦你的核弹）
--   · II 类空袭（发射井 / 核潜艇）**无视防空支援**（8.3）→ allowSupport=false，
--     此时防空力只取决于一环内最高的那个防空单位
--   · I 类空袭（飞机）才有同阵营 +5/个 支援，且**打击点所在格不计支援**（7.3）
local function DefenseStrength(plot, allowSupport)
	local candidates = {}
	local known, total = 0, 0
	local myId = LocalPlayerId()   -- 本地玩家（= 发射核弹的一方）
	local centerId = plot:GetIndex()
	for _, p in ipairs(Neighbor1(plot)) do
		total = total + 1
		if IsPlotVisible(p) then
			known = known + 1
			for _, u in ipairs(UnitsInPlot(p)) do
				local info = UnitInfo(u)
				if info.ok and info.aa and info.aa > 0 and info.domain ~= "DOMAIN_AIR" then
					if not IsOwnUnit(info.owner, myId) then
						table.insert(candidates, {
							owner = info.owner, aa = info.aa, support = 0,
							inCenter = (p:GetIndex() == centerId),
							-- ★ v0.55：防空主体的域（晋升类加力要看它，例如「对海军 +10」）
							domain = info.domain, unit = u,
						})
					end
				end
			end
		end
	end
	if #candidates == 0 then
		return 0, known, total
	end
	if allowSupport then
		for i, c in ipairs(candidates) do
			local n = 0
			for j, c2 in ipairs(candidates) do
				-- 支援只来自「打击点外一环」的格子，且只限同一玩家的单位互相支援
				if i ~= j and c2.owner == c.owner and not c2.inCenter then
					n = n + 1
				end
			end
			c.support = n * SUPPORT_BONUS
		end
	end
	local bestVal = -1
	local bestRec = nil
	for _, c in ipairs(candidates) do
		local v = c.aa + c.support
		if v > bestVal then
			bestVal = v
			bestRec = c
		end
	end
	return bestVal, known, total, bestRec
end

-- ---------------------------------------------------------------- 进攻力（发射井）
local function CityRangedStrength(pPlayer)
	local best = 3
	local ok, units = pcall(function() return pPlayer:GetUnits() end)
	if ok and units ~= nil then
		pcall(function()
			for _, u in units:Members() do
				local info = UnitInfo(u)
				if info.ok and info.domain ~= "DOMAIN_AIR" then
					local isRanged = (info.class == "PROMOTION_CLASS_RANGED")
						or (info.class == "PROMOTION_CLASS_NAVAL_RANGED")
					if isRanged and info.ranged > best then
						best = info.ranged
					end
				end
			end
		end)
	end
	return best
end

-- ★ v0.49：《空袭攻防》5.2「发射井的力 = 城市的远程力 = 核导弹的进攻力」
--   城市远程力可以直接读：市中心区域（District）的**攻击力**——
--   原版界面就是这么取的（UnitPanel.lua:2322 / 3482：pDistrict:GetAttackStrength() → RangedCombat）。
--   读不到再退回「按定义扫描」：远程力最高的陆地远程 / 海军远程单位（末日机甲不算）。
local function CityAttackStrength(pPlayer, city)
	if city ~= nil then
		local ok, v = pcall(function()
			local d = pPlayer:GetDistricts():FindID(city:GetDistrictID())
			if d == nil then
				return nil
			end
			return d:GetAttackStrength()
		end)
		if ok and type(v) == "number" and v >= 3 then
			return math.floor(v + 0.5), "市中心 District:GetAttackStrength()"
		end
	end
	return CityRangedStrength(pPlayer), "兜底：扫描本方最强远程单位"
end

-- ---------------------------------------------------------------- 收集靶标（单位投放）
-- v0.47：把滤镜推广到「喷气式轰炸机 / 轰炸机 / 核潜艇」
--   · 原版进入 WMD_STRIKE 时**只带一个参数 PARAM_WMD_TYPE**，发射平台 = 当前选中的单位
--     （WorldInput.lua:2173 OnInterfaceModeChange_WMD_Strike 用的就是 UI.GetHeadSelectedUnit()）
--   · 靶标 = UnitManager.GetOperationTargets(unit, UNITOPERATION_WMD_STRIKE, { WMD_TYPE })
--   · 进攻力 = 投放平台自己那个用来对抗防空的属性（见 AttackStrengthOfUnit：飞机取近战、核潜艇取远程）
--   · 不能用 GameInfo.Units[...].WMDCapable 做唯一门槛（UI 侧不一定有该列），
--     改用原版自己的可执行性判断 UnitManager.CanStartOperation
local function CollectUnitTargets(pPlayer, wmdIndex)
	local out = {}
	-- ★ v0.50：这些常量原来写得「直」，任何一个缺失都会抛错并被 pcall(RebuildLens) 吞掉，
	--   表现就是「滤镜完全不生效、还是原版的红」→ 现在全部防御 + 明确写日志。
	local OP_WMD = (UnitOperationTypes ~= nil and UnitOperationTypes.WMD_STRIKE) or nil
	local KEY_WMD = (UnitOperationTypes ~= nil and UnitOperationTypes.PARAM_WMD_TYPE)
		or (CityCommandTypes ~= nil and CityCommandTypes.PARAM_WMD_TYPE) or nil
	local RES_PLOTS = (UnitOperationResults ~= nil and UnitOperationResults.PLOTS) or nil
	if UnitManager == nil or OP_WMD == nil or RES_PLOTS == nil then
		Logf("单位投放：缺少必要全局 → 取不到靶标（UnitManager=%s，UnitOperationTypes.WMD_STRIKE=%s，UnitOperationResults.PLOTS=%s）",
			tostring(UnitManager ~= nil), tostring(OP_WMD), tostring(RES_PLOTS))
		return out
	end
	local params = {}
	if KEY_WMD ~= nil then
		params[KEY_WMD] = wmdIndex
	else
		Log("单位投放：找不到 PARAM_WMD_TYPE 常量（UnitOperationTypes / CityCommandTypes 都没有）→ params 为空表")
	end
	Logf("单位投放：常量 OP_WMD=%s KEY_WMD=%s RES_PLOTS=%s wmdIndex=%s",
		tostring(OP_WMD), tostring(KEY_WMD), tostring(RES_PLOTS), tostring(wmdIndex))

	local function addFromUnit(u, source)
		if u == nil then
			return 0
		end
		-- 取数整段再包一层 pcall：出错时把错误原文写进日志（不再静默失败）
		local okBody, nOrErr = pcall(function()
			local info = UnitInfo(u)
			local atk = AttackStrengthOfUnit(info)
			local uType = tostring((info.row ~= nil and info.row.UnitType) or "?")
			local label = uType .. "#" .. tostring(u:GetID())
			local ok, res = Try(function()
				return UnitManager.GetOperationTargets(u, OP_WMD, params)
			end)
			if not ok or type(res) ~= "table" then
				Logf("单位投放：平台=%s（%s）取靶标失败：%s", label, tostring(source), tostring(res))
				return 0
			end
			local plots = (RES_PLOTS ~= nil) and res[RES_PLOTS] or nil
			if type(plots) ~= "table" then
				-- 诊断：把返回表的键结构与 PLOTS 常量都写出来，方便定位（v0.50 起）
				local keys = {}
				if type(res) == "table" then
					for k, v in pairs(res) do
						table.insert(keys, tostring(k) .. "=" .. type(v))
						if #keys >= 12 then
							break
						end
					end
				end
				Logf("单位投放：平台=%s（%s）返回中没有 PLOTS（UnitOperationResults=%s，PLOTS 常量=%s，返回表键：%s）",
					label, tostring(source), tostring(UnitOperationResults ~= nil), tostring(RES_PLOTS),
					table.concat(keys, " "))
				return 0
			end
			local isAir = (info.domain == "DOMAIN_AIR")
			Logf("单位投放：平台=%s（%s）进攻力=%d（轰炸=%d 远程=%d 近战=%d）规则=%s 靶标=%d 格",
				label, tostring(source), atk, info.bombard or 0, info.ranged or 0, info.combat or 0,
				isAir and "I 类空袭（看剩余血量是否≥50）" or "II 类空袭（力差>13 即被拦）", #plots)
			for _, pid in ipairs(plots) do
				table.insert(out, {
					plotId = pid, attack = atk, label = label,
					unit = u, aircraft = isAir,
				})
			end
			return #plots
		end)
		if not okBody then
			Logf("单位投放：取靶标时出错（%s）：%s", tostring(source), tostring(nOrErr))
			return 0
		end
		return (type(nOrErr) == "number") and nOrErr or 0
	end

	-- ① 首选：当前选中的单位（原版进入本模式时它就是要发射的那一个）
	local okSel, sel = pcall(function() return UI.GetHeadSelectedUnit() end)
	Logf("单位投放：UI.GetHeadSelectedUnit() ok=%s 单位=%s", tostring(okSel), tostring(sel ~= nil))
	if okSel and sel ~= nil then
		if addFromUnit(sel, "选中单位") > 0 then
			return out
		end
	end

	-- ② 兜底：扫描本方所有「能投这枚核弹」的单位
	local okUnits, units = pcall(function() return pPlayer:GetUnits() end)
	if not okUnits or units == nil then
		return out
	end
	pcall(function()
		for _, u in units:Members() do
			if u ~= nil then
				local okCan, canDo = Try(function()
					return UnitManager.CanStartOperation(u, OP_WMD, nil, params)
				end)
				if okCan and canDo == true then
					addFromUnit(u, "扫描")
				end
			end
		end
	end)
	return out
end

local function CollectIcbmTargets(pPlayer, wmdIndex)
	local out = {}
	local okCity, city = pcall(function() return UI.GetHeadSelectedCity() end)
	if not okCity or city == nil then
		Log("ICBM 模式：未取得选中城市")
		return out
	end

	local params = {}
	params[CityCommandTypes.PARAM_WMD_TYPE] = wmdIndex
	local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
	local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
	-- 只接受合理的地图坐标（0..255），否则忽略（曾经取到过垃圾句柄）
	local function sane(v)
		return type(v) == "number" and v >= 0 and v <= 255
	end
	if okX and sane(x0) then
		params[CityCommandTypes.PARAM_X0] = x0
	end
	if okY and sane(y0) then
		params[CityCommandTypes.PARAM_Y0] = y0
	end
	Logf("ICBM 模式：城市=%s X0=%s Y0=%s", tostring(city:GetName()), tostring(x0), tostring(y0))

	local ok, res = Try(function()
		return CityManager.GetCommandTargets(city, CityCommandTypes.WMD_STRIKE, params)
	end)
	if not ok or type(res) ~= "table" then
		Logf("ICBM 模式：GetCommandTargets 失败（%s）", tostring(res))
		return out
	end
	local plots = res[CityCommandResults.PLOTS]
	if type(plots) ~= "table" then
		Log("ICBM 模式：返回中没有 PLOTS")
		return out
	end
	local attack, attackSrc = CityAttackStrength(pPlayer, city)
	Logf("ICBM 模式：进攻力(城市远程力)=%d 来源=%s 靶标=%d 格", attack, tostring(attackSrc), #plots)
	local label = "CITY:" .. tostring(city:GetName())
	for _, pid in ipairs(plots) do
		table.insert(out, { plotId = pid, attack = attack, label = label, aircraft = false })
	end
	return out
end

-- ---------------------------------------------------------------- 源格 / 模式标签
-- 弹道箭头的源格：
--   · ICBM(发射井)：接口模式参数 PARAM_X0/Y0 就是发射井所在城市坐标
--   · 单位投放：原版只带 PARAM_WMD_TYPE（WorldInput.lua:2173-2186），
--     源格只能取**当前选中单位**的坐标 —— 不修这里箭头会从第一个靶标格射出来
local function SourcePlotIndex(mode, entries)
	local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
	local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
	local function sane(v) return type(v) == "number" and v >= 0 and v <= 255 end
	if okX and okY and sane(x0) and sane(y0) then
		local okP, sp = pcall(function() return Map.GetPlot(x0, y0) end)
		if okP and sp ~= nil then
			return sp:GetIndex()
		end
	end
	if mode ~= MODE_ICBM then
		local okSel, u = pcall(function() return UI.GetHeadSelectedUnit() end)
		if okSel and u ~= nil then
			local okP, p = pcall(function() return Map.GetPlot(u:GetX(), u:GetY()) end)
			if okP and p ~= nil then
				return p:GetIndex()
			end
		end
	end
	if entries ~= nil and #entries > 0 then
		return entries[1].plotId
	end
	return -1
end

-- 日志里的模式名（单位投放时带上平台名，便于核对是哪一个在发射）
local function ModeLabel(mode, entries)
	if mode == MODE_ICBM then
		return "ICBM(发射井)"
	end
	if entries ~= nil and entries[1] ~= nil and entries[1].label ~= nil then
		return "单位投放(" .. tostring(entries[1].label) .. ")"
	end
	return "WMD(单位投放)"
end

-- ---------------------------------------------------------------- 主流程
local rankOf = { green = 3, yellow = 2, red = 1 }

local function RebuildLens(mode)
	Logf("RebuildLens 进入（mode=%s）", tostring(mode))
	local pPlayer, iPlayer = LocalPlayer()
	Logf("① LocalPlayer=%s id=%s", tostring(pPlayer ~= nil), tostring(iPlayer))
	if pPlayer == nil then
		return
	end
	Logf("② 标注图层=%s", tostring(m_layerFocus))
	if m_layerFocus == nil then
		Log("没有可用标注图层，跳过")
		return
	end

	Log("④ 解析 WMD 类型")
	-- ★ v0.51：**根本原因就在这一段**（2026-12-15 实机日志）
	--   · CityCommandTypes.PARAM_WMD_TYPE 与 UnitOperationTypes.PARAM_WMD_TYPE 是**两个不同的键**
	--     （哈希 −1480090105 / −603361542）
	--   · UI.GetInterfaceModeParameter(不存在的键) **不返回 nil，而是把那个键原样返回**
	--   实机日志：单位投放 vA=-1480090105（垃圾） vB=0（真值）；发射井 vA=0 vB=-603361542（垃圾）
	--   老代码 `(okA and vA) or (okB and vB)` 在单位投放时先读到垃圾就短路了，永远读不到真值
	--   → 把垃圾当核弹类型交给 GetOperationTargets → 返回里没有 PLOTS → 靶标 0 条 → 不涂色
	--   现在：按模式读对应的键 + **校验取值必须是 GameInfo.WMDs 里真的存在的行号**。
	local function ValidWmdIndex(v)
		if type(v) ~= "number" then
			return false
		end
		if v < 0 or v > 99 then
			return false
		end
		local rows = GameInfo.WMDs()
		if rows == nil then
			return true   -- 拿不到 WMDs 表时不做进一步校验
		end
		for row in rows do
			if row.Index == v then
				return true
			end
		end
		return false
	end
	local KEY_WMD_ICBM = (CityCommandTypes ~= nil and CityCommandTypes.PARAM_WMD_TYPE) or nil
	local KEY_WMD_UNIT = (UnitOperationTypes ~= nil and UnitOperationTypes.PARAM_WMD_TYPE) or nil
	local function ReadParam(key)
		if key == nil then
			return nil
		end
		local ok, v = pcall(function() return UI.GetInterfaceModeParameter(key) end)
		if ok and v ~= nil then
			return v
		end
		return nil
	end
	local vICBM = ReadParam(KEY_WMD_ICBM)
	local vUNIT = ReadParam(KEY_WMD_UNIT)
	Logf("⑤ 模式参数 keyICBM=%s vICBM=%s（有效=%s） keyUNIT=%s vUNIT=%s（有效=%s）",
		tostring(KEY_WMD_ICBM), tostring(vICBM), tostring(ValidWmdIndex(vICBM)),
		tostring(KEY_WMD_UNIT), tostring(vUNIT), tostring(ValidWmdIndex(vUNIT)))
	local wmdIndex, wmdSrc = nil, nil
	if mode == MODE_ICBM then
		-- 发射井：参数键是 CityCommandTypes 那个；读不到再试另一个键
		if ValidWmdIndex(vICBM) then
			wmdIndex, wmdSrc = vICBM, "CityCommandTypes.PARAM_WMD_TYPE"
		elseif ValidWmdIndex(vUNIT) then
			wmdIndex, wmdSrc = vUNIT, "UnitOperationTypes.PARAM_WMD_TYPE（备用）"
		end
	else
		-- 单位投放：参数键是 UnitOperationTypes 那个（原版 UnitPanel.lua:2571 就是用它设的）
		if ValidWmdIndex(vUNIT) then
			wmdIndex, wmdSrc = vUNIT, "UnitOperationTypes.PARAM_WMD_TYPE"
		elseif ValidWmdIndex(vICBM) then
			wmdIndex, wmdSrc = vICBM, "CityCommandTypes.PARAM_WMD_TYPE（备用）"
		end
	end
	if wmdIndex == nil then
		-- 兜底：本方手里真有的那一种核弹
		local okW, wmds = pcall(function() return pPlayer:GetWMDs() end)
		if okW and wmds ~= nil then
			for row in GameInfo.WMDs() do
				local okCnt, cnt = pcall(function() return wmds:GetWeaponCount(row.Index) end)
				if okCnt and cnt and cnt > 0 then
					wmdIndex, wmdSrc = row.Index, "兜底：本方持有的核弹（" .. tostring(row.WeaponType) .. "）"
					break
				end
			end
		end
	end
	if wmdIndex == nil then
		Log("RebuildLens：找不到可用核弹类型，跳过")
		return
	end
	Logf("⑤ 采用 WMD 类型=%s（来源：%s）", tostring(wmdIndex), tostring(wmdSrc))

	Log("[1/4] 准备取靶标")
	local entries
	if mode == MODE_ICBM then
		entries = CollectIcbmTargets(pPlayer, wmdIndex)
	else
		entries = CollectUnitTargets(pPlayer, wmdIndex)
	end
	Logf("[2/4] 靶标取回：%d 条", #entries)
	if #entries == 0 then
		Log("RebuildLens：没有拿到任何靶标，跳过涂色")
		return
	end

	local best = {}
	local nTargets, nGreen, nRed, nYellow, nSeenTiles = 0, 0, 0, 0, 0
	-- ★ v0.49 统计与抽样日志（用来核对判定是否与实机一致）
	local nAir, nAirSim, nAirFail = 0, 0, 0
	local nSub, nSubSim, nSubFail = 0, 0, 0
	local nSubPromo = 0
	local subPromoLabel = nil
	-- ★ v0.56/57：按「防空主体单位 ID」缓存 II 类判定用的两样东西：
	--   进攻方（核潜艇）的力、以及防守方的通用修正之和（同一台防空主体只算一次）
	local subAtkCache = {}
	local nSubSimDef, nSubFallbackDef = 0, 0
	local subSrcSample = nil
	local subSrcCount = 0
	local nDefModDefs = 0
	local defModSample = nil
	-- ★ v0.53：打击格本身就站着防空单位的那种格子（用户实测这类格子要比近战力）
	local nAirCenter, nAirCenterFix = 0, 0
	local airWorstHP, airWorstPlot = nil, nil
	local airWorstInfo = nil
	local nRedByRule, nRedByHP = 0, 0
	local tStart = (os ~= nil and os.clock ~= nil) and os.clock() or nil
	for _, e in ipairs(entries) do
		if Map.IsPlot(e.plotId) then
			nTargets = nTargets + 1
			local plot = Map.GetPlotByIndex(e.plotId)
			-- I 类（飞机）才有防空支援；II 类（发射井/核潜艇）无视支援
			local def, known, total, defRec = DefenseStrength(plot, e.aircraft == true)
			local atk = e.attack or 3
			local verdict = nil
			local redBy = nil
			if e.aircraft then
				-- ================= ★ v0.49：飞机投核 —— I 类空袭，结算后看剩余血量 =================
				--   规则（《空袭攻防》8.1）：飞机按 I 类空袭流程结算（拦截机 → 陆海防空 → 目标），
				--   结算后**剩余血量 ≥ 50 → 投弹成功**；< 50 → 被拦截。
				--   加减力因素（晋升/政策卡/文明能力/维克托/防空支援…）用引擎自己的模拟取。
				--   ⚠ 待补（用户 2026-12-15：之后再做）：「超级堡垒」PROMOTION_SUPERFORTRESS
				--     （轰炸机 4 级，Level=4 Column=2）会**豁免半血判定** —— 只要没被击落
				--     （剩余血量 > 0）核打击就算成功。取晋升列表的 API：
				--     unit:GetExperience():GetPromotions()（原版 UnitPanel.lua:2285 同源）。
				nAir = nAir + 1
				local hpNow = UnitHitPoints(e.unit)
				local dmg, sim = nil, nil
				local simRes, simWhy = SimulateStrike(e.unit, plot)
				if simRes ~= nil then
					sim = simRes
					dmg = simRes.total or 0
					nAirSim = nAirSim + 1
				else
					-- 兜底：手工公式（只有基础力，没有全部加减力）
					dmg = DamageFromDifference(def, atk)
					nAirFail = nAirFail + 1
				end
				-- ================= ★ v0.53：打击格本身就是防空单位的格子 =================
				--   用户 2026-12-15 实测：防空导弹车自己那一格，实机是拦得住的，引擎模拟却判成「能打」。
				--   因为模拟在「目标就是那个防空单位」时用的是飞机**轰炸力**（喷气轰炸机 115）
				--   vs 防空 125 → 力差 10 → 伤害 44 → 剩余 56 → 能打；
				--   而实机这一格比的仍是飞机**近战力**（85）vs 防空（125）→ 力差 40 → 伤害 147 → 被拦。
				--   处理：这一格另按近战力用 5.1 公式算一遍，与模拟值取更坏的那个。
				local centerAA = false
				local myIdC = LocalPlayerId()
				for _, cu in ipairs(UnitsInPlot(plot)) do
					local ci = UnitInfo(cu)
					if ci.ok and (ci.aa or 0) > 0 and ci.domain ~= "DOMAIN_AIR"
						and not IsOwnUnit(ci.owner, myIdC) then
						centerAA = true
						break
					end
				end
				if centerAA then
					nAirCenter = nAirCenter + 1
					-- ★ v0.56：这里的「近战力」也要带上升降力修正（政策卡/文明/晋升），
					--   修正量取引擎模拟给出的 ATTACKER 修正之和（只有基础力会在边界上误判）
					local atkMelee = atk + (((sim ~= nil) and sim.attackerMod) or 0)
					local dmgMelee = DamageFromDifference(def, atkMelee)   -- atk 对飞机＝近战力
					if dmgMelee > dmg then
						dmg = dmgMelee
						nAirCenterFix = nAirCenterFix + 1
					end
				end
				local remain = (hpNow or 100) - dmg
				if remain < HP_THRESHOLD then
					verdict = "red"
					redBy = "HP"
				elseif known < total then
					verdict = "yellow"       -- 血量够，但一环有迷雾，可能藏着更强的防空
				else
					verdict = "green"
				end
				if airWorstHP == nil or remain < airWorstHP then
					airWorstHP, airWorstPlot = remain, e.plotId
					airWorstInfo = {
						hp = hpNow, dmg = dmg, def = def, atk = atk,
						sim = sim, why = simWhy, remain = remain,
					}
				end
			else
				-- ================= II 类空袭（发射井 / 核潜艇）=================
				--   规则（《空袭攻防》8.3）：防空方**高于进攻方 13 力以上**（不含 13）才能拦截；
				--   无视防空支援，只比一环内最高的那个防空单位。
				--   ★ v0.54：**不能**按格子做引擎模拟。
				--     模拟＝「对该格做一次远程攻击」，进攻力会随**目标类型**变化
				--     （对海军单位的加力只在打到舰船时才生效）→ 同一个防空单位的
				--     「自己那格」与「周围一环」会算出两个进攻力 → 判定不一致。
				--     用户 2026-12-15 实测：导弹巡洋舰周围一环判拦截、它自己那格却判能打。
				--   　 II 类空袭的进攻力是**平台自身的一个定值**（发射井=城市远程力，
				--     核潜艇=基础战斗力），与打哪一格无关 → 直接用 e.attack，不做按格模拟。
				if e.unit ~= nil then
					nSub = nSub + 1
				end
				-- ★ v0.56/57：II 类空袭的进攻力与防守方修正，都按**防空主体**取（不按打击格取，v0.54 的教训）。
				--   同一台防空主体在整个视角里只算一次（按单位 ID 缓存）→ 中心格与周围一环必然同结果。
				local dUnit, dKey = nil, "none"
				if defRec ~= nil and defRec.unit ~= nil then
					dUnit = defRec.unit
					local okID, did = pcall(function() return dUnit:GetID() end)
					if okID and did ~= nil then
						dKey = tostring(did)
					end
				end
				local hit = subAtkCache[dKey]
				if hit == nil then
					local val, src = atk,
						(e.unit ~= nil) and "未模拟（核潜艇＝基础力）" or "未模拟（发射井＝城市远程力）"
					local dMod, dModSrc = 0, "无防空主体"
					local simU = nil
					if dUnit ~= nil then
						local okP, dplot = pcall(function()
							return Map.GetPlot(dUnit:GetX(), dUnit:GetY())
						end)
						if okP and dplot ~= nil then
							local simOk = false
							if e.unit ~= nil then
								-- ① 进攻方（核潜艇）：对防空主体所在格模拟一次，取「力 + 修正」
								simU = SimulateStrike(e.unit, dplot,
									(CombatTypes ~= nil) and CombatTypes.RANGED or nil)
								if simU ~= nil and simU.attackerStrength ~= nil then
									local v = simU.attackerStrength + (simU.attackerMod or 0)
									if v >= 3 then
										val = v
										simOk = true
										src = string.format("引擎模拟（攻=%s 修正=%s）",
											tostring(simU.attackerStrength), tostring(simU.attackerMod))
									end
								end
								if not simOk then
									-- 兜底：基础力 + 晋升表（PROMOTION_HOMING_TORPEDOES vs DOMAIN_SEA +10）
									local promoSet = UnitPromotionSet(e.unit)
									local bonus, bonusLabel = PromotionBonusVs(promoSet, defRec.domain)
									val = atk + bonus
									src = "兜底：基础力 " .. tostring(atk) .. " + 晋升表 " .. tostring(bonus)
									if bonus ~= 0 then
										subPromoLabel = bonusLabel
										nSubPromo = nSubPromo + 1
									end
								end
							end
							-- ② 防守方：政策卡 / 文明领袖那类通用战斗力修正（单位级防空修正已在 def 里）
							dMod, dModSrc = DefenderModifierSum(dUnit, simU)
						end
					end
					if e.unit ~= nil then
						if src:find("引擎模拟") ~= nil then
							nSubSimDef = nSubSimDef + 1
						else
							nSubFallbackDef = nSubFallbackDef + 1
						end
					end
					hit = { val = val, src = src, defMod = dMod, defSrc = dModSrc }
					subAtkCache[dKey] = hit
					-- 日志样本最多记 8 段，避免防空主体很多时刷屏
					if subSrcCount < 8 then
						subSrcCount = subSrcCount + 1
						local piece = src .. "；防守方修正 " .. tostring(dMod) .. "（" .. tostring(dModSrc) .. "）"
						subSrcSample = (subSrcSample or "") .. (subSrcSample and "｜" or "") .. piece
					end
					if dMod ~= 0 then
						nDefModDefs = nDefModDefs + 1
						defModSample = tostring(dMod) .. "（" .. tostring(dModSrc) .. "）"
					end
				end
				atk = hit.val
				if hit.defMod ~= nil and hit.defMod ~= 0 then
					def = def + hit.defMod
				end
				if (def - atk) > MARGIN then
					verdict = "red"
					redBy = "RULE"
				elseif known < total then
					verdict = "yellow"
				else
					verdict = "green"
				end
			end
			if verdict == "red" then
				nRed = nRed + 1
				if redBy == "HP" then
					nRedByHP = nRedByHP + 1
				else
					nRedByRule = nRedByRule + 1
				end
			elseif verdict == "yellow" then
				nYellow = nYellow + 1
			else
				nGreen = nGreen + 1
			end
			if known > 0 then
				nSeenTiles = nSeenTiles + 1
			end
			local cur = best[e.plotId]
			if cur == nil or rankOf[verdict] > rankOf[cur.rank] then
				best[e.plotId] = { rank = verdict }
			end
		end
	end

	-- ================= 设计（2026-12-14 最终定型）=================
	-- 需求：**只标"一定会被拦截"的格子**；没有防空情报/没有防空单位时什么都不画。
	-- 手段：原版自己的"目标瞄准框"
	--     UILens.FocusHex(m_layerFocus, plotId)   -- m_layerFocus = CreateLensLayerHash("Attack_Range")
	--   原版鼠标悬停到可打击目标上时打的就是这个框（WorldInput.lua:1625），
	--   它画在 Attack_Range 层，和射程红圈（Hex_Coloring_Attack）、弹道箭头互不干扰，
	--   退出时用 UILens.UnFocusHex 逐格撤掉即可。
	--   我们完全不写入任何彩色/攻击图层，因此不会破坏原版滤镜。
	-- ============================================================
	local bags = { green = {}, red = {}, yellow = {} }
	for plotId, info in pairs(best) do
		table.insert(bags[info.rank], plotId)
	end
	Logf("分类结果：能打=%d 不确定(视野不全)=%d 会被拦截=%d（靶标 %d）",
		#bags.green, #bags.yellow, #bags.red, nTargets)
	if nAir > 0 then
		Logf("航空核打击：飞机类靶标=%d，引擎模拟成功=%d 失败(用兜底公式)=%d；被拦截中 血量判定=%d / 力差判定=%d",
			nAir, nAirSim, nAirFail, nRedByHP, nRedByRule)
		if airWorstInfo ~= nil then
			local wp = Map.GetPlotByIndex(airWorstPlot)
			local s = airWorstInfo.sim
			Logf("最危险的靶标 (%s,%s)：当前血量=%s 本次伤害=%s → 剩余=%s（阈值 %d）；防空力=%s 进攻力=%s%s",
				tostring(wp ~= nil and wp:GetX() or "?"), tostring(wp ~= nil and wp:GetY() or "?"),
				tostring(airWorstInfo.hp), tostring(airWorstInfo.dmg), tostring(airWorstInfo.remain),
				HP_THRESHOLD, tostring(airWorstInfo.def), tostring(airWorstInfo.atk),
				s ~= nil
					and string.format("｜模拟：攻=%s+%s 守=%s+%s 拦截机伤=%s 防空伤=%s",
						tostring(s.attackerStrength), tostring(s.attackerMod),
						tostring(s.defenderStrength), tostring(s.defenderMod),
						tostring(s.interceptorDamage), tostring(s.antiairDamage))
					or ("｜模拟不可用：" .. tostring(airWorstInfo.why)))
		end
	end
	if nAirCenter > 0 then
		Logf("航空核打击（v0.53 中心防空格）：打击格内有防空单位=%d 格，其中按「近战力 vs 防空力」抬高过伤害=%d 格",
			nAirCenter, nAirCenterFix)
	end
	if nSub > 0 then
		Logf("核潜艇投放：靶标=%d，基础进攻力=%s；防空主体 %d 台（引擎模拟取到加力 %d 台 / 退回兜底 %d 台）；晋升表命中 %d 次（%s）",
			nSub, tostring((entries[1] ~= nil and entries[1].attack) or 0), nSubSimDef + nSubFallbackDef,
			nSubSimDef, nSubFallbackDef, nSubPromo,
			tostring(subPromoLabel or "未触发"))
		if subSrcSample ~= nil then
			Logf("II 类比力来源：%s", subSrcSample)
		end
	end
	if nDefModDefs > 0 then
		Logf("防守方加力：有 %d 台防空主体吃到了通用战斗力修正（例：%s）；单位级防空修正已含在 GetAntiAirCombat() 里",
			nDefModDefs, tostring(defModSample))
	end
	if tStart ~= nil and os ~= nil and os.clock ~= nil then
		Logf("（判定用时 %.2f 秒）", os.clock() - tStart)
	end

	-- ★ v0.42：打印「会被拦截」组的坐标（最多 20 个），便于在游戏里核对红格位置
	if #bags.red > 0 then
		local parts = {}
		for i, pid in ipairs(bags.red) do
			if i > 20 then
				table.insert(parts, "…")
				break
			end
			local p = Map.GetPlotByIndex(pid)
			if p ~= nil then
				table.insert(parts, string.format("(%d,%d)", p:GetX(), p:GetY()))
			end
		end
		Logf("被拦截格坐标：%s", table.concat(parts, " "))
	end

	-- ================= ★★ v0.29 决定性实验分支 =================
	if ENABLE_APPEAL_COLOR_TEST then
		if m_entryMarked then
			return
		end
		m_entryMarked = true
		if m_layerAppeal == nil then
			Log("警告：彩色图层哈希不可用，跳过实验")
			return
		end

		-- ① 先打开图层：让原版 SetAppealHexes() 把它的配色画完
		--    ⚠ 记下它本来是不是已经开着（玩家自己开魅力值滤镜的情况），退出时要还原
		local okWas, wasOn = pcall(function() return UILens.IsLayerOn(m_layerAppeal) end)
		m_lensWasOn = (okWas and wasOn == true)
		-- ★ v0.52：诊断——IsLensActive("Appeal") 是否会被 ToggleLayerOn 带起来（决定交还逻辑的判据）
		if m_colorSawLensActive == nil then
			m_colorSawLensActive = AppealLensIsActive()
		end
		Logf("① 彩色图层原状态：开着=%s（IsLensActive(Appeal)=%s）",
			tostring(m_lensWasOn), tostring(m_colorSawLensActive))
		if not m_lensWasOn then
			-- 层是我们开的 → 接下来那一次 LensLayerOn 事件属于我们（外部来的就是玩家的滤镜）
			m_selfLensOn = m_selfLensOn + 1
		end
		local okOn, errOn = Try(function() UILens.ToggleLayerOn(m_layerAppeal) end)
		Logf("① 打开彩色图层：ok=%s（%s）｜开完 IsLensActive(Appeal)=%s（ToggleLayerOn 会不会把滤镜拽起来，看这一项）",
			tostring(okOn), tostring(errOn), tostring(AppealLensIsActive()))
		if not okOn then
			m_selfLensOn = m_selfLensOn - 1
			return
		end
		-- ★ v0.52：从这一刻起这一层由本模组占用 —— 只有占用者才有权清理/关层
		m_colorOwned = true

		-- ② 清掉原版刚画的内容（这一层我们独占）
		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)
		Logf("② 清空彩色图层：ok=%s（%s）", tostring(okC), tostring(errC))

		-- ③ 用官方命名颜色上色
		local groups = {
			{ ids = bags.green, name = "能打",
			  cname = DEBUG_NAMED_ONLY and DEBUG_NAME_SAFE or COLOR_NAME_SAFE, alpha = ALPHA_SAFE, rgb = RGB_SAFE },
			{ ids = bags.yellow, name = "不确定",
			  cname = DEBUG_NAMED_ONLY and DEBUG_NAME_RISK or COLOR_NAME_RISK, alpha = ALPHA_RISK, rgb = RGB_RISK },
			{ ids = bags.red, name = "被拦截",
			  cname = DEBUG_NAMED_ONLY and DEBUG_NAME_BLOCKED or COLOR_NAME_BLOCKED, alpha = ALPHA_BLOCKED, rgb = RGB_BLOCKED },
		}
		for _, g in ipairs(groups) do
			if #g.ids > 0 then
				local color = TintedColor(g.cname, g.alpha, g.rgb)
				Logf("③ %s：颜色名=%s alpha=0x%02X 目标RGB=%s,%s,%s 值=%s", g.name, g.cname, g.alpha,
					g.rgb and tostring(g.rgb.r) or "?", g.rgb and tostring(g.rgb.g) or "?",
					g.rgb and tostring(g.rgb.b) or "?", tostring(color))
				if color ~= nil then
					local okP, errP = Try(function()
						UILens.SetLayerHexesColoredArea(m_layerAppeal, iPlayer, g.ids, color)
					end)
					Logf("③ %s：写入 %d 格 ok=%s（%s）", g.name, #g.ids, tostring(okP), tostring(errP))
				end
			end
		end

		-- ④ 去掉原版的红色底色，但保留弹道箭头/边框：
		--    原版 SelectedUnit.lua:144 的写法就是「空格子表 + 只给变体」——
		--    填充按格子表绘制，变体只负责附加美术，所以传 {} 就只剩箭头。
		local srcPlotIndex = SourcePlotIndex(mode, entries)

		local kVars = {}
		for _, e in ipairs(entries) do
			table.insert(kVars, { "AttackRange_Target", srcPlotIndex, e.plotId })
		end
		local okC2, errC2 = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		if ENABLE_BORDER_TEST then
			-- 画白色射程边框：格子表 + AttackBorder 变体
			local borderPlots, kBorderVars = {}, {}
			for _, e in ipairs(entries) do
				table.insert(borderPlots, e.plotId)
				table.insert(kBorderVars, { BORDER_VARIANT, srcPlotIndex, e.plotId })
			end
			local okC2, errC2 = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
			Logf("④ 清掉原版红底：ok=%s（%s）", tostring(okC2), tostring(errC2))
			local okB, errB = Try(function()
				UILens.SetLayerHexesArea(m_layerPaint, iPlayer, borderPlots, kBorderVars)
			end)
			Logf("④ 画白色边框：%d 格 变体=%s ok=%s（%s）",
				#borderPlots, BORDER_VARIANT, tostring(okB), tostring(errB))
		else
			-- 回到「只留箭头」的写法（原版 SelectedUnit.lua:144：空格子表 + 只给变体）
			local kArrowVars = {}
			for _, e in ipairs(entries) do
				table.insert(kArrowVars, { "AttackRange_Target", srcPlotIndex, e.plotId })
			end
			local okC3, errC3 = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
			Logf("④ 清掉原版红底：ok=%s（%s）", tostring(okC3), tostring(errC3))
			local okV, errV = Try(function()
				UILens.SetLayerHexesArea(m_layerPaint, iPlayer, {}, kArrowVars)
			end)
			Logf("④ 只保留箭头（空格子表 + %d 个变体）：ok=%s（%s）", #kArrowVars, tostring(okV), tostring(errV))
		end

		Logf("v0.30：能打(绿)=%d 不确定(黄)=%d 被拦截(红)=%d（彩色图层 %s；原版红底已撤，箭头保留）",
			#bags.green, #bags.yellow, #bags.red, APPEAL_LAYER_NAME)

		-- 登记重涂表：这一层会被原版反复重画，必须定时补写
		m_colorGroups = {}
		for _, g in ipairs(groups) do
			if #g.ids > 0 then
				table.insert(m_colorGroups, { ids = g.ids, cname = g.cname, name = g.name, alpha = g.alpha, rgb = g.rgb })
			end
		end
		m_colorPlayer = iPlayer
		m_colorTimer = COLOR_REFRESH_SECONDS   -- 立刻补一次
		Logf("登记重涂：%d 组，每 %.2f 秒补写一次", #m_colorGroups, COLOR_REFRESH_SECONDS)
		return
	end
	-- ================= v0.29 实验分支结束 =================

-- ================= ★ v0.28：用自带美术变体实现三色 =================
	-- 原版这层的颜色是 artdef 烘焙值，Lua 改不了（v0.24 证伪）。
	-- 所以本模组自带一份 ArtDefs/Overlay.artdef，克隆原版 AttackRange_Target 得到两个新变体：
	--     CCB_NukeSafe = 绿 rgb(60,220,90)    能打进去
	--     CCB_NukeRisk = 黄 rgb(245,200,40)   视野不全，无法确定
	-- 红色（确定被拦截）沿用原版 AttackRange_Target。
	-- 写入方式与原版完全一致：SetLayerHexesArea(层, 玩家, 格表, {变体名, 源格, 格})。
	if ENABLE_ART_PAINT then
		if m_entryMarked then
			return
		end
		m_entryMarked = true
		if m_layerPaint == nil then
			Log("警告：射程图层哈希不可用，跳过三色绘制")
			return
		end

		local srcPlotIndex = SourcePlotIndex(mode, entries)

		local bases = {
			{ ids = bags.green, art = ART_SAFE, name = "能打(绿)" },
			{ ids = bags.yellow, art = ART_RISK, name = "不确定(黄)" },
			{ ids = bags.red, art = ART_BLOCKED, name = "被拦截(红)" },
		}
		local plotList, variations = {}, {}
		for _, b in ipairs(bases) do
			if #b.ids > 0 then
				Logf("三色·%s：%d 格，变体=%s", b.name, #b.ids, b.art)
				for _, pid in ipairs(b.ids) do
					table.insert(plotList, pid)
					table.insert(variations, { b.art, srcPlotIndex, pid })
				end
			end
		end

		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		Logf("清空射程图层：ok=%s（%s）", tostring(okC), tostring(errC))

		local okP2, errP2 = Try(function()
			UILens.SetLayerHexesArea(m_layerPaint, iPlayer, plotList, variations)
		end)
		Logf("三色绘制完成：%d 格 ok=%s（%s）", #plotList, tostring(okP2), tostring(errP2))

		Logf("核打击视角 v0.28：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d（自带美术变体）",
			ModeLabel(mode, entries),
			nTargets, nSeenTiles, nGreen, nYellow, nRed)
		return
	end
	-- ================= 三色绘制分支结束 =================

	-- ================= ★ v0.24 实验分支：变体表补 TintColor =================
	-- 用原版自己的写入方式重画整个靶标列表，但给每个格子的变体表末位追加一个颜色数字：
	--     { "AttackRange_Target", 源格, 格, 颜色 }
	-- 若引擎按 artdef 参数表解析，这个颜色应能覆盖 TintColor(202,37,39) → 得到三色。
	-- 若无效 → 仍然是原版红（说明该参数无法从 Lua 侧覆盖）。
	-- 若崩溃 → 说明末位放数字是非法类型（本身也是有效结论）。
	if ENABLE_TINT_TEST then
		if m_entryMarked then
			return
		end
		m_entryMarked = true
		if m_layerPaint == nil then
			Log("警告：射程图层哈希不可用，跳过实验绘制")
			return
		end

		-- 源格（原版用它做弹道方向参数）
		local srcPlotIndex = SourcePlotIndex(mode, entries)

		local allPlots = { bags.green, bags.yellow, bags.red }
		local tints = { TINT_GREEN, TINT_YELLOW, TINT_RED }
		local names = { "能打(绿)", "不确定(黄)", "被拦截(红)" }
		local plotList, variations = {}, {}
		for gi = 1, 3 do
			local ids = allPlots[gi]
			if #ids > 0 then
				Logf("变体颜色·%s：%d 格，末位颜色=0x%08X，变体样例={%q, %s, <格>, 0x%08X}",
					names[gi], #ids, tints[gi], "AttackRange_Target", tostring(srcPlotIndex), tints[gi])
				for _, pid in ipairs(ids) do
					table.insert(plotList, pid)
					table.insert(variations, { "AttackRange_Target", srcPlotIndex, pid, tints[gi] })
				end
			end
		end

		-- 先清空原版写入的那圈红，避免两层叠加
		local okC, errC = Try(function() UILens.ClearLayerHexes(m_layerPaint) end)
		Logf("清空射程图层：ok=%s（%s）", tostring(okC), tostring(errC))

		local okP2, errP2 = Try(function()
			UILens.SetLayerHexesArea(m_layerPaint, iPlayer, plotList, variations)
		end)
		Logf("重画射程图层（带 TintColor 参数）：%d 格 ok=%s（%s）", #plotList, tostring(okP2), tostring(errP2))

		Logf("核打击视角 v0.24 实验：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d",
			ModeLabel(mode, entries),
			nTargets, nSeenTiles, nGreen, nYellow, nRed)
		return
	end
	-- ================= 实验分支结束 =================

	if m_entryMarked then
		return
	end
	m_entryMarked = true
	pcall(ClearMarks)

	-- ---------------- 标注方式②：战略地图文本 ----------------
	if ENABLE_TEXT_MARK then
		local list, texts = nil, nil
		if DEBUG_TEXT_SAMPLE > 0 then
			-- 调试：优先挑**离发射井最近**的靶标格，方便一眼找到
			local ox, oy = nil, nil
			do
				local okX, x0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_X0) end)
				local okY, y0 = pcall(function() return UI.GetInterfaceModeParameter(CityCommandTypes.PARAM_Y0) end)
				local function sane(v) return type(v) == "number" and v >= 0 and v <= 255 end
				if okX and okY and sane(x0) and sane(y0) then
					ox, oy = x0, y0
				end
			end
			local cand = {}
			for _, e in ipairs(entries) do
				local plot = Map.GetPlotByIndex(e.plotId)
				if plot ~= nil then
					local px, py = plot:GetX(), plot:GetY()
					local dist = 0
					if ox ~= nil then
						local dx, dy = px - ox, py - oy
						dist = dx * dx + dy * dy
					end
					table.insert(cand, { plotId = e.plotId, dist = dist })
				end
			end
			table.sort(cand, function(a, b) return a.dist < b.dist end)
			list, texts = {}, {}
			for i = 1, math.min(#cand, DEBUG_TEXT_SAMPLE) do
				list[i] = cand[i].plotId
				texts[i] = DEBUG_TEXTS[((i - 1) % #DEBUG_TEXTS) + 1]
			end
			Logf("【调试】文本标注样本 %d 格（选离发射井最近的格子；不做「一定会被拦截」过滤，只为验证能否显示）", #list)
		else
			list = bags.red
		end

		if #list == 0 then
			Log("没有「一定会被拦截」的格子（无防空情报或无防空单位）→ 不写任何标注，原版滤镜保持原样")
			m_textPlots = {}
		else
			-- 记下来交给每帧回调「反复补字」，让文字看起来常驻（AddWorldViewText 本身是飘字）
			m_textPlots = {}
			for i, plotId in ipairs(list) do
				table.insert(m_textPlots, {
					plotId = plotId,
					text = (texts and texts[i]) or TEXT_MARK,
				})
			end
			m_textTimer = TEXT_REFRESH_SECONDS   -- 立即补一次
			Logf("文本标注：登记 %d 格，每 %.1f 秒重写一次以保持常驻", #m_textPlots, TEXT_REFRESH_SECONDS)
		end
	end

	-- ---------------- 标注方式①：瞄准框（v0.25 已证伪，默认关闭） ----------------
	if not ENABLE_MARK then
		Logf("核打击视角已更新：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d",
			ModeLabel(mode, entries),
			nTargets, nSeenTiles, nGreen, nYellow, nRed)
		return
	end

	if m_layerFocus == nil then
		Log("警告：标注图层哈希不可用，跳过瞄准框标注")
		return
	end

	-- 决定要标注哪些格子
	local markList = bags.red
	if DEBUG_MARK_ALL then
		markList = {}
		for _, group in ipairs({ bags.green, bags.yellow, bags.red }) do
			for _, pid in ipairs(group) do
				table.insert(markList, pid)
			end
		end
		Logf("【调试】DEBUG_MARK_ALL=true → 标注全部 %d 个靶标格（仅用于验证瞄准框能否渲染）", #markList)
	end

	if #markList == 0 then
		Log("没有「一定会被拦截」的格子（无防空情报或无防空单位）→ 不做任何标注，原版滤镜保持原样")
		return
	end

	Logf("[4/4] 开始标注：%d 个格子", #markList)
	local nOk = 0
	for _, plotId in ipairs(markList) do
		local ok = Try(function() UILens.FocusHex(m_layerFocus, plotId) end)
		if ok then
			table.insert(m_markedPlots, plotId)
			nOk = nOk + 1
		end
	end
	Logf("标注完成：成功 %d / %d 格", nOk, #markList)

	Logf("核打击视角已更新：模式=%s 靶标=%d 可见格=%d → 能打=%d 不确定=%d 被拦截=%d（%s）",
		ModeLabel(mode, entries),
		nTargets, nSeenTiles, nGreen, nYellow, nRed,
		DEBUG_MARK_ALL and "调试：全标" or "只标必被拦截项")
end

-- ---------------------------------------------------------------- 触发
-- 本上下文没有 UI.GetInterfaceMode（实测调用抛 "function expected instead of nil"），
-- 因此优先用 Events.InterfaceModeChanged 送进来的参数自己记。
local function CurrentMode()
	if m_curMode ~= nil then
		return m_curMode
	end
	local ok, m = pcall(function() return UI.GetInterfaceMode() end)
	if ok then
		return m
	end
	return nil
end

local function IsNukeMode(m)
	if m == nil then
		return false
	end
	if MODE_UNIT ~= nil and m == MODE_UNIT then
		return true
	end
	if MODE_ICBM ~= nil and m == MODE_ICBM then
		return true
	end
	return false
end

-- ★ v0.50：pcall 包一层并记录错误 —— 静默失败是这次「喷气式轰炸机不生效」排查的最大障碍
local function SafeCall(fn, a, tag)
	local ok, err = pcall(fn, a)
	if not ok then
		Logf("出错（%s）：%s", tostring(tag), tostring(err))
	end
	return ok
end

local PENDING_NONE, PENDING_PAINT, PENDING_CLEAN = 0, 1, 2
local CLEAN_DELAY_SECONDS = 0.25
local CLEAN_DELAY_MAX_FRAMES = 20

local function QueuePaint(mode, why)
	m_pendingKind = PENDING_PAINT
	m_pendingRebuild = mode
	m_pendingFrames = 0
	m_pendingElapsed = 0.0
	Logf("（%s）已排队涂色：等原版把图层画完（%.1f 秒 / %d 帧上限）",
		why, REBUILD_DELAY_SECONDS, REBUILD_DELAY_MAX_FRAMES)
end

local function QueueClean(why)
	if m_pendingKind == PENDING_CLEAN then
		return
	end
	m_pendingKind = PENDING_CLEAN
	m_pendingRebuild = nil
	m_pendingFrames = 0
	m_pendingElapsed = 0.0
	Logf("（%s）已排队清理", why)
end

-- ---------------------------------------------------------------- 重涂（防被原版覆盖）
-- 原版 MinimapPanel 会在 Events.LensLayerOn 里把这一层按魅力值配色重画一遍，
-- 而该事件是**延迟派发**的 → 它的重画发生在我们上色之后。我们也订阅同一事件，
-- 由于本上下文比 MinimapPanel 晚加载，处理器排在它之后 → 补写落在原版重画之后。
local function RepaintColors(why)
	-- ★ v0.52：不是我们占用的层，一律不写（玩家的魅力值滤镜绝不能被我们覆盖）
	if not m_colorOwned then
		return
	end
	if #m_colorGroups == 0 or m_layerAppeal == nil then
		return
	end
	-- ★ v0.52：已经不在核打击视野里 → 立刻撒手，别去盖原版的魅力配色
	if not IsNukeMode(m_curMode) then
		SurrenderAppealLayer("已离开核打击视野，停止补写")
		return
	end
	-- 先清空：SetLayerHexesColoredArea 是追加语义，不清就会越叠越实
	Try(function() UILens.ClearLayerHexes(m_layerAppeal) end)
	local nWrote = 0
	for _, g in ipairs(m_colorGroups) do
		local color = TintedColor(g.cname, g.alpha, g.rgb)
		if color ~= nil then
			local ok = Try(function()
				UILens.SetLayerHexesColoredArea(m_layerAppeal, m_colorPlayer, g.ids, color)
			end)
			if ok then
				nWrote = nWrote + 1
			end
		end
	end
	Logf("补写三色（%s）：%d / %d 组", tostring(why), nWrote, #m_colorGroups)
end

local function OnLensLayerOnLocal(layerNum)
	if m_layerAppeal == nil or layerNum ~= m_layerAppeal then
		return
	end
	if not m_colorOwned then
		return
	end
	if m_selfLensOn > 0 then
		-- 这次「图层打开」是本模组自己触发的（核打击视野里上三色）
		m_selfLensOn = m_selfLensOn - 1
		if #m_colorGroups > 0 then
			RepaintColors("LensLayerOn")
		end
		return
	end
	-- ★ v0.52：不是我们触发的。还在核打击视野里、魅力值滤镜也没激活 → 当成引擎重放，补写即可
	--   （谨慎起见：绝不因为一次多余事件就把玩家拽进魅力值滤镜）
	if IsNukeMode(m_curMode) and not AppealLensIsActive() then
		if #m_colorGroups > 0 then
			RepaintColors("LensLayerOn（引擎重放）")
		end
		return
	end
	-- 玩家按了魅力值滤镜按钮（或别的模组打开了这一层）→ 立刻撒手，
	-- 让原版 SetAppealHexes() 的 5 档魅力配色回到画面上
	Log("外部打开了魅力值图层（LensLayerOn）→ 交还给玩家")
	SurrenderAppealLayer("外部打开魅力值图层")
end

local function OnLensLayerOffLocal(layerNum)
	if m_layerAppeal ~= nil and layerNum == m_layerAppeal then
		m_colorGroups = {}
		m_colorTimer = 0.0
		m_colorLogged = false
		m_colorOwned = false
		m_selfLensOn = 0
	end
end

local function OnInterfaceModeChanged(eOldMode, eNewMode)
	m_curMode = eNewMode
	local why = string.format("模式切换 %s -> %s", tostring(eOldMode), tostring(eNewMode))
	if IsNukeMode(eNewMode) then
		-- ★ v0.40：**立即重算**。
		--   v0.39 实测：本上下文是空 <Context />，ContextPtr:SetUpdate 注册成功但**不会被调用**
		--   （日志里只有「已排队涂色」，永远等不到「延迟到点」）→ 只能在这里直接做。
		--   原先延迟 1 秒是为了躲 2026-12-14 的崩溃，但那根因是运行时调用
		--   UILens.CreateLensLayerHash（v0.17 起已改到载入时建立），延迟不再必要。
		m_entryPainted = false
		m_entryMarked = false
		Logf("（%s）立即重算", why)
		SafeCall(RebuildLens, eNewMode, "进入核打击视野")
		-- 兜底：若每帧回调在别的环境里可用，它会在到点后再补算一次（已算过会自动跳过）
		QueuePaint(eNewMode, why)
	else
		m_textPlots = {}
		m_textTimer = 0.0
		m_textLogged = false
		-- ★ 立即清理（同样不能依赖每帧回调）
		Logf("（离开核打击视野）立即清理")
		SafeCall(CleanMarks, nil, "清理")
		QueueClean(string.format("离开核打击视野 %s -> %s", tostring(eOldMode), tostring(eNewMode)))
	end
end

-- 每帧回调：① 把排队的动推迟到原版绘图完成之后执行；② 定时重写地块文字（保持常驻）
local function OnUpdateLens(dt)
	local delta = (type(dt) == "number" and dt > 0) and dt or 0

	-- ② 文字重写：UI.AddWorldViewText 是飘字，会飘走/淡出，按固定间隔补写
	if #m_textPlots > 0 then
		m_textTimer = m_textTimer + delta
		if m_textTimer >= TEXT_REFRESH_SECONDS then
			m_textTimer = 0.0
			local ePlot = (EventSubTypes ~= nil) and EventSubTypes.PLOT or nil
			if ePlot ~= nil then
				local nOk = 0
				for _, item in ipairs(m_textPlots) do
					local plot = Map.GetPlotByIndex(item.plotId)
					if plot ~= nil then
						local x, y = plot:GetX(), plot:GetY()
						local ok = Try(function() UI.AddWorldViewText(ePlot, item.text, x, y, 0) end)
						if ok then
							nOk = nOk + 1
						end
					end
				end
				if not m_textLogged then
					m_textLogged = true
					Logf("文字常驻重写：%d / %d 格（每 %.1f 秒一次）", nOk, #m_textPlots, TEXT_REFRESH_SECONDS)
				end
			end
		end
	end

	-- 彩色图层重涂（原版会反复重画这一层，不补写就会被覆盖）
	if #m_colorGroups > 0 then
		m_colorTimer = m_colorTimer + delta
		if m_colorTimer >= COLOR_REFRESH_SECONDS then
			m_colorTimer = 0.0
			-- 复用统一的重涂逻辑（内部会先清空再写，避免追加叠加）
			if not m_colorLogged then
				m_colorLogged = true
				Logf("每帧回调可用（每 %.2f 秒补写一次）", COLOR_REFRESH_SECONDS)
			end
			RepaintColors("每帧回调")
		end
	end

	if m_pendingKind == PENDING_NONE then
		return
	end
	m_pendingFrames = m_pendingFrames + 1
	if delta > 0 then
		m_pendingElapsed = m_pendingElapsed + delta
	end

	local needSeconds = (m_pendingKind == PENDING_PAINT) and REBUILD_DELAY_SECONDS or CLEAN_DELAY_SECONDS
	local needFrames = (m_pendingKind == PENDING_PAINT) and REBUILD_DELAY_MAX_FRAMES or CLEAN_DELAY_MAX_FRAMES
	if m_pendingElapsed < needSeconds and m_pendingFrames < needFrames then
		return
	end

	local kind = m_pendingKind
	local mode = m_pendingRebuild
	local spentFrames = m_pendingFrames
	local spentSeconds = m_pendingElapsed
	m_pendingKind = PENDING_NONE
	m_pendingRebuild = nil
	m_pendingFrames = 0
	m_pendingElapsed = 0.0

	Logf("延迟到点（%d 帧 / %.2f 秒）→ 执行%s", spentFrames, spentSeconds,
		(kind == PENDING_PAINT) and "重算涂色" or "清理")
	if kind == PENDING_PAINT then
		SafeCall(RebuildLens, mode, "延迟重算")
	else
		SafeCall(CleanMarks, nil, "清理")
	end
end

local function OnTurnBegin()
	local m = CurrentMode()
	Logf("回合开始：模式=%s（%s）", tostring(m), IsNukeMode(m) and "核打击视野" or "普通视野")
	if IsNukeMode(m) then
		QueuePaint(m, "回合开始")
	else
		QueueClean("回合开始（不在核打击视野）")
	end
end

local function OnCitySelectionChanged()
	if ENABLE_CITY_HOOK and IsNukeMode(CurrentMode()) then
		SafeCall(RebuildLens, MODE_ICBM, "城市切换重算")
	end
end

if CCB_NUKE_LENS_ENABLED then
	pcall(function() Events.InterfaceModeChanged.Add(OnInterfaceModeChanged) end)
	-- ★ v0.46：热座换人时清掉视野缓存；若正在核打击视野里就重算一次（防串台）
	local okLPC = pcall(function()
		Events.LocalPlayerChanged.Add(function()
			m_visibility = nil
			m_visibilityId = nil
			m_entryPainted = false
			m_entryMarked = false
			local m = m_curMode
			if IsNukeMode(m) then
				Log("本地玩家切换 → 清除视野缓存并重算")
				SafeCall(RebuildLens, m, "换人重算")
			else
				SafeCall(CleanMarks, nil, "清理")
			end
		end)
	end)
	Log("LocalPlayerChanged 订阅: " .. tostring(okLPC))
	-- v0.41：原版会在 LensLayerOn 里重画彩色图层，我们在事件里排在它之后补写
	local okLensOn = pcall(function() Events.LensLayerOn.Add(OnLensLayerOnLocal) end)
	local okLensOff = pcall(function() Events.LensLayerOff.Add(OnLensLayerOffLocal) end)
	Log("LensLayerOn/Off 订阅: " .. tostring(okLensOn) .. "/" .. tostring(okLensOff))
	pcall(function() Events.LocalPlayerTurnBegin.Add(OnTurnBegin) end)
	if ENABLE_CITY_HOOK then
		pcall(function() Events.CitySelectionChanged.Add(OnCitySelectionChanged) end)
	end

	-- 关键：每帧回调，用来把重算挪到事件派发之外（原版 MapSearchPanel 也是这么做的）
	local okUpdate = pcall(function() ContextPtr:SetUpdate(OnUpdateLens) end)
	Log("每帧回调注册: " .. tostring(okUpdate))

	-- ★ v0.50：一次性把本上下文能不能拿到关键全局打印出来（排障用）
	Logf("常量检查：UnitOperationTypes=%s｜WMD_STRIKE=%s｜PARAM_WMD_TYPE=%s｜UnitOperationResults=%s｜PLOTS=%s｜CityCommandTypes.PARAM_WMD_TYPE=%s｜CombatManager=%s｜SimulateAttackInto=%s｜CombatResultParameters=%s｜CombatTypes=%s",
		tostring(UnitOperationTypes ~= nil),
		tostring(UnitOperationTypes ~= nil and UnitOperationTypes.WMD_STRIKE ~= nil),
		tostring(UnitOperationTypes ~= nil and UnitOperationTypes.PARAM_WMD_TYPE ~= nil),
		tostring(UnitOperationResults ~= nil),
		tostring(UnitOperationResults ~= nil and UnitOperationResults.PLOTS ~= nil),
		tostring(CityCommandTypes ~= nil and CityCommandTypes.PARAM_WMD_TYPE ~= nil),
		tostring(CombatManager ~= nil),
		tostring(CombatManager ~= nil and CombatManager.SimulateAttackInto ~= nil),
		tostring(CombatResultParameters ~= nil),
		tostring(CombatTypes ~= nil))
	Logf("核打击视角 v0.59 已加载（攻防双方的加力都按防空主体取；II 类空袭不按格模拟；中心防空格按近战力判定；魅力值图层改为占用制：玩家开魅力值滤镜时一律交还；判定：飞机看剩余血量≥50，发射井/核潜艇看力差>13；事件=%s，WMD_STRIKE=%s，ICBM_STRIKE=%s，城市钩子=%s，彩色实验=%s，文本标注=%s）",
		tostring(Events.InterfaceModeChanged ~= nil), tostring(MODE_UNIT ~= nil), tostring(MODE_ICBM ~= nil),
		tostring(ENABLE_CITY_HOOK), tostring(ENABLE_APPEAL_COLOR_TEST), tostring(ENABLE_TEXT_MARK))
else
	Log("核打击视角已停用（CCB_NUKE_LENS_ENABLED=false，未注册任何事件）")
end
