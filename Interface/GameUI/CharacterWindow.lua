
-- The menu bar button that opens this window, kept so the attribute point badge can be updated
-- while the window itself is closed.
local characterMenuBarButton = nil;

-- Latched hint state. It is raised when the server grants new attribute points and lowered again
-- when the player closes the character window - deliberately not driven by "points > 0", because
-- saving points up for a more expensive attribute is a valid choice that must not be nagged about.
local attributePointHintActive = false;

-- Last replicated attribute point count, so only an increase counts as a grant. nil until the
-- player object is known (PLAYER_ENTER_WORLD establishes the baseline without raising the hint).
local lastKnownAttributePoints = nil;

-- Mirrors the latched hint onto the menu bar button. The badge shows how many points are waiting.
local function CharacterWindow_UpdateAttributePointBadge()
    local player = GetUnit("player");
    local points = player and player:GetAvailableAttributePoints() or 0;

    MenuBarButton_SetBadge(characterMenuBarButton, attributePointHintActive and points or 0);
end

-- Raises the hint when the available attribute points went up since the last update. Spending
-- points lowers the count and must never re-raise it.
local function CharacterWindow_TrackAttributePointGrant()
    local player = GetUnit("player");
    if not player then
        return;
    end

    local points = player:GetAvailableAttributePoints();
    if lastKnownAttributePoints ~= nil and points > lastKnownAttributePoints then
        attributePointHintActive = true;
    end

    lastKnownAttributePoints = points;
    CharacterWindow_UpdateAttributePointBadge();
end

-- Interface sound entry id (data/editor sounds.data) of the quest completed sound.
local SOUND_ATTRIBUTE_STAGE_REACHED = 171;

-- Assigned points per attribute id at the last update and the class they belong to. nil until the
-- player object is known.
local lastAssignedPoints = nil;
local lastAssignedClass = nil;

-- Clicks on the add buttons the server has not answered yet, per attribute id. Only points that rise
-- through such a click announce a stage.
local pendingPointClicks = {};

-- Returns the highest stage the assigned points reach and the number of stages the attribute has.
local function CharacterWindow_GetAttributeStage(attributeId, assignedPoints)
    local reached, count = 0, 0;
    while true do
        local threshold = GetAttributeStageInfo(attributeId, count + 1);
        if threshold <= 0 then
            return reached, count;
        end

        count = count + 1;
        if assignedPoints >= threshold then
            reached = count;
        end
    end
end

local function CharacterWindow_StoreAssignedPoints(player)
    lastAssignedPoints = nil;
    lastAssignedClass = nil;
    if not player then
        return;
    end

    lastAssignedPoints = {};
    lastAssignedClass = player:GetClass();
    for index = 0, GetNumAttributes() - 1 do
        local id = GetAttributeInfo(index);
        lastAssignedPoints[id] = player:GetAssignedAttributePoints(id);
    end
end

-- Announces the stages the player reached by assigning points. Points that change in any other way
-- (login, class change, reset) only become the new baseline and void all unanswered clicks.
local function CharacterWindow_TrackAttributeStages()
    local player = GetUnit("player");
    local previous, previousClass = lastAssignedPoints, lastAssignedClass;
    CharacterWindow_StoreAssignedPoints(player);

    local isBaseline = not player or not previous or lastAssignedClass ~= previousClass;
    if not isBaseline then
        for id, points in pairs(lastAssignedPoints) do
            if points < (previous[id] or 0) then
                isBaseline = true;
            end
        end
    end

    if isBaseline then
        pendingPointClicks = {};
        return;
    end

    for index = 0, GetNumAttributes() - 1 do
        local id, name = GetAttributeInfo(index);
        local points, before = lastAssignedPoints[id], previous[id] or 0;
        local clicks = pendingPointClicks[id] or 0;
        if points > before and clicks > 0 then
            pendingPointClicks[id] = math.max(0, clicks - (points - before));

            local stage = CharacterWindow_GetAttributeStage(id, points);
            if stage > CharacterWindow_GetAttributeStage(id, before) then
                PlaySoundEntry(SOUND_ATTRIBUTE_STAGE_REACHED);
                ChatFrame:AddMessage(string.format(Localize("ATTRIBUTE_STAGE_REACHED"), name, stage), 1.0, 1.0, 0.0);
            end
        end
    end
end

function CharacterWindow_Toggle()
    if (CharacterWindow:IsVisible()) then
        HideUIPanel(CharacterWindow);
    else
        local player = GetUnit("player");
        if player then
            CharacterWindowTitle:SetText(player:GetName());
            CharacterFrameModel:SetProperty("ModelFile", "Models/Character/Human/Male/HumanMale.hmsh");
        end

        CharacterFrameModel:SetHeight(CharacterFrameModel:GetHeight() + 1);
        ShowUIPanel(CharacterWindow);
    end
end

function CharacterWindow_OnAttributeChanged(self)
    CharacterWindow_TrackAttributePointGrant();
    CharacterWindow_TrackAttributeStages();
    CharacterWindow_RefreshStats(self);

    if GameTooltip:IsVisible() then
        for _, entry in ipairs(self.statTooltips or {}) do
            if entry.frame:IsHovered() then
                entry.onEnter(entry.frame);
                break;
            end
        end
    end
end

function CharacterWindow_OnLoad(self)
	-- Bind the named control so decorative header changes cannot break closing.
	CharacterWindowCloseButton:SetClickedHandler(CharacterWindow_Toggle);

    self:RegisterEvent("PLAYER_ATTRIBUTES_CHANGED", CharacterWindow_OnAttributeChanged);
    self:RegisterEvent("PLAYER_ENTER_WORLD", CharacterWindow_OnEnterWorld);
    self:RegisterEvent("PLAYER_MODEL_CHANGED", CharacterWindow_OnPlayerModelChanged);
    self:RegisterEvent("PLAYER_KNOWN_CLASSES_CHANGED", CharacterWindow_OnKnownClassesChanged);
    self:RegisterEvent("PLAYER_SPELL_CAST_START", CharacterWindow_OnClassChangeCastStart);
    self:RegisterEvent("PLAYER_SPELL_CAST_FINISH", CharacterWindow_OnClassChangeCastEnded);
    self:RegisterEvent("PLAYER_SPELL_CAST_FAILED", CharacterWindow_OnClassChangeCastEnded);

    CharacterWindowTab = 1;
    for i = 1, 2 do
        local tabButton = _G["CharacterWindowTab" .. i];
        if tabButton then
            tabButton:SetClickedHandler(CharacterWindowTab_OnClick);
        end
    end

    -- Class row click handlers are declared on the concrete XML frames. Template script handlers
    -- are compiled after inheritance is resolved, so declaring the handler only on the template
    -- would not copy it to the concrete rows.
    for i = 1, CHARACTER_MAX_CLASS_ROWS do
        local classButton = _G["CharacterClassButton" .. i];
        if classButton then
            classButton:Hide();
        end
    end

    -- Register the character window in the menu bar as a button
	characterMenuBarButton = AddMenuBarButton("Interface/GameUI/Alestia/MenuIcons/Character.htex", CharacterWindow_Toggle, "MENUBAR_TOOLTIP_CHARACTER", "TOGGLECHARACTERWINDOW", "CHARACTER_ATTRIBUTE_POINTS_AVAILABLE");

    -- Share each tooltip across its label and value, and track both for live refresh.
    self.statTooltips = {};
    local function bindTooltip(frame, onEnter)
        frame:SetOnEnterHandler(onEnter);
        frame:SetOnLeaveHandler(CharacterWindow_HideTooltip);
        table.insert(self.statTooltips, { frame = frame, onEnter = onEnter });
    end

    CharacterWindow_CreateAttributeRows();
    local function onAttributeEnter(frame)
        CharacterWindow_StatLabel_OnEnter(frame, frame.id);
    end
    for _, row in ipairs(attributeRows) do
        bindTooltip(row.label, onAttributeEnter);
        bindTooltip(row.value, onAttributeEnter);
        bindTooltip(row.add, CharacterWindow_AddAttributeButton_OnEnter);
        bindTooltip(row.stages, onAttributeEnter);
    end

    local secondaryStats = {
        { "CharacterArmor", CharacterWindow_ArmorLabel_OnEnter },
        { "CharacterDamage", CharacterWindow_DamageLabel_OnEnter },
        { "CharacterAttackPower", CharacterWindow_AttackPowerLabel_OnEnter },
        { "CharacterAttackTime", CharacterWindow_AttackSpeedLabel_OnEnter },
        { "CharacterMeleeCrit", CharacterWindow_MeleeCritLabel_OnEnter },
        { "CharacterSpellDamage", CharacterWindow_SpellDamageLabel_OnEnter },
        { "CharacterSpellHealing", CharacterWindow_SpellHealingLabel_OnEnter },
        { "CharacterSpellCrit", CharacterWindow_SpellCritLabel_OnEnter },
        { "CharacterManaRegen", CharacterWindow_ManaRegenLabel_OnEnter },
    };
    for _, stat in ipairs(secondaryStats) do
        bindTooltip(_G[stat[1] .. "Label"], stat[2]);
        bindTooltip(_G[stat[1] .. "Stat"], stat[2]);
    end

    -- The stat list is taller than the page, so it scrolls. The scroll bar moves the content
    -- frame inside its clipping parent; the mouse wheel drives the same bar.
    CharacterAttributesScrollBar:SetMinimum(0);
    CharacterAttributesScrollBar:SetMaximum(0);
    CharacterAttributesScrollBar:SetValue(0);
    CharacterAttributesScrollBar:SetStep(CHARACTER_STAT_ROW_STEP);
    CharacterAttributesScrollBar:SetOnValueChangedHandler(function(bar, value)
        CharacterAttributesContent:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, -value);
    end);
    CharacterAttributesScrollBar:Disable();

    CharacterAttributesPage:SetOnMouseWheelHandler(function(frame, delta)
        CharacterAttributesScrollBar:SetValue(CharacterAttributesScrollBar:GetValue() - delta * CharacterAttributesScrollBar:GetStep());
    end);

    CharacterWindow_EnableEquipmentQualityBorders();
end

-- Height of one stat row plus the gap below it, in UI units. Kept in sync with the row offsets
-- in CharacterWindow.xml so one wheel notch scrolls by exactly one row.
CHARACTER_STAT_ROW_STEP = 56;

-- Offset of the first attribute row inside CharacterWindowPrimaryStatsFrame (below its header).
local CHARACTER_ATTRIBUTE_ROWS_TOP = 48;

-- Layout of CharacterWindow.xml, which is authored for five attribute rows: the primary stats
-- frame height and the top offsets of the sections below it. CharacterWindow_CreateAttributeRows
-- moves those sections by however much taller or shorter the attribute list really is.
local CHARACTER_XML_ATTRIBUTE_COUNT = 5;
local CHARACTER_XML_PRIMARY_HEIGHT = 328;
local CHARACTER_XML_SECONDARY_TOP = 388;
local CHARACTER_XML_CASTER_TOP = 724;
local CHARACTER_XML_CONTENT_HEIGHT = 996;

-- Height of the content frame. The scroll range is the part of it that does not fit into the
-- clipping frame. Updated by CharacterWindow_CreateAttributeRows.
CHARACTER_STAT_CONTENT_HEIGHT = CHARACTER_XML_CONTENT_HEIGHT;

-- Size of a stage mark (CharacterStageMarkTemplate) and the gap between two of them, in UI units. The
-- texture of the mark has a wide transparent edge, so the frames overlap.
local CHARACTER_STAGE_MARK_SIZE = 32;
local CHARACTER_STAGE_MARK_GAP = -4;

-- Space between the right edge of an attribute row and its stage marks: the add button and the value.
local CHARACTER_STAGE_MARKS_RIGHT = 132;

-- How far the glow of an add button reaches out from under the button, in UI units.
local CHARACTER_ADD_GLOW_MARGIN = 22;

-- One entry per attribute row: { id = attribute id, label = frame, value = frame, add = button,
-- addGlow = pulsing glow behind the button, stages = frame around the marks, stageMarks = one frame per stage }, in display order. Kept
-- file-local, frames do not keep custom Lua fields between handler calls.
attributeRows = {};

-- Creates a label, value and "+" button row for every attribute defined by the game data and
-- makes room for them by moving the sections below the attribute list.
function CharacterWindow_CreateAttributeRows()
    local count = GetNumAttributes();
    for index = 0, count - 1 do
        local id = GetAttributeInfo(index);
        local top = CHARACTER_ATTRIBUTE_ROWS_TOP + index * CHARACTER_STAT_ROW_STEP;

        local label = CharacterStatLabelTemplate:Clone();
        CharacterWindowPrimaryStatsFrame:AddChild(label);
        label.id = id;
        label:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);
        label:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, 16);

        -- One mark per stage between the name and the value, the name gets the rest of the row.
        local stages = CharacterStageMarksTemplate:Clone();
        CharacterWindowPrimaryStatsFrame:AddChild(stages);
        stages.id = id;
        local stageMarks = {};
        local _, stageCount = CharacterWindow_GetAttributeStage(id, 0);
        local markStep = CHARACTER_STAGE_MARK_SIZE + CHARACTER_STAGE_MARK_GAP;
        for stage = 1, stageCount do
            local mark = CharacterStageMarkTemplate:Clone();
            stages:AddChild(mark);
            mark:SetSize(CHARACTER_STAGE_MARK_SIZE, CHARACTER_STAGE_MARK_SIZE);
            mark:SetAnchor(AnchorPoint.V_CENTER, AnchorPoint.V_CENTER, nil, 0);
            mark:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, (stage - 1) * markStep);
            table.insert(stageMarks, mark);
        end
        stages:SetWidth(stageCount * markStep);
        stages:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);
        stages:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -CHARACTER_STAGE_MARKS_RIGHT);
        label:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -CHARACTER_STAGE_MARKS_RIGHT - stageCount * markStep);

        local value = CharacterStatValueTemplate:Clone();
        CharacterWindowPrimaryStatsFrame:AddChild(value);
        value.id = id;
        value:SetText("0");
        value:SetWidth(60);
        value:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);
        value:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -72);

        -- The glow lies behind the button and reaches out from under its edge.
        local addGlow = CharacterAttributeButtonGlowTemplate:Clone();
        CharacterWindowPrimaryStatsFrame:AddChild(addGlow);
        addGlow:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top - CHARACTER_ADD_GLOW_MARGIN);
        addGlow:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, CHARACTER_ADD_GLOW_MARGIN - 16);
        addGlow:SetSize(44 + 2 * CHARACTER_ADD_GLOW_MARGIN, 44 + 2 * CHARACTER_ADD_GLOW_MARGIN);
        addGlow:Hide();

        local add = CharacterAttributeButtonTemplate:Clone();
        CharacterWindowPrimaryStatsFrame:AddChild(add);
        add.id = id;
        add:SetText("+");
        add:SetSize(44, 44);
        add:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);
        add:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -16);
        add:SetClickedHandler(CharacterWindow_AddAttributeClicked);

        table.insert(attributeRows, { id = id, label = label, value = value, add = add, addGlow = addGlow, stages = stages, stageMarks = stageMarks });
    end

    CharacterWindow_RefreshAttributeNames();

    local delta = (count - CHARACTER_XML_ATTRIBUTE_COUNT) * CHARACTER_STAT_ROW_STEP;
    CharacterWindowPrimaryStatsFrame:SetHeight(CHARACTER_XML_PRIMARY_HEIGHT + delta);
    CharacterWindowSecondaryStatsFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, CHARACTER_XML_SECONDARY_TOP + delta);
    CharacterWindowCasterStatsFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, CHARACTER_XML_CASTER_TOP + delta);
    CHARACTER_STAT_CONTENT_HEIGHT = CHARACTER_XML_CONTENT_HEIGHT + delta;
    CharacterAttributesContent:SetHeight(CHARACTER_STAT_CONTENT_HEIGHT);
end

-- Writes the (localized) attribute names into the attribute rows.
function CharacterWindow_RefreshAttributeNames()
    for _, row in ipairs(attributeRows) do
        row.label:SetText(GetAttributeName(row.id));
    end
end

-- Enables the add buttons the player has enough points for and lets them pulse. All pulses start
-- over together when a button joins, so that they stay in step.
function CharacterWindow_RefreshAttributeButtons(pointsAvailable)
    local joined = false;
    for _, row in ipairs(attributeRows) do
        local affordable = UnitAttributeCost("player", row.id) <= pointsAvailable;
        if affordable then
            row.add:Enable();
            row.addGlow:Show();
        else
            row.add:Disable();
            row.addGlow:Hide();
        end

        joined = joined or (affordable and not row.pulsing);
        row.pulsing = affordable;
    end

    if joined then
        for _, row in ipairs(attributeRows) do
            if row.pulsing then
                row.addGlow:PlayAnimation("Pulse");
            end
        end
    end
end

-- Lights the marks of the stages the player has reached.
function CharacterWindow_RefreshStageMarks(player)
    for _, row in ipairs(attributeRows) do
        local reached = CharacterWindow_GetAttributeStage(row.id, player:GetAssignedAttributePoints(row.id));
        for stage, mark in ipairs(row.stageMarks) do
            if stage <= reached then
                mark:Enable();
            else
                mark:Disable();
            end
        end
    end
end

function CharacterWindow_UpdateScrollRange()
    CharacterAttributesScrollBar:SetValue(0);
    CharacterAttributesContent:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, 0);

    -- GetHeight reports screen pixels for an anchored frame, the content height is in UI units.
    local clipHeight = CharacterAttributesClip:GetHeight() / GetUIScale().y;
    if CHARACTER_STAT_CONTENT_HEIGHT > clipHeight then
        CharacterAttributesScrollBar:SetMaximum(CHARACTER_STAT_CONTENT_HEIGHT - clipHeight);
        CharacterAttributesScrollBar:Enable();
    else
        CharacterAttributesScrollBar:SetMaximum(0);
        CharacterAttributesScrollBar:Disable();
    end
end

function CharacterWindow_AddAttributeButton_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    local cost = unit:GetAttributeCost(self.id);
    local available = unit:GetAvailableAttributePoints();

    GameTooltip_Clear();
    GameTooltip:ClearAnchors();
    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, self, 0);
    GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

    GameTooltip_AddLine(string.format(Localize("CHARACTER_ATTRIBUTE_COST"), cost), TOOLTIP_LINE_LEFT, "FFFFD100");

    -- A disabled button gives no feedback on click, so the tooltip has to say why: name the cost
    -- the attribute needs and what the player actually has, in red.
    if (cost > available) then
        GameTooltip_AddLine(string.format(Localize("CHARACTER_ATTRIBUTE_NOT_ENOUGH_POINTS"), cost, available), TOOLTIP_LINE_LEFT, "FFFF4040");
    end

    GameTooltip:Show();
end

function CharacterWindow_ArmorLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    GameTooltip_Clear();
    GameTooltip:ClearAnchors();
    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, self, 0);
    GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

    GameTooltip_AddLine(Localize("ARMOR"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
    GameTooltip_AddLine(string.format(Localize("ARMOR_DESCRIPTION"), unit:GetArmorReductionFactor() * 100.0), TOOLTIP_LINE_LEFT, "FFFFFFFF");

    GameTooltip:Show();
end

function CharacterWindow_HideTooltip()
    GameTooltip:Hide();
end

function CharacterWindow_DamageLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    GameTooltip_Clear();
    GameTooltip:ClearAnchors();
    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, self, 0);
    GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

    GameTooltip_AddLine(Localize("DAMAGE"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
    GameTooltip_AddLine(Localize("CHARACTER_DAMAGE_DESCRIPTION"), TOOLTIP_LINE_LEFT, "FFFFFFFF");

    GameTooltip:Show();
end

-- Opens the shared game tooltip below a combat stat row.
-- @param self The hovered stat label or value frame the tooltip is anchored to.
-- @param titleKey Localization key of the stat name shown as the tooltip header.
-- @param lines List of already localized description lines shown underneath.
function CharacterWindow_ShowStatTooltip(self, titleKey, lines)
    GameTooltip_Clear();
    GameTooltip:ClearAnchors();
    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, self, 0);
    GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

    GameTooltip_AddLine(Localize(titleKey), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
    for _, line in ipairs(lines) do
        GameTooltip_AddLine(line, TOOLTIP_LINE_LEFT, "FFFFFFFF");
    end

    GameTooltip:Show();
end

-- Builds one "<amount> from <attribute>" line per attribute that contributes to a stat, so the
-- tooltip names where the value actually comes from.
local function CharacterWindow_AttributeSourceLines(lines, unit, getAmount)
    for index = 0, GetNumAttributes() - 1 do
        local statId, name = GetAttributeInfo(index);
        local amount = getAmount(unit, statId);
        if amount and amount > 0 then
            table.insert(lines, string.format(Localize("CHARACTER_STAT_FROM_ATTRIBUTE"), amount, name));
        end
    end
end

function CharacterWindow_AttackPowerLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    local lines = { Localize("CHARACTER_ATTACK_POWER_DESCRIPTION") };
    CharacterWindow_AttributeSourceLines(lines, unit, function(u, statId) return u:GetAttributeEffect(statId, "attackPower"); end);

    CharacterWindow_ShowStatTooltip(self, "ATTACK_POWER", lines);
end

function CharacterWindow_MeleeCritLabel_OnEnter(self)
    if not GetUnit("player") then
        return;
    end

    CharacterWindow_ShowStatTooltip(self, "CHARACTER_MELEE_CRIT", { Localize("CHARACTER_MELEE_CRIT_DESCRIPTION") });
end

function CharacterWindow_SpellDamageLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    local lines = { Localize("CHARACTER_SPELL_DAMAGE_DESCRIPTION") };
    CharacterWindow_AttributeSourceLines(lines, unit, function(u, statId) return u:GetAttributeEffect(statId, "spellDamage"); end);

    CharacterWindow_ShowStatTooltip(self, "CHARACTER_SPELL_DAMAGE", lines);
end

function CharacterWindow_SpellHealingLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    local lines = { Localize("CHARACTER_SPELL_HEALING_DESCRIPTION") };
    CharacterWindow_AttributeSourceLines(lines, unit, function(u, statId) return u:GetAttributeEffect(statId, "healing"); end);

    CharacterWindow_ShowStatTooltip(self, "CHARACTER_SPELL_HEALING", lines);
end

function CharacterWindow_SpellCritLabel_OnEnter(self)
    if not GetUnit("player") then
        return;
    end

    CharacterWindow_ShowStatTooltip(self, "CHARACTER_SPELL_CRIT", { Localize("CHARACTER_SPELL_CRIT_DESCRIPTION") });
end

function CharacterWindow_ManaRegenLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    local regen = unit:GetManaRegen();
    local castingRegen = unit:GetManaRegenCasting();
    local castingPercent = 0;
    if regen > 0 then
        castingPercent = castingRegen / regen * 100;
    end

    CharacterWindow_ShowStatTooltip(self, "CHARACTER_MANA_REGEN", {
        Localize("CHARACTER_MANA_REGEN_DESCRIPTION"),
        string.format(Localize("CHARACTER_MANA_REGEN_NOT_CASTING"), regen),
        string.format(Localize("CHARACTER_MANA_REGEN_CASTING"), castingRegen, castingPercent),
        Localize("CHARACTER_MANA_REGEN_COMBAT_NOTE"),
    });
end

function CharacterWindow_AttackSpeedLabel_OnEnter(self)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    GameTooltip_Clear();
    GameTooltip:ClearAnchors();
    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, self, 0);
    GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

    GameTooltip_AddLine(Localize("ATTACK_SPEED"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
    GameTooltip_AddLine(Localize("CHARACTER_ATTACK_SPEED_DESCRIPTION"), TOOLTIP_LINE_LEFT, "FFFFFFFF");

    GameTooltip:Show();
end

-- Tooltip colors of the attribute stages: title of an active bonus, and everything about a stage whose
-- bonus is not active.
local STAGE_ACTIVE_TITLE_COLOR = "FFFFD100";
local STAGE_INACTIVE_COLOR = "FF9A9A9A";

-- Extra space above every stage in the tooltip, in UI units.
local STAGE_SPACING = 10;

-- Everything an attribute can do, in tooltip order: the effect name of unit:GetAttributeEffect and
-- the localization key of its tooltip line. The class data decides which attribute does what.
local ATTRIBUTE_EFFECTS = {
    { effect = "attackPower", text = "ATTRIBUTE_EFFECT_ATTACK_POWER" },
    { effect = "spellDamage", text = "ATTRIBUTE_EFFECT_SPELL_DAMAGE" },
    { effect = "healing", text = "ATTRIBUTE_EFFECT_HEALING" },
    { effect = "crit", text = "ATTRIBUTE_EFFECT_CRIT" },
    { effect = "critDamage", text = "ATTRIBUTE_EFFECT_CRIT_DAMAGE" },
    { effect = "health", text = "ATTRIBUTE_EFFECT_HEALTH" },
    { effect = "armor", text = "ATTRIBUTE_EFFECT_ARMOR" },
    { effect = "blockValue", text = "ATTRIBUTE_EFFECT_BLOCK_VALUE" },
    { effect = "healthRegen", text = "ATTRIBUTE_EFFECT_HEALTH_REGEN" },
    { effect = "mana", text = "ATTRIBUTE_EFFECT_MANA" },
    { effect = "manaRegen", text = "ATTRIBUTE_EFFECT_MANA_REGEN" },
    { effect = "rage", text = "ATTRIBUTE_EFFECT_RAGE" },
    { effect = "energy", text = "ATTRIBUTE_EFFECT_ENERGY" },
    { effect = "dodge", text = "ATTRIBUTE_EFFECT_DODGE" },
    { effect = "critTaken", text = "ATTRIBUTE_EFFECT_CRIT_TAKEN" },
};

-- Adds the stages of an attribute to the tooltip: what each one grants, which bonuses are active and
-- how many points the next one takes.
local function CharacterWindow_AddStageLines(unit, attributeId)
    local points = unit:GetAssignedAttributePoints(attributeId);
    local reached, count = CharacterWindow_GetAttributeStage(attributeId, points);
    if count == 0 then
        return;
    end

    for stage = 1, count do
        local threshold, spellId = GetAttributeStageInfo(attributeId, stage);
        local spell = spellId > 0 and gameData.spells:GetById(spellId) or nil;
        if spell then
            -- The bonus of stage 1 stays, every later one replaces the one before it.
            local isReplaced = stage > 1 and stage < reached;
            local isActive = stage <= reached and not isReplaced;

            local status = string.format(Localize("ATTRIBUTE_STAGE_POINTS"), threshold);
            if isReplaced then
                status = Localize("ATTRIBUTE_STAGE_REPLACED");
            elseif isActive then
                status = Localize("ATTRIBUTE_STAGE_ACTIVE");
            end

            GameTooltip_AddSpacer(STAGE_SPACING);
            local titleColor = isActive and STAGE_ACTIVE_TITLE_COLOR or STAGE_INACTIVE_COLOR;
            GameTooltip_AddDualLine(string.format(Localize("ATTRIBUTE_STAGE_TITLE"), stage, spell.name), status, titleColor, titleColor);
            if not isReplaced then
                GameTooltip_AddLine(GetSpellDescription(spell), TOOLTIP_LINE_LEFT, isActive and "FFFFFFFF" or STAGE_INACTIVE_COLOR);
            end
        end
    end

    local progress = Localize("ATTRIBUTE_STAGE_MAX");
    if reached < count then
        progress = string.format(Localize("ATTRIBUTE_STAGE_PROGRESS"), points, (GetAttributeStageInfo(attributeId, reached + 1)));
    end
    GameTooltip_AddSpacer(STAGE_SPACING);
    GameTooltip_AddLine(progress, TOOLTIP_LINE_LEFT, "FFFFD100");
end

function CharacterWindow_StatLabel_OnEnter(self, statId)
    local unit = GetUnit("player");
    if not unit then
        return;
    end

    GameTooltip_Clear();

    local statName, description;
    for index = 0, GetNumAttributes() - 1 do
        local id, name, desc = GetAttributeInfo(index);
        if id == statId then
            statName, description = name, desc;
        end
    end

    if not statName then
        return;
    end

    -- Add stat name as header
    GameTooltip_AddLine(statName, TOOLTIP_LINE_LEFT, "FFFFD100", "title");

    -- The game data says what the attribute is for, the lines below what it gives right now.
    local hasText = description ~= nil and description ~= "";
    if hasText then
        GameTooltip_AddLine(description, TOOLTIP_LINE_LEFT, "FFFFFFFF");
    end

    for _, entry in ipairs(ATTRIBUTE_EFFECTS) do
        local amount = unit:GetAttributeEffect(statId, entry.effect);
        if amount > 0 then
            GameTooltip_AddLine(string.format(Localize(entry.text), amount), TOOLTIP_LINE_LEFT, "FFFFFFFF");
            hasText = true;
        end
    end

    -- Some class/attribute combinations have no effect. Still explain the attribute.
    if not hasText then
        GameTooltip_AddLine(Localize("CHARACTER_STAT_NO_BONUS"), TOOLTIP_LINE_LEFT, "FFFFFFFF");
    end

    CharacterWindow_AddStageLines(unit, statId);

    -- Too tall to open below the row like the other stat tooltips, so it stands beside the window.
    GameTooltip_AnchorToFrame(CharacterWindow, "RIGHT", 16, self);
    GameTooltip:Show();
end

function CharacterWindow_OnShow(this)
    -- The clipping frame is only correctly sized once the window is laid out, so the scroll
    -- range is derived here rather than in OnLoad.
    CharacterWindow_UpdateScrollRange();

    CharacterWindow_RefreshStats();
    CharacterWindow_RefreshClasses();
	CharacterWindow_UpdateTabs();
    CharacterWindow_UpdateEquipmentWarning();
    CharacterFrameModel:SetUnit("player");

    local player = GetUnit("player");
    if player then
        CharacterLevelLabel:SetText(string.format(Localize("LEVEL_FORMAT"), player:GetLevel()));
    end
end

function CharacterWindow_OnHide(this)
    -- Seeing the character sheet is all the hint was for. Leaving points unspent on purpose is
    -- fine, so closing the window clears the badge even while points remain.
    attributePointHintActive = false;
    CharacterWindow_UpdateAttributePointBadge();
end

function CharacterWindow_OnKnownClassesChanged(self)
    -- Refresh whenever the known-class set or active class changes (learning a class-change spell,
    -- switching class, etc.). Safe to run while hidden.
    CharacterWindow_RefreshClasses();
    CharacterWindow_UpdateEquipmentWarning();
end

-- Paperdoll equipment slot frames, scanned to detect items the active class can no longer use.
local CHARACTER_EQUIPMENT_SLOTS = {
    "CharacterInvSlotHead", "CharacterInvSlotNeck", "CharacterInvSlotShoulder",
    "CharacterInvSlotBack", "CharacterInvSlotChest", "CharacterInvSlotShirt",
    "CharacterInvSlotTabard", "CharacterInvSlotWrists", "CharacterInvSlotHands",
    "CharacterInvSlotWaist", "CharacterInvSlotLegs", "CharacterInvSlotFeet",
    "CharacterInvSlotFinger1", "CharacterInvSlotFinger2", "CharacterInvSlotTrinket1",
    "CharacterInvSlotTrinket2", "CharacterInvSlotMainHand", "CharacterInvSlotOffHand",
    "CharacterInvSlotRanged", "CharacterInvSlotGlider",
};

-- The paperdoll slots color their button border by the equipped item's quality, so the
-- character sheet shows at a glance what is worn where. Bag, bank and mail slots share the
-- same button template but keep their plain frames.
function CharacterWindow_EnableEquipmentQualityBorders()
    for _, slotName in ipairs(CHARACTER_EQUIPMENT_SLOTS) do
        local slot = _G[slotName];
        if slot then
            InventoryItemButton_EnableQualityBorder(slot);
        end
    end
end

function CharacterWindow_UpdateEquipmentWarning()
    if not CharacterEquipmentWarning then
        return;
    end

    local anyDisabled = false;
    for _, slotName in ipairs(CHARACTER_EQUIPMENT_SLOTS) do
        local slot = _G[slotName];
        if slot then
            local item = GetInventorySlotItem("player", slot.id);
            if item and not item:IsUsable() then
                anyDisabled = true;
                break;
            end
        end
    end

    if anyDisabled then
        CharacterEquipmentWarning:SetText(Localize("CHARACTER_EQUIPMENT_DISABLED_WARNING"));
        CharacterEquipmentWarning:Show();
    else
        CharacterEquipmentWarning:Hide();
    end
end

CHARACTER_MAX_CLASS_ROWS = 8;

function CharacterWindow_UpdateTabs()
    for i = 1, 2 do
        local tabButton = _G["CharacterWindowTab" .. i];
        if tabButton then
            tabButton:SetChecked(i == CharacterWindowTab);
        end
    end

    if CharacterWindowTab == 2 then
        CharacterAttributesPage:Hide();
        CharacterClassesPage:Show();
    else
        CharacterClassesPage:Hide();
        CharacterAttributesPage:Show();
    end
end

function CharacterWindow_SelectTab(tabId)
    CharacterWindowTab = tabId;
    CharacterWindow_UpdateTabs();

    if tabId == 2 then
        CharacterWindow_RefreshClasses();
    end
end

function CharacterWindowTab_OnClick(self)
    CharacterWindow_SelectTab(self.id);
end

function CharacterClassButton_OnClick(self)
    -- The active class can't be switched to itself; only non-active known classes cast their
    -- class-change spell to switch.
    -- `self` is a fresh Lua wrapper per click, so plain fields set on the global row (changeSpellId,
    -- isActiveClass) are not visible here. Resolve the row from the C++-backed userData instead.
    local player = GetUnit("player");
    local index = self.userData;
    if not player or type(index) ~= "number" or player:IsKnownClassActive(index) then
		CharacterWindow_RefreshClasses();
        return;
    end

    local spellId = player:GetKnownClassChangeSpell(index);
    if spellId and spellId > 0 then
        CastSpellById(spellId);
		-- CheckboxRenderer toggles before invoking OnClick. Restore selection from the active class;
		-- the cast-start event will replace the row status once the server accepts the spell.
		CharacterWindow_RefreshClasses();
	else
		CharacterWindow_RefreshClasses();
    end
end

function CharacterWindow_OnClassChangeCastStart(self, spell)
    if not spell then
        return;
    end

    for i = 1, CHARACTER_MAX_CLASS_ROWS do
        local button = _G["CharacterClassButton" .. i];
        if button and button.changeSpellId == spell.id then
            button:GetChild(2):SetProperty("TextColor", "FFFFD100");
            button:GetChild(2):SetText(Localize("CLASS_STATUS_CHANGING"));
            button:Disable();
            return;
        end
    end
end

function CharacterWindow_OnClassChangeCastEnded(self)
    CharacterWindow_RefreshClasses();
end

function CharacterWindow_RefreshClasses()
    local player = GetUnit("player");
    local count = player and player:GetKnownClassCount() or 0;
    local shown = math.min(count, CHARACTER_MAX_CLASS_ROWS);

    for i = 1, CHARACTER_MAX_CLASS_ROWS do
        local button = _G["CharacterClassButton" .. i];
        if button then
            local index = i - 1;
            if index < shown then
                local className = player:GetKnownClassName(index) or "";
                local classLevel = player:GetKnownClassLevel(index);
				local maxClassLevel = player:GetKnownClassMaxLevel(index);
				local classXp = player:GetKnownClassXp(index);
				local xpToNextLevel = player:GetKnownClassXpToNextLevel(index);
				local isUnlocked = player:IsKnownClassUnlocked(index);
                local isActive = player:IsKnownClassActive(index);

                button.userData = index;
                button.changeSpellId = player:GetKnownClassChangeSpell(index);
                button.isActiveClass = isActive;
				button:SetChecked(isActive);

                button:GetChild(0):SetText(className);

				if not isUnlocked then
					button:GetChild(0):SetProperty("TextColor", "FF808080");
					button:GetChild(1):SetProperty("TextColor", "FF808080");
					button:GetChild(1):SetText(Localize("CLASS_RANK_UNAVAILABLE"));
					button:GetChild(2):SetProperty("TextColor", "FF808080");
					button:GetChild(2):SetText(Localize("CLASS_STATUS_LOCKED"));
					button:GetChild(3):Hide();
					button:Disable();
				elseif isActive then
                    button:GetChild(0):SetProperty("TextColor", "FFEED37C");
                    button:GetChild(1):SetProperty("TextColor", "FFEED37C");
					button:GetChild(1):SetText(string.format(Localize("CLASS_RANK_FORMAT"), classLevel, maxClassLevel));
					button:GetChild(2):SetProperty("TextColor", "FFEED37C");
					button:GetChild(2):SetText(Localize("CLASS_STATUS_ACTIVE"));
                    button:Disable();
                else
                    button:GetChild(0):SetProperty("TextColor", "FFFFFFFF");
                    button:GetChild(1):SetProperty("TextColor", "FFB9A26A");
					button:GetChild(1):SetText(string.format(Localize("CLASS_RANK_FORMAT"), classLevel, maxClassLevel));
					button:GetChild(2):SetProperty("TextColor", "FFB9A26A");
					if button.changeSpellId and button.changeSpellId > 0 then
						button:GetChild(2):SetText(Localize("CLASS_STATUS_CLICK_TO_ACTIVATE"));
						button:Enable();
					else
						button:GetChild(2):SetText(Localize("CLASS_STATUS_UNAVAILABLE"));
						button:Disable();
					end
                end

				local experienceBar = button:GetChild(3);
				if isUnlocked and xpToNextLevel > 0 then
					experienceBar:SetProgress(math.min(1.0, classXp / xpToNextLevel));
					experienceBar:SetText(string.format(Localize("CLASS_XP_FORMAT"), classXp, xpToNextLevel));
					experienceBar:Show();
				elseif isUnlocked then
					experienceBar:SetProgress(1.0);
					experienceBar:SetText(Localize("CLASS_RANK_MAX"));
					experienceBar:Show();
				end

                button:Show();
            else
                button:Hide();
            end
        end
    end

end

function CharacterWindow_AddAttributeClicked(this)
    pendingPointClicks[this.id] = (pendingPointClicks[this.id] or 0) + 1;
    AddAttributePoint(this.id);
    CharacterWindow_AddAttributeButton_OnEnter(this);
end

function CharacterWindow_OnEnterWorld(this)
    CharacterFrameModel:SetUnit("player");

    -- Points already on the character when entering the world were not granted just now, so they
    -- only set the baseline; the badge stays down until the next grant.
    local player = GetUnit("player");
    lastKnownAttributePoints = player and player:GetAvailableAttributePoints() or nil;
    attributePointHintActive = false;
    CharacterWindow_UpdateAttributePointBadge();

    -- The same goes for the stages those points reached earlier.
    pendingPointClicks = {};
    CharacterWindow_StoreAssignedPoints(player);
end

function CharacterWindow_OnPlayerModelChanged(self)
    CharacterFrameModel:SetUnit("player");
end

function CharacterWindow_RefreshStats()
    local player = GetUnit("player");
    local attributePointsAvailable = player:GetAvailableAttributePoints();

    CharacterWindow_RefreshAttributeButtons(attributePointsAvailable);
    CharacterWindow_RefreshStageMarks(player);

    -- Unspent points are called out wherever they can be seen: a glowing gold counter and a gold
    -- "Unspent attribute points" header in here, and the menu bar badge while this window is shut.
    local hasUnspentPoints = attributePointsAvailable > 0;
    CharacterWindowAttributePointsHeader:SetText(Localize(hasUnspentPoints and "CHARACTER_UNSPENT_POINTS" or "CHARACTER_AVAILABLE_POINTS"));
    CharacterWindowAttributePointsLabel:SetText(tostring(attributePointsAvailable));
    CharacterWindowAttributePointsLabel:SetProperty("TextColor", hasUnspentPoints and "FFF3CF50" or "FF99958C");
    CharacterWindowAttributePointsLabel:SetProperty("GlowTint", hasUnspentPoints and "FFFFD100" or "00000000");

    for _, row in ipairs(attributeRows) do
        local base, modifier = UnitStat("player", row.id);

        local statValue = row.value;
        if (statValue ~= nil) then
            statValue:SetText(tostring(base + modifier));

            if (modifier > 0) then
                statValue:SetProperty("Color", "FF20FF20")
            elseif (modifier < 0) then
                statValue:SetProperty("Color", "FFFF2020")
            else
                statValue:SetProperty("Color", "FFFFFFFF")
            end
        end
    end

    -- Combat statistics
    if CharacterAttackTimeStat then
        local attackTimeSeconds = player:GetAttackTime() / 1000.0;
        CharacterAttackTimeStat:SetText(string.format("%.2f", attackTimeSeconds));
    end
    
    if CharacterAttackPowerStat then
        CharacterAttackPowerStat:SetText(string.format("%.0f", player:GetAttackPower()));
    end

    if CharacterDamageStat then
        local minDamage = player:GetMinDamage();
        local maxDamage = player:GetMaxDamage();
        if minDamage == maxDamage then
            CharacterDamageStat:SetText(string.format("%.0f", minDamage));
        else
            CharacterDamageStat:SetText(string.format("%.0f - %.0f", minDamage, maxDamage));
        end
    end
    
    if CharacterArmorStat then
        local baseArmor, modifierArmor = UnitArmor("player");
        CharacterArmorStat:SetText(tostring(baseArmor + modifierArmor));
        if (modifierArmor > 0) then
            CharacterArmorStat:SetProperty("Color", "FF20FF20")
        elseif (modifierArmor < 0) then
            CharacterArmorStat:SetProperty("Color", "FFFF2020")
        else
            CharacterArmorStat:SetProperty("Color", "FFFFFFFF")
        end
    end

    if CharacterMeleeCritStat then
        CharacterMeleeCritStat:SetText(string.format(Localize("CHARACTER_PERCENT_FORMAT"), player:GetMeleeCritChance()));
    end

    -- Caster and healer statistics
    if CharacterSpellDamageStat then
        CharacterSpellDamageStat:SetText(string.format("%.0f", player:GetSpellDamage()));
    end

    if CharacterSpellHealingStat then
        CharacterSpellHealingStat:SetText(string.format("%.0f", player:GetSpellHealing()));
    end

    if CharacterSpellCritStat then
        CharacterSpellCritStat:SetText(string.format(Localize("CHARACTER_PERCENT_FORMAT"), player:GetSpellCritChance()));
    end

    if CharacterManaRegenStat then
        CharacterManaRegenStat:SetText(string.format("%.0f", player:GetManaRegen()));
    end

end
