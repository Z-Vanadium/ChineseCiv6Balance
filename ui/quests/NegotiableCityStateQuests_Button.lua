-- NegotiableCityStateQuests_Button
-- Author: Konomi
-- DateCreated: 5/25/2025 13:14:04
--------------------------------------------------------------

local m_LaunchButtonInstance = {};

function ToggleQuestsPopup()
	print("[CCB-CQR] launch button clicked")
	LuaEvents.ChoosableQuestsButton_TogglePopup()
	if m_LaunchButtonInstance.QuestReduxAlertIndicator then
		m_LaunchButtonInstance.QuestReduxAlertIndicator:SetHide(true)
	end
end

function OnUpdateLaunchIndicator(showPin)
	if m_LaunchButtonInstance.QuestReduxAlertIndicator == nil then
		return
	end
	m_LaunchButtonInstance.QuestReduxAlertIndicator:SetHide(not showPin)
end

function AttachLaunchButton()
    local buttonStack = ContextPtr:LookUpControl("/InGame/LaunchBar/ButtonStack");

    ContextPtr:BuildInstanceForControl("ChoosableQuestsItem", m_LaunchButtonInstance, buttonStack);
    m_LaunchButtonInstance.ChoosableQuestsButton:RegisterCallback(Mouse.eLClick, ToggleQuestsPopup);

    -- if m_LaunchButtonInstance.ChoosableQuestsButton ~= nil then
		ContextPtr:BuildInstanceForControl("ChoosableQuestsPinInstance", {}, buttonStack);
		-- if m_LaunchPinInstance.PinInstance ~= nil then
			-- m_LaunchPinInstance.PinInstance:SetHide(true)
		-- end
		-- if LuaEvents.CQR_RequestLaunchMeetPin ~= nil then
		-- 	LuaEvents.CQR_RequestLaunchMeetPin()
		-- end
	-- end

    -- Resize.
    buttonStack:CalculateSize();

    local backing = ContextPtr:LookUpControl("/InGame/LaunchBar/LaunchBacking");
    backing:SetSizeX(buttonStack:GetSizeX() + 116);

    local backingTile = ContextPtr:LookUpControl("/InGame/LaunchBar/LaunchBackingTile");
    backingTile:SetSizeX(buttonStack:GetSizeX() - 20);

    LuaEvents.LaunchBar_Resize(buttonStack:GetSizeX());
end

function OnLoadGameViewStateDone()
	AttachLaunchButton();
end

local function OnButtonShutdown()
	Events.LoadGameViewStateDone.Remove(OnLoadGameViewStateDone)
	LuaEvents.CQR_UpdateLaunchIndicator.Remove(OnUpdateLaunchIndicator)
end

function Initialize()
	ContextPtr:SetShutdown(OnButtonShutdown)
    Events.LoadGameViewStateDone.Add(OnLoadGameViewStateDone);
	LuaEvents.CQR_UpdateLaunchIndicator.Add(OnUpdateLaunchIndicator);
end

Initialize();
