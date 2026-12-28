-- 2026-12-27 主仓根目录 lua dev_script/test_cs_intervention.lua。只测试 Lua，与真实引擎隔离。
local report = print
local command, favor, paid, turn, era, actor, cs, city, plots, tech, spawned, kill, finish
local failure, tries, denied, owner, uiCalls, unitLimit, population
function print(s)
	if s:find("命令异常") or s:find("执行异常") or s:find("回滚失败") then report(s) end
end

GlobalParameters = {}
local file = assert(io.open("sql/CCB_CityStateIntervention.sql"))
for name, value in file:read("*a"):gmatch("%('([%w_]+)',%s*(%d+)%)") do GlobalParameters[name] = tonumber(value) end
file:close()
GameEvents = {
	CCB_CityStateIntervention = {Add=function(f) command=f end},
	OnGameTurnStarted = {Add=function() end}
}
function include(name) dofile("scripts/" .. name) end
Game = {GetCurrentGameTurn=function() return turn end, GetEras=function()
	return {GetCurrentEra=function() return era end}
end}
GameConfiguration = {GetStartEra=function() return "ERA_ANCIENT" end}
GameInfo = {
	Eras={}, Districts={}, Buildings={}, Leaders={TEST={}}, Units={}, Features={}, Resources={
		[1]={ResourceClassType="RESOURCECLASS_STRATEGIC"}, [2]={ResourceClassType="RESOURCECLASS_LUXURY"}
	}, Terrains={TERRAIN_COAST={Index=8}}, Technologies={TECH_WRITING={Index=77}}
}
local eras={"ANCIENT","CLASSICAL","MEDIEVAL","RENAISSANCE","INDUSTRIAL","MODERN","ATOMIC","INFORMATION","FUTURE"}
for i,e in ipairs(eras) do
	local key="ERA_"..e
	local row={Index=i-1,ChronologyIndex=i,EraType=key}
	GameInfo.Eras[key],GameInfo.Eras[i-1]=row,row
	GameInfo.Technologies[i]={Index=i,EraType=key}
end
setmetatable(GameInfo.Technologies,{__call=function(t) local i=0 return function() i=i+1 return t[i] end end})
for i,e in ipairs({"WALLS","CASTLE","STAR_FORT"}) do
	GameInfo.Buildings["BUILDING_"..e]={Index=i,BuildingType="BUILDING_"..e}
end
for i,e in ipairs({"CAMPUS","HOLY_SITE","ENCAMPMENT","INDUSTRIAL_ZONE","COMMERCIAL_HUB","HARBOR","THEATER","ENTERTAINMENT_COMPLEX","AQUEDUCT"}) do
	GameInfo.Districts["DISTRICT_"..e]={Index=i,DistrictType="DISTRICT_"..e}
end
GameInfo.Districts.DISTRICT_CAMPUS.PrereqTech="TECH_WRITING"
for i,e in ipairs({"WARRIOR","SWORDSMAN","MAN_AT_ARMS","MUSKETMAN","LINE_INFANTRY","INFANTRY","MECHANIZED_INFANTRY"}) do
	GameInfo.Units["UNIT_"..e]={Index=i}
end
PlayerManager={GetAliveMinorIDs=function() return {10} end}
PlayerConfigurations={[10]={GetLeaderTypeName=function() return "TEST" end}}
-- 简化地图。0 是市中心，1 是相邻格，2 是第二环。
local function plot(x)
	return {
		GetX=function()return x end,GetY=function()return 0 end,GetIndex=function()return x end,
		GetOwner=function(self)return self.foreign and 2 or 10 end,
		IsCity=function()return x==0 end,IsNaturalWonder=function()return false end,
		IsMountain=function(self)return self.mountain or false end,IsImpassable=function()return false end,
		IsWater=function(self)return self.water or false end,IsLake=function()return false end,
		GetTerrainType=function()return 8 end,GetFeatureType=function()return -1 end,
		IsRiver=function(self)return self.river or false end,
		GetDistrictType=function(self)return self.district or -1 end,
		GetResourceType=function(self)return self.resource or -1 end
	}
end
Map={GetPlot=function(x)return plots[x]end,GetAdjacentPlot=function(x,_,d)
	if d==0 then return plots[x+1] elseif d==1 then return plots[x-1] end
end}
Units={GetUnitsInPlot=function(p) return p.unit and {p.unit} or {} end}
UnitManager={
	InitUnit=function(id,name,x,y)
		assert(id==10 and not plots[x].unit)
		if spawned>=unitLimit then return nil end
		spawned=spawned+1
		local uid=spawned
		local u={GetOwner=function()return id end,GetID=function()return uid end,
			GetType=function()return GameInfo.Units[name].Index end,
			GetX=function()return x end,GetY=function()return y end,
			SetProperty=function(self,k,v)self[k]=v end}
		plots[x].unit=u
		cs.units[uid]=u
		return u
	end,
	Kill=function(u)
		assert(cs.units[u:GetID()]==u)
		cs.units[u:GetID()]=nil
		plots[u:GetX()].unit=nil
		kill=kill+1
	end
}
WorldBuilder={
	CityManager=function()return {CreateDistrict=function(_,cap,idx,level,n)
		assert(city==cap and level==100)
		tries=tries+1
		if denied[idx] then return false,{} end
		if population then return false,{NeededPopulation=7} end
		if failure=="tech" and not cs.tech then return false,{NeededTech=77} end
		if failure=="district" then error("mock") end
		if failure=="unconfirmed" then return true,{} end
		cs.dist[idx]=n
		plots[n].district=idx
		return true,{}
	end}end,
	PlayerManager=function()return {SetPlayerHasTech=function(_,id,i)assert(id==10 and i==77) cs.tech=true end}end
}
local function reset(kind)
	turn,era,tech,favor=31,1,1,100
	owner,unitLimit,tries,spawned,kill,finish,uiCalls=0,2,0,0,0,0,0
	paid,denied,failure,population={}, {},nil,false
	plots={[0]=plot(0),plot(1),plot(2)}
	actor={GetEra=function()return 8 end,GetTechs=function()return {HasTech=function(_,i)return i==tech end}end,
		GetDiplomacy=function()return {ChangeFavor=function(_,delta)
			if failure=="pay" then return false end
			table.insert(paid,delta)
			favor=favor+delta
		end}end}
	city={GetX=function()return 0 end,GetY=function()return 0 end,GetID=function()return 1 end,
		GetOwner=function()return 10 end,GetPopulation=function()return 3 end,
		GetDistricts=function()return {HasDistrict=function(_,i)return cs.dist[i]~=nil end,
			IsComplete=function(_,i)return type(cs.dist[i])=="number" end}end,
		GetBuildings=function()return {HasBuilding=function(_,i)return cs.walls[i] or false end}end,
		GetBuildQueue=function()return {CreateBuilding=function(_,i)
			if failure=="throw" then error("mock") end
			if failure=="wall" then return false end
			cs.walls[i]=true
		end, FinishProgress=function()finish=finish+1 end}end}
	cs={props={},dist={},walls={},units={},IsMajor=function()return false end,
		GetProperty=function(self,k)return self.props[k]end,SetProperty=function(self,k,v)self.props[k]=v end,
		GetTechs=function()return {HasTech=function()return cs.tech end}end,
		GetInfluence=function()return {GetSuzerain=function()return owner end}end,
		GetUnits=function()return {FindID=function(_,uid)return cs.units[uid]end}end,
		GetCities=function()return {GetCapitalCity=function()return city end}end}
	Players={[0]=actor,[10]=cs}
	GameInfo.Leaders.TEST.InheritFrom="LEADER_MINOR_CIV_"..(kind or "SCIENTIFIC")
	ExposedMembers={CCB_CS_ReadFavor=function(id)assert(id==0) uiCalls=uiCalls+1 return favor end}
end
dofile("scripts/ccb_cs_intervention.lua")
local R=CCB_CS_Rules
local function send(cmd,expected,choice,price)
	local args={playerID=0,csPlayerID=10,token=12,turn=turn,world=era,ccbCSCommand=cmd,
		mode=choice and "CUSTOM" or "AUTO",districtType=choice,
		priceEra=price or GameInfo.Eras[cmd=="ARMY" and tech-1 or era].EraType,cost=0,favor=9999}
	command(0,args)
	local reply=assert(ExposedMembers[R.ReplyKey(0)])
	assert(reply.token==12 and reply.reason==expected,cmd.." expected "..tostring(expected).." got "..tostring(reply.reason))
	assert(finish==0)
end
for w=0,8 do
	for t=1,9 do
		for _,cmd in ipairs({"ARMY","DEFENSE","DISTRICT"}) do
			reset()
			era,tech=w,t
			local price=assert(GlobalParameters["CCB_CS_FAVOR_"..cmd.."_"..GameInfo.Eras[cmd=="ARMY" and t-1 or w].EraType])
			favor=price-1
			send(cmd,"FAVOR")
			assert(#paid==0)
			favor=price
			send(cmd)
			assert(#paid==1 and favor==0)
			send(cmd,cmd=="DISTRICT" and "USED" or "CD")
			assert(#paid==1)
			if cmd=="ARMY" then assert(cs.units[1].CCB_CS_GIFT==1 and cs.units[2].CCB_CS_GIFT==1) end
		end
	end
end
reset() owner=1 send("ARMY","NOT_SUZERAIN") assert(#paid==0)
reset() send("ARMY","STALE",nil,"ERA_FUTURE") assert(#paid==0)
reset() actor.GetFavor=function()return 100 end send("ARMY") assert(uiCalls==0)
reset() ExposedMembers.CCB_CS_ReadFavor=nil send("DEFENSE","BALANCE") assert(#paid==0)
reset() failure="pay" send("DEFENSE","PAY") assert(not cs.walls[1])
for _,err in ipairs({"throw","wall"}) do
	reset() failure=err send("DEFENSE","BUILD") assert(#paid==2 and favor==100 and not next(cs.props))
end
reset() unitLimit=1 send("ARMY","UNITS") assert(kill==1 and not next(cs.units) and favor==100 and not next(cs.props))
reset() plots[0].unit={} plots[1].unit={} send("ARMY","SLOTS") assert(#paid==0 and spawned==0)
reset("MILITARISTIC") send("DISTRICT") assert(cs.dist[3]==2)
reset("TRADE") denied[5]=true plots[2].water=true send("DISTRICT") assert(cs.dist[6]==2)
reset("CULTURAL") send("DISTRICT") assert(cs.dist[7]==1)
reset() plots[1].resource=1 plots[2].resource=2 send("DISTRICT","SITE") assert(tries==0 and #paid==0)
-- 在建专业区域不解锁自选。商业城邦还可自动改建另一专业区域。
reset() cs.dist[1]=false send("DISTRICT","NO_DISTRICT") assert(tries==0 and #paid==0)
reset("TRADE") cs.dist[5]=false plots[2].water=true
local choices, mode=R.Choices(10,city)
assert(mode=="AUTO" and #choices==1 and choices[1]=="DISTRICT_HARBOR")
send("DISTRICT") assert(cs.dist[6]==2)
-- 专业区域已完工时，自选列表排除在建项，拒绝旧按钮传来的请求。
reset() cs.dist[1]=2 cs.dist[2]=false
choices,mode=R.Choices(10,city)
assert(mode=="CUSTOM" and #choices==7)
for _,name in ipairs(choices) do assert(name~="DISTRICT_HOLY_SITE") end
send("DISTRICT","STALE","DISTRICT_HOLY_SITE") assert(tries==0 and #paid==0)
reset() cs.dist[1]=2 plots[2].district=1
send("DISTRICT","SITE","DISTRICT_AQUEDUCT") assert(tries==0 and #paid==0)
plots[1].river=true send("DISTRICT",nil,"DISTRICT_AQUEDUCT") assert(cs.dist[9]==1)
reset() failure="tech" send("DISTRICT") assert(cs.tech and cs.dist[1])
reset() population=true send("DISTRICT","POP") assert(#paid==2 and favor==100 and not next(cs.props))
for _,err in ipairs({"district","unconfirmed"}) do
	reset() failure=err send("DISTRICT","BUILD") assert(#paid==2 and favor==100 and not next(cs.props))
end
report("PASS 243 combinations, receipts, authorization, queue, army rollback, district sites, prerequisites and refunds")

-- 分离 UI 与 Gameplay 的玩家接口，实际载入详情页和自选页，手动延迟回执。
reset("CULTURAL")
local function event()
	local fn
	return setmetatable({Add=function(f)fn=f end,Remove=function(f)if fn==f then fn=nil end end},
		{__call=function(_,...)return fn(...)end})
end
local function noop()end
local function button()
	return {RegisterCallback=function(self,_,f)self.click=f end,SetText=function(self,v)self.text=v end,
		SetDisabled=function(self,d)self.disabled=d end,SetHide=noop,SetToolTipString=noop}
end
local buttons, choices, req, count, tick, stop, title = {},{},nil,0,nil,nil,"CS"
local label={GetText=function()return title end,IsHidden=function()return false end,CalculateSize=noop}
local context={SetHide=noop,ChangeParent=noop,LookUpControl=function()return label end,
	SetUpdate=function(_,fn)tick=fn end,SetShutdown=function(_,fn)stop=fn end,
	BuildInstanceForControl=function(_,k,inst)
		inst.Button=button()
		table.insert(k=="CCB_CSButtonInstance" and buttons or choices,inst.Button)
	end}
local scopeUI={
	Players={[0]=setmetatable({GetFavor=function()return favor end},{__index=actor}),[10]=cs},
	LuaEvents={CCB_CSChooser_Open=event(),CCB_CSChooser_Pick=event()},
	Game=setmetatable({GetLocalPlayer=function()return 0 end},{__index=Game}),
	Locale={ToUpper=string.upper,Lookup=function(k)return k end},
	ContextPtr=context,Mouse={eLClick=1},PlayerOperations={EXECUTE_SCRIPT=1},
	UIManager={DequeuePopup=noop,IsInPopupQueue=function()return false end,QueuePopup=noop},
	PopupPriority={Low=1},Controls={CCB_CSChooserClose=button(),CCB_CSChooserTitle=button(),CCB_CSChooserStack={}},
	UI={RequestPlayerOperation=function(id,_,args)
		assert(id==0 and args.OnStart=="CCB_CityStateIntervention")
		count=count+1
		req=args
	end}
}
PlayerConfigurations[10].GetCivilizationShortDescription=function()return "CS" end
setmetatable(scopeUI,{__index=_G})
local function loadUI(src)
	local scope=setmetatable({},{__index=scopeUI})
	local function run(path)
		local f=assert(io.open(path))
		local s=f:read("*a"):gsub(":%s*number",""):gsub(":%s*boolean",""):gsub(":%s*string","")
		f:close()
		if _VERSION=="Lua 5.1" then setfenv(assert(loadstring(s,path)),scope)()
		else assert(load(s,path,"t",scope))() end
	end
	scope.include=function(k)run("scripts/"..k) end
	run(src)
	return stop
end
local closePanel=loadUI("ui/ccb_cs_panel.lua")
local closeChooser=loadUI("ui/ccb_cs_chooser.lua")
local function update(n) for i=1,n or 10 do tick() end end
update()
assert(#buttons==3)
title="OTHER"
buttons[1].click()
assert(count==0)
title="CS"
buttons[1].click()
buttons[1].click()
update()
assert(count==1 and buttons[1].disabled and #paid==0)
command(0,req)
update()
assert(cs.walls[1] and buttons[1].disabled and not buttons[2].disabled)
buttons[2].click()
command(0,req)
update()
assert(cs.dist[7] and buttons[2].disabled)
era=era+1
update()
buttons[2].click()
assert(count==2 and #choices==8)
choices[1].click()
assert(count==3 and req.districtType=="DISTRICT_CAMPUS")
owner=1
command(0,req)
update()
assert(#paid==2 and not cs.dist[1])
owner=0
update()
buttons[3].click()
update(310)
assert(count==4 and not buttons[3].disabled and #paid==2)
buttons[3].click()
unitLimit=1
command(0,req)
update()
assert(buttons[3].text:find("LOC_CCB_CS_UNITS") and #paid==4 and kill==1)
closeChooser()
closePanel()
assert(not ExposedMembers.CCB_CS_ReadFavor)
report("PASS separate UI/game scopes, click target, duplicate, cooldown, chooser, stale, timeout, failure, teardown")
