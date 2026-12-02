local _, SC = ...
local M, C = SC.Model, SC.Client
local UI = {}
SC.UI = UI

local window, grip, left, right, add, search, list, selected, picking, mode, minimap
local dragIn
local refresh, showList
local icon = "Interface\\AddOns\\SpellChat\\Media\\Icon"
local roundIcon = "Interface\\AddOns\\SpellChat\\Media\\IconRound"
local question = "Interface\\Icons\\INV_Misc_QuestionMark"
local width, height = 772, 604

local function sound(kit)
    local id = SOUNDKIT and SOUNDKIT[kit]
    if id then PlaySound(id) end
end

local function setAtlas(texture, name)
    if not (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)) then return false end
    texture:SetAtlas(name)
    return true
end

-- Dark panel with a thin bronze edge.
local function plate(parent, alpha)
    local item = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    item:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    item:SetBackdropColor(0.03, 0.02, 0.01, alpha)
    item:SetBackdropBorderColor(0.6, 0.48, 0.26, 1)
    return item
end

-- Bordered multi-line text box. Clicking anywhere inside it starts typing, and the border lights up.
local function textBox(parent, x, y, w, h, max)
    local box = plate(parent, 0.9)
    box:SetPoint("TOPLEFT", x, -y)
    box:SetSize(w, h)
    local item = CreateFrame("EditBox", nil, box)
    item:SetPoint("TOPLEFT", 10, -8)
    item:SetSize(w - 20, h - 16)
    item:SetMultiLine(true)
    item:SetAutoFocus(false)
    item:SetFontObject(ChatFontNormal)
    item:SetMaxBytes(max)
    item:SetScript("OnEnterPressed", item.ClearFocus)
    item:SetScript("OnEscapePressed", item.ClearFocus)
    item:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(1, 0.82, 0.35, 1) end)
    item:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(0.6, 0.48, 0.26, 1) end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() item:SetFocus() end)
    return item
end

-- Inset panel lined with the spellbook page, darkened to keep light text readable.
local function panel(parent, x, y, w, h)
    local item = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    item:SetPoint("TOPLEFT", x, -y)
    item:SetSize(w, h)
    local art = item:CreateTexture(nil, "BACKGROUND", nil, 1)
    art:SetPoint("TOPLEFT", 3, -3)
    art:SetPoint("BOTTOMRIGHT", -3, 3)
    if setAtlas(art, "spellbook-Page-Right-C60") then
        art:SetVertexColor(0.27, 0.22, 0.17)
    else
        art:SetColorTexture(0.07, 0.05, 0.035, 0.9)
    end
    return item
end

local function divider(parent, y, w)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Common\\UI-TooltipDivider-Transparent")
    line:SetVertexColor(0.95, 0.75, 0.4)
    line:SetPoint("TOPLEFT", 0, -y)
    line:SetSize(w, 8)
end

local function iconBorder(parent, texture, size)
    local border = parent:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    border:SetPoint("CENTER", texture, "CENTER")
    border:SetSize(size, size)
end

local function label(parent, text, x, y, style)
    local item = parent:CreateFontString(nil, "OVERLAY", style or "GameFontNormal")
    item:SetPoint("TOPLEFT", x, -y)
    item:SetText(text)
    return item
end

local function button(parent, text, x, y, w, click, kit)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetSize(w, 24)
    item:SetPoint("TOPLEFT", x, -y)
    item:SetText(text)
    if click then
        item:SetScript("OnClick", function()
            sound(kit or "IG_MAINMENU_OPTION_CHECKBOX_ON")
            click()
        end)
    end
    return item
end

local function edit(parent, x, y, w, max, template)
    local item = CreateFrame("EditBox", nil, parent, template or "InputBoxTemplate")
    item:SetSize(w, 24)
    item:SetPoint("TOPLEFT", x + 6, -y)
    item:SetAutoFocus(false)
    item:SetMaxBytes(max)
    item:SetScript("OnEnterPressed", item.ClearFocus)
    item:SetScript("OnEscapePressed", item.ClearFocus)
    return item
end

local function tooltip(item, title, body)
    item:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    item:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Make a control's caption explain it too. The area belongs to the control, so it hides with it.
local function explain(item, caption, body)
    tooltip(item, caption:GetText(), body)
    local area = CreateFrame("Frame", nil, item)
    area:SetAllPoints(caption)
    area:EnableMouse(true)
    tooltip(area, caption:GetText(), body)
end

local function trough(frame)
    local track = plate(frame, 0.75)
    track:SetFrameLevel(frame:GetFrameLevel())
    track:SetPoint("TOPLEFT", frame, "TOPRIGHT", 2, 3)
    track:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 26, -3)
end

local function scroll(parent, x, y, w, h)
    local frame = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    frame:SetPoint("TOPLEFT", x, -y)
    frame:SetSize(w, h)
    trough(frame)
    local child = CreateFrame("Frame", nil, frame)
    child:SetSize(w, h)
    frame:SetScrollChild(child)
    return child, frame
end

local function dropdown(parent, title, x, y, width, entries, get, set, help)
    local widget = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    widget.caption = label(parent, title, x, y)
    widget:SetPoint("TOPLEFT", x, -(y + 15))
    widget:SetWidth(width)
    widget:SetupMenu(function(_, root)
        for _, item in ipairs(entries()) do
            root:CreateRadio(item[2], function(value) return get() == value end, set, item[1])
        end
    end)
    if help then explain(widget, widget.caption, help) end
    return widget
end

local channelOrder = { "SAY_GROUP", "SMART", "SAY", "YELL", "PARTY", "RAID", "RAID_WARNING", "INSTANCE_CHAT", "GUILD", "WHISPER", "LOCAL" }
local function channels()
    local items = {}
    for _, key in ipairs(channelOrder) do
        if key == "LOCAL" or (C_ChatInfo and C_ChatInfo.SendChatMessage and
            (key == "SMART" or key == "SAY_GROUP" or _G["CHAT_MSG_" .. key])) then
            items[#items + 1] = { key, M.channels[key] }
        end
    end
    return items
end

local channelHelp = {
    SAY_GROUP = "Instance: Say\nWorld, grouped: Party or Raid\nWorld, solo: nothing",
    SMART = "Uses your raid, instance or\nparty chat. Quiet when solo.",
    SAY = "Only works in instances.\nPick Auto to use Party chat outdoors.",
    YELL = "Only works in instances.\nPick Auto to use Party chat outdoors.",
}

local function triggers()
    return { { "success", M.triggers.success }, { "start", M.triggers.start } }
end

local function missing()
    return { { "generic", "Use general words" }, { "suppress", "Don't announce" } }
end

local function check(parent, text, x, y, change, help)
    local item = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    item:SetPoint("TOPLEFT", x - 4, -y)
    local caption = item:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    caption:SetPoint("LEFT", item, "RIGHT", 1, 0)
    caption:SetText(text)
    item:SetHitRectInsets(0, -(caption:GetStringWidth() + 4), 0, 0)
    if help then tooltip(item, text, help) end
    item:SetScript("OnClick", function(self)
        local on = self:GetChecked() == true
        sound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
        change(on)
    end)
    return item
end

local function confirm(message, action)
    StaticPopupDialogs.SPELLCHAT_CONFIRM = {
        text = message, button1 = ACCEPT, button2 = CANCEL, timeout = 0, whileDead = true,
        hideOnEscape = true, OnAccept = action,
    }
    StaticPopup_Show("SPELLCHAT_CONFIRM")
end

local function config()
    return selected and SC.Profile().configs[selected]
end

local function write(field, value)
    local c = config()
    if not c then return end
    c[field] = value
    SC.Engine.Rebuild()
    refresh()
end

-- Commit pending field edits to the current configuration before selecting another.
local editor = {}
local function blur()
    for _, key in ipairs({ "recipient", "message", "cooldown" }) do
        if editor[key] then editor[key]:ClearFocus() end
    end
end

local function choose(id)
    blur()
    selected = id
    refresh()
end

local function setOption(field, value)
    SC.settings[field] = value
    if field == "minimap" then minimap:SetShown(value) end
    if field == "lock" then grip:SetShown(not value) end
end

local function addSpell(spell)
    if not spell then return end
    blur()
    local data = M.Config(SC.settings.defaults)
    -- Choosing a lower rank means that rank; otherwise follow the highest one as new ranks are learned.
    data.spell, data.rank, data.message = spell.id, spell.low and spell.id or nil, "%spell%!"
    selected = M.Add(SC.Profile(), data)
    picking = false
    search:SetText("")
    SC.Engine.Rebuild()
    refresh()
    return selected
end

local rows = {}
local function rowAt(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Button", nil, list)
    row:SetSize(216, 35)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 36)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    if not setAtlas(row.bg, "Options_List_Active") then row.bg:SetColorTexture(0.85, 0.65, 0.25, 0.28) end
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(27, 27)
    row.icon:SetPoint("LEFT", 7, 0)
    iconBorder(row, row.icon, 45)
    row.title = label(row, "", 44, 4, "GameFontNormal")
    row.title:SetWidth(146)
    row.title:SetWordWrap(false)
    row.title:SetJustifyH("LEFT")
    row.detail = label(row, "", 44, 20, "GameFontHighlightSmall")
    row.detail:SetAlpha(0.75)
    row.detail:SetWordWrap(false)
    row.detail:SetWidth(146)
    row.detail:SetJustifyH("LEFT")
    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove:SetSize(23, 23)
    row.remove:SetPoint("RIGHT", 0, 0)
    tooltip(row.remove, "Delete this configuration")
    row.remove:SetScript("OnClick", function()
        local id, profile = row.id, SC.Profile()
        if not id then return end
        sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        confirm("Delete the " .. row.title:GetText() .. " configuration?", function()
            profile.configs[id] = nil
            if selected == id then selected = nil end
            SC.Engine.Rebuild()
            refresh()
        end)
    end)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function(self)
        local c = self.id and SC.Profile().configs[self.id]
        if c then
            local ok, reason = C.Pickup(C.Resolve(c))
            if not ok then SC.Print(reason) end
        end
    end)
    row:SetScript("OnReceiveDrag", dragIn)
    row:SetScript("OnClick", function(self)
        if GetCursorInfo() == "spell" then dragIn(); return end
        sound("IG_QUEST_LIST_SELECT")
        if picking then addSpell(self.spell) else choose(self.id) end
    end)
    row:SetScript("OnEnter", function(self)
        if self.spell then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(self.spell.id)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
    return row
end

showList = function()
    local needle, count = search:GetText():lower(), 0
    local function show(id, spell, text, detail)
        if not (text .. " " .. detail):lower():find(needle, 1, true) then return end
        count = count + 1
        local row = rowAt(count)
        row.id, row.spell = id, spell
        row.remove:SetShown(id ~= nil)
        row.title:SetText(text)
        row.detail:SetText(detail)
        row.icon:SetTexture(spell and spell.icon or question)
        row.bg:SetShown(id ~= nil and id == selected)
        row:Show()
    end
    if picking then
        for _, spell in ipairs(C.list) do
            if not SC.settings.highestOnly or not spell.low then
                show(nil, spell, spell.name, spell.rank or "")
            end
        end
    else
        local ids = {}
        for id in pairs(SC.Profile().configs) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local c = SC.Profile().configs[id]
            local resolved = C.Resolve(c)
            local spell = resolved or C.spells[c.spell]
            local state = c.enabled and (resolved and "Enabled" or "Unavailable") or "Disabled"
            local rank = spell and spell.rank
            show(id, spell, spell and spell.name or ("Spell #" .. c.spell), rank and rank ~= "" and rank .. " · " .. state or state)
        end
    end
    for i = count + 1, #rows do rows[i]:Hide() end
    list:SetHeight(math.max(1, count * 36))
    left.empty:SetShown(count == 0)
    left.empty:SetText(needle ~= "" and "No matching spells." or picking and "No active spells found." or "No configured spells yet.")
end

local function updatePreview()
    local c = config()
    if not c then return end
    local mayLack = M.MayLack(c.message)
    editor.missing:SetShown(mayLack)
    editor.missing.caption:SetShown(mayLack)
    local values = {}
    for key, value in pairs(M.examples) do values[key] = value end
    local spell = C.Resolve(c)
    if spell then values.spell, values.rank = spell.name, spell.rank or M.examples.rank end
    local message, issue = M.Render(c.message, values, c.missing)
    if message and #message > 255 then issue = "Preview exceeds the chat limit of 255 bytes." end
    editor.preview:SetText(issue or (message ~= "" and message or "Empty announcement"))
    editor.preview:SetTextColor(issue and 1 or 0.92, issue and 0.4 or 0.92, issue and 0.4 or 0.92)
    return not issue and message or nil
end

function UI.InsertToken(field, token)
    local text = field:GetText()
    if #text + #token > field:GetMaxBytes() then return false end
    local cursor = field:GetCursorPosition()
    local updated = text:sub(1, cursor) .. token .. text:sub(cursor + 1)
    field:SetFocus()
    field:SetText(updated)
    field:HighlightText(0, 0)
    field:SetCursorPosition(cursor + #token)
    return true
end

-- Undo and redo for the announcement being edited. Text boxes have none of their own.
-- Typing is grouped into words; pastes, buttons and resets are steps of their own.
local history = {}
local function shared(a, b, from, to, step)
    local count, limit = 0, math.min(#a, #b)
    while count < limit and a:byte(from(a) + count * step) == b:byte(from(b) + count * step) do count = count + 1 end
    return count
end
local function first() return 1 end
local function last(text) return #text end

local function follow(c)
    history = { owner = c, text = c.message, undo = {}, redo = {} }
end

local function record(c, text, whole)
    if history.owner ~= c then follow(c) end
    local before, now = history.text, GetTime()
    if text == before then return end
    local growth = #text - #before
    local at = shared(before, text, first, nil, 1)
    -- A keystroke only adds or only removes; replacing text with something else is a step of its own.
    local pure = at + shared(before, text, last, nil, -1) >= math.min(#before, #text)
    local kind = not whole and pure and growth ~= 0 and math.abs(growth) <= 4 and (growth > 0 and "add" or "cut") or nil
    local newWord = kind == "add" and before:sub(at, at) == " " and text:sub(at + 1, at + 1) ~= " "
    local joins = kind and kind == history.kind and now - history.time < 1 and not newWord
    if not joins then
        if #history.undo == 100 then table.remove(history.undo, 1) end
        history.undo[#history.undo + 1] = before
    end
    history.text, history.kind, history.time, history.redo = text, kind, now, {}
end

local function travel(from, to)
    local c = config()
    if not c or history.owner ~= c or #from == 0 then return end
    local text, before = table.remove(from), history.text
    to[#to + 1] = before
    history.text, history.kind = text, nil
    c.message = text
    -- Leave the cursor just after whatever changed, never inside a multi-byte letter.
    local cursor = math.max(#text - shared(before, text, last, nil, -1), shared(before, text, first, nil, 1))
    while cursor < #text and text:byte(cursor + 1) >= 128 and text:byte(cursor + 1) < 192 do cursor = cursor + 1 end
    editor.message:SetText(text)
    editor.message:SetCursorPosition(cursor)
    updatePreview()
end

local function shortcut(_, key)
    if not IsControlKeyDown() or IsAltKeyDown() then return end
    if key == "Y" or (key == "Z" and IsShiftKeyDown()) then
        travel(history.redo or {}, history.undo)
    elseif key == "Z" then
        travel(history.undo or {}, history.redo)
    end
end

local function insertAnnouncementToken(token)
    local c = config()
    if not c then return end
    if not UI.InsertToken(editor.message, token) then
        SC.Print("The announcement would exceed 255 bytes.")
        return
    end
    local text = editor.message:GetText()
    record(c, text, true)
    c.message = text
    updatePreview()
end

local function buildEditor()
    local canvas
    canvas, editor.scroll = scroll(right, 14, 10, 440, 504)
    canvas:SetHeight(656)
    local header = plate(canvas, 0.6)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetSize(438, 48)
    editor.icon = header:CreateTexture(nil, "ARTWORK")
    editor.icon:SetSize(30, 30)
    editor.icon:SetPoint("LEFT", 10, 0)
    iconBorder(header, editor.icon, 50)
    editor.title = label(header, "", 52, 16, "GameFontNormalLarge")
    editor.title:SetWidth(270)
    editor.title:SetWordWrap(false)
    editor.title:SetJustifyH("LEFT")
    editor.enabled = check(header, "Enabled", 336, 8, function(v) write("enabled", v) end,
        "Turns this spell's announcement on or off without deleting it.")
    editor.rank = dropdown(canvas, "Spell rank", 0, 58, 207, function()
        local items = { { "highest", "Highest Available Rank" } }
        if config() then
            for _, spell in ipairs(C.Ranks(config())) do
                items[#items + 1] = { spell.id, spell.rank and spell.rank ~= "" and spell.rank or spell.name }
            end
            local rank = config().rank
            if rank and not C.Resolve(config()) then
                items[#items + 1] = { rank, "Unavailable fixed rank (" .. rank .. ")" }
            end
        end
        return items
    end, function() return config() and (config().rank or "highest") end,
        function(v) write("rank", v ~= "highest" and v or nil) end,
        "Announce only your highest learned rank, or one specific rank.")

    editor.trigger = dropdown(canvas, "Announcement trigger", 222, 58, 207, triggers,
        function() return config() and config().trigger end, function(v) write("trigger", v) end,
        "On Successful Cast waits until the spell goes off. On Cast Start announces as a cast or channel begins, so it does nothing for instant spells.")
    label(canvas, "Scope · Any Cast of This Spell", 0, 106, "GameFontHighlightSmall")
    editor.channel = dropdown(canvas, "Chat channel", 0, 125, 207, channels,
        function() return config() and config().channel end, function(v) write("channel", v) end,
        "Where this announcement goes. Auto: Say or Party uses Say in instances and group chat outdoors. Auto: Party or Raid always uses group chat. Local preview shows it only to you.")
    editor.channelHelp = label(canvas, "", 222, 128, "GameFontHighlightSmall")
    editor.channelHelp:SetWidth(214)
    editor.channelHelp:SetJustifyH("LEFT")
    editor.recipientLabel = label(canvas, "Whisper recipient", 222, 125)
    editor.recipient = edit(canvas, 222, 140, 198, 100)
    explain(editor.recipient, editor.recipientLabel, "Who to whisper, written as Name or Name-Realm.")
    editor.recipient:SetScript("OnEditFocusLost", function(self)
        if config() and config().channel == "WHISPER" then write("recipient", self:GetText()) end
    end)
    divider(canvas, 169, 438)
    local messageLabel = label(canvas, "Announcement", 0, 182)
    editor.message = textBox(canvas, 0, 198, 438, 84, 255)
    explain(editor.message, messageLabel, "The message to send, up to 255 bytes. Use the buttons below to add spell details and raid markers. Ctrl+Z undoes and Ctrl+Y redoes.")
    editor.message:SetScript("OnKeyDown", shortcut)
    editor.message:SetScript("OnTextChanged", function(self, user)
        if not user or not config() then return end
        -- Chat messages are a single line, so pasted line breaks become spaces.
        local text = self:GetText()
        if text:find("[\r\n]") then
            local cursor = self:GetCursorPosition()
            text = text:gsub("\r\n", "\n"):gsub("[\r\n]", " ")
            self:SetText(text)
            self:SetCursorPosition(math.min(cursor, #text))
        end
        local c = config()
        record(c, text)
        c.message = text
        updatePreview()
    end)
    local x = 0
    for _, v in ipairs(M.variables) do
        local token = "%" .. v[1] .. "%"
        local w = v[1] == "mouseover" and 76 or v[1] == "cooldown" and 74 or 55
        local item = button(canvas, v[1], x, 290, w, function()
            insertAnnouncementToken(token)
        end)
        tooltip(item, token, v[2] .. ". Example: " .. v[3])
        x = x + w + 2
    end
    label(canvas, "Raid markers", 0, 326)
    local markers = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
    for i, marker in ipairs(markers) do
        local token = "{" .. marker .. "}"
        local item = button(canvas, "", 90 + (i - 1) * 35, 320, 32, function()
            insertAnnouncementToken(token)
        end)
        local texture = item:CreateTexture(nil, "ARTWORK")
        texture:SetSize(18, 18)
        texture:SetPoint("CENTER")
        texture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
        tooltip(item, token, "Adds this raid marker to your message.")
    end
    divider(canvas, 349, 438)
    label(canvas, "What others will see (sample values)", 0, 362)
    local preview = CreateFrame("Frame", nil, canvas)
    preview:SetPoint("TOPLEFT", 0, -378)
    preview:SetSize(438, 54)
    local tint = preview:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints()
    tint:SetColorTexture(0.85, 0.65, 0.3, 0.10)
    local bar = preview:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMLEFT", 0, 0)
    bar:SetWidth(3)
    bar:SetColorTexture(0.85, 0.65, 0.3, 0.85)
    editor.preview = label(preview, "", 10, 9, "GameFontHighlightSmall")
    editor.preview:SetWidth(418)
    editor.preview:SetHeight(38)
    editor.preview:SetJustifyH("LEFT")
    editor.preview:SetJustifyV("TOP")
    tooltip(button(canvas, "Test Locally", 0, 440, 105, function()
        local message = updatePreview()
        if message and message:match("%S") then SC.Print(message) end
    end), "Test Locally", "Shows the preview in your chat window. Nobody else sees it.")
    tooltip(button(canvas, "Reset Message", 114, 440, 115, function() write("message", "%spell%!") end),
        "Reset Message", "Replaces this message with the default: %spell%!")
    editor.drag = button(canvas, "Drag to Action Bar", 245, 440, 155)
    editor.drag:RegisterForDrag("LeftButton")
    editor.drag:SetScript("OnDragStart", function()
        local c = config()
        if c then
            local ok, issue = C.Pickup(C.Resolve(c))
            if not ok then SC.Print(issue) end
        end
    end)
    tooltip(editor.drag, "Drag to Action Bar", "Drag from here onto an action bar to place this spell. If you learn a new rank, check that your bar updated.")
    divider(canvas, 471, 438)
    editor.missing = dropdown(canvas, "If a detail is missing", 222, 483, 207, missing,
        function() return config() and config().missing end, function(v) write("missing", v) end,
        "Your message uses a detail the game may not report, such as the target. Use general words writes \"the target\" or \"unknown\" instead. Don't announce skips the message.")
    local cooldownLabel = label(canvas, "Seconds between announcements", 0, 483)
    editor.cooldown = edit(canvas, 0, 498, 100, 6)
    explain(editor.cooldown, cooldownLabel, "The shortest time between two announcements of this spell, 0 to 600 seconds. It never stops you from casting.")
    editor.cooldown:SetScript("OnEditFocusLost", function(self)
        if config() then write("cooldown", math.max(0, math.min(600, tonumber(self:GetText()) or config().cooldown))) end
    end)
    editor.group = check(canvas, "Quiet when solo", 0, 530, function(v) write("group", v) end,
        "Doesn't announce this spell while you're alone. Only matters for channels that work solo: Guild, Whisper, Local preview, and Say or Yell in instances. Party and Raid already need a group.")
    editor.combat = check(canvas, "Combat Only", 160, 530, function(v) write("combat", v) end,
        "Announces this spell only while you're in combat.")
    tooltip(button(canvas, "Duplicate", 0, 567, 105, function()
        if not config() then return end
        blur()
        selected = M.Add(SC.Profile(), config())
        SC.Engine.Rebuild()
        refresh()
    end), "Duplicate", "Copies this setup, so one spell can have more than one announcement.")
    editor.conflict = label(canvas, "", 0, 599, "GameFontHighlightSmall")
    label(canvas, "The time limit only affects announcements. You can still cast normally.", 0, 634, "GameFontHighlightSmall")
    local sendTest = button(canvas, "Send Test to Channel", 114, 567, 166, function()
        local c = config()
        local message = updatePreview()
        if not c or not message or not message:match("%S") then return end
        local channel = C.Channel(c.channel)
        if not channel or channel == "LOCAL" then SC.Print("Choose an available chat channel first."); return end
        local ok, reason = C.Send(message, channel, c.recipient)
        if not ok then SC.Print(reason) end
    end)
    tooltip(sendTest, "Send Test to Channel", "Posts the preview, with its sample values, to this spell's real chat channel. Other people will see it.")
    editor.conflict:SetWidth(426)
    editor.conflict:SetJustifyH("LEFT")
end

local function refreshEditor()
    local c = config()
    local active = c and not picking
    editor.scroll:SetShown(not not active)
    right.empty:SetShown(not active)
    right.empty.text:SetText(picking and "Choose a learned spell from the list." or "Select a configuration, or choose Add Spell to get started.")
    if not active then return end
    local resolved = C.Resolve(c)
    local spell = resolved or C.spells[c.spell]
    editor.icon:SetTexture(spell and spell.icon or question)
    editor.title:SetText(spell and spell.name or ("Spell #" .. c.spell))
    editor.enabled:SetChecked(c.enabled)
    editor.channel:GenerateMenu()
    editor.trigger:GenerateMenu()
    editor.rank:GenerateMenu()
    editor.missing:GenerateMenu()
    if editor.message:GetText() ~= c.message then
        editor.message:SetText(c.message)
        editor.message:SetCursorPosition(0)
    end
    if history.owner ~= c then follow(c) else record(c, c.message, true) end
    if not editor.recipient:HasFocus() then editor.recipient:SetText(c.recipient) end
    if not editor.cooldown:HasFocus() then editor.cooldown:SetText(tostring(c.cooldown)) end
    editor.recipient:SetShown(c.channel == "WHISPER")
    editor.recipientLabel:SetShown(c.channel == "WHISPER")
    editor.channelHelp:SetText(channelHelp[c.channel] or "")
    editor.group:SetChecked(c.group)
    editor.combat:SetChecked(c.combat)
    editor.drag:SetEnabled(resolved ~= nil)
    local problem
    for id, other in pairs(SC.Profile().configs) do
        if resolved and id ~= selected and c.enabled and other.enabled and
            C.Resolve(other) == resolved and c.trigger == other.trigger and
            (c.channel == other.channel or c.channel == "SMART" or other.channel == "SMART") and
            (c.channel ~= "WHISPER" or c.recipient:lower() == other.recipient:lower()) then
            problem = "Another setup may post this cast to the same place. Only the first one is sent."
            break
        end
    end
    editor.conflict:SetText(problem or (not resolved and "No confirmed learned rank for this configuration." or ""))
    updatePreview()
end

local options, optionChecks, profileMenu, profileName, transfer, defaultMenus, interval, defaultCooldown
local function changedProfile(name)
    blur()
    SC.character.selected = name ~= "character" and name or nil
    selected = nil
    SC.Engine.ProfileChanged()
    refresh()
end

local function saveProfile(copy, rename)
    local name, previous = profileName:GetText():match("^%s*(.-)%s*$"), SC.character.selected
    if not M.ValidProfileName(name) or name == "character" then SC.Print("Enter a valid account profile name."); return end
    if SC.account.profiles[name] then SC.Print("A profile already uses that name."); return end
    if rename and not previous then SC.Print("Select an account profile to rename."); return end
    SC.account.profiles[name] = copy and M.Profile(SC.Profile()) or M.Profile()
    if rename then
        SC.account.profiles[name] = SC.account.profiles[previous]
        SC.account.profiles[previous] = nil
    end
    changedProfile(name)
end

local function profileEntries()
        local names = {}
        for name in pairs(SC.account.profiles) do names[#names + 1] = name end
        table.sort(names)
        local entries = { { "character", "This character" } }
        for _, name in ipairs(names) do entries[#entries + 1] = { name, name } end
        return entries
end

local optionHelp = {
    enabled = "The master switch. When off, SpellChat doesn't announce anything.",
    autoChat = "Sends announcements to chat. When off, they're shown only to you, as long as Show local feedback is on.",
    feedback = "Shows private notes when something goes wrong with an announcement, such as a missing target or a whisper with no name. Only you see them.",
    minimap = "Shows the SpellChat button on your minimap. You can always open SpellChat with /spellchat.",
    lock = "Stops the window from being moved or resized.",
    debug = "For troubleshooting. Records up to 40 recent SpellChat events, shown in Diagnostics, until you reload or log out. Leave this off unless you're looking into a problem.",
}

local function buildOptions()
    local canvas
    options = panel(window, 12, 66, 748, 524)
    canvas = scroll(options, 14, 10, 700, 504)
    canvas:SetHeight(631)
    label(canvas, "General", 0, 0, "GameFontNormalLarge")
    label(canvas, "Defaults apply to new spell configurations.", 0, 25, "GameFontHighlightSmall")
    defaultMenus = {}
    defaultMenus[1] = dropdown(canvas, "Default trigger", 0, 46, 208, triggers,
        function() return SC.settings.defaults.trigger end, function(v) SC.settings.defaults.trigger = v end,
        "When new spells you add will announce: on a successful cast, or as a cast or channel begins.")
    defaultMenus[2] = dropdown(canvas, "Default channel", 224, 46, 208, channels,
        function() return SC.settings.defaults.channel end, function(v) SC.settings.defaults.channel = v end,
        "The chat channel new spells start with. Auto: Say or Party works in most places.")
    defaultMenus[3] = dropdown(canvas, "Default if a detail is missing", 448, 46, 208, missing,
        function() return SC.settings.defaults.missing end, function(v) SC.settings.defaults.missing = v end,
        "What new spells do when their message uses a detail the game doesn't report, such as the target: write general words, or skip the message.")
    optionChecks = {}
    local function option(field, title, x, y)
        optionChecks[field] = check(canvas, title, x, y, function(v) setOption(field, v) end, optionHelp[field])
    end
    local defaultCooldownLabel = label(canvas, "Default cooldown (seconds)", 0, 103)
    defaultCooldown = edit(canvas, 190, 97, 80, 6)
    explain(defaultCooldown, defaultCooldownLabel, "The time between announcements that new spells start with, 0 to 600 seconds.")
    defaultCooldown:SetScript("OnEditFocusLost", function(self)
        SC.settings.defaults.cooldown = math.max(0, math.min(600, tonumber(self:GetText()) or SC.settings.defaults.cooldown))
        self:SetText(tostring(SC.settings.defaults.cooldown))
    end)

    divider(canvas, 126, 692)
    label(canvas, "Announcements", 0, 139, "GameFontNormalLarge")
    option("enabled", "Enable SpellChat", 0, 163)
    option("autoChat", "Send cast announcements to chat", 224, 163)
    option("feedback", "Show local feedback", 474, 163)
    local intervalLabel = label(canvas, "Global interval (seconds)", 0, 201)
    interval = edit(canvas, 190, 195, 80, 6)
    explain(interval, intervalLabel, "The shortest time between announcements of any spells, 0 to 30 seconds. Casts inside it aren't announced.")
    interval:SetScript("OnEditFocusLost", function(self)
        SC.settings.interval = math.max(0, math.min(30, tonumber(self:GetText()) or SC.settings.interval))
        self:SetText(tostring(SC.settings.interval))
    end)
    label(canvas, "Blizzard blocks automatic Say and Yell outside instances, so those casts stay quiet.", 0, 231, "GameFontHighlightSmall")

    divider(canvas, 249, 692)
    label(canvas, "Interface", 0, 262, "GameFontNormalLarge")
    option("minimap", "Show minimap button", 0, 287)
    option("lock", "Lock window position", 224, 287)
    tooltip(button(canvas, "Center Window", 0, 320, 140, function()
        SC.character.x, SC.character.y = 0, 0
        window:ClearAllPoints()
        window:SetPoint("CENTER")
    end), "Center Window", "Moves the window back to the middle of your screen.")
    tooltip(button(canvas, "Reset Size", 148, 320, 100, function() UI.ResetSize() end),
        "Reset Size", "Returns the window to its normal size.")

    divider(canvas, 348, 692)
    label(canvas, "Profiles", 0, 361, "GameFontNormalLarge")
    profileMenu = dropdown(canvas, "Active profile", 0, 386, 208, profileEntries, function() return SC.character.selected or "character" end, changedProfile,
        "Which set of spells this character uses. This character is private to it. Named profiles can be used by any of your characters.")
    local profileLabel = label(canvas, "Account profile name", 224, 386)
    profileName = edit(canvas, 224, 400, 199, 48)
    explain(profileName, profileLabel, "The name to use for Create, Duplicate, Rename and Import.")
    tooltip(button(canvas, "Create", 448, 400, 75, function() saveProfile(false, false) end),
        "Create", "Makes a new, empty account profile with the name you typed.")
    tooltip(button(canvas, "Duplicate", 529, 400, 82, function() saveProfile(true, false) end),
        "Duplicate", "Copies the active profile to a new account profile with the name you typed.")
    tooltip(button(canvas, "Rename", 617, 400, 74, function() saveProfile(true, true) end),
        "Rename", "Renames the active account profile to the name you typed.")
    tooltip(button(canvas, "Reset Profile", 0, 439, 105, function()
        local p = SC.Profile()
        confirm("Remove all configurations from the active profile?", function()
            p.configs = {}
            changedProfile(SC.character.selected or "character")
        end)
    end), "Reset Profile", "Removes every spell from the active profile, after asking you first.")
    tooltip(button(canvas, "Delete Profile", 112, 439, 105, function()
        local name = SC.character.selected
        if not name then SC.Print("Select an account profile to delete."); return end
        confirm("Delete the active account profile?", function()
            SC.account.profiles[name] = nil
            changedProfile("character")
        end)
    end), "Delete Profile", "Deletes the active account profile, after asking you first.")
    tooltip(button(canvas, "Export", 224, 439, 78, function()
        local data, reason = M.Export(SC.Profile())
        if not data then SC.Print(reason); return end
        UI.ShowTransfer("Export · copy the selected text", data)
    end), "Export", "Shows the active profile as text you can copy and share.")
    tooltip(button(canvas, "Import", 308, 439, 78, function()
        UI.ShowTransfer("Import · enter a new account profile name first", "")
    end), "Import", "Makes a new account profile from exported text. Type its name first.")

    divider(canvas, 470, 692)
    label(canvas, "Advanced", 0, 483, "GameFontNormalLarge")
    option("debug", "Capture debug events", 0, 507)
    tooltip(button(canvas, "Diagnostics", 224, 508, 140, UI.Diagnostics), "Diagnostics",
        "Opens a private report to copy into a bug report: versions, spells found, your latest cast and what SpellChat did with it.")
    label(canvas, "SpellChat " .. SC.version .. " · World of Warcraft: Forever", 0, 550, "GameFontHighlightSmall")
    tooltip(button(canvas, "Reset Global Settings", 0, 573, 170, function()
        confirm("Restore SpellChat global options to their defaults?", function()
            local defaults = M.Load()
            SC.settings = defaults.settings
            SC.account.settings = SC.settings
            minimap:SetShown(SC.settings.minimap)
            grip:SetShown(not SC.settings.lock)
            UI.PositionMinimap()
            refresh()
        end)
    end), "Reset Global Settings", "Restores the options on this page to their defaults, after asking you first. Your spells and profiles are kept.")
end

function UI.ShowTransfer(title, data)
    if not transfer then
        transfer = CreateFrame("Frame", nil, window, "BackdropTemplate")
        transfer:SetFrameLevel(window:GetFrameLevel() + 40)
        transfer:SetPoint("CENTER")
        transfer:SetSize(580, 320)
        transfer:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
        transfer:SetBackdropColor(0.025, 0.025, 0.025, 1)
        transfer:EnableMouse(true)
        transfer.title = label(transfer, "", 16, 16, "GameFontNormalLarge")
        local sf = CreateFrame("ScrollFrame", nil, transfer, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 16, -45)
        sf:SetSize(525, 222)
        local field = CreateFrame("EditBox", nil, sf)
        field:SetSize(518, 222)
        field:SetMultiLine(true)
        field:SetAutoFocus(false)
        field:SetFontObject(ChatFontNormal)
        field:SetMaxBytes(400000)
        field:SetScript("OnEscapePressed", function(self) self:ClearFocus(); transfer:Hide() end)
        sf:SetScrollChild(field)
        trough(sf)
        transfer.field = field
        transfer.import = button(transfer, "Import Profile", 16, 280, 130, function()
            local name = profileName:GetText():match("^%s*(.-)%s*$")
            if not M.ValidProfileName(name) or SC.account.profiles[name] or name == "character" then
                SC.Print("Enter a new account profile name before importing."); return
            end
            local data, reason = M.Import(field:GetText())
            if not data then SC.Print(reason); return end
            SC.account.profiles[name] = data
            transfer:Hide()
            changedProfile(name)
        end)
        button(transfer, "Close", 468, 280, 94, function() transfer:Hide() end)
    end
    transfer.title:SetText(title)
    transfer.import:SetShown(data == "")
    transfer:Show()
    transfer.field:SetText(data)
    transfer.field:SetFocus()
    transfer.field:HighlightText()
end

function UI.Diagnostics()
    UI.OpenOptions()
    local version, build, _, toc = GetBuildInfo()
    local lines = { "SpellChat " .. SC.version,
        ("Client %s (%s) · Interface %s"):format(version, build, toc),
        ("Active spellbook entries: %d"):format(#C.list),
        SC.settings.autoChat and "Experimental live chat enabled" or "Local feedback mode",
        SC.settings.debug and "Debug capture enabled" or "Debug capture disabled" }
    for _, entry in ipairs(SC.Engine.log) do lines[#lines + 1] = entry end
    if SC.Engine.lastSuccess then lines[#lines + 1] = SC.Engine.lastSuccess end
    if SC.Engine.lastOutcome then lines[#lines + 1] = SC.Engine.lastOutcome end
    if SC.lastBlocked then lines[#lines + 1] = SC.lastBlocked end
    UI.ShowTransfer("Diagnostics · private to this client", table.concat(lines, "\n"))
end

refresh = function()
    if not window then return end
    local editing = mode ~= "options"
    left:SetShown(editing)
    right:SetShown(editing)
    options:SetShown(not editing)
    window.profile:SetShown(editing)
    window.profile.caption:SetShown(editing)
    if editing then window.profile:GenerateMenu() end
    window.options:SetText(editing and "Options" or "Spells")
    if editing then
        add:SetText(picking and "Back to Configurations" or "Add Spell")
        showList()
        refreshEditor()
    else
        for key, item in pairs(optionChecks) do item:SetChecked(SC.settings[key]) end
        for _, menu in ipairs(defaultMenus) do menu:GenerateMenu() end
        profileMenu:GenerateMenu()
        interval:SetText(tostring(SC.settings.interval))
        defaultCooldown:SetText(tostring(SC.settings.defaults.cooldown))
    end
end

function UI.RefreshIfShown()
    if window and window:IsShown() and mode ~= "options" then refresh() end
end

dragIn = function()
    if InCombatLockdown() then SC.Print("Add spells outside combat."); return end
    local spell = C.CursorSpell()
    if spell and addSpell(spell) then ClearCursor() end
end

local function fitScale(scale)
    local largest = math.min(1.6, (UIParent:GetWidth() - 20) / width, (UIParent:GetHeight() - 20) / height)
    return math.min(math.max(scale, 0.6), largest)
end

local function savePosition()
    local x, y = window:GetCenter()
    local px, py = UIParent:GetCenter()
    SC.character.x, SC.character.y = x - px / window:GetScale(), y - py / window:GetScale()
end

-- The window's top-left corner in screen pixels.
local function corner()
    local scale = window:GetEffectiveScale()
    return window:GetLeft() * scale, window:GetTop() * scale
end

-- Scale the window while the given corner stays put on screen.
local function resize(scale, left, top)
    window:SetScale(fitScale(scale))
    local effective = window:GetEffectiveScale()
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / effective, top / effective)
end

function UI.ResetSize()
    resize(1, corner())
    SC.character.scale = window:GetScale()
    savePosition()
end

local function buildGrip()
    grip = CreateFrame("Button", nil, window)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetFrameLevel(window:GetFrameLevel() + 520)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetShown(not SC.settings.lock)
    tooltip(grip, "Resize", "Drag to make the window larger or smaller. Right-click to return to the normal size.")
    -- Cursor distance from the corner, measured along the window's diagonal. The corner is fixed for
    -- the whole drag: the game may push the window back on screen, which must not change its size.
    local function reach(self)
        local x, y = GetCursorPosition()
        return (x - self.left) * width + (self.top - y) * height
    end
    local function stop(self)
        if not self.reach then return end
        self.reach = nil
        self:SetScript("OnUpdate", nil)
        SC.character.scale = window:GetScale()
        savePosition()
    end
    grip:SetScript("OnMouseDown", function(self, key)
        if key ~= "LeftButton" then return end
        self.left, self.top = corner()
        self.reach, self.scale = reach(self), window:GetScale()
        self:SetScript("OnUpdate", function()
            resize(self.scale * math.max(reach(self), 1) / self.reach, self.left, self.top)
        end)
    end)
    grip:SetScript("OnMouseUp", function(self, key)
        stop(self)
        if key == "RightButton" then UI.ResetSize() end
    end)
    grip:SetScript("OnHide", stop)
end

local function buildWindow()
    window = CreateFrame("Frame", "SpellChatWindow", UIParent, "PortraitFrameTemplate")
    window:Hide()
    window:SetSize(width, height)
    window:SetTitle("SpellChat")
    window:SetPortraitToAsset(roundIcon)
    window.CloseButton:SetScript("OnClick", function() window:Hide() end)
    window:SetScale(fitScale(SC.character.scale))
    window:SetPoint("CENTER", UIParent, "CENTER", SC.character.x, SC.character.y)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) if not SC.settings.lock then self:StartMoving() end end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    window:SetScript("OnShow", function() sound("IG_SPELLBOOK_OPEN") end)
    window:SetScript("OnHide", function()
        sound("IG_SPELLBOOK_CLOSE")
        if transfer then transfer:Hide() end
    end)
    table.insert(UISpecialFrames, "SpellChatWindow")
    window.profile = dropdown(window, "Active profile", 172, 17, 200, profileEntries,
        function() return SC.character.selected or "character" end, changedProfile,
        "Which set of spells this character uses. Make and manage profiles in Options.")
    window.profile.caption:ClearAllPoints()
    window.profile.caption:SetPoint("RIGHT", window.profile, "LEFT", -8, 0)
    window.options = button(window, "Options", 660, 32, 100, function()
        mode = mode == "options" and "spells" or "options"
        if transfer then transfer:Hide() end
        blur()
        refresh()
    end, "IG_CHARACTER_INFO_TAB")
    tooltip(window.options, "Options and Spells", "Switches between your spells and SpellChat's settings.")

    left = CreateFrame("Frame", nil, window)
    left:SetSize(252, 524)
    left:SetPoint("TOPLEFT", 12, -66)
    search = edit(left, 2, 2, 242, 100, "SearchBoxTemplate")
    search:HookScript("OnTextChanged", function() showList() end)
    if search.Instructions then search.Instructions:SetText("Search spells") end
    tooltip(search, "Search spells", "Filters the list by spell name or rank.")
    local filter = check(left, "Highest ranks in spell picker", 4, 27, function(value)
        SC.settings.highestOnly = value
        showList()
    end, "Hides lower ranks when you're choosing a spell to add.")
    filter:SetChecked(SC.settings.highestOnly)
    local listScroll
    local listBox = panel(left, 0, 60, 252, 426)
    list, listScroll = scroll(listBox, 5, 6, 216, 414)
    for _, surface in ipairs({left, listScroll, list, filter, search}) do
        surface:EnableMouse(true)
        surface:SetScript("OnReceiveDrag", dragIn)
    end
    left.empty = label(listBox, "", 14, 16, "GameFontHighlight")
    add = button(left, "Add Spell", 0, 494, 252, function()
        if GetCursorInfo() then dragIn(); return end
        blur()
        picking = not picking
        search:SetText("")
        refresh()
    end, "IG_ABILITY_PAGE_TURN")
    add:SetScript("OnReceiveDrag", dragIn)
    tooltip(add, "Add Spell", "Browse your learned spells, or drop a spell from your spellbook here.")

    right = panel(window, 270, 66, 490, 524)
    right.empty = CreateFrame("Frame", nil, right)
    right.empty:SetAllPoints()
    local book = right.empty:CreateTexture(nil, "ARTWORK")
    book:SetSize(56, 56)
    book:SetPoint("CENTER", 0, 40)
    book:SetTexture(icon)
    iconBorder(right.empty, book, 94)
    right.empty.text = right.empty:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    right.empty.text:SetPoint("TOP", book, "BOTTOM", 0, -18)
    right.empty.text:SetWidth(380)
    buildEditor()
    buildOptions()
    buildGrip()
end

function UI.Toggle()
    if not window then buildWindow() end
    window:SetShown(not window:IsShown())
    if window:IsShown() then refresh() end
end

function UI.OpenOptions()
    if not window then buildWindow() end
    blur()
    mode = "options"
    window:Show()
    refresh()
end

function UI.PositionMinimap()
    if minimap:GetParent() ~= Minimap then return end -- a button bag is holding it
    local angle = math.rad(SC.settings.angle)
    minimap:ClearAllPoints()
    minimap:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * (Minimap:GetWidth() / 2 + 5),
        math.sin(angle) * (Minimap:GetHeight() / 2 + 5))
end

function UI.Initialize()
    BINDING_HEADER_SPELLCHAT = "SpellChat"
    BINDING_NAME_SPELLCHAT_TOGGLE = "Open or close SpellChat"
    SpellChat_Toggle = UI.Toggle
    -- Minimap button bags find addon buttons by name.
    minimap = CreateFrame("Button", "SpellChatMinimapButton", Minimap)
    minimap:SetFrameStrata("MEDIUM")
    minimap:SetSize(32, 32)
    minimap:SetNormalTexture(roundIcon)
    local normal = minimap:GetNormalTexture()
    normal:ClearAllPoints()
    normal:SetPoint("CENTER", -1, 1)
    normal:SetSize(19, 19)
    local rim = minimap:CreateTexture(nil, "OVERLAY")
    rim:SetSize(53, 53)
    rim:SetPoint("TOPLEFT")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    minimap:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    minimap:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimap:RegisterForDrag("LeftButton")
    minimap:SetScript("OnClick", function(_, key)
        if key == "RightButton" then UI.OpenOptions() else UI.Toggle() end
    end)
    local function follow()
        local x, y = GetCursorPosition()
        local mx, my = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        SC.settings.angle = math.deg(math.atan2(y / scale - my, x / scale - mx)) % 360
        UI.PositionMinimap()
    end
    minimap:SetScript("OnDragStart", function(self)
        if self:GetParent() == Minimap then self:SetScript("OnUpdate", follow) end
    end)
    minimap:SetScript("OnDragStop", function(self)
        if not self:GetScript("OnUpdate") then return end
        self:SetScript("OnUpdate", nil)
        follow()
    end)
    tooltip(minimap, "SpellChat", "Left-click: Open or close\nRight-click: Options\nDrag: Move this button")
    minimap:SetShown(SC.settings.minimap)
    UI.PositionMinimap()
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local page = CreateFrame("Frame")
        label(page, "SpellChat", 16, 16, "GameFontNormalLarge")
        button(page, "Open SpellChat Options", 16, 47, 180, UI.OpenOptions)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, "SpellChat"))
    end
end
