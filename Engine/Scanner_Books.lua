-- =========================================================================
-- Engine/Scanner_Books.lua
-- Multi-page book & plaque harvester with live ItemTextFrame HUD badge.
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

-- -------------------------------------------------------------------------
-- ItemTextFrame HUD Status Badge
-- -------------------------------------------------------------------------
local function EnsureBookBadge()
    if ChronicleWeaverBookBadge or not ItemTextFrame then
        return ChronicleWeaverBookBadge
    end

    local badge = CreateFrame("Button", "ChronicleWeaverBookBadge", ItemTextFrame, "BackdropTemplate")
    badge:SetSize(280, 24)
    badge:SetPoint("TOP", ItemTextFrame, "TOP", 0, -38)
    badge:SetFrameLevel(ItemTextFrame:GetFrameLevel() + 10)

    badge:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    badge:SetBackdropColor(0.08, 0.09, 0.12, 0.94)
    badge:SetBackdropBorderColor(0.75, 0.58, 0.18, 1.0)

    local text = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", badge, "CENTER", 0, 0)
    text:SetText("|cff4cd964[OK] ChronicleWeaver: Archived|r")
    badge.text = text

    badge:SetScript("OnClick", function(self)
        if self.currentBookKey then
            if ns.SelectEntry then
                ns.SelectEntry(self.currentBookKey)
            end
            if ns.ToggleMainFrame then
                ns.ToggleMainFrame()
            end
        end
    end)

    badge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("ChronicleWeaver Book Harvester", 1, 0.82, 0.45)
        GameTooltip:AddLine("This lore text has been permanently archived in your personal Codex.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Click to view in the Codex Reader.", 0.6, 0.8, 1.0)
        GameTooltip:Show()
    end)

    badge:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    ItemTextFrame:HookScript("OnHide", function()
        if ChronicleWeaverBookBadge then
            ChronicleWeaverBookBadge:Hide()
        end
    end)

    return badge
end

-- -------------------------------------------------------------------------
-- Capture & Archive In-Game Book Page
-- -------------------------------------------------------------------------
local function CaptureItemText()
    if not ns.db or ns.db.trackBooks == false then
        if ChronicleWeaverBookBadge then
            ChronicleWeaverBookBadge:Hide()
        end
        return
    end
    ns.db.books = ns.db.books or {}

    -- 1. Resolve Document Title with fallback chain
    local rawTitle = ItemTextGetItem and ItemTextGetItem()
    if not rawTitle or rawTitle == "" or ns.IsSecret(rawTitle) then
        if ItemTextFrameTitleText and ItemTextFrameTitleText.GetText then
            rawTitle = ItemTextFrameTitleText:GetText()
        end
    end
    if not rawTitle or rawTitle == "" or ns.IsSecret(rawTitle) then
        if GetTitleText then
            rawTitle = GetTitleText()
        end
    end
    if not rawTitle or rawTitle == "" or ns.IsSecret(rawTitle) then
        if UnitExists("target") then
            rawTitle = UnitName("target")
        end
    end
    if not rawTitle or rawTitle == "" or ns.IsSecret(rawTitle) then
        if GameTooltipTextLeft1 and GameTooltipTextLeft1.GetText then
            rawTitle = GameTooltipTextLeft1:GetText()
        end
    end

    local title = ns.SafeString(rawTitle, nil)
    if not title or title == "" then return end

    -- 2. Resolve Page Body
    local rawPageText = ItemTextGetText and ItemTextGetText()
    if (not rawPageText or rawPageText == "" or ns.IsSecret(rawPageText)) and ItemTextPageText and ItemTextPageText.GetText then
        rawPageText = ItemTextPageText:GetText()
    end
    local pageText = ns.SafeString(rawPageText, nil)

    if not pageText or pageText == "" then
        -- Retry asynchronously once if frame was just rendered
        if ItemTextFrame and ItemTextFrame:IsShown() and not ns._retryingItemText then
            ns._retryingItemText = true
            if C_Timer and C_Timer.After then
                C_Timer.After(0.15, function()
                    ns._retryingItemText = false
                    CaptureItemText()
                end)
            end
        end
        return
    end

    -- 3. Resolve Page Number
    local pageNum = (ItemTextGetPage and ItemTextGetPage()) or 1
    if ns.IsSecret(pageNum) or type(pageNum) ~= "number" or pageNum < 1 then
        pageNum = 1
    end

    local bookKey = "book:" .. title
    local zone, subzone, mapID, x, y = ns.GetPlayerLocationData()
    local playerKey = ns.GetPlayerKey()

    -- 4. Store in SavedVariables without overwriting other pages
    local record = ns.db.books[bookKey] or {
        title = title,
        zone = zone,
        subzone = subzone,
        mapID = mapID,
        x = x,
        y = y,
        pages = {},
        maxPage = 1,
        pageCount = 0,
        character = playerKey,
        characters = {},
        faction = ns.GetPlayerFaction(),
    }
    record.pages = record.pages or {}
    record.characters = record.characters or {}
    if record.character then record.characters[record.character] = true end
    record.characters[playerKey] = true

    local isNewPage = not record.pages[pageNum]
    if isNewPage then
        record.pageCount = (record.pageCount or 0) + 1
    end
    record.pages[pageNum] = pageText
    record.maxPage = math.max(record.maxPage or 1, pageNum)

    if (not record.x or record.x == 0) and x and x > 0 then
        record.mapID = mapID
        record.x = x
        record.y = y
    end

    ns.db.books[bookKey] = record

    -- 5. Upsert into runtime Codex index
    if ns.RegisterSavedBookInCodex then
        ns.RegisterSavedBookInCodex(bookKey, record)
    end
    ns.UnlockEntry(bookKey)

    -- 6. Update ItemTextFrame HUD Badge
    local badge = EnsureBookBadge()
    if badge then
        badge.currentBookKey = bookKey
        local totalPages = record.pageCount or record.maxPage or 1
        badge.text:SetText(string.format("|cff4cd964[OK] ChronicleWeaver: Page %d Archived (%d Page%s Total)|r",
            pageNum,
            totalPages,
            totalPages == 1 and "" or "s"
        ))
        badge:Show()
    end

    if isNewPage and ns.db.chatAlerts ~= false then
        ns.Print(string.format("Archived page %d of book |cffffd100%s|r!", pageNum, title))
    end
end

ns.RegisterEvent("ITEM_TEXT_READY", CaptureItemText)
ns.RegisterEvent("ITEM_TEXT_BEGIN", CaptureItemText)
ns.RegisterEvent("ITEM_TEXT_TRANSLATION", CaptureItemText)

-- -------------------------------------------------------------------------
-- Gossip Plaque / Inscription Harvester (for objects opening GossipFrame)
-- -------------------------------------------------------------------------
local LORE_PLAQUE_KEYWORDS = {
    "book", "tome", "scroll", "plaque", "tablet", "monument",
    "inscription", "diary", "journal", "letter", "chronicle", "history",
}

local function IsLorePlaqueTitle(title)
    if not title or title == "" then return false end
    local titleLower = title:lower()
    for i = 1, #LORE_PLAQUE_KEYWORDS do
        if titleLower:find(LORE_PLAQUE_KEYWORDS[i], 1, true) then
            return true
        end
    end
    return false
end

local function SafeUnitName(unit)
    if not UnitExists or not UnitName then return nil end
    local exists = UnitExists(unit)
    if ns.IsSecret(exists) or not exists then return nil end
    local name = ns.SafeString(UnitName(unit), nil)
    if name == "" then return nil end
    return name
end

local function GetCurrentGossipTitleAndText()
    local title = SafeUnitName("npc") or SafeUnitName("target")
    if not title and GossipFrameTitleText and GossipFrameTitleText.GetText then
        title = ns.SafeString(GossipFrameTitleText:GetText(), nil)
        if title == "" then title = nil end
    end
    if not title or title == "" then
        return nil, nil
    end

    local rawText = nil
    if C_GossipInfo and C_GossipInfo.GetText then
        rawText = C_GossipInfo.GetText()
    elseif GetGossipText then
        rawText = GetGossipText()
    end
    local text = ns.SafeString(rawText, nil)
    if not text or text == "" or #text < 20 then
        return title, nil
    end
    return title, text
end

local function HasActiveOrAvailableGossipQuests()
    if C_GossipInfo then
        if type(C_GossipInfo.GetAvailableQuests) == "function" then
            local ok, avail = pcall(C_GossipInfo.GetAvailableQuests)
            if ok and type(avail) == "table" and not ns.IsSecret(avail) and #avail > 0 then
                return true
            end
        end
        if type(C_GossipInfo.GetActiveQuests) == "function" then
            local ok, active = pcall(C_GossipInfo.GetActiveQuests)
            if ok and type(active) == "table" and not ns.IsSecret(active) and #active > 0 then
                return true
            end
        end
    end
    if type(_G.GetNumGossipAvailableQuests) == "function" then
        local ok, count = pcall(_G.GetNumGossipAvailableQuests)
        if ok and type(count) == "number" and not ns.IsSecret(count) and count > 0 then
            return true
        end
    end
    if type(_G.GetNumGossipActiveQuests) == "function" then
        local ok, count = pcall(_G.GetNumGossipActiveQuests)
        if ok and type(count) == "number" and not ns.IsSecret(count) and count > 0 then
            return true
        end
    end
    return false
end

local gossipSessionActive = false

function ns.IsCurrentGossipLorePlaque(assumeGossipEvent)
    local isShown = false
    if GossipFrame and type(GossipFrame.IsShown) == "function" then
        local okShown, rawShown = pcall(GossipFrame.IsShown, GossipFrame)
        if okShown and not ns.IsSecret(rawShown) and rawShown then
            isShown = true
        end
    end
    if not isShown and not gossipSessionActive and assumeGossipEvent ~= true then
        return false
    end
    if HasActiveOrAvailableGossipQuests() then
        return false
    end
    local title, text = GetCurrentGossipTitleAndText()
    if not title or not text then
        return false
    end
    return IsLorePlaqueTitle(title)
end

local function CheckGossipForPlaque()
    gossipSessionActive = true
    if not ns.db or ns.db.trackBooks == false or not ns.db.books then return end

    local title, text = GetCurrentGossipTitleAndText()
    if not title or not text then return end

    if IsLorePlaqueTitle(title) then
        local bookKey = "book:" .. title
        local zone, subzone, mapID, x, y = ns.GetPlayerLocationData()
        local playerKey = ns.GetPlayerKey()

        local record = ns.db.books[bookKey] or {
            title = title,
            zone = zone,
            subzone = subzone,
            mapID = mapID,
            x = x,
            y = y,
            pages = {},
            maxPage = 1,
            pageCount = 0,
            character = playerKey,
            characters = {},
            faction = ns.GetPlayerFaction(),
        }
        record.pages = record.pages or {}
        record.characters = record.characters or {}
        if record.character then record.characters[record.character] = true end
        record.characters[playerKey] = true

        local isNew = not record.pages[1]
        record.pages[1] = text
        record.pageCount = math.max(record.pageCount or 0, 1)
        record.maxPage = math.max(record.maxPage or 1, 1)
        ns.db.books[bookKey] = record

        if ns.RegisterSavedBookInCodex then
            ns.RegisterSavedBookInCodex(bookKey, record)
        end
        ns.UnlockEntry(bookKey)

        if isNew and ns.db.chatAlerts ~= false then
            ns.Print(string.format("Archived plaque inscription: |cffffd100%s|r!", title))
        end
    end
end

ns.RegisterEvent("GOSSIP_SHOW", CheckGossipForPlaque)
ns.RegisterEvent("GOSSIP_CLOSED", function()
    gossipSessionActive = false
end)
