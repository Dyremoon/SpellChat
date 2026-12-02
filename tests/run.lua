local SC = {}
local checked = 0
local function equal(actual, expected)
    checked = checked + 1
    assert(actual == expected, ("check %d: expected %s, got %s"):format(checked, tostring(expected), tostring(actual)))
end

for _, file in ipairs({ "Model", "Client", "Engine", "UI", "Core" }) do
    assert(loadfile("SpellChat/" .. file .. ".lua"))
end
for _, file in ipairs({ "Model", "Client", "Engine" }) do
    assert(loadfile("SpellChat/" .. file .. ".lua"))("SpellChat", SC)
end

local M, C, E = SC.Model, SC.Client, SC.Engine
equal(M.Render("%% %spell% %target% 99%", { spell = "Heal" }), "% Heal the target 99%")
equal(M.Render("%spell%%player%", { spell = "Heal", player = "Malfurion" }), "HealMalfurion")
equal(M.Render("%%spell%%", {}), "%spell%")
equal(M.Render("%unsupported%", {}), nil)
equal(M.Render("%target%", {}, "suppress"), nil)
equal(M.Render("%target%", { target = "Tyrande" }, "suppress"), "Tyrande")

local account, character = M.Load({ profiles = { Bad = 1 }, settings = { feedback = false } }, {
    profile = { configs = { [3] = { spell = 2, enabled = false }, [2] = { spell = "bad" } } },
})
equal(account.settings.feedback, false)
equal(character.profile.nextID, 4)
equal(character.profile.configs[3].enabled, false)
equal(character.profile.configs[2], nil)
equal(M.Load({ schema = 2 }), nil)
equal(M.Add(character.profile, { spell = 3, rank = 3, message = "%spell% : é", cooldown = 0.125 }), 4)
local decoded = assert(M.Import(assert(M.Export(character.profile))))
equal(decoded.configs[1].enabled, false)
equal(decoded.configs[2].message, "%spell% : é")
equal(decoded.configs[2].cooldown, 0.125)
equal(M.Import("SpellChat/1\n2:0:success:SAY:0:1:0:0:generic::0000"), nil)
equal(M.Import("SpellChat/1\n2:0:invalid:SAY:0:1:0:0:generic::"), nil)
equal(M.Import("return os.execute('untrusted')"), nil)

local now, grouped, combat, output = 10, false, false, {}
GetTime = function() return now end
UnitName = function(unit) if unit == "player" then return "Malfurion" end end
UnitAffectingCombat = function() return combat end
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
IsInGroup = function(category) return grouped and category ~= 2 end
IsInRaid = function() return false end
IsInGuild = function() return false end
SC.Print = function(message) output[#output + 1] = message end
C_SpellBook = { FindBaseSpellByID = function(id) if id <= 3 then return 1 end end }
local lower = { base = 1, id = 2, name = "Heal", rank = "Rank 1", low = false }
local upper = { base = 1, id = 3, name = "Heal", rank = "Rank 2", low = false }
C.spells, C.families = { [2] = lower }, { [1] = { lower } }
equal(C.Resolve({ spell = 2 }), lower)
C.spells[3], C.families[1][2] = upper, upper
equal(C.Resolve({ spell = 2 }), nil)
lower.low = true
equal(C.Resolve({ spell = 2 }), upper)
equal(C.Resolve({ spell = 2, rank = 2 }), lower)
equal(C.Resolve({ spell = 2, rank = 999 }), nil)
equal(C.Channel("SMART"), nil)

SC.settings = account.settings
equal(SC.settings.autoChat, true)
SC.settings.autoChat = false
SC.settings.feedback = true
local profile = M.Profile()
SC.Profile = function() return profile end
M.Add(profile, { spell = 2, channel = "LOCAL", message = "%target%!", cooldown = 2 })
M.Add(profile, { spell = 2, channel = "LOCAL", message = "duplicate", group = true })
M.Add(profile, { spell = 2, channel = "SAY", message = "%spell%!", combat = true })
E.Rebuild()
E.Cast("UNIT_SPELLCAST_SENT", "player", "Wrong", "failed", 3)
E.Cast("UNIT_SPELLCAST_FAILED", "player", "failed", 3)
E.Cast("UNIT_SPELLCAST_START", "player", "failed", 3)
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "party1", "party", 3)
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "old rank", 2)
equal(#output, 0)
E.Cast("UNIT_SPELLCAST_SENT", "player", "Tyrande", "good", 3)
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "good", 3)
equal(output[1], "Tyrande!")
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "good", 3)
now = 10.5
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "global limit", 3)
equal(#output, 1)
now = 11
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "config limit", 3)
equal(#output, 1)
now, grouped, combat = 13, true, true
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "another", 3)
equal(output[2], "the target!")
equal(output[3], "Local preview (Say): Heal!")
equal(#output, 3)
equal(E.lastDraft, "Heal!")

local calls = 0
C_ChatInfo = { SendChatMessage = function() calls = calls + 1; error("blocked") end }
SC.settings.autoChat = true
now = 16
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "blocked", 3)
equal(calls, 1)
equal(output[5], "The client rejected the chat request. Heal!")
issecretvalue = function(v) return v == "SECRET" end
now = 20
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "SECRET", 3)
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "secret-id", "SECRET")
equal(#output, 7)
IsInInstance = function() return false end
local delivered
C_ChatInfo.SendChatMessage = function(message, channel) delivered = channel .. " " .. message end
now = 25
local before = #output
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "outdoor", 3)
equal(delivered, nil)
for i = before + 1, #output do equal(output[i]:find("Blizzard", 1, true), nil) end
equal(E.lastOutcome, "Cast matched. Outdoor SAY is restricted.")
IsInInstance = function() return true end
delivered = nil
local roar = { base = 5209, id = 5209, name = "Challenging Roar", low = false }
C.spells[5209], C.families[5209] = roar, { roar }
local characterProfile = M.Profile()
local roarID = M.Add(characterProfile, {spell = 5209, channel = "SAY",
    message = "%spell%! [Enemies attacking me for 6 seconds]"})
now = 30
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "inactive-profile", 5209)
equal(delivered, nil)
local cursor
InCombatLockdown = function() return false end
GetCursorInfo = function() return cursor end
C_SpellBook.PickupSpellBookItem = function(slot, bank)
    equal(slot, 6)
    equal(bank, 0)
    cursor = "spell"
end
equal(C.Pickup({slot = 6, bank = 0}), true)
SC.Profile = function() return characterProfile end
E.ProfileChanged()
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "active-profile", 5209)
equal(delivered, "SAY Challenging Roar! [Enemies attacking me for 6 seconds]")
delivered, now = nil, 35
characterProfile.configs[roarID].trigger = "start"
E.Cast("UNIT_SPELLCAST_START", "player", nil, 5209)
equal(delivered, "SAY Challenging Roar! [Enemies attacking me for 6 seconds]")
characterProfile.configs[roarID].trigger = "success"
characterProfile.configs[roarID].channel = "SAY_GROUP"
IsInInstance = function() return false end
grouped, delivered, now = true, nil, 50
E.Cast("UNIT_SPELLCAST_START", "player", "no-cast", 5209)
E.Cast("UNIT_SPELLCAST_FAILED", "player", "no-cast", 5209)
E.Cast("UNIT_SPELLCAST_INTERRUPTED", "player", "interrupted", 5209)
equal(delivered, nil)
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "outdoor-group", 5209)
equal(delivered, "PARTY Challenging Roar! [Enemies attacking me for 6 seconds]")
grouped, delivered, now = false, nil, 55
local quiet = #output
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "outdoor-solo", 5209)
equal(#output, quiet)
equal(delivered, nil)
now = 57
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "outdoor-solo-again", 5209)
equal(#output, quiet)
equal(C.Channel("SAY_GROUP"), "SAY")
grouped = true
equal(C.Channel("SAY_GROUP"), "PARTY")
local savedRaid = IsInRaid
IsInRaid = function() return true end
equal(C.Channel("SAY_GROUP"), "RAID")
IsInInstance = function() return true end
equal(C.Channel("SAY_GROUP"), "SAY")
IsInRaid = savedRaid
equal(C.Channel("SAY_GROUP"), "SAY")
grouped = false
equal(C.Channel("SAY_GROUP"), "SAY")
equal(M.Config({spell = 1, channel = "SAY_GROUP"}).channel, "SAY_GROUP")
IsInInstance = function() return true end
now = 60
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "indoor", 5209)
equal(delivered, "SAY Challenging Roar! [Enemies attacking me for 6 seconds]")
local migrated = M.Profile({configs = {[6] = {spell = 3627, trigger = "native", message = "test", channel = "SAY"}}})
equal(migrated.configs[6].trigger, "success")
equal(M.Config({spell = 3627, trigger = "press"}).trigger, "success")
local rejuvenation = {id = 3627, base = 3627, name = "Rejuvenation", rank = "Rank 6", low = false}
C.spells[3627], C.families[3627] = rejuvenation, {rejuvenation}
SC.Profile = function() return migrated end
E.ProfileChanged()
now, delivered = 70, nil
E.Cast("UNIT_SPELLCAST_FAILED", "player", "failed-rejuvenation", 3627)
equal(delivered, nil)
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "good-rejuvenation", 3627)
equal(delivered, "SAY test")
equal(E.lastOutcome, "Chat requested: SAY")
assert(loadfile("SpellChat/UI.lua"))("SpellChat", SC)
local field = {
    text = "Casting  on %player%", cursor = 8,
    GetText = function(self) return self.text end,
    GetCursorPosition = function(self) return self.cursor end,
    GetMaxBytes = function() return 255 end,
    SetFocus = function(self) self.cursor = 0 end,
    SetText = function(self, text) self.text = text end,
    HighlightText = function() end,
    SetCursorPosition = function(self, pos) self.cursor = pos end,
}
equal(SC.UI.InsertToken(field, "%target%"), true)
equal(SC.UI.InsertToken(field, "%spell%"), true)
equal(field.text, "Casting %target%%spell% on %player%")
equal(field.cursor, 23)
equal(SC.UI.InsertToken(field, "{star}"), true)
equal(field.text, "Casting %target%%spell%{star} on %player%")
field.text = string.rep("x", 254)
equal(SC.UI.InsertToken(field, "{skull}"), false)
equal(#field.text, 254)

-- Moving the old account-wide Group Only option onto each spell.
local function spells(...) return { configs = { { spell = 5, group = false }, { spell = 6, group = true } } } end
local acct, first = M.Load({ settings = { group = true }, profiles = { Shared = spells() } }, { profile = spells() })
equal(acct.settings.group, nil)
equal(acct.profiles.Shared.configs[1].group, true)
equal(first.profile.configs[1].group, true)
equal(acct.settings.defaults.group, true)
first.profile.configs[1].group, acct.profiles.Shared.configs[1].group, acct.settings.defaults.group = false, false, false
local again, same = M.Load(acct, first)
equal(same.profile.configs[1].group, false)
equal(again.profiles.Shared.configs[1].group, false)
equal(again.settings.defaults.group, false)
local _, second = M.Load(again, { profile = spells() })
equal(second.profile.configs[1].group, true)
local plain, off = M.Load({ settings = { group = false }, profiles = { Shared = spells() } }, { profile = spells() })
equal(off.profile.configs[1].group, false)
equal(off.profile.configs[2].group, true)
equal(plain.profiles.Shared.configs[1].group, false)
equal(off.groupMoved, nil)

-- Combat Only moves the same way, and independently of Group Only.
local function fighters() return { configs = { { spell = 5, combat = false, group = false } } } end
local cAcct, cChar = M.Load({ settings = { combat = true, remember = false }, profiles = { Shared = fighters() } }, { profile = fighters(), x = 12, y = 34 })
equal(cAcct.settings.combat, nil)
equal(cAcct.settings.remember, nil)
equal(cAcct.profiles.Shared.configs[1].combat, true)
equal(cAcct.profiles.Shared.configs[1].group, false)
equal(cChar.profile.configs[1].combat, true)
equal(cChar.profile.configs[1].group, false)
equal(cAcct.settings.defaults.combat, true)
equal(cChar.x, 12)
cChar.profile.configs[1].combat = false
local cAgain, cSame = M.Load(cAcct, cChar)
equal(cSame.profile.configs[1].combat, false)
local _, cOther = M.Load(cAgain, { profile = fighters() })
equal(cOther.profile.configs[1].combat, true)
equal(cOther.profile.configs[1].group, false)
local both, bothChar = M.Load({ settings = { combat = true, legacyGroup = true } }, { profile = fighters(), groupMoved = true })
equal(bothChar.profile.configs[1].combat, true)
equal(bothChar.profile.configs[1].group, false)
equal(both.settings.legacyGroup, true)

-- Which messages can be missing a detail.
for message, expected in pairs({ ["%spell%!"] = false, ["%player% casts %spell%"] = false, ["plain"] = false, [""] = false,
    ["%%target%%"] = false, ["100% ready"] = false, ["%bogus%"] = false, ["%spell% on %target%"] = true, ["(%rank%)"] = true,
    ["%cooldown%"] = true, ["%mouseover%"] = true, ["%focus%"] = true, ["%%%target%"] = true }) do
    equal(M.MayLack(message), expected)
end
local none, why = M.Render("%target%", {}, "suppress")
equal(none, nil)
equal(why, "Not announced: the game didn't report %target%.")

-- Options that no longer exist are dropped from older saves without touching the spells.
local trimmed, kept = M.Load({ settings = { tooltips = false, smartSay = true, duplicates = false, defaultFixed = true, interval = 2 } },
    { profile = { configs = { { spell = 5, rank = 5, channel = "SMART", message = "kept" } } } })
for _, field in ipairs({ "tooltips", "smartSay", "duplicates", "defaultFixed" }) do equal(trimmed.settings[field], nil) end
equal(trimmed.settings.interval, 2)
equal(kept.profile.configs[1].rank, 5)
equal(kept.profile.configs[1].channel, "SMART")
equal(kept.profile.configs[1].message, "kept")

-- Two setups that reach the same place post once per cast.
local twice, posts = M.Profile(), {}
M.Add(twice, { spell = 5209, channel = "PARTY", message = "first" })
M.Add(twice, { spell = 5209, channel = "SMART", message = "second" })
SC.Profile = function() return twice end
E.ProfileChanged()
local send = C_ChatInfo.SendChatMessage
C_ChatInfo.SendChatMessage = function(text, channel) posts[#posts + 1] = channel .. " " .. text end
grouped, now = true, 400
IsInInstance = function() return false end
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "one-post", 5209)
equal(table.concat(posts, "|"), "PARTY first")
C_ChatInfo.SendChatMessage = send

-- Solo outdoors is silent for every channel that can't be used there.
local alone = M.Profile()
local aloneID = M.Add(alone, { spell = 5209, message = "alone" })
SC.Profile = function() return alone end
E.ProfileChanged()
SC.settings.feedback, grouped, delivered, now = true, false, nil, 600
IsInInstance = function() return false end
UnitIsGroupLeader = function() return false end
UnitIsGroupAssistant = UnitIsGroupLeader
for _, channel in ipairs({ "SAY", "YELL", "SAY_GROUP", "SMART", "PARTY", "RAID", "RAID_WARNING", "INSTANCE_CHAT" }) do
    alone.configs[aloneID].channel, now = channel, now + 10
    local lines = #output
    E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "alone-" .. channel, 5209)
    equal(delivered, nil)
    equal(#output, lines)
end
-- A silent cast doesn't start the spell's time limit, so joining a group works straight away.
alone.configs[aloneID].channel, alone.configs[aloneID].cooldown, now = "SAY_GROUP", 60, 800
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "alone-then", 5209)
grouped, now = true, 800.1
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "joined", 5209)
equal(delivered, "PARTY alone")
-- Real mistakes while grouped are still explained.
alone.configs[aloneID].channel, alone.configs[aloneID].cooldown, now = "RAID", 0, 900
local lines = #output
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "wrong-channel", 5209)
equal(output[lines + 1], "Chat channel unavailable (Raid).")
E.lastBatch = -math.huge -- the clock restarts below

-- A message the game blocks is reported as blocked, not as sent, and doesn't start the time limit.
local guard = M.Profile()
local guardID = M.Add(guard, { spell = 5209, channel = "PARTY", message = "guarded", cooldown = 60 })
SC.Profile = function() return guard end
E.ProfileChanged()
E.lastBatch, grouped, now = -math.huge, true, 1000
IsInInstance = function() return true, "party" end
local realSend, refuse = C_ChatInfo.SendChatMessage, true
C_ChatInfo.SendChatMessage = function(...)
    if refuse then SC.blocked = true else return realSend(...) end
end
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "refused", 5209)
equal(E.lastOutcome, "The game blocked PARTY chat (party)")
equal(SC.lastBlocked, "The game blocked PARTY chat (party)")
refuse, delivered, now = false, nil, 1001
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "accepted", 5209)
equal(delivered, "PARTY guarded")
equal(E.lastOutcome, "Chat requested: PARTY")
C_ChatInfo.SendChatMessage, E.lastBatch = realSend, -math.huge

-- Quiet when solo, per spell.
IsInInstance = function() return true end
local solo = M.Profile()
local soloID = M.Add(solo, { spell = 5209, channel = "SAY", message = "solo", group = true })
SC.Profile = function() return solo end
E.ProfileChanged()
grouped, delivered, now = false, nil, 500
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "quiet-solo", 5209)
equal(delivered, nil)
grouped, now = true, 510
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "quiet-grouped", 5209)
equal(delivered, "SAY solo")
solo.configs[soloID].group = false
grouped, delivered, now = false, nil, 520
E.Cast("UNIT_SPELLCAST_SUCCEEDED", "player", "loud-solo", 5209)
equal(delivered, "SAY solo")
print(("SpellChat: %d checks passed"):format(checked))
