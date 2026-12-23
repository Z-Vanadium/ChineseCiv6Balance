-- 2026-12-22 P33。只读玩法属性，完工播放一次 GS 力场，常驻光环由可回收的地图锚点管理。
local PROJECT=GameInfo.Projects["PROJECT_CCB_CITY_DEFENSE"]
if not PROJECT then return end
local layers, hooks, pulse, activated = {}, {}, {}, {}
local dirty, mounted, elapsed, lastCount = true, false, 0, 0
local function log(s) print("[CCB-CityDef-UI] "..s) end
local function listen(e,fn)
    if e then e.Add(fn); hooks[#hooks+1]={e,fn} end
end
local function invalidate() dirty=true end
local function hide()
    Controls.Shields:SetHide(true)
    pulse={}
    dirty=true
end
local function redraw()
    local id=Game.GetLocalPlayer()
    local me=id and id>=0 and Players[id]
    if not me or (GameConfiguration.IsHotseat() and not me:IsTurnActive()) then
        hide()
        return
    end
    local strategic=UI.GetWorldRenderView()==WorldRenderView.VIEW_2D
    local vision=PlayersVisibility[id]
    local count=0
    for _,player in ipairs(PlayerManager.GetAliveMajors()) do
        local owner=player:GetID()
        if player:GetProperty("CCB_CITY_DEFENSE_DONE")==1 then
            for _,city in player:GetCities():Members() do
                local x,y=city:GetX(),city:GetY()
                if city:GetOwner()==owner and (owner==id or (vision and vision:IsVisible(x,y))) then
                    count=count+1
                    if not mounted then
                        local world=ContextPtr:LookUpControl("/InGame/WorldViewControls")
                        if world then Controls.Shields:ChangeParent(world); mounted=true end
                    end
                    local m=layers[count]
                    if not m then
                        m={}
                        ContextPtr:BuildInstanceForControl("CityShield",m,Controls.Shields)
                        layers[count]=m
                    end
                    -- 战略视图缩小光环保留地块信息，不播放三维粒子。
                    if m.strategic~=strategic then
                        m.strategic=strategic
                        local size=strategic and 330 or 512
                        m.Ring:SetSizeVal(size,size)
                    end
                    local wx,wy,wz=UI.GridToWorld(x,y)
                    m.Anchor:SetWorldPositionVal(wx,wy,wz or 0)
                    m.Anchor:SetHide(false)
                    -- 不强制穿透迷雾，读档、切换视图、移动镜头都不重播。
                    if pulse[owner] and not strategic and WorldView and WorldView.PlayEffectAtXY then
                        local ok,err=pcall(WorldView.PlayEffectAtXY,"CCB_CITY_SHIELD_ACTIVATE",x,y)
                        if not ok then log("activation "..tostring(err)) end
                    end
                end
            end
            activated[owner]=true
            pulse[owner]=nil
        end
    end
    for n=count+1,#layers do layers[n].Anchor:SetHide(true) end
    Controls.Shields:SetHide(count==0)
    if count~=lastCount then log("visible="..count); lastCount=count end
end

listen(Events.CityProjectCompleted,function(owner,city,project,cancelled)
    if cancelled==true then return end
    if project and (project==PROJECT.Index or project==PROJECT.Hash) and not activated[owner] then
        pulse[owner]=true
        invalidate()
    end
end)
listen(Events.CityVisibilityChanged,invalidate)
listen(Events.CityAddedToMap,invalidate)
listen(Events.CityRemovedFromMap,invalidate)
listen(Events.CityTransfered,invalidate)
listen(Events.WorldRenderViewChanged,invalidate)
listen(Events.LocalPlayerChanged,hide)
listen(Events.LoadGameViewStateDone,function() activated={}; hide() end)
listen(Events.LocalPlayerTurnBegin,invalidate)
listen(Events.LocalPlayerTurnEnd,function() if GameConfiguration.IsHotseat() then hide() end end)
ContextPtr:SetHide(false)
ContextPtr:SetUpdate(function(dt)
    elapsed=elapsed+dt
    if not dirty and elapsed<1 then return end
    elapsed=0
    redraw()
    dirty=false
end)
ContextPtr:SetShutdown(function()
    hide()
    ContextPtr:ClearUpdate()
    if mounted then Controls.Shields:ChangeParent(Controls.Host) end
    for _,h in ipairs(hooks) do h[1].Remove(h[2]) end
end)
log("P33 v1.1 loaded")
