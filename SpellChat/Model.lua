local _, SC = ...
local M = {}
SC.Model = M

M.channels = { LOCAL = "Local preview", SAY = "Say", YELL = "Yell", PARTY = "Party",
    RAID = "Raid", RAID_WARNING = "Raid Warning", INSTANCE_CHAT = "Instance",
    SAY_GROUP = "Auto: Say or Party", GUILD = "Guild", WHISPER = "Whisper", SMART = "Auto: Party or Raid" }
M.triggers = { success = "On Successful Cast", start = "On Cast Start" }
M.variables = {
    { "spell", "Spell name", "Rebirth" }, { "target", "Recipient reported for this cast", "Tyrande" },
    { "player", "Your character name", "Malfurion" }, { "rank", "Spellbook rank text", "Rank 2" },
    { "cooldown", "Reported cooldown remaining", "30 s" }, { "mouseover", "Mouseover unit", "Thrall" },
    { "focus", "Focus unit", "Jaina" },
}
local known = {}
M.examples = {}
for _, v in ipairs(M.variables) do
    known[v[1]], M.examples[v[1]] = true, v[3]
end

function M.Render(message, values, missing)
    local parts, pos, issue = {}, 1
    while pos <= #message do
        local first = message:find("%", pos, true)
        if not first then
            parts[#parts + 1] = message:sub(pos)
            break
        end
        parts[#parts + 1] = message:sub(pos, first - 1)
        local token = message:sub(first):match("^%%([%a_][%w_]*)%%")
        if message:sub(first + 1, first + 1) == "%" then
            parts[#parts + 1], pos = "%", first + 2
        elseif token then
            if not known[token] then return nil, "Unknown variable %" .. token .. "%" end
            local value = values[token]
            if not value or value == "" then
                issue = issue or token
                value = token == "target" and "the target" or "unknown"
            end
            parts[#parts + 1], pos = value, first + #token + 2
        else
            parts[#parts + 1], pos = "%", first + 1
        end
    end
    if issue and missing == "suppress" then
        return nil, "Not announced: the game didn't report %" .. issue .. "%.", issue
    end
    return table.concat(parts)
end

-- Whether a message uses a detail the game might not report. Spell and player names are always known.
function M.MayLack(message)
    local _, _, token = M.Render(message, { spell = "x", player = "x" }, "suppress")
    return token ~= nil
end

local function integer(value)
    return type(value) == "number" and value >= 1 and value <= 2147483647 and value % 1 == 0
end

local function bounded(value, default, max)
    return type(value) == "number" and value >= 0 and value <= max and value or default
end

local function stringValue(value, default, max)
    if type(value) ~= "string" or #value > max or value:find("[%z\1-\31\127]") then return default end
    return value
end

local function boolean(value, default)
    if type(value) == "boolean" then return value end
    return default
end

function M.Config(raw)
    if type(raw) ~= "table" or not integer(raw.spell) then return end
    return {
        spell = raw.spell, rank = integer(raw.rank) and raw.rank or nil,
        message = stringValue(raw.message, "%spell%!", 255),
        trigger = type(raw.trigger) == "string" and M.triggers[raw.trigger] and raw.trigger or "success",
        channel = type(raw.channel) == "string" and M.channels[raw.channel] and raw.channel or "SAY",
        recipient = stringValue(raw.recipient, "", 100),
        enabled = boolean(raw.enabled, true), group = boolean(raw.group, false),
        combat = boolean(raw.combat, false), cooldown = bounded(raw.cooldown, 0, 600),
        missing = raw.missing == "suppress" and "suppress" or "generic",
    }
end

local function configList(raw)
    local result, maxID = {}, 0
    if type(raw) == "table" then
        for id, value in pairs(raw) do
            if integer(id) then
                local config = M.Config(value)
                if config then
                    result[id], maxID = config, math.max(maxID, id)
                end
            end
        end
    end
    return result, maxID + 1
end

function M.Profile(raw)
    raw = type(raw) == "table" and raw or {}
    local configs, nextID = configList(raw.configs)
    return { configs = configs, nextID = integer(raw.nextID) and math.max(nextID, raw.nextID) or nextID }
end

function M.Load(account, character)
    account = type(account) == "table" and account or {}
    character = type(character) == "table" and character or {}
    if (type(account.schema) == "number" and account.schema > 1) or
        (type(character.schema) == "number" and character.schema > 1) then
        return nil, "Saved data was created by a newer version."
    end
    local settings = type(account.settings) == "table" and account.settings or {}
    local profiles = {}
    if type(account.profiles) == "table" then
        for name, profile in pairs(account.profiles) do
            if M.ValidProfileName(name) and type(profile) == "table" then profiles[name] = M.Profile(profile) end
        end
    end
    local own = M.Profile(character.profile)
    local defaults = M.Config(type(settings.defaults) == "table" and setmetatable({spell = 1}, {__index = settings.defaults}) or {spell = 1})
    -- Group Only and Combat Only were once account-wide options. Where one was on, turn on each spell's own
    -- setting: shared profiles and new spells right away, each character's own spells when that character loads.
    local function moved(field, legacy, done)
        local wasOn = settings[field] == true or settings[legacy] == true
        local function turnOn(profile)
            for _, config in pairs(profile.configs) do config[field] = true end
        end
        if settings[field] == true then
            defaults[field] = true
            for _, profile in pairs(profiles) do turnOn(profile) end
        end
        if wasOn and character[done] ~= true then turnOn(own) end
        return wasOn or nil
    end
    local legacyGroup = moved("group", "legacyGroup", "groupMoved")
    local legacyCombat = moved("combat", "legacyCombat", "combatMoved")
    local selected = type(character.selected) == "string" and profiles[character.selected] and character.selected or nil
    return {
        schema = 1, profiles = profiles,
        settings = {
            enabled = boolean(settings.enabled, true), minimap = boolean(settings.minimap, true),
            angle = bounded(settings.angle, 225, 360), lock = boolean(settings.lock, false),
            feedback = boolean(settings.feedback, true),
            debug = boolean(settings.debug, false),
            legacyGroup = legacyGroup, legacyCombat = legacyCombat,
            interval = bounded(settings.interval, 0.75, 30), highestOnly = boolean(settings.highestOnly, false),
            autoChat = settings.deliveryVersion ~= 1 or boolean(settings.autoChat, true), deliveryVersion = 1,
            defaults = defaults,
        },
    }, {
        schema = 1, profile = own, selected = selected, groupMoved = legacyGroup, combatMoved = legacyCombat,
        scale = math.max(0.6, bounded(character.scale, 1, 1.6)),
        x = bounded(character.x and type(character.x) == "number" and character.x + 10000, 10000, 20000) - 10000,
        y = bounded(character.y and type(character.y) == "number" and character.y + 10000, 10000, 20000) - 10000,
    }
end

function M.ValidProfileName(name)
    return type(name) == "string" and #name <= 48 and name:match("%S") and not name:find("[%z\1-\31\127]")
end

function M.Add(profile, raw)
    local config = M.Config(raw)
    if not config or not integer(profile.nextID) then return end
    local id = profile.nextID
    profile.configs[id], profile.nextID = config, id + 1
    return id
end

local function hex(value)
    return (value:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

local function unhex(value)
    if #value % 2 ~= 0 or value:find("[^a-f0-9]") then return end
    return (value:gsub("..", function(pair) return string.char(tonumber(pair, 16)) end))
end

function M.Export(profile)
    local lines, ids = { "SpellChat/1" }, {}
    for id in pairs(profile.configs) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local c = profile.configs[id]
        lines[#lines + 1] = table.concat({ c.spell, c.rank or 0, c.trigger, c.channel, c.cooldown,
            c.enabled and 1 or 0, c.group and 1 or 0, c.combat and 1 or 0, c.missing,
            hex(c.recipient), hex(c.message) }, ":")
    end
    if #lines > 501 then return nil, "Export supports up to 500 configurations." end
    return table.concat(lines, "\n")
end

function M.Import(input)
    if type(input) ~= "string" or #input > 400000 then return nil, "Invalid or oversized export." end
    input = input:gsub("\r\n", "\n")
    if input == "SpellChat/1" then return M.Profile() end
    local body = input:match("^SpellChat/1\n(.+)$")
    if not body then return nil, "Expected a SpellChat/1 export." end
    local result = M.Profile()
    for line in (body .. "\n"):gmatch("(.-)\n") do
        local spell, rank, trigger, channel, seconds, enabled, group, combat, missing, recipient, message =
            line:match("^(%d+):(%d+):(%a+):([A-Z_]+):([%d.e+-]+):([01]):([01]):([01]):(%a+):([a-f0-9]*):([a-f0-9]*)$")
        spell, rank, seconds = tonumber(spell), tonumber(rank), tonumber(seconds)
        recipient, message = recipient and unhex(recipient), message and unhex(message)
        if trigger == "press" or trigger == "native" then trigger = "success" end
        if result.nextID > 500 or not integer(spell) or (rank ~= 0 and not integer(rank)) or
            not M.triggers[trigger] or not M.channels[channel] or not bounded(seconds, nil, 600) or
            not stringValue(recipient, nil, 100) or not stringValue(message, nil, 255) or
            (missing ~= "suppress" and missing ~= "generic") then
            return nil, "Invalid configuration on line " .. (result.nextID + 1) .. "."
        end
        M.Add(result, { spell = spell, rank = rank, trigger = trigger, channel = channel, cooldown = seconds,
            enabled = enabled == "1", group = group == "1", combat = combat == "1",
            missing = missing, recipient = recipient, message = message })
    end
    return result
end
