-- 2026-12-21 新增军事卫星管理。仅显示本地玩家的卫星，正式变更走同步的 PlayerOperation。
include("SupportFunctions");
include("CCB_SatelliteRules.lua");
local S = CCBSatellite;
local C = Controls;
local cards, tiles, listeners = {}, {}, {};
local selected, current, candidate, hover, pending, lastRaw, message;
local mode, timer, poll = "closed", 0, 0;
local overlay, fallback, painted;
local function T(key, ...) return Locale.Lookup("LOC_CCB_SAT_"..key,...); end
local function Log(msg) print("[CCB-SAT-UI] "..msg); end
local function Local()
    local id = Game.GetLocalPlayer();
    if id and id>=0 then return Players[id],id; end
end
local function Coord(i)
    if i==nil or i<0 then return T("UNSET"); end
    local p = Map.GetPlotByIndex(i);
    return string.format("X %d   Y %d", p:GetX(), p:GetY());
end
local function Stage(s)
    return T(s.target<0 and "NEW" or s.ready and "READY" or "ACTIVE");
end
local function Title(s) return T("NUMBER", string.format("%02d",s.serial)); end

-- 2026-12-22 常驻标记只读本地玩家已生效的目标。待变轨时保留旧点，候选点只走 Paint。
local markers, mounted, lastCount = {}, false, 0;
local function HideMarkers()
    if C.MarkerLayer then C.MarkerLayer:SetHide(true); end
    lastCount=0;
end
local function SyncMarkers(list)
    if not C.MarkerLayer then return; end -- 兼容热加载期间尚未更新的 XML
    local player=Local();
    if not player or (GameConfiguration.IsHotseat() and not player:IsTurnActive()) then
        HideMarkers(); return;
    end
    local plots, counts = {}, {};
    for _,s in ipairs(list) do
        local i=s.target;
        if i>=0 and i<Map.GetPlotCount() then
            if not counts[i] then plots[#plots+1]=i; end
            counts[i]=(counts[i] or 0)+1;
        end
    end
    if #plots>0 and not mounted then
        local world=ContextPtr:LookUpControl("/InGame/WorldViewControls");
        if world then C.MarkerLayer:ChangeParent(world); mounted=true; end
    end
    for n,i in ipairs(plots) do
        local m=markers[n];
        if not m then
            m={};
            ContextPtr:BuildInstanceForControl("SatelliteMarker",m,C.MarkerLayer);
            m.Icon:SetIcon("ICON_TECH_SATELLITES",30);
            markers[n]=m;
        end
        local p=Map.GetPlotByIndex(i);
        local x,y,z=UI.GridToWorld(p:GetX(),p:GetY());
        m.Anchor:SetWorldPositionVal(x,y,z or 0);
        m.Badge:SetHide(counts[i]==1);
        if counts[i]>1 then m.Count:SetText(tostring(counts[i])); end
        m.Anchor:SetHide(false);
    end
    for n=#plots+1,#markers do markers[n].Anchor:SetHide(true); end
    C.MarkerLayer:SetHide(#plots==0);
    if #plots~=lastCount then
        lastCount=#plots;
        Log("markers="..lastCount.." world="..tostring(mounted));
    end
end

-- 只借用调试高亮（原版 TunerUIRiverPanel 的调用方式）。缺失时使用 GS 电力范围描边。
-- 仅在选点或短时定位期间绘制。没有任何视野写操作。
local function Clear()
    if not painted then return; end
    local ok,err = pcall(function()
        if fallback then overlay:ClearPlotChannel(); else overlay:ClearAll(); end
        overlay:SetVisible(false);
    end);
    if not ok then Log("clear "..tostring(err)); end
    painted=false;
end

local function Paint(i)
    if not i then Clear(); return; end
    local ok,err=pcall(function()
        if not overlay then
            overlay=UILens.GetOverlay("DebugHexHighlight");
            if not overlay then fallback=true; overlay=UILens.GetOverlay("PowerRange"); end
        end
        if not overlay then return; end
        local ids=S.Area(i);
        painted=true;
        if fallback then
            overlay:ClearPlotChannel();
            overlay:SetVisible(true);
            overlay:ShowHighlights(false);
            overlay:ShowBorders(true);
            local color=UI.GetColorValue("COLOR_YELLOW");
            overlay:SetBorderColors(0,color,color);
            overlay:SetPlotChannel(ids,0);
        else
            overlay:SetChannelOn(0);
            overlay:ClearAll();
            overlay:SetVisible(true);
            overlay:HighlightColoredHexes(ids,UI.GetColorValue(0.14,0.74,0.94,0.40),0);
            overlay:HighlightColoredHexes({i},UI.GetColorValue(1,0.76,0.20,0.92),0);
        end
    end);
    if not ok then
        Log("overlay "..tostring(err));
        Clear();
        if not fallback then fallback=true; overlay=UILens.GetOverlay("PowerRange"); end
    end
end

local function Layout()
    local w,h=UIManager:GetScreenSizeVal();
    local width=math.min(1100,w-52);
    C.Page:SetSizeVal(width, math.min(596,h-84));
    C.Page:ReprocessAnchoring();
    local body=width-380;
    C.Details:SetSizeX(body);
    C.Geography:SetWrapWidth(body-286);
    C.Effect:SetWrapWidth(body-14);
    C.Strip:SetSizeX(math.min(w-36,824));
end

local function Alert(list)
    local active,ready=0,0;
    for _,s in ipairs(list) do
        if s.target>=0 then active=active+1; end
        if s.ready and s.target>=0 then ready=ready+1; end
    end
    LuaEvents.CCB_SatelliteAlert(ready>0 or #list>active);
    C.Total:SetText(T("TOTAL",#list));
    C.Summary:SetText(T("SUMMARY",active,#list-active,ready));
    local ok,err=pcall(SyncMarkers,list);
    if not ok then HideMarkers(); Log("marker error "..tostring(err)); end
end

local function Geography(p, id)
    local terrain=GameInfo.Terrains[p:GetTerrainType()];
    local continent=GameInfo.Continents[p:GetContinentType()];
    local region=continent and Locale.Lookup(continent.Description) or T("WATER");
    local lines={region.."  /  "..Locale.Lookup(terrain.Name)};
    local visible=PlayersVisibility[id];
    if visible and visible:IsVisible(p:GetX(),p:GetY()) then
        local owner=p:GetOwner();
        local conf=owner>=0 and PlayerConfigurations[owner];
        lines[#lines+1]=T("OWNER",conf and Locale.Lookup(conf:GetCivilizationShortDescription()) or T("NONE"));
        local city,distance;
        for _,i in ipairs(S.Area(p:GetIndex())) do
            local q=Map.GetPlotByIndex(i);
            if visible:IsVisible(q:GetX(),q:GetY()) and q:IsCity() then
                local d=Map.GetPlotDistance(p:GetX(),p:GetY(),q:GetX(),q:GetY());
                if not distance or distance>d then
                    local found=Cities.GetCityInPlot(q:GetX(),q:GetY());
                    if found then city=found; distance=d; end
                end
            end
        end
        if city then lines[#lines+1]=T("NEAR",Locale.Lookup(city:GetName()),distance); end
    end
    return table.concat(lines,"[NEWLINE]");
end

-- 右栏地形缩略图只读取已经确认的中心。按奇偶行错开，横向接缝取近端。
local function MiniMap(center)
    C.Logo:SetHide(center~=nil);
    C.MapTiles:SetHide(center==nil);
    if not center then return; end
    local width=Map.GetGridSize();
    local area=S.Area(center:GetIndex());
    for n,i in ipairs(area) do
        local tile=tiles[n];
        if not tile then
            tile={};
            ContextPtr:BuildInstanceForControl("SatelliteTile",tile,C.MapTiles);
            tiles[n]=tile;
        end
        local p=Map.GetPlotByIndex(i);
        local dx=p:GetX()-center:GetX();
        if dx>width/2 then dx=dx-width; elseif dx< -width/2 then dx=dx+width; end
        local dy=p:GetY()-center:GetY();
        local offset=(p:GetY()%2-center:GetY()%2)*10;
        tile.Root:SetOffsetVal(105+dx*20+offset,82-dy*15);
        local color;
        if i==center:GetIndex() then color=UI.GetColorValue(0.76,0.49,0.13,1);
        elseif p:IsWater() then color=UI.GetColorValue(0.17,0.40,0.56,1);
        elseif p:IsMountain() then color=UI.GetColorValue(0.64,0.60,0.51,1);
        elseif p:IsHills() then color=UI.GetColorValue(0.55,0.56,0.31,1);
        else color=UI.GetColorValue(0.28,0.52,0.39,1); end
        tile.Fill:SetColor(color); tile.Cap:SetColor(color);
        tile.Center:SetHide(i~=center:GetIndex());
        tile.Root:SetHide(false);
    end
    for n=#area+1,#tiles do tiles[n].Root:SetHide(true); end
end

local Draw;
local function Card(n)
    if cards[n] then return cards[n]; end
    local c={};
    ContextPtr:BuildInstanceForControl("SatelliteCard",c,C.Cards);
    c.Icon:SetIcon("ICON_TECH_SATELLITES",42);
    c.Select:RegisterCallback(Mouse.eMouseEnter,function() c.Hover:SetHide(false); end);
    c.Select:RegisterCallback(Mouse.eMouseExit,function() c.Hover:SetHide(true); end);
    c.Select:RegisterCallback(Mouse.eLClick,function()
        selected=c.serial;
        message=nil;
        C.Scroll:SetScrollValue(0);
        Draw();
    end);
    cards[n]=c;
    return c;
end

local function Details(id)
    local s=current;
    local base=s and S.Base(id,s);
    local p=s and s.target>=0 and Map.GetPlotByIndex(s.target) or nil;
    C.Name:SetText(s and Title(s) or T("TITLE"));
    C.Status:SetText(s and Stage(s) or T("EMPTY"));
    TruncateStringWithTooltip(C.Base,C.Details:GetSizeX()-215,base and T("BASE",Locale.Lookup(base:GetName())) or T("REQUIRE"));
    C.Turn:SetText(s and T("TURN",s.turn) or "");
    C.Coords:SetText(p and Coord(s.target) or T("UNSET"));
    C.Geography:SetText(p and Geography(p,id) or T(s and "PICK_HELP" or "INTRO"));
    C.Geography:ReprocessAnchoring();
    C.Effect:SetOffsetVal(6,math.max(264,118+C.Geography:GetSizeY()));
    MiniMap(p);
    C.Effect:SetText(T("EFFECT"));
    C.Effect:ReprocessAnchoring();
    C.Details:SetSizeY(math.max(278,132+C.Geography:GetSizeY())+math.max(44,C.Effect:GetSizeY()));
    C.Scroll:CalculateSize();
    C.Locate:SetHide(not (s and s.ready and p));
    C.Action:SetHide(not base);
    if s then C.Action:SetText(T(not s.ready and "LOCATE" or p and "RETARGET" or "SCAN")); end
    C.Action:SetDisabled(pending~=nil or (s and s.ready and not Players[id]:IsTurnActive()) or false);
    local reason="";
    if s and base then
        if not s.ready then
            local project=GameInfo.Projects[S.reorbit];
            local cost=base:GetBuildQueue():GetProjectCost(project.Index);
            reason=T("COST",cost);
        elseif p then reason=T("KEEP");
        else reason=T("FIRST"); end
    end
    C.Reason:SetWrapWidth(C.Details:GetSizeX()-(s and s.ready and p and 325 or 190));
    C.Reason:SetText(pending and T("WAIT") or message or reason);
end

Draw=function()
    local player,id=Local();
    if not player then return; end
    local list=S.Read(player);
    lastRaw=player:GetProperty(S.key);
    Alert(list);
    current=nil;
    for _,s in ipairs(list) do if s.serial==selected then current=s; break; end end
    current=current or list[1];
    selected=current and current.serial;
    for n,s in ipairs(list) do
        local c=Card(n);
        local city=S.Base(id,s);
        c.serial=s.serial;
        c.Root:SetHide(false);
        c.Selected:SetHide(s.serial~=selected);
        c.Title:SetText(Title(s));
        TruncateStringWithTooltip(c.Location,204,city and Locale.Lookup(city:GetName()) or "—");
        c.Stage:SetText(Stage(s).."   "..(s.target>=0 and Coord(s.target) or ""));
    end
    for n=#list+1,#cards do cards[n].Root:SetHide(true); end
    C.Cards:CalculateSize();
    C.ListScroll:CalculateSize();
    Details(id);
end

local function Switch(to)
    Clear();
    mode=to;
    hover=nil; candidate=nil; timer=0;
    C.Page:SetHide(to~="panel");
    C.PickMap:SetHide(to~="pick");
    C.Strip:SetHide(to~="pick" and to~="locate");
    if to=="panel" then Layout(); Draw(); end
end
local function Close() Switch("closed"); end
local function Back() Switch("panel"); end
local function Toggle()
    Log("toggle from="..mode);
    if mode~="closed" then Close(); return; end
    if not Local() then return; end
    message=nil;
    Back();
    Log("opened contextHidden="..tostring(ContextPtr:IsHidden()).." pageHidden="..tostring(C.Page:IsHidden()));
end
local function Locate()
    if not current or current.target<0 then return; end
    local p=Map.GetPlotByIndex(current.target);
    Switch("locate");
    C.Cancel:SetHide(true);
    C.Confirm:SetDisabled(false);
    C.Confirm:SetText(T("RETURN"));
    C.PickTitle:SetText(Title(current).."    "..Coord(current.target));
    C.Hint:SetText(T("LOCATED"));
    UI.LookAtPlot(p:GetX(),p:GetY());
    Paint(current.target);
end
local function Cursor()
    local i=UI.GetCursorPlotID();
    if i and i>=0 and i<Map.GetPlotCount() then return i; end
end
local function Preview(i)
    hover=i;
    Paint(i);
    C.PickTitle:SetText(Title(current).."    "..Coord(i));
    C.Hint:SetText(T(candidate and "LOCKED" or "HOVER"));
    C.Confirm:SetDisabled(candidate==nil or candidate==current.target);
    if candidate==current.target then C.Hint:SetText(T("SAME")); end
end
local function Pick()
    if not current or pending then return; end
    if not current.ready then Locate(); return; end
    Switch("pick");
    C.Cancel:SetHide(false);
    C.Confirm:SetText(T(current.target<0 and "CONFIRM" or "CHANGE"));
    Preview(Cursor());
end
local function SelectPlot()
    if mode~="pick" then return; end
    candidate=Cursor();
    Preview(candidate);
end
local function Confirm()
    if mode=="locate" then Back(); return; end
    if mode~="pick" or not candidate or candidate==current.target or pending then return; end
    local p,id=Local();
    if not p or not p:IsTurnActive() then Close(); return; end
    local s=current;
    local plot=candidate;
    pending={serial=s.serial,plot=plot,elapsed=0};
    message=nil;
    Switch("panel");
    UI.RequestPlayerOperation(id,PlayerOperations.EXECUTE_SCRIPT,{
        OnStart="CCB_SetSatelliteTarget",serial=s.serial,baseCity=s.city,
        revision=s.revision,turn=Game.GetCurrentGameTurn(),plot=plot
    });
    Log("request serial="..s.serial.." target="..plot);
end

local function Input(input)
    if mode=="closed" then return false; end
    if input:GetMessageType()==KeyEvents.KeyUp and input:GetKey()==Keys.VK_ESCAPE then
        if mode=="panel" then Close(); else Back(); end
        return true;
    end
    return false;
end

-- 面板关闭时仅在数据变化后更新角标和常驻标记，不重建卡片或绘制临时范围。
local function Update(dt)
    if mode=="pick" and not candidate then
        local i=Cursor();
        if i~=hover then Preview(i); end
    elseif mode=="locate" then
        timer=timer+dt;
        if timer>5 then Close(); end
    end
    if pending then pending.elapsed=pending.elapsed+dt; end
    poll=poll+dt;
    if poll<0.25 then return; end
    poll=0;
    local player=Local();
    if not player then
        if lastCount>0 then HideMarkers(); lastRaw=nil; end
        return;
    end
    local raw=player:GetProperty(S.key);
    local changed=raw~=lastRaw;
    if pending and (changed or pending.elapsed>6) then
        local matched=false;
        for _,s in ipairs(S.Read(player)) do
            if s.serial==pending.serial and s.target==pending.plot and not s.ready then matched=true; end
        end
        if matched or pending.elapsed>6 then
            if not matched then message=T("RETRY"); Log("request not confirmed"); end
            pending=nil; changed=true;
        end
    end
    if changed then
        lastRaw=raw;
        if mode=="closed" then Alert(S.Read(player));
        else Back(); end
    end
end

local function Listen(e,callback)
    e.Add(callback); listeners[#listeners+1]={e,callback};
end
local function Refresh()
    local player=Local();
    if player then Alert(S.Read(player)); end
    if mode=="panel" then Draw(); end
end
local function Reset()
    Close();
    HideMarkers();
    lastRaw=nil; selected=nil; pending=nil; current=nil; message=nil;
    C.ListScroll:SetScrollValue(0);
    LuaEvents.CCB_SatelliteAlert(false);
end

C.Logo:SetIcon("ICON_TECH_SATELLITES",128);
C.Close:RegisterCallback(Mouse.eLClick,Close);
C.Action:RegisterCallback(Mouse.eLClick,Pick);
C.Locate:RegisterCallback(Mouse.eLClick,Locate);
C.PickMap:RegisterCallback(Mouse.eLClick,SelectPlot);
C.PickMap:RegisterCallback(Mouse.eRClick,Back);
C.Cancel:RegisterCallback(Mouse.eLClick,Back);
C.Confirm:RegisterCallback(Mouse.eLClick,Confirm);
ContextPtr:SetInputHandler(Input,true);
-- 2026-12-21 InGame 默认隐藏整个插件。保留上下文可见，让关闭期间的角标轮询继续运行。
-- 实际窗口、地图点击层和操作条默认隐藏，显隐只由 Switch 管理。
ContextPtr:SetHide(false);
ContextPtr:SetUpdate(Update);
ContextPtr:SetShutdown(function()
    Clear(); ContextPtr:ClearUpdate();
    HideMarkers();
    if mounted then C.MarkerLayer:ChangeParent(C.MarkerHost); end
    for _,l in ipairs(listeners) do l[1].Remove(l[2]); end
end);
Listen(LuaEvents.CCB_SatelliteToggle,Toggle);
Listen(LuaEvents.CCB_SatelliteRefresh,Refresh);
Listen(LuaEvents.CCB_ResearchPanel_Toggle,Close);
Listen(Events.LocalPlayerChanged,Reset);
Listen(Events.LocalPlayerTurnEnd,function()
    Close();
    if GameConfiguration.IsHotseat() then HideMarkers(); end
end);
Listen(Events.LoadGameViewStateDone,Refresh);
Listen(Events.LocalPlayerTurnBegin,Refresh);
Listen(Events.SystemUpdateUI,function(e)
    if mode=="panel" and e==SystemUpdateUI.ScreenResize then Layout(); Draw(); end
end);
Log("panel v1.2 loaded markerLayer="..tostring(C.MarkerLayer~=nil));
