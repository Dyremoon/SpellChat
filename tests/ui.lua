-- Builds the real window against a strict widget mock. Unknown widget methods raise errors.
local checked = 0
local function equal(actual, expected, what)
    checked = checked + 1
    assert(actual == expected, ("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)))
end

local all, played = {}, {}
local known = {}
for name in ([[
    SetMaxBytes SetAutoFocus HighlightText SetJustifyH SetJustifyV SetWordWrap SetTextColor SetVertexColor
    SetColorTexture SetAlpha SetScrollChild SetBackdrop SetBackdropColor SetBackdropBorderColor SetFrameStrata
    SetClampedToScreen SetMovable EnableMouse RegisterForDrag RegisterForClicks SetHighlightTexture SetNormalTexture
    SetEnabled SetMultiLine SetFontObject StartMoving StopMovingOrSizing SetPortraitToAsset SetTitle
    SetPushedTexture SetHitRectInsets GenerateMenu SetOwner SetSpellByID RegisterEvent RegisterUnitEvent UnregisterEvent
]]):gmatch("%S+") do known[name] = function() end end

local methods = setmetatable({}, { __index = function(_, key)
    if known[key] then return known[key] end
    if type(key) == "string" and key:match("^[A-Z]") and key ~= "SetInstructions" and key ~= "Instructions" then
        error("unknown widget method " .. key, 2)
    end
end })
local meta = { __index = methods }
local function new(kind, name, parent, template)
    local item = setmetatable({ kind = kind, parent = parent, template = template, scripts = {}, points = {},
        shown = true, text = "", w = 0, h = 0 }, meta)
    all[#all + 1] = item
    return item
end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:ClearAllPoints() self.points = {} end
function methods:SetAllPoints() self.points = { { "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", 0, 0 } } end
function methods:SetSize(w, h) self.w, self.h = w, h end
function methods:SetWidth(w) self.w = w end
function methods:SetHeight(h) self.h = h end
function methods:GetWidth() return self.w end
function methods:GetHeight() return self.h end
function methods:SetScale(v) self.scaled = v end
function methods:GetScale() return self.scaled or 1 end
function methods:GetEffectiveScale() return self:GetScale() end
function methods:GetLeft() return (self.screenLeft or 100) / self:GetScale() end
function methods:GetTop() return (self.screenTop or 900) / self:GetScale() end
function methods:GetStringWidth() return #self.text * 6 end
function methods:AddLine(text, r, g, b, wrap) self.body, self.wrap = text, wrap end
function methods:GetCenter() return 0, 0 end
function methods:GetFrameLevel() return 1 end
function methods:SetFrameLevel() end
function methods:CreateTexture(_, layer) local t = new("Texture", nil, self); t.layer = layer; return t end
function methods:CreateFontString(_, _, font) local t = new("FontString", nil, self); t.font = font; return t end
function methods:GetParent() return self.parent end
function methods:SetParent(p) self.parent = p end
function methods:GetName() return self.name end
function methods:IsObjectType(k) return self.kind == k end
function methods:GetScript(e) return self.scripts[e] end
function methods:GetNormalTexture() return new("Texture", nil, self) end
function methods:SetTexture(value) self.texture = value end
function methods:SetAtlas(value) self.texture = value end
function methods:SetScript(event, handler) self.scripts[event] = handler end
function methods:HookScript(event, handler)
    local old = self.scripts[event]
    self.scripts[event] = old and function(...) old(...); handler(...) end or handler
end
function methods:Fire(event, ...) if self.scripts[event] then self.scripts[event](self, ...) end end
function methods:Show() if not self.shown then self.shown = true; self:Fire("OnShow") end end
function methods:Hide() if self.shown then self.shown = false; self:Fire("OnHide") end end
function methods:SetShown(on) if on then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:SetText(text)
    self.text = text
    if self.kind == "EditBox" then self:Fire("OnTextChanged", false) end
end
function methods:GetText() return self.text end
function methods:GetMaxBytes() return 255 end
function methods:GetCursorPosition() return 0 end
function methods:SetCursorPosition(at) self.cursor = at end
function methods:SetFocus() if not self.focus then self.focus = true; self:Fire("OnEditFocusGained") end end
function methods:HasFocus() return self.focus == true end
function methods:ClearFocus() if self.focus then self.focus = false; self:Fire("OnEditFocusLost") end end
function methods:SetChecked(on) self.checked = on end
function methods:GetChecked() return self.checked end
function methods:SetupMenu(generator) self.generator = generator end

CreateFrame = function(kind, name, parent, template)
    local item = new(kind, name, parent, template)
    if template == "PortraitFrameTemplate" then item.CloseButton = new("Button", nil, item) end
    if template == "SearchBoxTemplate" then item.Instructions = new("FontString", nil, item) end
    if name then _G[name] = item; item.name = name end
    return item
end
UIParent, Minimap = new("Frame"), new("Frame")
UIParent.w, UIParent.h, Minimap.w, Minimap.h = 1920, 1080, 140, 140
GameTooltip, UISpecialFrames, StaticPopupDialogs = new("GameTooltip"), {}, {}
ChatFontNormal = {}
math.atan2 = math.atan2 or math.atan
GetCursorInfo = function() end
InCombatLockdown = function() return false end
StaticPopup_Show = function() end
local clock = 0
GetTime = function() return clock end
IsInGroup, IsInRaid = function() return false end, function() return false end
C_ChatInfo = { SendChatMessage = function() end }
CHAT_MSG_SAY, CHAT_MSG_PARTY, CHAT_MSG_WHISPER = "Say", "Party", "Whisper"
SOUNDKIT = setmetatable({}, { __index = function(_, key) return key end })
PlaySound = function(id) played[#played + 1] = id end

local SC = { version = "test", Print = function() end }
for _, file in ipairs({ "Model", "Client", "Engine", "UI" }) do
    assert(loadfile("SpellChat/" .. file .. ".lua"))("SpellChat", SC)
end
local M, C = SC.Model, SC.Client
SC.account, SC.character = M.Load()
SC.settings = SC.account.settings
SC.Profile = function() return SC.character.profile end
for id, name in pairs({ [10] = "Alpha", [20] = "Bravo" }) do
    local spell = { id = id, base = id, name = name, rank = "Rank " .. id / 10, icon = name .. "Icon", slot = id }
    C.spells[id], C.families[id] = spell, { spell }
    C.list[#C.list + 1] = spell
end
local profile = SC.Profile()
local alpha = M.Add(profile, { spell = 10, message = "alpha text", channel = "WHISPER", recipient = "Ann", cooldown = 5 })
local bravo = M.Add(profile, { spell = 20, message = "bravo text", channel = "WHISPER", recipient = "Bob", cooldown = 9,
    group = true, enabled = false })

local function heard(kit)
    for i = #played, 1, -1 do if played[i] == kit then played = {}; return true end end
    return false
end
local function find(test)
    for _, item in ipairs(all) do if test(item) then return item end end
end

SC.UI.Initialize()
SC.UI.Toggle()
equal(heard("IG_SPELLBOOK_OPEN"), true, "window open sound")

local rowAlpha = find(function(f) return f.remove and f.id == alpha end)
local rowBravo = find(function(f) return f.remove and f.id == bravo end)
local title = find(function(f) return f.kind == "FontString" and f.w == 270 end)
local message = find(function(f) return f.kind == "EditBox" and f.w == 418 end)
local recipient = find(function(f) return f.kind == "EditBox" and f.w == 198 end)
local cooldown = find(function(f) return f.kind == "EditBox" and f.w == 100 end)
local function checkbox(text)
    local caption = find(function(f) return f.kind == "FontString" and f.text == text end)
    return caption.parent
end
local enabled, group = checkbox("Enabled"), checkbox("Quiet when solo")

-- Every editor field follows the selected configuration, in both directions.
for _, case in ipairs({ { rowAlpha, "Alpha", "alpha text", "Ann", "5", true, false },
    { rowBravo, "Bravo", "bravo text", "Bob", "9", false, true },
    { rowAlpha, "Alpha", "alpha text", "Ann", "5", true, false } }) do
    case[1]:Fire("OnClick")
    equal(heard("IG_QUEST_LIST_SELECT"), true, "row sound")
    equal(title.text, case[2], "title")
    equal(message.text, case[3], "message")
    equal(recipient.text, case[4], "recipient")
    equal(cooldown.text, case[5], "cooldown")
    equal(enabled.checked, case[6], "enabled")
    equal(group.checked, case[7], "group")
end

-- An unfinished field edit is saved to the spell being edited, never to the next one selected.
recipient:SetFocus()
recipient.text = "Cara"
rowBravo:Fire("OnClick")
equal(profile.configs[alpha].recipient, "Cara", "edit kept on previous spell")
equal(profile.configs[bravo].recipient, "Bob", "next spell untouched")
equal(recipient.text, "Bob", "field shows next spell")
cooldown:SetFocus()
cooldown.text = "33"
rowAlpha:Fire("OnClick")
equal(profile.configs[bravo].cooldown, 33, "cooldown kept on previous spell")
equal(profile.configs[alpha].cooldown, 5, "cooldown on next spell untouched")
message.text = "typed"
message:Fire("OnTextChanged", true)
equal(profile.configs[alpha].message, "typed", "typing edits the selected spell")
equal(profile.configs[bravo].message, "bravo text", "typing leaves other spells alone")

-- Channel guidance follows the selected configuration.
local help = find(function(f) return f.kind == "FontString" and f.w == 214 end)
equal(help.text, "", "no guidance beside the whisper field")
profile.configs[alpha].channel = "SAY_GROUP"
rowAlpha:Fire("OnClick")
equal(help.text:find("Party or Raid", 1, true) ~= nil, true, "auto guidance")
equal(recipient.shown, false, "recipient hidden")
profile.configs[alpha].channel = "SAY"
rowAlpha:Fire("OnClick")
equal(help.text:find("Only works in instances", 1, true) ~= nil, true, "say guidance")
local channelMenu = find(function(f) return f.caption and f.caption.text == "Chat channel" end)
local choices = {}
local menuSet
channelMenu.generator(nil, { CreateRadio = function(_, text, _, set, value)
    choices[#choices + 1], menuSet = text, set
end })
equal(choices[1], "Auto: Say or Party", "auto listed first")
menuSet("SAY_GROUP")
equal(profile.configs[alpha].channel, "SAY_GROUP", "auto can be selected")

-- Sounds
enabled:SetChecked(false)
enabled:Fire("OnClick")
equal(heard("IG_MAINMENU_OPTION_CHECKBOX_OFF"), true, "checkbox off sound")
equal(profile.configs[alpha].enabled, false, "checkbox applies")
enabled:SetChecked(true)
enabled:Fire("OnClick")
equal(heard("IG_MAINMENU_OPTION_CHECKBOX_ON"), true, "checkbox on sound")
local function press(text)
    find(function(f) return f.kind == "Button" and f.text == text end):Fire("OnClick")
end
press("Reset Message")
equal(heard("IG_MAINMENU_OPTION_CHECKBOX_ON"), true, "button sound")
equal(message.text, "%spell%!", "reset message")
press("Add Spell")
equal(heard("IG_ABILITY_PAGE_TURN"), true, "page turn sound")
press("Back to Configurations")
press("Duplicate")
equal(profile.configs[3].spell, 10, "duplicate")
press("Options")
equal(heard("IG_CHARACTER_INFO_TAB"), true, "tab sound")
local caption = find(function(f) return f.kind == "FontString" and f.text == "Active profile" end)
equal(caption.shown, false, "profile caption hides with its dropdown")
press("Spells")
equal(caption.shown, true, "profile caption returns")

-- Every scroll frame has a bordered track.
for _, frame in ipairs(all) do
    if frame.kind == "ScrollFrame" then
        local track = find(function(f) return f.parent == frame and f.template == "BackdropTemplate" end)
        equal(track ~= nil, true, "scroll track")
    end
end
SpellChatWindow.CloseButton:Fire("OnClick")
equal(heard("IG_SPELLBOOK_CLOSE"), true, "window close sound")

-- Hovering any interactive control explains it.
SC.UI.Toggle()
local tip = GameTooltip
local function hover(item)
    tip.text, tip.body, tip.wrap = "", nil, nil
    item:Fire("OnEnter")
    return tip.text, tip.body
end
local explained = 0
for _, item in ipairs(all) do
    local interactive = item.kind == "CheckButton" or item.kind == "EditBox" or item.kind == "DropdownButton" or
        (item.kind == "Button" and item.template == "UIPanelButtonTemplate")
    local root = item
    while root.parent and root ~= SpellChatWindow do root = root.parent end
    if interactive and root == SpellChatWindow then
        local heading, body = hover(item)
        equal(heading ~= "" and body ~= nil and #body > 10 and tip.wrap == true, true,
            "explanation for " .. item.kind .. " " .. tostring(item.text))
        explained = explained + 1
    end
end
equal(explained > 40, true, "explained controls")
local _, about = hover(checkbox("Capture debug events"))
equal(about:find("For troubleshooting", 1, true) ~= nil, true, "debug help")
for _, gone in ipairs({ "Fix new entries to the selected rank", "Suppress overlapping channels",
    "Smart Channel falls back to Say", "Show contextual tooltips", "Remember position" }) do
    equal(find(function(f) return f.kind == "FontString" and f.text == gone end), nil, gone .. " is gone")
end

equal(find(function(f) return f.kind == "FontString" and f.text == "Group Only" end), nil, "Group Only is gone")
group:SetChecked(true)
group:Fire("OnClick")
local quieted
for _, c in pairs(profile.configs) do if c.group and c.spell == 10 then quieted = true end end
equal(quieted, true, "Quiet when solo applies to the selected spell")

-- The missing-detail option appears only while the message uses a detail that could be missing.
local missingMenu = find(function(f) return f.caption and f.caption.text == "If a detail is missing" end)
local function typeMessage(text)
    message.text = text
    message:Fire("OnTextChanged", true)
    equal(missingMenu.shown, missingMenu.caption.shown, "menu and caption together")
    return missingMenu.shown
end
equal(typeMessage("%spell%!"), false, "hidden for spell only")
equal(typeMessage("%spell% on %target%!"), true, "shown as soon as a target is typed")
equal(typeMessage("%spell%!"), false, "hidden again when it is removed")
press("target")
equal(missingMenu.shown, true, "shown after the target button")
local words, pick = {}
missingMenu.generator(nil, { CreateRadio = function(_, text, _, set) words[#words + 1], pick = text, set end })
equal(table.concat(words, "|"), "Use general words|Don't announce", "wording")
pick("suppress")
typeMessage("%spell%!")
typeMessage("%spell% %focus%")
local kept
for _, c in pairs(profile.configs) do if c.message == "%spell% %focus%" then kept = c.missing end end
equal(kept, "suppress", "choice is kept while hidden")

-- Adding a lower rank announces that rank. Adding the highest follows new ranks.
local function add(id, low)
    local spell = C.spells[id]
    spell.low = low
    press("Add Spell")
    local row = find(function(f) return f.remove and f.spell == spell and f.id == nil and f.shown end)
    row:Fire("OnClick")
    local newest = profile.configs[profile.nextID - 1]
    equal(newest.spell, id, "added spell")
    spell.low = nil
    return newest.rank
end
equal(add(10, true), 10, "lower rank is fixed")
equal(add(20, false), nil, "highest rank is followed")

-- The announcement is a bordered text box; the preview is not.
local box = message.parent
equal(box.template, "BackdropTemplate", "announcement has a border")
equal(box.w == 438 and box.h == 84, true, "announcement box size")
message:ClearFocus()
box:Fire("OnMouseDown")
equal(message.focus, true, "clicking the box starts typing")
message:Fire("OnEnterPressed")
local previewText = find(function(f) return f.kind == "FontString" and f.w == 418 end)
equal(previewText.parent.template, nil, "preview has no border")
typeMessage("one\ntwo\r\nthree")
equal(message.text, "one two three", "line breaks become spaces")
local single
for _, c in pairs(profile.configs) do if c.message == "one two three" then single = M.Config(c).message end end
equal(single, "one two three", "message survives a reload")

local combatBoxes = 0
for _, f in ipairs(all) do if f.kind == "FontString" and f.text == "Combat Only" then combatBoxes = combatBoxes + 1 end end
equal(combatBoxes, 1, "Combat Only is only in the spell editor")
SC.character.x, SC.character.y = -1, -1
SpellChatWindow:Fire("OnDragStop")
equal(SC.character.x == -1 or SC.character.y == -1, false, "position is always remembered")

-- Undo and redo in the announcement box.
local ctrl, shift, alt = true, false, false
IsControlKeyDown = function() return ctrl end
IsShiftKeyDown = function() return shift end
IsAltKeyDown = function() return alt end
local function key(k) message:Fire("OnKeyDown", k); return message.text end
local function edited()
    for _, c in pairs(profile.configs) do if c.message == message.text then return true end end
    return false
end
local function keys(text) -- type one letter at a time
    for i = 1, #text do clock = clock + 0.1; typeMessage(message.text .. text:sub(i, i)) end
end
rowBravo:Fire("OnClick")
rowAlpha:Fire("OnClick")
press("Reset Message")
rowBravo:Fire("OnClick")
rowAlpha:Fire("OnClick")
local start = message.text
equal(key("Z"), start, "nothing to undo on a fresh spell")
keys("help")
keys(" me")
equal(key("Z"), start .. "help ", "undo one word")
equal(edited(), true, "undo is saved to the spell")
equal(key("Z"), start, "undo the first word")
equal(key("Z"), start, "stops at the beginning")
equal(key("Y"), start .. "help ", "redo a word")
equal(key("Y"), start .. "help me", "redo everything")
equal(key("Y"), start .. "help me", "stops at the end")
key("Z")
shift = true
equal(key("Z"), start .. "help me", "Ctrl+Shift+Z redoes")
shift = false
clock = clock + 5
keys("!")
equal(key("Z"), start .. "help me", "a pause starts a new step")
key("Z")
clock = clock + 5
keys("x")
equal(key("Y"), start .. "help x", "typing after undo clears redo")
clock = clock + 5
typeMessage(message.text .. " a long pasted piece of text")
equal(key("Z"), start .. "help x", "a paste is one step")
press("target")
equal(message.text == start .. "help x", false, "button adds a variable")
equal(key("Z"), start .. "help x", "a button is one step")
press("Reset Message")
equal(message.text, "%spell%!", "message reset")
equal(key("Z"), start .. "help x", "Reset Message can be undone")
typeMessage("one two three")
typeMessage("one three")
key("Z")
equal(message.text, "one two three", "undo a deletion in the middle")
equal(message.cursor >= 4 and message.cursor <= 8, true, "cursor lands beside the change")
typeMessage("caf\195\169 ok")
typeMessage("caf\208\169 ok")
key("Z")
local byte = message.text:byte(message.cursor + 1)
equal(byte ~= nil and byte >= 128 and byte < 192, false, "cursor never splits a letter")
ctrl = false
local still = message.text
equal(key("Z"), still, "plain Z types normally")
ctrl, alt = true, true
equal(key("Z"), still, "AltGr is left alone")
alt = false
equal(key("C"), still, "other shortcuts are left alone")
local alphaText, bravoText = message.text
rowBravo:Fire("OnClick")
bravoText = message.text
equal(key("Z"), bravoText, "undo never crosses into another spell")
equal(profile.configs[alpha].message, alphaText, "the other spell is untouched")
typeMessage("bravo edit that is long")
rowAlpha:Fire("OnClick")
equal(key("Z"), alphaText, "switching spells starts a fresh history")
for i = 1, 150 do clock = clock + 5; typeMessage("step " .. i) end
for _ = 1, 200 do key("Z") end
equal(message.text, "step 50", "keeps the last 100 steps")

-- Minimap button bags: the rules ClassicUIForever uses to recognize an addon button.
local mini = find(function(f) return f.name == "SpellChatMinimapButton" end)
equal(mini ~= nil and mini:GetParent() == Minimap, true, "named minimap button")
local called = mini:GetName()
equal(called:lower():find("minimap", 1, true) ~= nil, true, "bag: name mentions minimap")
equal(called:find("^[Mm]ini[Mm]ap"), nil, "bag: name does not start with minimap")
equal(mini:IsObjectType("Button") and mini:IsShown(), true, "bag: shown button")
local pouch = CreateFrame("Frame")
mini:SetParent(pouch)
mini:ClearAllPoints()
mini:SetPoint("CENTER", pouch, "TOPLEFT", 33, -33)
SC.UI.PositionMinimap()
equal(mini.points[1][2], pouch, "stays where the bag put it")
local angle = SC.settings.angle
mini:Fire("OnDragStart")
equal(mini:GetScript("OnUpdate"), nil, "no dragging inside a bag")
mini:Fire("OnDragStop")
equal(SC.settings.angle, angle, "bag does not change its minimap spot")
mini:SetParent(Minimap)
SC.UI.PositionMinimap()
equal(mini.points[1][2], Minimap, "returns to the minimap when released")

-- Resizing from the corner grip.
local grip = find(function(f) return f.scripts.OnMouseDown and f.parent == SpellChatWindow and f.w == 16 end)
local cursorX, cursorY = 100 + 772, 900 - 604
GetCursorPosition = function() return cursorX, cursorY end
local function anchor() local p = SpellChatWindow.points[1]; return p[1], p[4] * SpellChatWindow:GetScale(), p[5] * SpellChatWindow:GetScale() end
grip:Fire("OnMouseDown", "LeftButton")
grip:Fire("OnUpdate")
equal(math.abs(SpellChatWindow:GetScale() - 1) < 1e-6, true, "no jump when the drag starts")
cursorX, cursorY = 100 + 772 * 1.25, 900 - 604 * 1.25
grip:Fire("OnUpdate")
equal(math.abs(SpellChatWindow:GetScale() - 1.25) < 1e-6, true, "follows the cursor")
local point, ax, ay = anchor()
equal(point, "TOPLEFT", "anchored by the top-left corner")
equal(math.abs(ax - 100) + math.abs(ay - 900) < 1e-6, true, "top-left corner stays put")
grip:Fire("OnMouseUp", "LeftButton")
equal(math.abs(SC.character.scale - 1.25) < 1e-6, true, "size saved")
cursorX = 5000
grip:Fire("OnUpdate")
equal(math.abs(SpellChatWindow:GetScale() - 1.25) < 1e-6, true, "stops on release")
grip:Fire("OnMouseDown", "LeftButton")
cursorX, cursorY = 9000, -9000
grip:Fire("OnUpdate")
equal(math.abs(SpellChatWindow:GetScale() - 1.6) < 1e-6, true, "largest size")
cursorX, cursorY = -500, 2000
grip:Fire("OnUpdate")
equal(math.abs(SpellChatWindow:GetScale() - 0.6) < 1e-6, true, "smallest size")
grip:Fire("OnMouseUp", "LeftButton")
grip:Fire("OnMouseUp", "RightButton")
equal(SpellChatWindow:GetScale(), 1, "right-click resets")
equal(SC.character.scale, 1, "reset is saved")
-- The game pushes the window back on screen while it grows; a still cursor must not keep growing it.
SpellChatWindow.screenLeft = 100
cursorX, cursorY = 100 + 772, 900 - 604
grip:Fire("OnMouseDown", "LeftButton")
cursorX, cursorY = 100 + 772 * 1.1, 900 - 604 * 1.1
for step = 1, 30 do
    grip:Fire("OnUpdate")
    SpellChatWindow.screenLeft = 100 - step * 10
end
equal(math.abs(SpellChatWindow:GetScale() - 1.1) < 1e-6, true, "no runaway growth at the screen edge")
grip:Fire("OnMouseUp", "LeftButton")
SpellChatWindow.screenLeft = nil
grip:Fire("OnMouseUp", "RightButton")
local lock = checkbox("Lock window position")
lock:SetChecked(true)
lock:Fire("OnClick")
equal(grip.shown, false, "locked window hides the grip")
lock:SetChecked(false)
lock:Fire("OnClick")
equal(grip.shown, true, "unlocked window shows the grip")
for saved, expected in pairs({ [0.2] = 0.6, [1.3] = 1.3, [9] = 1 }) do
    local _, char = M.Load(nil, { scale = saved })
    equal(char.scale, expected, "saved size " .. saved)
end
local _, fresh = M.Load(nil, {})
equal(fresh.scale, 1, "older saves open at normal size")

-- Local messages go to a chat tab the player can see, even when General is behind another tab.
local heardIn
local function chatFrame(visible, docked)
    local f = { isDocked = docked, visible = visible }
    function f:IsVisible() return self.visible end
    function f:AddMessage(text) heardIn = self; self.last = text end
    return f
end
assert(loadfile("SpellChat/Core.lua"))("SpellChat", SC)
ChatFrame1, ChatFrame2, ChatFrame3, ChatFrame4 = chatFrame(true, 1), chatFrame(false, 1), chatFrame(false), chatFrame(false, 1)
DEFAULT_CHAT_FRAME = ChatFrame1
SC.Print("hello")
equal(heardIn, ChatFrame1, "General in front")
ChatFrame1.visible, ChatFrame4.visible = false, true
SC.Print("hello")
equal(heardIn, ChatFrame4, "Party tab in front")
equal(ChatFrame4.last:find("hello", 1, true) ~= nil, true, "message text kept")
ChatFrame3.visible = true
SC.Print("hello")
equal(heardIn, ChatFrame4, "docked tab beats a floating window")
ChatFrame3.visible, ChatFrame4.visible, ChatFrame2.visible = false, false, true
SC.Print("hello")
equal(heardIn, ChatFrame2, "combat log is used when it is the only one showing")
ChatFrame2.visible = false
SC.Print("hello")
equal(heardIn, ChatFrame1, "General when no chat window is visible")

-- The load message: once per login or reload, after chat has settled, in the visible tab.
local core
for _, f in ipairs(all) do if f.scripts.OnEvent then core = f end end
local waiting = {}
C_Timer = { After = function(_, fn) waiting[#waiting + 1] = fn end }
ChatFrame1.visible, ChatFrame4.visible = false, true
ChatFrame1.last, ChatFrame4.last = nil, nil
SLASH_SPELLCHAT2 = "/sc"
core:Fire("OnEvent", "SPELLS_CHANGED")
equal(#waiting, 0, "no greeting before the world loads")
core:Fire("OnEvent", "PLAYER_ENTERING_WORLD", true, false)
core:Fire("OnEvent", "PLAYER_ENTERING_WORLD", false, false)
equal(#waiting, 1, "greets once, not on every loading screen")
waiting[1]()
equal(heardIn, ChatFrame4, "greets in the visible tab")
equal(ChatFrame4.last, "|cffedc36cSpellChat|r  v" .. SC.version .. " loaded. Type /spellchat or /sc to open it.", "greeting text")
SLASH_SPELLCHAT2, waiting = nil, {}
assert(loadfile("SpellChat/Core.lua"))("SpellChat", SC)
for _, f in ipairs(all) do if f.scripts.OnEvent then core = f end end
core:Fire("OnEvent", "PLAYER_ENTERING_WORLD", false, true)
waiting[1]()
equal(ChatFrame4.last, "|cffedc36cSpellChat|r  v" .. SC.version .. " loaded. Type /spellchat to open it.", "no /sc when another addon has it")
print(("SpellChat UI: %d checks passed"):format(checked))
return all
