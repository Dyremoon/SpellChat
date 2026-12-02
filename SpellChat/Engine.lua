local _, SC = ...
local M, C = SC.Model, SC.Client
local E = { index = {}, targets = {}, events = {}, last = {}, log = {}, lastBatch = -math.huge }
SC.Engine = E

function E.Note(text)
    if not SC.settings or not SC.settings.debug then return end
    if #E.log == 40 then table.remove(E.log, 1) end
    E.log[#E.log + 1] = ("%0.2f  %s"):format(GetTime(), text)
end

function E.Rebuild()
    E.index = {}
    for id, config in pairs(SC.Profile().configs) do
        local spell = C.Resolve(config)
        if config.enabled and spell then
            local bucket = E.index[spell.id] or {}
            E.index[spell.id] = bucket
            bucket[#bucket + 1] = { id = id, config = config, spell = spell }
        end
    end
    for _, bucket in pairs(E.index) do
        table.sort(bucket, function(a, b) return a.id < b.id end)
    end
end

function E.ProfileChanged()
    E.last = {}
    E.Rebuild()
end

local nextPrune = 0
local function prune(now)
    if now < nextPrune then return end
    nextPrune = now + 15
    for guid, entry in pairs(E.targets) do
        if now - entry.time > 120 then E.targets[guid] = nil end
    end
    for key, time in pairs(E.events) do
        if now - time > 120 then E.events[key] = nil end
    end
end

local function feedback(reason, message)
    E.Note(reason)
    if SC.settings.feedback then SC.Print(reason .. (message and " " .. message or "")) end
end

-- Returns whether an announcement went out, so a silent one never uses up its time limits.
local function deliver(config, message, channel)
    E.lastOutcome = "Announcement channel: " .. channel
    if channel == "LOCAL" then
        SC.Print(message)
        return true
    end
    E.lastDraft = message
    if not SC.settings.autoChat then
        feedback("Local preview (" .. M.channels[channel] .. "):", message)
        return true
    end
    if (channel == "SAY" or channel == "YELL") and IsInInstance and not IsInInstance() then
        E.lastOutcome = "Cast matched. Outdoor " .. channel .. " is restricted."
        E.Note(E.lastOutcome)
        return false
    end
    local sent, reason, blocked = C.Send(message, channel, config.recipient)
    E.lastOutcome = sent and ("Chat requested: " .. channel) or blocked and SC.lastBlocked or reason
    E.Note(E.lastOutcome)
    if blocked then return false end
    if not sent then
        feedback(reason, message)
        return true
    end
    return true
end

-- Channels that only exist in a group. Being solo is normal, so it isn't worth a note.
local groupChannels = { PARTY = true, RAID = true, RAID_WARNING = true, INSTANCE_CHAT = true, SMART = true }

local function process(bucket, trigger, target, now)
    local options = SC.settings
    if not options.enabled then return end
    local grouped, inCombat = IsInGroup(), UnitAffectingCombat("player")
    if not C.Readable(grouped) then grouped = false end
    if not C.Readable(inCombat) then inCombat = false end
    if now - E.lastBatch < options.interval then E.Note("Global interval"); return end
    local destinations, count, values = {}, 0
    for _, entry in ipairs(bucket) do
        local c, id = entry.config, entry.id
        if c.trigger == trigger and (not c.group or grouped) and (not c.combat or inCombat) and
            now - (E.last[id] or -math.huge) >= c.cooldown then
            local channel = C.Channel(c.channel)
            if not channel and not grouped and groupChannels[c.channel] then
                E.lastOutcome = "Cast matched. Not in a group."
                E.Note(E.lastOutcome)
            elseif not channel then
                feedback("Chat channel unavailable (" .. M.channels[c.channel] .. ").")
            else
                local destination = channel .. "\001" .. (channel == "WHISPER" and c.recipient:lower() or "")
                if destinations[destination] then
                    E.Note("Overlapping destination for configuration " .. id)
                else
                    values = values or C.Values(entry.spell, target)
                    local message, issue = M.Render(c.message, values, c.missing)
                    if message and message:match("%S") and #message <= 255 and not message:find("[%z\1-\31\127]") then
                        if deliver(c, message, channel) then
                            E.last[id], destinations[destination], count = now, true, count + 1
                            if count >= 3 then break end
                        end
                    else
                        feedback(issue or "Announcement is empty, too long, or contains control characters.")
                    end
                end
            end
        end
    end
    if count > 0 then E.lastBatch = now end
end

local triggers = {
    UNIT_SPELLCAST_START = "start", UNIT_SPELLCAST_CHANNEL_START = "start",
    UNIT_SPELLCAST_SUCCEEDED = "success",
}

function E.Cast(event, unit, a, b, c)
    if not C.Readable(unit) or unit ~= "player" then return end
    local sent = event == "UNIT_SPELLCAST_SENT"
    local guid, spellID
    if sent then guid, spellID = b, c else guid, spellID = a, b end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        E.lastSuccess = "Latest player success: " .. (C.Readable(spellID) and tostring(spellID) or "restricted ID")
        E.lastOutcome = "No matching enabled rank or success rule."
    end
    if not C.Readable(spellID) or type(spellID) ~= "number" then return end
    guid = C.Text(guid)
    local now = GetTime()
    prune(now)
    local trigger = triggers[event]
    if sent then
        if guid and E.index[spellID] then
            E.targets[guid] = { id = spellID, name = C.Text(a), time = now }
        end
        return
    elseif not trigger then
        if guid then E.targets[guid] = nil end
        return
    end
    local bucket = E.index[spellID]
    if not bucket then E.Note("No enabled resolved configuration for spell " .. spellID); return end
    if guid then
        local key = trigger .. ":" .. guid
        if E.events[key] then return end
        E.events[key] = now
    end
    E.Note(("%s %d"):format(trigger, spellID))
    local context = guid and E.targets[guid]
    process(bucket, trigger, context and context.id == spellID and context.name, now)
end
