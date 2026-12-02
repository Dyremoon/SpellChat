local _, SC = ...
local C = { spells = {}, families = {}, list = {} }
SC.Client = C

function C.Readable(value)
    return not issecretvalue or not issecretvalue(value)
end

function C.Text(value)
    if C.Readable(value) and type(value) == "string" and value ~= "" then return value end
end

function C.Refresh()
    local spells, families, list = {}, {}, {}
    local book = C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if not book or not bank then return end
    for line = 1, book.GetNumSpellBookSkillLines() do
        local skill = book.GetSpellBookSkillLineInfo(line)
        if skill then
            for slot = skill.itemIndexOffset + 1, skill.itemIndexOffset + skill.numSpellBookItems do
                local data = book.GetSpellBookItemInfo(slot, bank)
                if data and data.itemType == Enum.SpellBookItemType.Spell and data.spellID and
                    not spells[data.spellID] and not book.IsSpellBookItemPassive(slot, bank) and
                    not book.IsSpellBookItemOffSpec(slot, bank) then
                    local name, rank = book.GetSpellBookItemName(slot, bank)
                    name, rank = C.Text(name) or C.Text(data.name), C.Text(rank) or C.Text(data.subName)
                    if name then
                        local base = book.FindBaseSpellByID(data.spellID) or data.actionID or data.spellID
                        local spell = { id = data.spellID, base = base, name = name, rank = rank,
                            icon = data.iconID, slot = slot, bank = bank, low = book.IsSpellBookItemLowRank(slot, bank) }
                        local family = families[base] or {}
                        families[base], spells[spell.id] = family, spell
                        family[#family + 1], list[#list + 1] = spell, spell
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        if a.low ~= b.low then return not a.low end
        return a.slot < b.slot
    end)
    C.spells, C.families, C.list = spells, families, list
end

function C.Resolve(config)
    local anchor = C.spells[config.spell]
    local base = anchor and anchor.base or (C_SpellBook and C_SpellBook.FindBaseSpellByID(config.spell)) or config.spell
    local family = C.families[base]
    if not family then return end
    if config.rank then
        local spell = C.spells[config.rank]
        if spell and spell.base == base then return spell end
        return
    end
    local highest
    for _, spell in ipairs(family) do
        if not spell.low then
            if highest then return end
            highest = spell
        end
    end
    return highest
end

function C.Ranks(config)
    local anchor = C.spells[config.spell]
    local base = anchor and anchor.base or (C_SpellBook and C_SpellBook.FindBaseSpellByID(config.spell)) or config.spell
    return C.families[base] or {}
end

function C.Pickup(spell)
    if not spell then return nil, "The selected rank is unavailable." end
    if InCombatLockdown() then return nil, "Action dragging is unavailable during combat." end
    if GetCursorInfo() then return nil, "Clear your cursor before dragging a spell." end
    local ok = pcall(C_SpellBook.PickupSpellBookItem, spell.slot, spell.bank)
    if not ok or GetCursorInfo() ~= "spell" then return nil, "The spell could not be picked up." end
    return true
end

function C.CursorSpell()
    local kind, slot, bank, id = GetCursorInfo()
    if kind ~= "spell" then return end
    if type(id) == "number" and C.spells[id] then return C.spells[id] end
    if bank == Enum.SpellBookSpellBank.Player and type(slot) == "number" then
        local indexed = C_SpellBook.GetSpellBookItemInfo(slot, bank)
        if indexed and (not id or indexed.spellID == id) then return C.spells[indexed.spellID] end
    end
end

function C.Values(spell, target)
    local values = { spell = spell.name, rank = spell.rank, target = target,
        player = C.Text(UnitName("player")), mouseover = C.Text(UnitName("mouseover")),
        focus = C.Text(UnitName("focus")) }
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(spell.id)
        if C.Readable(info) and info and C.Readable(info.startTime) and C.Readable(info.duration) and
            C.Readable(info.isOnGCD) and not info.isOnGCD and info.duration and info.duration > 0 then
            values.cooldown = ("%g s"):format(math.ceil(math.max(0, info.startTime + info.duration - GetTime())))
        end
    end
    return values
end

function C.Channel(channel)
    local instance = IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
    local raid = IsInRaid(LE_PARTY_CATEGORY_HOME)
    local group = IsInGroup(LE_PARTY_CATEGORY_HOME)
    if channel == "SAY_GROUP" then
        if IsInInstance() then return "SAY" end
        return raid and "RAID" or instance and "INSTANCE_CHAT" or group and "PARTY" or "SAY"
    end
    if channel == "SMART" then
        return raid and "RAID" or instance and "INSTANCE_CHAT" or group and "PARTY" or nil
    end
    if channel == "INSTANCE_CHAT" and not instance then return end
    if channel == "RAID" and not raid then return end
    if channel == "PARTY" and (not group or raid) then return end
    if channel == "GUILD" and not IsInGuild() then return end
    if channel == "RAID_WARNING" and (not raid or not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player"))) then return end
    return channel
end

function C.Send(message, channel, recipient)
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage
    if not send then return nil, "Chat API unavailable." end
    if channel == "WHISPER" and (recipient == "" or recipient:find("[%s|]")) then
        return nil, "Enter a whisper recipient as Name-Realm."
    end
    SC.blocked = nil
    local ok, result = pcall(send, message, channel, nil, channel == "WHISPER" and recipient or nil)
    -- The game reports a blocked message while the call is still running.
    if SC.blocked then
        local _, place = IsInInstance()
        SC.lastBlocked = ("The game blocked %s chat (%s%s)"):format(channel, C.Text(place) or "unknown",
            InCombatLockdown() and ", in combat" or "")
        return nil, "The game blocked this message.", true
    end
    if not ok or result == false then return nil, "The client rejected the chat request." end
    return true
end
