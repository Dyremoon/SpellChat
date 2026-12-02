local name, SC = ...
SC.version = "1.3.2"

-- General can be hidden behind another tab, so use the docked tab the player is looking at.
local function visibleChat()
    if DEFAULT_CHAT_FRAME:IsVisible() then return DEFAULT_CHAT_FRAME end
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local chat = _G["ChatFrame" .. i]
        if chat and chat.isDocked and chat:IsVisible() then return chat end
    end
    return DEFAULT_CHAT_FRAME
end

function SC.Print(message)
    visibleChat():AddMessage("|cffedc36cSpellChat|r  " .. message)
end

function SC.Profile()
    local selected = SC.character.selected
    return selected and SC.account.profiles[selected] or SC.character.profile
end

local frame = CreateFrame("Frame")
local castEvents = {
    "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
}
local function refresh()
    SC.Client.Refresh()
    SC.Engine.Rebuild()
    SC.Engine.Note(("Spellbook refreshed: %d active entries"):format(#SC.Client.list))
    if SC.UI then SC.UI.RefreshIfShown() end
end

-- One line per login or reload. The short wait lets chat tabs settle so it lands in the visible one.
local greeted
local function greet()
    if greeted then return end
    greeted = true
    -- /sc is only ours when no other addon already uses it.
    local commands = SLASH_SPELLCHAT2 and "/spellchat or /sc" or "/spellchat"
    C_Timer.After(2, function() SC.Print("v" .. SC.version .. " loaded. Type " .. commands .. " to open it.") end)
end

local function slash(message, editBox)
    if not editBox then
        local active = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
        editBox = active and active()
    end
    if editBox and editBox.GetText then
        local text = editBox:GetText():lower()
        local cmd = text:match("^%s*(/%S+)")
        if text == "" or cmd == "/sc" or cmd == "/spellchat" then
            editBox:SetText("")
            local deactivate = ChatFrameUtil and ChatFrameUtil.DeactivateChat or ChatEdit_DeactivateChat
            if deactivate then deactivate(editBox) else editBox:ClearFocus(); editBox:Hide() end
        end
    end
    local command = message:match("^%s*(.-)%s*$"):lower()
    if command == "" or command == "toggle" then SC.UI.Toggle()
    elseif command == "options" then SC.UI.OpenOptions()
    elseif command == "diagnostics" then SC.UI.Diagnostics()
    elseif command == "last" then
        if SC.Engine.lastDraft then
            SC.UI.OpenOptions()
            SC.UI.ShowTransfer("Last announcement · copy to chat", SC.Engine.lastDraft)
        else
            SC.Print("No local announcement to copy yet.")
        end
    else SC.Print("/spellchat [toggle | options | diagnostics | last | help]") end
end

local function initialize()
    local account, character = SC.Model.Load(SpellChatDB, SpellChatCharacterDB)
    if not account then SC.Print(character); return end
    SC.account, SC.character, SC.settings = account, character, account.settings
    SpellChatDB, SpellChatCharacterDB = account, character
    SC.Engine.Note("Initialized SpellChat " .. SC.version)
    for _, event in ipairs(castEvents) do
        local ok = pcall(frame.RegisterUnitEvent, frame, event, "player")
        if not ok then
            ok = pcall(frame.RegisterEvent, frame, event)
            if not ok then SC.Engine.Note("Unavailable event " .. event) end
        end
    end
    frame:RegisterEvent("ADDON_ACTION_BLOCKED")
    frame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    frame:RegisterEvent("SPELLS_CHANGED")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    SLASH_SPELLCHAT1 = "/spellchat"
    local taken
    for key, value in pairs(_G) do
        if type(key) == "string" and key:match("^SLASH_") and type(value) == "string" and value:lower() == "/sc" then
            taken = true
            break
        end
    end
    if not taken then SLASH_SPELLCHAT2 = "/sc" end
    SlashCmdList.SPELLCHAT = slash
    SC.UI.Initialize()
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, unit, ...)
    if event == "ADDON_LOADED" then
        if unit == name then
            self:UnregisterEvent(event)
            initialize()
        end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if SC.Client.Text(unit) == name then
            SC.blocked = true
            SC.lastBlocked = event .. " " .. (SC.Client.Text((...)) or "(unknown action)")
        end
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        refresh()
        if event == "PLAYER_ENTERING_WORLD" then greet() end
    else
        SC.Engine.Cast(event, unit, ...)
    end
end)
