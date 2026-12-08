-- =========================================================================
-- UI/DossierView.lua
-- Grand Archivist Case File, Investigation Progress Bar, Synthesis Card
-- & Responsive Evidence Board for Lore Dossiers.
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local clueButtons = {}
local chapterBoxes = {}
local ROMAN_NUMERALS = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII" }

-- -------------------------------------------------------------------------
-- Factory: Evidence Card Button (with Mouse-Wheel Forwarding)
-- -------------------------------------------------------------------------
local function EnsureClueButton(parentFrame, index)
    if clueButtons[index] then
        clueButtons[index]:SetParent(parentFrame)
        return clueButtons[index]
    end

    local btn = CreateFrame("Button", "ChronicleWeaverClueBtn" .. index, parentFrame, "BackdropTemplate")
    btn:SetHeight(40)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })

    -- Mouse-wheel forwarding so scrolling over evidence cards scrolls the story
    btn:EnableMouseWheel(true)
    btn:SetScript("OnMouseWheel", function(_, delta)
        if ns.ScrollStoryByDelta then
            ns.ScrollStoryByDelta(delta)
        end
    end)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.85, 0.70, 0.35, 0.16)

    -- 28x28 Icon on left of card
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    -- Thin gold border frame around the 28x28 icon
    local iconBorder = btn:CreateTexture(nil, "OVERLAY")
    iconBorder:SetSize(32, 32)
    iconBorder:SetPoint("CENTER", icon, "CENTER", 0, 0)
    iconBorder:SetTexture("Interface\\Tooltips\\UI-Tooltip-Border")
    iconBorder:SetVertexColor(0.70, 0.55, 0.25, 0.85)
    btn.iconBorder = iconBorder

    -- Right-aligned interactive arrow indicator (">")
    local arrow = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText(">")
    arrow:SetTextColor(0.58, 0.45, 0.28)
    btn.arrow = arrow

    -- Title line (Strict 1-line truncation, anchored before arrow)
    local title = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    title:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    if title.SetMaxLines then title:SetMaxLines(1) end
    btn.title = title

    -- Subtext / provenance
    local meta = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    meta:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 2)
    meta:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
    meta:SetJustifyH("LEFT")
    meta:SetWordWrap(false)
    if meta.SetMaxLines then meta:SetMaxLines(1) end
    btn.meta = meta

    btn:SetScript("OnClick", function(self)
        if self.isRedacted then
            return
        end
        if self.clueKey and ns.SelectEntry then
            ns.SelectEntry(self.clueKey)
        end
    end)

    btn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(1.0, 0.85, 0.25, 1.0)
        if self.arrow and not self.isRedacted then
            self.arrow:SetTextColor(1.0, 0.85, 0.30)
        end

        if self.isRedacted then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Undiscovered Field Evidence", 0.85, 0.72, 0.45)
            GameTooltip:AddLine("Explore " .. (self.clueZone or "Azeroth") .. " to uncover this clue.", 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        elseif self.clueKey and ns.LoreByKey and ns.LoreByKey[self.clueKey] then
            local e = ns.LoreByKey[self.clueKey]
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(e.title or "Unknown Clue", 1, 0.82, 0.45)
            if e.summary and e.summary ~= "" then
                GameTooltip:AddLine(e.summary, 0.9, 0.9, 0.9, true)
            end
            GameTooltip:AddLine("Click to open this chronicle in its category tab.", 0.6, 0.8, 1.0)
            GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function(self)
        local isDark = (ns.db and ns.db.theme == "DARK")
        if self.isRedacted then
            if isDark then
                self:SetBackdropBorderColor(0.35, 0.28, 0.18, 0.60)
            else
                self:SetBackdropBorderColor(0.50, 0.40, 0.25, 0.60)
            end
        else
            if isDark then
                self:SetBackdropBorderColor(0.55, 0.42, 0.22, 0.85)
            else
                self:SetBackdropBorderColor(0.62, 0.48, 0.28, 0.90)
            end
        end
        if self.arrow then
            self.arrow:SetTextColor(0.58, 0.45, 0.28)
        end
        GameTooltip:Hide()
    end)

    clueButtons[index] = btn
    return btn
end

-- -------------------------------------------------------------------------
-- Factory: Ensure Case Header & Investigation Progress Box
-- -------------------------------------------------------------------------
local function EnsureCaseHeaderBox(parentFrame)
    if parentFrame.caseHeaderBox then
        return parentFrame.caseHeaderBox
    end

    local box = CreateFrame("Frame", nil, parentFrame, "BackdropTemplate")
    box:SetHeight(48)
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        if ns.ScrollStoryByDelta then ns.ScrollStoryByDelta(delta) end
    end)

    local caseMeta = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    caseMeta:SetPoint("TOPLEFT", 10, -7)
    caseMeta:SetPoint("TOPRIGHT", -10, -7)
    caseMeta:SetJustifyH("LEFT")
    caseMeta:SetWordWrap(false)
    box.caseMeta = caseMeta

    local progressLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    progressLabel:SetPoint("BOTTOMLEFT", 10, 9)
    progressLabel:SetJustifyH("LEFT")
    box.progressLabel = progressLabel

    local barBg = CreateFrame("Frame", nil, box, "BackdropTemplate")
    barBg:SetHeight(10)
    barBg:SetPoint("LEFT", progressLabel, "RIGHT", 10, 0)
    barBg:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    barBg:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    barBg:SetBackdropColor(0.05, 0.04, 0.04, 0.85)
    barBg:SetBackdropBorderColor(0.45, 0.36, 0.22, 0.85)
    box.barBg = barBg

    local barFill = barBg:CreateTexture(nil, "ARTWORK")
    barFill:SetPoint("TOPLEFT", 1, -1)
    barFill:SetPoint("BOTTOMLEFT", 1, 1)
    barFill:SetWidth(1)
    barFill:SetColorTexture(0.85, 0.68, 0.28, 0.95)
    box.barFill = barFill

    parentFrame.caseHeaderBox = box
    return box
end

-- -------------------------------------------------------------------------
-- Factory: Ensure Archivist's Synthesis & Field Directives Card
-- -------------------------------------------------------------------------
local function EnsureSynthesisBox(parentFrame)
    if parentFrame.synthesisBox then
        return parentFrame.synthesisBox
    end

    local box = CreateFrame("Frame", nil, parentFrame, "BackdropTemplate")
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        if ns.ScrollStoryByDelta then ns.ScrollStoryByDelta(delta) end
    end)

    -- Left gold/crimson vertical accent bar
    local accent = box:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", 2, -2)
    accent:SetPoint("BOTTOMLEFT", 2, 2)
    accent:SetWidth(3)
    accent:SetColorTexture(0.88, 0.72, 0.32, 1.0)
    box.accent = accent

    local header = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", 12, -8)
    header:SetPoint("TOPRIGHT", -10, -8)
    header:SetJustifyH("LEFT")
    box.header = header

    local body = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
    body:SetPoint("RIGHT", box, "RIGHT", -12, 0)
    body:SetJustifyH("LEFT")
    body:SetSpacing(3)
    box.body = body

    local leads = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    leads:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 0, -8)
    leads:SetPoint("RIGHT", box, "RIGHT", -12, 0)
    leads:SetJustifyH("LEFT")
    leads:SetSpacing(2)
    box.leads = leads

    if ns.AttachHyperlinkHandlers then
        ns.AttachHyperlinkHandlers(box)
    end

    parentFrame.synthesisBox = box
    return box
end

-- -------------------------------------------------------------------------
-- Factory: Ensure Collectible Chapter Card
-- -------------------------------------------------------------------------
local function EnsureChapterBox(parentFrame, index)
    if chapterBoxes[index] then
        chapterBoxes[index]:SetParent(parentFrame)
        return chapterBoxes[index]
    end

    local box = CreateFrame("Frame", nil, parentFrame, "BackdropTemplate")
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        if ns.ScrollStoryByDelta then ns.ScrollStoryByDelta(delta) end
    end)

    local accent = box:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", 2, -2)
    accent:SetPoint("BOTTOMLEFT", 2, 2)
    accent:SetWidth(3)
    box.accent = accent

    local header = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", 12, -10)
    header:SetPoint("TOPRIGHT", -10, -10)
    header:SetJustifyH("LEFT")
    header:SetWordWrap(true)
    box.header = header

    local body = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
    body:SetPoint("RIGHT", box, "RIGHT", -12, 0)
    body:SetJustifyH("LEFT")
    body:SetSpacing(3)
    box.body = body

    local piecesLine = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    piecesLine:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 0, -8)
    piecesLine:SetPoint("RIGHT", box, "RIGHT", -12, 0)
    piecesLine:SetJustifyH("LEFT")
    piecesLine:SetSpacing(2)
    box.piecesLine = piecesLine

    if ns.AttachHyperlinkHandlers then
        ns.AttachHyperlinkHandlers(box)
    end

    chapterBoxes[index] = box
    return box
end

local function FormatChapterPiecesLine(st, isDark, isSpoilerFree)
    if not st or not st.pieces or #st.pieces == 0 then
        return ""
    end
    local tokens = {}
    for _, pKey in ipairs(st.pieces) do
        local pEntry = ns.LoreByKey and ns.LoreByKey[pKey]
        local unlocked = pEntry and ns.IsEntryUnlocked and ns.IsEntryUnlocked(pEntry)
        if isSpoilerFree and not unlocked then
            local catStr = (pEntry and pEntry.category) or "Clue"
            local zoneStr = (pEntry and pEntry.zone) or "Azeroth"
            local cCol = isDark and "|cff7d7872" or "|cff6e5c48"
            table.insert(tokens, string.format("%s[ ] Unfound %s (%s)|r", cCol, catStr, zoneStr))
        else
            local rawLabel = (pEntry and type(pEntry.triggerValue) == "string" and pEntry.triggerValue ~= "" and pEntry.triggerValue)
                or (pEntry and pEntry.title)
                or pKey
            if #rawLabel > 34 then
                rawLabel = rawLabel:sub(1, 31) .. "..."
            end
            local catTag = (pEntry and pEntry.category and pEntry.category:sub(1, 1)) or "L"
            if unlocked then
                local col = isDark and "|cff4cd964" or "|cff1b6e2b"
                table.insert(tokens, string.format("%s|Hcw:%s|h[+ %s: %s]|h|r", col, pKey, catTag, rawLabel))
            else
                local col = isDark and "|cffd4a85a" or "|cff6e4418"
                table.insert(tokens, string.format("%s|Hcw:%s|h[o %s: %s]|h|r", col, pKey, catTag, rawLabel))
            end
        end
    end
    local prefix = isDark and "|cffb89a64Puzzle Pieces:|r " or "|cff6b3010Puzzle Pieces:|r "
    return prefix .. table.concat(tokens, "  ")
end

-- -------------------------------------------------------------------------
-- Render Dossier Evidence Board Content (Responsive Fluid Grid in ScrollChild)
-- -------------------------------------------------------------------------
function ns.RenderDossierView(parentFrame, dossierEntry, entryStoryFS)
    if not parentFrame or not dossierEntry then return 0 end

    local isDark = (ns.db and ns.db.theme == "DARK")
    local isSpoilerFree = (ns.db and ns.db.spoilerFree == true)
    local availWidth = math.max(450, (parentFrame:GetWidth() or 500) - 16)

    -- Query matched clues & multi-chapter puzzle breakdown from WeaveEngine
    local allClues = (ns.GetDossierClues and ns.GetDossierClues(dossierEntry.key)) or {}
    local chapterStates, unlockedChaptersCount, totalChaptersCount, clueToChapterIdx = {}, 0, 0, {}
    if ns.GetDossierChapterBreakdown then
        chapterStates, unlockedChaptersCount, totalChaptersCount, clueToChapterIdx =
            ns.GetDossierChapterBreakdown(dossierEntry)
    end

    -- Auto-discover Dossier if at least 1 clue has been discovered
    if ns.db and ns.db.discovered and not ns.db.discovered[dossierEntry.key] then
        for _, cKey in ipairs(allClues) do
            if ns.db.discovered[cKey] then
                ns.db.discovered[dossierEntry.key] = time()
                break
            end
        end
    end

    -- Count unlockedClues vs totalClues
    local unlockedCluesCount = 0
    for _, cKey in ipairs(allClues) do
        local cEntry = ns.LoreByKey and ns.LoreByKey[cKey]
        if cEntry and ns.IsEntryUnlocked and ns.IsEntryUnlocked(cEntry) then
            unlockedCluesCount = unlockedCluesCount + 1
        end
    end

    local totalCluesCount = #allClues
    local pct = (totalCluesCount > 0) and math.floor((unlockedCluesCount / totalCluesCount) * 100 + 0.5) or 100

    -- 1. Case Classification & Investigation Progress Banner
    local caseBox = EnsureCaseHeaderBox(parentFrame)
    caseBox:ClearAllPoints()
    caseBox:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", 0, 0)
    caseBox:SetWidth(availWidth)

    local caseId = dossierEntry.caseId or "ARCH-00"
    local classification = dossierEntry.classification or "Historical Investigation"
    local archivist = dossierEntry.archivist or "Grand Archivist Council"
    local progressStr
    if totalChaptersCount > 0 then
        progressStr = string.format("%d / %d Chapters  |  %d / %d Pieces (%d%%)",
            unlockedChaptersCount, totalChaptersCount, unlockedCluesCount, totalCluesCount, pct)
    else
        progressStr = string.format("%d / %d Clues (%d%%)", unlockedCluesCount, totalCluesCount, pct)
    end

    if isDark then
        caseBox:SetBackdropColor(0.10, 0.09, 0.08, 0.95)
        caseBox:SetBackdropBorderColor(0.65, 0.52, 0.25, 0.90)
        caseBox.caseMeta:SetText(string.format("|cffffd100[%s]|r  |cffd4a85a%s|r  |cff888888|  Filed by: %s|r", caseId, classification, archivist))
        caseBox.progressLabel:SetText("|cffd4a85aSaga Progress:|r " .. progressStr)
    else
        caseBox:SetBackdropColor(0.84, 0.77, 0.63, 0.95)
        caseBox:SetBackdropBorderColor(0.58, 0.44, 0.24, 0.95)
        caseBox.caseMeta:SetText(string.format("|cff7a1c14[%s]|r  |cff3d220a%s|r  |cff5c4938|  Filed by: %s|r", caseId, classification, archivist))
        caseBox.progressLabel:SetText("|cff7a1c14Saga Progress:|r |cff2b1808" .. progressStr .. "|r")
    end

    local barTotalW = math.max(70, availWidth - (caseBox.progressLabel:GetStringWidth() or 250) - 34)
    local fillRatio = (totalCluesCount > 0) and (unlockedCluesCount / totalCluesCount) or 1
    if fillRatio <= 0 then
        caseBox.barFill:Hide()
    else
        caseBox.barFill:SetWidth(math.max(4, math.floor((barTotalW - 2) * fillRatio)))
        if fillRatio >= 1 then
            caseBox.barFill:SetColorTexture(0.30, 0.78, 0.38, 0.95)
        else
            caseBox.barFill:SetColorTexture(0.85, 0.68, 0.28, 0.95)
        end
        caseBox.barFill:Show()
    end
    caseBox:Show()

    -- 2. Historical Prologue / Briefing Story (with WeaveEngine entity highlighting)
    entryStoryFS:ClearAllPoints()
    entryStoryFS:SetPoint("TOPLEFT", caseBox, "BOTTOMLEFT", 0, -12)
    entryStoryFS:SetPoint("TOPRIGHT", parentFrame, "TOPRIGHT", -4, 0)

    local storyText = dossierEntry.story or dossierEntry.summary or ""
    if ns.WeaveTextConnections then
        storyText = select(1, ns.WeaveTextConnections(storyText))
    end
    if not isDark and ns.HighlightForParchment then
        storyText = ns.HighlightForParchment(storyText)
    end
    if ns.InjectHyperlinks then
        storyText = ns.InjectHyperlinks(storyText)
    end
    entryStoryFS:SetText(storyText)
    local storyHeight = entryStoryFS:GetStringHeight() or 60

    local currentOffsetY = 48 + 12 + storyHeight
    local lastAnchorFrame = entryStoryFS

    -- 2B. Collectible Multi-Chapter Saga Cards
    for i = 1, #chapterBoxes do
        chapterBoxes[i]:Hide()
    end

    if totalChaptersCount > 0 then
        for i, st in ipairs(chapterStates) do
            local chBox = EnsureChapterBox(parentFrame, i)
            chBox:ClearAllPoints()
            chBox:SetPoint("TOPLEFT", lastAnchorFrame, "BOTTOMLEFT", 0, (i == 1) and -12 or -10)
            chBox:SetWidth(availWidth)

            local ch = st.chapter or {}
            local chTitle = ch.title or ("Chapter " .. tostring(i))
            local statusText
            if st.isComplete then
                statusText = string.format("[Chapter Complete -- %d / %d Puzzle Pieces]", st.unlockedCount, st.totalCount)
            elseif st.isUnlocked then
                statusText = string.format("[Story Unlocked -- %d / %d Puzzle Pieces]", st.unlockedCount, st.totalCount)
            elseif isSpoilerFree then
                statusText = string.format("[Chapter Sealed -- 0 / %d Puzzle Pieces]", st.totalCount)
            else
                statusText = string.format("[Spoiler Preview -- 0 / %d Puzzle Pieces]", st.totalCount)
            end

            if isDark then
                chBox:SetBackdropColor(0.09, 0.08, 0.09, 0.94)
                if st.isComplete then
                    chBox:SetBackdropBorderColor(0.30, 0.72, 0.36, 0.90)
                    chBox.accent:SetColorTexture(0.30, 0.78, 0.38, 1.0)
                    chBox.header:SetText(string.format("|cffffd100%s|r  |cff4cd964%s|r", chTitle, statusText))
                elseif st.isUnlocked or not isSpoilerFree then
                    chBox:SetBackdropBorderColor(0.75, 0.58, 0.25, 0.90)
                    chBox.accent:SetColorTexture(0.88, 0.72, 0.32, 1.0)
                    chBox.header:SetText(string.format("|cffffd100%s|r  |cffd4a85a%s|r", chTitle, statusText))
                else
                    chBox:SetBackdropBorderColor(0.45, 0.24, 0.18, 0.75)
                    chBox.accent:SetColorTexture(0.55, 0.22, 0.16, 0.95)
                    chBox.header:SetText(string.format("|cff9d9080%s|r  |cffaa6655%s|r", chTitle, statusText))
                end
                chBox.body:SetTextColor(0.91, 0.87, 0.79)
                chBox.body:SetShadowColor(0, 0, 0, 1)
                chBox.body:SetShadowOffset(1, -1)
            else
                chBox:SetBackdropColor(0.87, 0.81, 0.68, 0.96)
                if st.isComplete then
                    chBox:SetBackdropBorderColor(0.20, 0.55, 0.26, 0.95)
                    chBox.accent:SetColorTexture(0.20, 0.60, 0.28, 1.0)
                    chBox.header:SetText(string.format("|cff2b1808%s|r  |cff1b6e2b%s|r", chTitle, statusText))
                elseif st.isUnlocked or not isSpoilerFree then
                    chBox:SetBackdropBorderColor(0.60, 0.44, 0.22, 0.95)
                    chBox.accent:SetColorTexture(0.78, 0.56, 0.20, 1.0)
                    chBox.header:SetText(string.format("|cff2b1808%s|r  |cff7a1c14%s|r", chTitle, statusText))
                else
                    chBox:SetBackdropBorderColor(0.48, 0.30, 0.22, 0.80)
                    chBox.accent:SetColorTexture(0.55, 0.22, 0.16, 0.90)
                    chBox.header:SetText(string.format("|cff5c4938%s|r  |cff7a2820%s|r", chTitle, statusText))
                end
                chBox.body:SetTextColor(0.16, 0.10, 0.05)
                chBox.body:SetShadowColor(0, 0, 0, 0)
                chBox.body:SetShadowOffset(0, 0)
            end

            if st.isUnlocked or not isSpoilerFree then
                local chText = ch.text or ""
                if ns.WeaveTextConnections then
                    chText = select(1, ns.WeaveTextConnections(chText))
                end
                if not isDark and ns.HighlightForParchment then
                    chText = ns.HighlightForParchment(chText)
                end
                if ns.InjectHyperlinks then
                    chText = ns.InjectHyperlinks(chText)
                end
                chBox.body:SetText(chText)
            else
                local hintText = (ch.hint and ch.hint ~= "")
                    and ("Where to Collect Puzzle Pieces: " .. ch.hint)
                    or "Explore the associated zones, quests, and chronicles to unlock this chapter."
                chBox.body:SetText("This chapter of the chronicle remains sealed. Collect at least one matching quest, book, zone, NPC, or relic puzzle piece below (or switch Spoilers: Shown) to assemble this part of the story.\n\n" .. hintText)
            end

            local piecesText = FormatChapterPiecesLine(st, isDark, isSpoilerFree)
            if piecesText ~= "" then
                chBox.piecesLine:SetText(piecesText)
                chBox.piecesLine:Show()
            else
                chBox.piecesLine:SetText("")
                chBox.piecesLine:Hide()
            end

            local hdrH = math.max(16, chBox.header:GetStringHeight() or 16)
            local bodyH = math.max(18, chBox.body:GetStringHeight() or 24)
            local pcsH = (piecesText ~= "") and (math.max(16, chBox.piecesLine:GetStringHeight() or 16) + 8) or 0
            local chHeight = 10 + hdrH + 6 + bodyH + pcsH + 12
            chBox:SetHeight(chHeight)
            chBox:Show()

            currentOffsetY = currentOffsetY + ((i == 1) and 12 or 10) + chHeight
            lastAnchorFrame = chBox
        end
    end

    -- 3. Concluding Saga Synthesis & Field Directives Card
    local synBox = EnsureSynthesisBox(parentFrame)
    if dossierEntry.synthesis or dossierEntry.leads then
        synBox:ClearAllPoints()
        synBox:SetPoint("TOPLEFT", lastAnchorFrame, "BOTTOMLEFT", 0, -14)
        synBox:SetWidth(availWidth)

        local isSynthesisUnlocked
        local sealedHeaderText
        if totalChaptersCount > 0 then
            isSynthesisUnlocked = (not isSpoilerFree) or (unlockedChaptersCount >= totalChaptersCount)
            sealedHeaderText = string.format("[Concluding Saga Synthesis -- Sealed (%d / %d Chapters Unlocked)]", unlockedChaptersCount, totalChaptersCount)
        else
            local reqClues = math.min(2, totalCluesCount)
            isSynthesisUnlocked = (not isSpoilerFree) or (unlockedCluesCount >= reqClues)
            sealedHeaderText = string.format("[Concluding Saga Synthesis -- Sealed (%d / %d Clues Required)]", unlockedCluesCount, reqClues)
        end

        if isDark then
            synBox:SetBackdropColor(0.11, 0.09, 0.12, 0.95)
            synBox:SetBackdropBorderColor(0.75, 0.58, 0.25, 0.95)
            synBox.accent:SetColorTexture(0.92, 0.75, 0.32, 1.0)
            synBox.header:SetText(isSynthesisUnlocked
                and "|cffffd100[Complete Saga Synthesis -- All Chapters Assembled]|r"
                or ("|cffd4a85a" .. sealedHeaderText .. "|r"))
            synBox.body:SetTextColor(0.92, 0.88, 0.80)
            synBox.body:SetShadowColor(0, 0, 0, 1)
            synBox.body:SetShadowOffset(1, -1)
            synBox.leads:SetTextColor(0.75, 0.82, 0.92)
        else
            synBox:SetBackdropColor(0.85, 0.78, 0.64, 0.98)
            synBox:SetBackdropBorderColor(0.60, 0.42, 0.20, 1.0)
            synBox.accent:SetColorTexture(0.55, 0.16, 0.10, 1.0)
            synBox.header:SetText(isSynthesisUnlocked
                and "|cff7a1c14[Complete Saga Synthesis -- All Chapters Assembled]|r"
                or ("|cff7a1c14" .. sealedHeaderText .. "|r"))
            synBox.body:SetTextColor(0.16, 0.10, 0.05)
            synBox.body:SetShadowColor(0, 0, 0, 0)
            synBox.body:SetShadowOffset(0, 0)
            synBox.leads:SetTextColor(0.32, 0.22, 0.12)
        end

        if isSynthesisUnlocked then
            local synText = dossierEntry.synthesis or ""
            if ns.WeaveTextConnections then
                synText = select(1, ns.WeaveTextConnections(synText))
            end
            if not isDark and ns.HighlightForParchment then
                synText = ns.HighlightForParchment(synText)
            end
            if ns.InjectHyperlinks then
                synText = ns.InjectHyperlinks(synText)
            end
            synBox.body:SetText(synText)
        else
            if totalChaptersCount > 0 then
                synBox.body:SetText(string.format("The overarching conclusion of this chronicle remains sealed until at least one puzzle piece is uncovered in all %d chapters (%d / %d currently unlocked, or toggle Spoilers: Shown).", totalChaptersCount, unlockedChaptersCount, totalChaptersCount))
            else
                synBox.body:SetText("The overarching deduction connecting these events remains sealed under Spoiler-Safe protection. Uncover matching field clues in Azeroth (or toggle Spoilers: Shown) to synthesize the hidden truth.")
            end
        end

        if dossierEntry.leads and dossierEntry.leads ~= "" then
            local leadPrefix = isDark and "|cffd4a85aField Directives:|r " or "|cff7a1c14Field Directives:|r "
            synBox.leads:SetText(leadPrefix .. dossierEntry.leads)
            synBox.leads:Show()
        else
            synBox.leads:SetText("")
            synBox.leads:Hide()
        end

        local bodyH = synBox.body:GetStringHeight() or 36
        local leadsH = (dossierEntry.leads and dossierEntry.leads ~= "") and ((synBox.leads:GetStringHeight() or 18) + 8) or 0
        local synHeight = 28 + bodyH + leadsH + 12
        synBox:SetHeight(synHeight)
        synBox:Show()

        currentOffsetY = currentOffsetY + 14 + synHeight
    else
        synBox:Hide()
    end

    -- 4. Clues Header Label
    if not parentFrame.cluesHeader then
        local hdr = parentFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        hdr:SetJustifyH("LEFT")
        parentFrame.cluesHeader = hdr
    end
    local cluesHeader = parentFrame.cluesHeader
    cluesHeader:ClearAllPoints()
    if synBox:IsShown() then
        cluesHeader:SetPoint("TOPLEFT", synBox, "BOTTOMLEFT", 0, -16)
        currentOffsetY = currentOffsetY + 16
    else
        cluesHeader:SetPoint("TOPLEFT", lastAnchorFrame, "BOTTOMLEFT", 0, -18)
        currentOffsetY = currentOffsetY + 18
    end
    cluesHeader:SetPoint("RIGHT", parentFrame, "RIGHT", -10, 0)
    cluesHeader:SetText(string.format("Collected Puzzle Pieces & Field Evidence (%d / %d Found)", unlockedCluesCount, totalCluesCount))

    if isDark then
        cluesHeader:SetTextColor(0.95, 0.80, 0.45)
        cluesHeader:SetShadowColor(0, 0, 0, 1)
        cluesHeader:SetShadowOffset(1, -1)
    else
        cluesHeader:SetTextColor(0.32, 0.14, 0.04)
        cluesHeader:SetShadowColor(0, 0, 0, 0)
        cluesHeader:SetShadowOffset(0, 0)
    end
    cluesHeader:Show()

    currentOffsetY = currentOffsetY + 28

    -- Empty state notice
    if not parentFrame.emptyNotice then
        local notice = parentFrame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        notice:SetJustifyH("LEFT")
        notice:SetSpacing(3)
        parentFrame.emptyNotice = notice
    end
    local emptyNotice = parentFrame.emptyNotice

    if totalCluesCount == 0 then
        emptyNotice:ClearAllPoints()
        emptyNotice:SetPoint("TOPLEFT", cluesHeader, "BOTTOMLEFT", 0, -10)
        emptyNotice:SetPoint("RIGHT", parentFrame, "RIGHT", -10, 0)
        emptyNotice:SetText("No matching field evidence uncovered yet.\nExplore Azeroth, read ancient tomes, complete quests, and speak with key figures to piece together this dossier!")
        if isDark then
            emptyNotice:SetTextColor(0.60, 0.60, 0.65)
        else
            emptyNotice:SetTextColor(0.45, 0.35, 0.22)
        end
        emptyNotice:Show()
        currentOffsetY = currentOffsetY + 55
    else
        emptyNotice:Hide()
    end

    -- Hide all existing buttons
    for i = 1, #clueButtons do
        clueButtons[i]:Hide()
    end

    -- Sort unlocked clues first, followed by locked clues
    local sortedClues = {}
    for _, cKey in ipairs(allClues) do
        table.insert(sortedClues, cKey)
    end
    table.sort(sortedClues, function(aKey, bKey)
        local aEntry = ns.LoreByKey and ns.LoreByKey[aKey]
        local bEntry = ns.LoreByKey and ns.LoreByKey[bKey]
        local aUnlocked = (aEntry and ns.IsEntryUnlocked and ns.IsEntryUnlocked(aEntry)) and 1 or 0
        local bUnlocked = (bEntry and ns.IsEntryUnlocked and ns.IsEntryUnlocked(bEntry)) and 1 or 0
        if aUnlocked ~= bUnlocked then
            return aUnlocked > bUnlocked
        end
        local aTitle = (aEntry and aEntry.title) or aKey
        local bTitle = (bEntry and bEntry.title) or bKey
        return aTitle:lower() < bTitle:lower()
    end)

    -- Responsive Grid Calculation:
    local numCols = (availWidth >= 820) and 3 or 2
    local totalCards = math.min(#sortedClues, 40)
    local cardHeight = 40
    local gapX = 10
    local gapY = 8
    local cardWidth = math.floor((availWidth - (gapX * (numCols - 1))) / numCols)

    for i = 1, totalCards do
        local clueKey = sortedClues[i]
        local clueEntry = ns.LoreByKey and ns.LoreByKey[clueKey]
        local isClueUnlocked = clueEntry and ns.IsEntryUnlocked and ns.IsEntryUnlocked(clueEntry)
        local isRedacted = isSpoilerFree and not isClueUnlocked
        local btn = EnsureClueButton(parentFrame, i)

        local colIndex = (i - 1) % numCols
        local rowIndex = math.floor((i - 1) / numCols)
        local x = colIndex * (cardWidth + gapX)
        local y = currentOffsetY + (rowIndex * (cardHeight + gapY))

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", x, -y)
        btn:SetSize(cardWidth, cardHeight)
        btn.clueKey = clueKey
        btn.isRedacted = isRedacted
        local zoneName = (clueEntry and (clueEntry.zone or clueEntry.era or "Azeroth")) or "Azeroth"
        btn.clueZone = zoneName
        local chIdx = clueToChapterIdx and clueToChapterIdx[clueKey]
        local chPrefix = chIdx and ("Ch. " .. (ROMAN_NUMERALS[chIdx] or tostring(chIdx)) .. " | ") or ""

        if isRedacted then
            -- REDACTED MYSTERY CARD
            btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            btn.icon:SetDesaturated(true)
            btn.icon:SetVertexColor(0.55, 0.50, 0.45, 0.85)

            btn.title:SetText("Undiscovered Field Clue")
            local catStr = (clueEntry and clueEntry.category) or "Lore"
            btn.meta:SetText(string.format("%sUnfound %s | %s", chPrefix, catStr, zoneName))

            if btn.arrow then btn.arrow:Hide() end

            if isDark then
                btn:SetBackdropColor(0.08, 0.07, 0.07, 0.90)
                btn:SetBackdropBorderColor(0.35, 0.28, 0.18, 0.60)
                btn.title:SetTextColor(0.58, 0.54, 0.50)
                btn.title:SetShadowColor(0, 0, 0, 1)
                btn.title:SetShadowOffset(1, -1)
                btn.meta:SetTextColor(0.48, 0.45, 0.42)
                btn.meta:SetShadowColor(0, 0, 0, 1)
                btn.meta:SetShadowOffset(1, -1)
            else
                btn:SetBackdropColor(0.80, 0.73, 0.60, 0.90)
                btn:SetBackdropBorderColor(0.50, 0.40, 0.25, 0.60)
                btn.title:SetTextColor(0.52, 0.44, 0.36)
                btn.title:SetShadowColor(0, 0, 0, 0)
                btn.title:SetShadowOffset(0, 0)
                btn.meta:SetTextColor(0.50, 0.42, 0.35)
                btn.meta:SetShadowColor(0, 0, 0, 0)
                btn.meta:SetShadowOffset(0, 0)
            end
        else
            -- FULL UNLOCKED / SHOWN EVIDENCE CARD
            if btn.arrow then btn.arrow:Show() end

            if isDark then
                btn:SetBackdropColor(0.12, 0.10, 0.09, 0.95)
                btn:SetBackdropBorderColor(0.55, 0.42, 0.22, 0.85)
                btn.title:SetTextColor(0.95, 0.92, 0.85)
                btn.title:SetShadowColor(0, 0, 0, 1)
                btn.title:SetShadowOffset(1, -1)
                btn.meta:SetTextColor(0.65, 0.70, 0.78)
                btn.meta:SetShadowColor(0, 0, 0, 1)
                btn.meta:SetShadowOffset(1, -1)
            else
                btn:SetBackdropColor(0.84, 0.77, 0.63, 0.95)
                btn:SetBackdropBorderColor(0.62, 0.48, 0.28, 0.90)
                btn.title:SetTextColor(0.16, 0.10, 0.05)
                btn.title:SetShadowColor(0, 0, 0, 0)
                btn.title:SetShadowOffset(0, 0)
                btn.meta:SetTextColor(0.42, 0.30, 0.18)
                btn.meta:SetShadowColor(0, 0, 0, 0)
                btn.meta:SetShadowOffset(0, 0)
            end

            if clueEntry then
                local iconPath = clueEntry.icon
                    or (ns.CategoryIcons and ns.CategoryIcons[clueEntry.category])
                    or "Interface\\Icons\\INV_Misc_Book_09"
                btn.icon:SetTexture(iconPath)
                btn.icon:SetDesaturated(false)
                btn.icon:SetVertexColor(1.0, 1.0, 1.0, 1.0)

                local tag = (ns.CategoryTags and ns.CategoryTags[clueEntry.category]) or ""
                local prefix = (tag ~= "") and (tag .. " ") or ""
                btn.title:SetText(prefix .. (clueEntry.title or clueKey))

                local zoneStr = clueEntry.zone or "Azeroth"
                local catStr = clueEntry.category or "Lore"
                local stateTag = isClueUnlocked and "|cff4cd964Verified|r" or "|cffaa9977Unverified|r"
                if not isDark and isClueUnlocked then
                    stateTag = "|cff1b6e2bVerified|r"
                elseif not isDark then
                    stateTag = "|cff6e5a42Unverified|r"
                end
                btn.meta:SetText(string.format("%s%s | %s | %s", chPrefix, catStr, zoneStr, stateTag))
            else
                btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                btn.icon:SetDesaturated(false)
                btn.icon:SetVertexColor(1.0, 1.0, 1.0, 1.0)
                btn.title:SetText(clueKey)
                btn.meta:SetText(chPrefix .. "Harvested Clue")
            end
        end

        btn:Show()
    end

    local numRows = math.ceil(totalCards / numCols)
    currentOffsetY = currentOffsetY + (numRows * (cardHeight + gapY))

    return currentOffsetY + 24
end

function ns.HideDossierClues()
    for _, btn in ipairs(clueButtons) do
        btn:Hide()
    end
    for _, chBox in ipairs(chapterBoxes) do
        chBox:Hide()
    end
    local main = ChronicleWeaverMainFrame
    if main and main.readerPanel and main.readerPanel.storyScrollChild then
        local child = main.readerPanel.storyScrollChild
        if child.caseHeaderBox then child.caseHeaderBox:Hide() end
        if child.synthesisBox then child.synthesisBox:Hide() end
        if child.cluesHeader then child.cluesHeader:Hide() end
        if child.emptyNotice then child.emptyNotice:Hide() end
        if main.readerPanel.entryStory then
            main.readerPanel.entryStory:ClearAllPoints()
            main.readerPanel.entryStory:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
            main.readerPanel.entryStory:SetPoint("TOPRIGHT", child, "TOPRIGHT", -4, 0)
        end
    end
end
