-- =========================================================================
-- Engine/WeaveEngine.lua
-- Bi-directional backlinks, keyword weaving & topic dossier clustering.
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

ns.Backlinks = {}
ns.DossierClues = {}

-- -------------------------------------------------------------------------
-- Helper: Case-Insensitive Pattern Generator & Escaper
-- -------------------------------------------------------------------------
local function MakeCaseInsensitivePattern(pattern)
    local p = pattern:gsub("(%%?)(.)", function(percent, letter)
        if percent ~= "" then
            return percent .. letter
        elseif letter:match("%a") then
            return string.format("[%s%s]", letter:lower(), letter:upper())
        elseif letter:match("[%(%)%.%%%+%-%*%?%[%]%^%$]") then
            return "%" .. letter
        else
            return letter
        end
    end)
    return p
end

local function GetDossierZonesLower(dossier)
    if dossier._zonesLower then
        return dossier._zonesLower
    end
    local lowerList = {}
    if dossier.zones then
        for _, z in ipairs(dossier.zones) do
            if type(z) == "string" and z ~= "" then
                lowerList[#lowerList + 1] = z:lower()
            end
        end
    end
    dossier._zonesLower = lowerList
    return lowerList
end

local function EntryMatchesDossierZones(dossierZonesLower, entryZoneLower)
    if not dossierZonesLower or #dossierZonesLower == 0 then return true end
    if not entryZoneLower or entryZoneLower == "" or entryZoneLower == "unknown" or entryZoneLower == "azeroth" then
        return true
    end
    for i = 1, #dossierZonesLower do
        local lz = dossierZonesLower[i]
        if entryZoneLower == lz or entryZoneLower:find(lz, 1, true) or lz:find(entryZoneLower, 1, true) then
            return true
        end
    end
    return false
end

-- -------------------------------------------------------------------------
-- Build Weavable Candidates List
-- -------------------------------------------------------------------------
local cachedCandidates = nil

local function BuildWeavableCandidates()
    if cachedCandidates then return cachedCandidates end

    local list = {}
    local seen = {}

    -- 1. Entity names and triggers in ns.LoreEntries
    if ns.LoreEntries then
        for _, entry in ipairs(ns.LoreEntries) do
            if entry.category ~= "Dossier" then
                if entry.triggerValue and type(entry.triggerValue) == "string" and #entry.triggerValue >= 3 then
                    local val = entry.triggerValue
                    local lval = val:lower()
                    if not seen[lval] then
                        seen[lval] = true
                        local pat = MakeCaseInsensitivePattern(val)
                        table.insert(list, {
                            phrase = val,
                            lowerPhrase = lval,
                            key = entry.key,
                            frontierPat = "%f[%a](" .. pat .. ")%f[%A]",
                        })
                    end
                end

                if entry.title and type(entry.title) == "string" and #entry.title >= 3 then
                    -- Strip level indicators e.g. " (Levels 13-18)" and sub-clauses
                    local cleanTitle = entry.title:gsub("%s*%b()", ""):gsub("%s*:%s*.*", ""):gsub("^%s*(.-)%s*$", "%1")
                    local ltitle = cleanTitle:lower()
                    if #cleanTitle >= 3 and not seen[ltitle] then
                        seen[ltitle] = true
                        local pat = MakeCaseInsensitivePattern(cleanTitle)
                        table.insert(list, {
                            phrase = cleanTitle,
                            lowerPhrase = ltitle,
                            key = entry.key,
                            frontierPat = "%f[%a](" .. pat .. ")%f[%A]",
                        })
                    end
                end
            end
        end
    end

    -- 2. Topic keywords in ns.RawLoreTopics
    if ns.RawLoreTopics then
        for _, topic in ipairs(ns.RawLoreTopics) do
            if topic.keywords then
                for _, kw in ipairs(topic.keywords) do
                    if type(kw) == "string" and #kw >= 3 then
                        local lkw = kw:lower()
                        if not seen[lkw] then
                            seen[lkw] = true
                            local pat = MakeCaseInsensitivePattern(kw)
                            table.insert(list, {
                                phrase = kw,
                                lowerPhrase = lkw,
                                key = topic.key,
                                frontierPat = "%f[%a](" .. pat .. ")%f[%A]",
                            })
                        end
                    end
                end
            end
        end
    end

    -- Sort longest phrases first to prevent substring collisions
    table.sort(list, function(a, b)
        return #a.phrase > #b.phrase
    end)

    cachedCandidates = list
    return cachedCandidates
end

ns.BuildWeavableCandidates = BuildWeavableCandidates

function ns.InvalidateWeaveCache()
    cachedCandidates = nil
end

-- -------------------------------------------------------------------------
-- 1. Weave Text Connections & Case-Insensitive Gold Highlighter
-- -------------------------------------------------------------------------
function ns.WeaveTextConnections(rawText)
    if not rawText or ns.IsSecret(rawText) then
        return "", {}
    end
    if type(rawText) ~= "string" or rawText == "" then
        return tostring(rawText or ""), {}
    end

    local candidates = BuildWeavableCandidates()
    local numCandidates = #candidates
    if numCandidates == 0 then
        return rawText, {}
    end

    local lowerText = rawText:lower()
    local spoilerFree = (ns.db and ns.db.spoilerFree == true) and true or false
    local unlockedCache = {}
    local loreByKey = ns.LoreByKey
    local isEntryUnlocked = ns.IsEntryUnlocked

    local wovenText = rawText
    local tokens = {}
    local matchedKeys = {}
    local seenKeys = {}

    for i = 1, numCandidates do
        local cand = candidates[i]
        -- Fast plain substring pre-check skips 99%+ of non-matching entries in O(1)
        if lowerText:find(cand.lowerPhrase, 1, true) then
            local canHighlight = true
            if spoilerFree then
                local cached = unlockedCache[cand.key]
                if cached == nil then
                    local targetEntry = loreByKey and loreByKey[cand.key]
                    cached = (targetEntry and isEntryUnlocked and isEntryUnlocked(targetEntry)) and true or false
                    unlockedCache[cand.key] = cached
                end
                canHighlight = cached
            end

            if canHighlight then
                local frontierPat = cand.frontierPat
                if wovenText:match(frontierPat) then
                    if not seenKeys[cand.key] then
                        seenKeys[cand.key] = true
                        table.insert(matchedKeys, cand.key)
                    end

                    wovenText = wovenText:gsub(frontierPat, function(matchedWord)
                        local idx = #tokens + 1
                        tokens[idx] = "|cffffd100[" .. matchedWord .. "]|r"
                        return "\001" .. idx .. "\002"
                    end)
                end
            end
        end
    end

    -- Restore tokens from placeholders
    if #tokens > 0 then
        wovenText = wovenText:gsub("\001(%d+)\002", function(idxStr)
            return tokens[tonumber(idxStr)] or ""
        end)
    end

    return wovenText, matchedKeys
end

-- -------------------------------------------------------------------------
-- 2. Rebuild Bi-Directional Backlinks & Topic Dossier Clusters
-- -------------------------------------------------------------------------
local function GetEntrySearchLower(entry)
    if entry._searchLower then
        return entry._searchLower, entry._titleLower, entry._zoneLower
    end
    local parts = {}
    if entry.title and entry.title ~= "" then parts[#parts + 1] = entry.title end
    if entry.summary and entry.summary ~= "" then parts[#parts + 1] = entry.summary end
    if entry.story and entry.story ~= "" then parts[#parts + 1] = entry.story end
    if entry.npc and entry.npc ~= "" then parts[#parts + 1] = entry.npc end
    if entry.zone and entry.zone ~= "" then parts[#parts + 1] = entry.zone end
    entry._searchLower = table.concat(parts, " "):lower()
    entry._titleLower = (entry.title or ""):lower()
    entry._zoneLower = (entry.zone or ""):lower()
    return entry._searchLower, entry._titleLower, entry._zoneLower
end

local function GetDossierCompiledPatterns(dossier)
    if dossier._compiledPatterns then
        return dossier._compiledPatterns
    end
    local patterns = {}
    local keywords = dossier.keywords or {}
    for _, kw in ipairs(keywords) do
        if type(kw) == "string" and #kw >= 3 then
            local kwLower = kw:lower()
            local escapedKw = kwLower:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%1")
            table.insert(patterns, {
                plain = kwLower,
                pat = "%f[%a]" .. escapedKw .. "%f[%A]",
            })
        end
    end
    dossier._compiledPatterns = patterns
    return patterns
end

local DOSSIERS_PER_TICK = 2
local rebuildGeneration = 0

function ns.RebuildLoreWeb(sync)
    rebuildGeneration = rebuildGeneration + 1
    local myGen = rebuildGeneration

    ns.InvalidateWeaveCache()

    if not ns.LoreEntries then
        ns.Backlinks = {}
        ns.DossierClues = {}
        return
    end

    local newBacklinks = {}
    local newDossierClues = {}
    local backlinksSet = {}

    -- 1. Initialize backlink tables for all registered entries
    for _, entry in ipairs(ns.LoreEntries) do
        newBacklinks[entry.key] = {}
        backlinksSet[entry.key] = {}
    end

    local function AddBacklink(targetKey, sourceKey)
        if not targetKey or not sourceKey or targetKey == sourceKey then return end
        newBacklinks[targetKey] = newBacklinks[targetKey] or {}
        backlinksSet[targetKey] = backlinksSet[targetKey] or {}
        if not backlinksSet[targetKey][sourceKey] then
            backlinksSet[targetKey][sourceKey] = true
            table.insert(newBacklinks[targetKey], sourceKey)
        end
    end

    -- 2. Bi-directional backlinks from explicit 'related' references
    for _, entry in ipairs(ns.LoreEntries) do
        if entry.related and type(entry.related) == "table" then
            for _, targetKey in ipairs(entry.related) do
                AddBacklink(targetKey, entry.key)
            end
        end
    end

    -- Expose explicit backlinks right away
    ns.Backlinks = newBacklinks

    -- 3. Collect dossiers for clustering
    local dossiers = {}
    for _, entry in ipairs(ns.LoreEntries) do
        if entry.category == "Dossier" then
            table.insert(dossiers, entry)
        end
    end

    local loreEntriesSnapshot = {}
    for i = 1, #ns.LoreEntries do
        loreEntriesSnapshot[i] = ns.LoreEntries[i]
    end
    local numEntries = #loreEntriesSnapshot
    local loreByKey = ns.LoreByKey

    local function ProcessDossier(dossier)
        local dKey = dossier.key
        local clues = {}
        newDossierClues[dKey] = clues

        -- Preserve the pristine initial seed related list without runaway array expansion
        dossier._seedRelated = dossier._seedRelated or dossier.related or {}
        local cluesMap = {}

        -- Seed with initial related keys
        for _, relKey in ipairs(dossier._seedRelated) do
            if not cluesMap[relKey] and (not loreByKey or loreByKey[relKey]) then
                cluesMap[relKey] = true
                clues[#clues + 1] = relKey
            end
        end

        -- Seed with any puzzle-piece clues attached directly to dossier chapters
        if type(dossier.chapters) == "table" then
            for _, ch in ipairs(dossier.chapters) do
                if type(ch.clues) == "table" then
                    for _, cKey in ipairs(ch.clues) do
                        if not cluesMap[cKey] and (not ns.LoreByKey or ns.LoreByKey[cKey]) then
                            cluesMap[cKey] = true
                            table.insert(ns.DossierClues[dKey], cKey)
                        end
                    end
                end
            end
        end

        local compiledPatterns = GetDossierCompiledPatterns(dossier)
        local numPatterns = #compiledPatterns
        if numPatterns > 0 then
            local dZonesLower = GetDossierZonesLower(dossier)
            local hasDossierZones = (#dZonesLower > 0)

            for i = 1, numEntries do
                local entry = loreEntriesSnapshot[i]
                if entry.key ~= dKey and entry.category ~= "Dossier" and not cluesMap[entry.key] then
                    local searchLower, titleLower, zoneLower = GetEntrySearchLower(entry)
                    local hasKnownZone = zoneLower ~= "" and zoneLower ~= "unknown" and zoneLower ~= "azeroth"
                    local inZone = true
                    if hasDossierZones and hasKnownZone then
                        inZone = EntryMatchesDossierZones(dZonesLower, zoneLower)
                    end

                    local matched = false
                    if inZone then
                        for p = 1, numPatterns do
                            local item = compiledPatterns[p]
                            if searchLower:find(item.plain, 1, true) and searchLower:match(item.pat) then
                                matched = true
                                break
                            end
                        end
                    else
                        for p = 1, numPatterns do
                            local item = compiledPatterns[p]
                            if titleLower:find(item.plain, 1, true) and titleLower:match(item.pat) then
                                matched = true
                                break
                            end
                        end
                    end

                    if matched then
                        cluesMap[entry.key] = true
                        clues[#clues + 1] = entry.key
                    end
                end
            end
        end

        for i = 1, #clues do
            AddBacklink(clues[i], dKey)
        end
    end

    local function FinishRebuild()
        if myGen ~= rebuildGeneration then return end
        ns.Backlinks = newBacklinks
        ns.DossierClues = newDossierClues
        if ns.SendMessage then
            ns.SendMessage("LORE_WEB_REBUILT")
        end
    end

    if sync == true or not (C_Timer and C_Timer.After) or #dossiers <= DOSSIERS_PER_TICK then
        for i = 1, #dossiers do
            ProcessDossier(dossiers[i])
        end
        FinishRebuild()
        return
    end

    local nextIndex = 1
    local function Step()
        if myGen ~= rebuildGeneration then return end
        local limit = math.min(#dossiers, nextIndex + DOSSIERS_PER_TICK - 1)
        for i = nextIndex, limit do
            ProcessDossier(dossiers[i])
        end
        nextIndex = limit + 1
        if nextIndex <= #dossiers then
            C_Timer.After(0, Step)
        else
            FinishRebuild()
        end
    end

    C_Timer.After(0, Step)
end

-- -------------------------------------------------------------------------
-- 3. Debounced Lore Web Rebuild Scheduler
-- -------------------------------------------------------------------------
local loreWebRebuildTimer = nil
local scheduleGeneration = 0

function ns.ScheduleLoreWebRebuild(delay)
    delay = delay or 0.5
    scheduleGeneration = scheduleGeneration + 1
    local myScheduleGen = scheduleGeneration
    if loreWebRebuildTimer and loreWebRebuildTimer.Cancel then
        loreWebRebuildTimer:Cancel()
        loreWebRebuildTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        loreWebRebuildTimer = C_Timer.NewTimer(delay, function()
            if myScheduleGen ~= scheduleGeneration then return end
            loreWebRebuildTimer = nil
            ns.RebuildLoreWeb(false)
        end)
    elseif C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            if myScheduleGen ~= scheduleGeneration then return end
            loreWebRebuildTimer = nil
            ns.RebuildLoreWeb(false)
        end)
    else
        ns.RebuildLoreWeb(true)
    end
end

-- -------------------------------------------------------------------------
-- Query Helpers
-- -------------------------------------------------------------------------
function ns.GetBacklinks(entryKey)
    return ns.Backlinks[entryKey] or {}
end

function ns.GetDossierClues(dossierKey)
    return ns.DossierClues[dossierKey] or {}
end

function ns.GetConnectedLore(entryKey)
    local entry = ns.LoreByKey and ns.LoreByKey[entryKey]
    local connected = {}
    local seen = { [entryKey] = true }

    if entry and entry.related then
        for _, relKey in ipairs(entry.related) do
            if not seen[relKey] then
                seen[relKey] = true
                table.insert(connected, relKey)
            end
        end
    end

    if ns.Backlinks[entryKey] then
        for _, bKey in ipairs(ns.Backlinks[entryKey]) do
            if not seen[bKey] then
                seen[bKey] = true
                table.insert(connected, bKey)
            end
        end
    end

    return connected
end

-- -------------------------------------------------------------------------
-- Multi-Chapter Dossier Puzzle-Piece Resolution
-- Maps static chapter puzzle pieces and dynamically harvested quests/books/
-- relics/gossip into chronological dossier chapters.
-- -------------------------------------------------------------------------
local function ScoreEntryForChapter(entry, ch, chZones, chTriggers)
    if not entry then return 0 end
    local score = 0
    local searchLower, titleLower = GetEntrySearchLower(entry)

    if type(ch.keywords) == "table" then
        for _, kw in ipairs(ch.keywords) do
            if type(kw) == "string" and #kw >= 3 then
                local lkw = kw:lower()
                if titleLower:find(lkw, 1, true) then
                    score = score + 3
                elseif searchLower:find(lkw, 1, true) then
                    score = score + 2
                end
            end
        end
    end

    if entry.zone and entry.zone ~= "" and chZones[entry.zone:lower()] then
        score = score + 2
    end
    if entry.triggerValue and type(entry.triggerValue) == "string" and chTriggers[entry.triggerValue:lower()] then
        score = score + 2
    end
    return score
end

function ns.GetDossierChapterBreakdown(dossierEntry)
    if not dossierEntry or type(dossierEntry.chapters) ~= "table" or #dossierEntry.chapters == 0 then
        return {}, 0, 0, {}
    end

    local chapterStates = {}
    local clueToChapterIdx = {}
    local assignedStatic = {}
    local chZonesByIdx = {}
    local chTriggersByIdx = {}

    for i, ch in ipairs(dossierEntry.chapters) do
        local pieces = {}
        local pieceSeen = {}
        local zMap = {}
        local tMap = {}

        if type(ch.clues) == "table" then
            for _, cKey in ipairs(ch.clues) do
                local cEntry = ns.LoreByKey and ns.LoreByKey[cKey]
                if (not ns.LoreByKey) or cEntry then
                    if not pieceSeen[cKey] then
                        pieceSeen[cKey] = true
                        table.insert(pieces, cKey)
                    end
                    assignedStatic[cKey] = true
                    if not clueToChapterIdx[cKey] then
                        clueToChapterIdx[cKey] = i
                    end
                    if cEntry then
                        if cEntry.zone and cEntry.zone ~= "" and cEntry.zone ~= "Unknown" and cEntry.zone ~= "Azeroth" then
                            zMap[cEntry.zone:lower()] = true
                        end
                        if cEntry.triggerValue and type(cEntry.triggerValue) == "string" then
                            tMap[cEntry.triggerValue:lower()] = true
                        end
                    end
                end
            end
        end

        chZonesByIdx[i] = zMap
        chTriggersByIdx[i] = tMap
        chapterStates[i] = {
            index = i,
            chapter = ch,
            pieces = pieces,
            pieceSeen = pieceSeen,
            unlockedCount = 0,
            totalCount = 0,
            isUnlocked = false,
            isComplete = false,
        }
    end

    -- Route additional matched clues (e.g. harvested quests, books, gossip, relics)
    -- into the best-matching chronological chapter.
    local allClues = ns.GetDossierClues and ns.GetDossierClues(dossierEntry.key) or {}
    for _, cKey in ipairs(allClues) do
        if not assignedStatic[cKey] then
            local cEntry = ns.LoreByKey and ns.LoreByKey[cKey]
            local bestIdx = 1
            local bestScore = 0
            for i, ch in ipairs(dossierEntry.chapters) do
                local s = ScoreEntryForChapter(cEntry, ch, chZonesByIdx[i], chTriggersByIdx[i])
                if s > bestScore then
                    bestScore = s
                    bestIdx = i
                end
            end
            local st = chapterStates[bestIdx]
            if st and not st.pieceSeen[cKey] then
                st.pieceSeen[cKey] = true
                table.insert(st.pieces, cKey)
            end
            clueToChapterIdx[cKey] = bestIdx
        end
    end

    local unlockedChaptersCount = 0
    local totalChaptersCount = #chapterStates
    for _, st in ipairs(chapterStates) do
        local uCount = 0
        for _, pKey in ipairs(st.pieces) do
            local pEntry = ns.LoreByKey and ns.LoreByKey[pKey]
            if pEntry and ns.IsEntryUnlocked and ns.IsEntryUnlocked(pEntry) then
                uCount = uCount + 1
            end
        end
        st.unlockedCount = uCount
        st.totalCount = #st.pieces
        st.isUnlocked = (uCount > 0)
        st.isComplete = (st.totalCount > 0 and uCount >= st.totalCount)
        if st.isUnlocked then
            unlockedChaptersCount = unlockedChaptersCount + 1
        end
    end

    return chapterStates, unlockedChaptersCount, totalChaptersCount, clueToChapterIdx
end
