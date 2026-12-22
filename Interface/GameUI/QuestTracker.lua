-- Quest Tracker: compact panel below the minimap.
-- Supports collapse/expand per quest, color-coded status, dynamic height.

-- Quest status values (from shared/game/quest.h)
local QS_COMPLETE   = 1
local QS_FAILED     = 5
local QS_INCOMPLETE = 3  -- and anything else

local style = GameUITheme and GameUITheme.QuestTracker

-- Colors
local COLOR_TITLE_NORMAL   = style and style.titleColor or "FFF3CF50"   -- warm gold
local COLOR_STATUS_FAILED  = "FFFF8070"   -- failure detail
local COLOR_TITLE_DISABLED = "FFB8B1A4"   -- muted, but readable over the world
local COLOR_OBJ_INCOMPLETE = style and style.objectiveColor or "FFCEC8BC"   -- warm ivory
local COLOR_OBJ_COMPLETE   = style and style.completedColor or "FF86DE56"   -- completed objective

-- Layout constants (logical 4K units)
local PAD          = 24    -- outer padding
local TITLE_H      = style and style.titleHeight or 36   -- minimum title row height (collapse button + text)
local OBJ_H        = style and style.objectiveHeight or 28   -- minimum objective row height
local QUEST_GAP    = 16    -- gap between quests
local OBJ_INDENT   = style and style.objectiveIndent or 36   -- indent for objective text

-- Max slots in the pool
local MAX_QUESTS   = 5
local MAX_OBJS     = 4

-- How far the aura rows reach past the bottom edge of the AuraBar frame: the bar is 256 high
-- (AuraBar.xml), but its debuff row starts 164 below the bar's top and ends with a duration
-- label 164 + 128 + 4 + 32 = 328 further down (AuraButton.xml), so 72 units stick out.
local AURA_ROWS_OVERHANG = 72

-- Per-quest collapse state: questId -> bool (true = collapsed)
local collapsed = {}

-- Accumulator used to throttle the live timer refresh (seconds).
local timerAccum = 0

-- Formats a remaining-seconds value as "M:SS" (or "H:MM:SS" for long timers).
local function FormatQuestTime(seconds)
    seconds = math.floor(seconds)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, s)
    end
    return string.format("%d:%02d", m, s)
end

-- Pool of pre-built slot data (filled in OnLoad)
local slots = {}   -- slots[i] = { toggle, title, objs = {o1..o4} }
local backdrop
local spine

local function UpdateBackdrop(frame, elapsed)
    local hovered = frame:IsHovered()
    if not hovered then
        for i = 0, frame:GetChildCount() - 1 do
            if frame:GetChild(i):IsHovered() then
                hovered = true
                break
            end
        end
    end

    local opacity = backdrop:GetOpacity(false)
    local target = hovered and style.hoverBackdropOpacity or 0
    if opacity < target then
        backdrop:SetOpacity(math.min(target, opacity + elapsed * 4))
    elseif opacity > target then
        backdrop:SetOpacity(math.max(target, opacity - elapsed * 3))
    end
end

-- Keeps the tracker below the minimap without ever letting it rise into the aura rows, which
-- share this corner of the screen: the bar sits left of the minimap, but the tracker is wider
-- than the minimap and reaches under it. A collapsed minimap (Minimap_Toggle shrinks it to 56)
-- would otherwise pull the "Quest" heading onto the first buff's icon and duration text, so in
-- that state the tracker hangs below the aura rows instead.
function QuestTracker_UpdateAnchor()
    if not QuestTrackerFrame then return end

    -- The notice about merging worlds comes first. It hangs below the minimap itself.
    if WorldMergeFrame and WorldMergeFrame:IsVisible() then
        QuestTrackerFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, WorldMergeFrame, PAD)
    elseif AuraBar and MinimapContent and not MinimapContent:IsVisible() then
        QuestTrackerFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, AuraBar, AURA_ROWS_OVERHANG + PAD)
    elseif Minimap then
        QuestTrackerFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, Minimap, PAD)
    end
end

function QuestTracker_OnLoad(self)
    -- Build slot references from the pre-named XML frames
    for qi = 1, MAX_QUESTS do
        local s = {
            toggle = _G["QuestTrackerToggle" .. qi],
            collapse = _G["QuestTrackerCollapse" .. qi],
            title  = _G["QuestTrackerTitle"  .. qi],
            objs   = {},
        }
        for oi = 1, MAX_OBJS do
            s.objs[oi] = _G["QuestTrackerObj" .. qi .. "_" .. oi]
        end
        if style then
            WayfinderTrackerGlyph:CopyVisuals(s.toggle)
            WayfinderTrackerGlyph:CopyVisuals(s.collapse)
            WayfinderTrackerTitle:CopyVisuals(s.title)
            s.title:SetProperty("Font", "WayfinderTrackerTitleFont")
            s.title:SetProperty("TextColorHover", "FFFFEAC1")
            s.title:SetProperty("TextColorPush", "FFCBB483")
            for _, objective in ipairs(s.objs) do
                objective:SetProperty("Font", "WayfinderTrackerDetailFont")
            end
        end
        slots[qi] = s
    end

    if style then
        backdrop = WayfinderTrackerInk:Clone()
        backdrop:SetFrameLevel(-2)
        self:AddChild(backdrop)
        backdrop:SetOpacity(0)
        for _, point in ipairs({ AnchorPoint.TOP, AnchorPoint.LEFT, AnchorPoint.BOTTOM, AnchorPoint.RIGHT }) do
            backdrop:SetAnchor(point, point, self, 0)
        end
        spine = WayfinderTrackerSpine:Clone()
        spine:SetFrameLevel(-1)
        self:AddChild(spine)
        spine:SetWidth(2)
        spine:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, PAD + 15)
    end

    self:RegisterEvent("QUEST_LOG_UPDATE", QuestTracker_Refresh)
    self:RegisterEvent("QUEST_ACCEPTED",   QuestTracker_Refresh)
    self:RegisterEvent("QUEST_ABANDONED",  QuestTracker_Refresh)
    QuestTracker_UpdateAnchor()
    QuestTracker_Refresh()
end

-- Open the quest log and navigate to questId
local function OpenQuestInLog(questId)
    QuestLogSelectQuest(questId)
    if not QuestLogFrame:IsVisible() then
        ShowUIPanel(QuestLogFrame)
    end
    QuestLog_Update(questId)
    QuestLogFrame_UpdateQuestDetails()
end

function QuestTracker_TitleClick(qi)
    local slot = slots[qi]
    if not slot or not slot.questId then return end
    OpenQuestInLog(slot.questId)
end

function QuestTracker_ToggleCollapse(qi)
    local slot = slots[qi]
    if not slot or not slot.questId then return end
    if slot.statusOnly then
        OpenQuestInLog(slot.questId)
        return
    end
    collapsed[slot.questId] = not collapsed[slot.questId]
    QuestTracker_Refresh()
end

function QuestTracker_Refresh()
    local numQuests = GetNumQuestLogEntries()
    local selectedQuest = QuestLogFrame:IsVisible() and GetQuestLogSelection() or 0
    local restoreSelection = false

    -- Hide all slots first
    for qi = 1, MAX_QUESTS do
        local s = slots[qi]
        s.questId = nil
        s.toggle:Hide()
        s.collapse:Hide()
        s.title:Hide()
        for oi = 1, MAX_OBJS do s.objs[oi]:Hide() end
    end

    -- Accumulate visible quests (all for now; filtering comes with server tracking)
    local questList = {}
    for qi = 1, numQuests do
        local entry = GetQuestLogEntry(qi - 1)
        if entry and entry.quest and entry.id ~= 0 then
            questList[#questList + 1] = entry
            restoreSelection = restoreSelection or entry.id == selectedQuest
        end
    end

    if #questList == 0 then
        if backdrop then backdrop:SetOpacity(0) end
        QuestTrackerFrame:Hide()
        return
    end

    -- --- Layout pass ---
    -- We reposition every visible row using SetAnchor relative to QuestTrackerFrame top.
    -- Accumulate offsetY as we go.

    local frameW = QuestTrackerFrame:GetWidth()
    local titleW = frameW - PAD * 2 - TITLE_H * 2   -- width left for title text (TITLE_H reserved for toggle btn)
    local objW   = frameW - PAD * 2 - OBJ_INDENT

    local offsetY = style and style.headingHeight or 72
    local slotIdx = 0

    for _, entry in ipairs(questList) do
        if slotIdx >= MAX_QUESTS then break end
        slotIdx = slotIdx + 1

        local s      = slots[slotIdx]
        s.questId = entry.id
        local status = entry.status
        local isComplete = (status == QS_COMPLETE)
        local isFailed   = (status == QS_FAILED)
        local isDisabled = not IsQuestAllowedForClass(entry.quest)
        local isUnlock   = IsClassUnlockQuest(entry.quest)
        local isCollapsed = collapsed[entry.id] or false

        -- Keep quest names consistent; communicate outcomes in the detail row.
        local titleColor = isDisabled and COLOR_TITLE_DISABLED or COLOR_TITLE_NORMAL

        -- Collapse toggle button: show only when there are objectives and not complete/failed/disabled
        s.statusOnly = isComplete or isFailed or isDisabled
        s.toggle:ClearAnchors()
        s.toggle:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, QuestTrackerFrame, PAD)
        s.toggle:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, QuestTrackerFrame, offsetY)
        local statusIcon = isComplete and "Interface/Icons/Icon_QuestCompleted.htex" or "Interface/Icons/Icon_QuestInProgress.htex"
        local statusTint = isDisabled and "FF777777" or (isFailed and "FFFF6655" or "FFFFFFFF")
        if style then
            statusIcon = isComplete and style.icons.completed or (isFailed and style.icons.failed or style.icons.active)
            statusTint = isDisabled and "FF8D8C85" or (isFailed and COLOR_STATUS_FAILED or (isComplete and COLOR_OBJ_COMPLETE or "FFFFFFFF"))
        end
        s.toggle:SetProperty("StatusIcon", statusIcon)
        s.toggle:SetProperty("StatusTint", statusTint)
        s.toggle:Show()
        if not s.statusOnly then
            s.collapse:ClearAnchors()
            s.collapse:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, QuestTrackerFrame, -PAD)
            s.collapse:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, QuestTrackerFrame, offsetY)
            if style then
                s.collapse:SetProperty("StatusIcon", isCollapsed and style.icons.expand or style.icons.collapse)
            else
                s.collapse:SetText(isCollapsed and "+" or "-")
            end
            s.collapse:Show()
        end

        -- Title frame
        local titleLeft = PAD + TITLE_H
        -- Build the title text, optionally annotated with a failed marker or a live countdown.
        local titleText = entry.quest.title
        if isUnlock then
            titleText = string.format(Localize("QUEST_CLASS_UNLOCK_FORMAT"), titleText)
        end
        -- A timed quest without objectives is complete from the moment it is accepted, but its
        -- deadline keeps running and still fails the quest, so the countdown stays on the title
        -- until the quest is turned in or lost.
        if not isDisabled and not isFailed then
            local timeLeft = GetQuestLogTimeLeft(entry.id)
            if timeLeft and timeLeft > 0 then
                titleText = titleText .. "  (" .. FormatQuestTime(timeLeft) .. ")"
            end
        end

        s.title:SetProperty("TextColor", titleColor)
        s.title:SetWidth(titleW)
        s.title:SetText(titleText)
        -- Measure actual wrapped height and set it
        local titleH = math.max(TITLE_H, s.title:GetTextHeight() + 4)
        s.title:SetHeight(titleH)
        s.title:ClearAnchors()
        s.title:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, QuestTrackerFrame, titleLeft)
        s.title:SetAnchor(AnchorPoint.TOP,  AnchorPoint.TOP,  QuestTrackerFrame, offsetY)
        s.title:Show()

        -- Title click (wired in XML via QuestTracker_TitleClick) opens the quest log;
        -- the toggle button handles collapse. No hover handler is needed here.

        offsetY = offsetY + titleH

        -- Short state text belongs below the title, not in a wrapping title suffix.
        if isDisabled or isFailed or isComplete then
            local detail = s.objs[1]
            local key = isDisabled and "QUEST_WRONG_CLASS" or (isFailed and "QUEST_FAILED" or "HUD_QUEST_READY")
            local color = isDisabled and COLOR_TITLE_DISABLED or (isFailed and COLOR_STATUS_FAILED or COLOR_OBJ_COMPLETE)
            detail:SetProperty("TextColor", color)
            detail:SetWidth(objW)
            detail:SetText(Localize(key))
            local detailH = math.max(OBJ_H, detail:GetTextHeight() + 4)
            detail:SetHeight(detailH)
            detail:ClearAnchors()
            detail:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, QuestTrackerFrame, PAD + OBJ_INDENT)
            detail:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, QuestTrackerFrame, offsetY)
            detail:Show()
            offsetY = offsetY + detailH
        end

        -- Objectives (hidden when complete, failed, class-disabled, or collapsed)
        if not isComplete and not isFailed and not isDisabled and not isCollapsed then
            QuestLogSelectQuest(entry.id)
            local numObj = GetQuestObjectiveCount()
            for oi = 1, math.min(numObj, MAX_OBJS) do
                local objText = GetQuestObjectiveText(oi - 1)
                -- Detect X/Y completion by parsing the fraction
                local isDone = false
                if objText then
                    local cur, req = string.match(objText, "(%d+)%s*/%s*(%d+)")
                    if cur and req then
                        isDone = (tonumber(cur) >= tonumber(req))
                    end
                end
                local objColor = isDone and COLOR_OBJ_COMPLETE or COLOR_OBJ_INCOMPLETE

                local ofs = s.objs[oi]
                ofs:SetProperty("TextColor", objColor)
                ofs:SetWidth(objW)
                ofs:SetText(objText or "")
                local objH = math.max(OBJ_H, ofs:GetTextHeight() + 4)
                ofs:SetHeight(objH)
                ofs:ClearAnchors()
                ofs:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, QuestTrackerFrame, PAD + OBJ_INDENT)
                ofs:SetAnchor(AnchorPoint.TOP,  AnchorPoint.TOP,  QuestTrackerFrame, offsetY)
                ofs:Show()
                offsetY = offsetY + objH
            end
        end

        if slotIdx < #questList and slotIdx < MAX_QUESTS then
            offsetY = offsetY + QUEST_GAP
        end
    end

    -- Objective queries change the shared selection. Keep the open log on the user's quest.
    if restoreSelection and GetQuestLogSelection() ~= selectedQuest then
        QuestLogSelectQuest(selectedQuest)
    end

    if spine then
        if slotIdx > 1 then
            spine:SetAnchor(AnchorPoint.TOP, AnchorPoint.V_CENTER, slots[1].toggle, 0)
            spine:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.V_CENTER, slots[slotIdx].toggle, 0)
            spine:Show()
        else
            spine:Hide()
        end
    end

    QuestTrackerFrame:SetHeight(offsetY + (style and style.bottomPadding or PAD))
    QuestTrackerFrame:Show()
end

-- Periodically refreshes the tracker so active quest timers count down live.
function QuestTracker_OnUpdate(self, elapsed)
    if backdrop then UpdateBackdrop(self, elapsed) end
    timerAccum = timerAccum + elapsed
    if timerAccum < 1.0 then
        return
    end
    timerAccum = 0

    if QuestTrackerFrame:IsVisible() then
        QuestTracker_Refresh()
    end
end
