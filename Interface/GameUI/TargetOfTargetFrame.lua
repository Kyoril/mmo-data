-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Small frame next to the target frame: name, level and health of the unit the target has selected
-- (the "targettarget" unit). A click selects that unit. It follows the level and colour rules of
-- TargetFrame.lua, which is loaded before this file.

-- Console variable deciding whether the frame is used at all (Options, Interface). On unless set.
TARGET_OF_TARGET_CVAR = "ShowTargetOfTarget";

-- What the frame shows right now, so that texts and colours are only set when they change. nil while
-- the frame is hidden. Units are told apart by their guid string, as Lua numbers cannot hold every guid.
local shown = nil;

local function HasChanged(key, value)
    if shown[key] == value then
        return false;
    end

    shown[key] = value;
    return true;
end

local function IsSwitchedOn()
    local value = GetCVar(TARGET_OF_TARGET_CVAR);
    return value == nil or (value ~= "0" and value ~= "" and value ~= "false");
end

-- The unit to show, or nil. Players who selected themselves would only see their own selection.
local function FindUnit(target)
    local player = GetUnit("player");
    if target == nil or player == nil or target:GetGuidString() == player:GetGuidString() then
        return nil;
    end

    return GetUnit("targettarget");
end

local function UpdateLevel(unit)
    local skull = UnitLevel_ShowsSkull(unit);
    local text = skull and "" or tostring(unit:GetLevel());
    if HasChanged("level", text) then
        TargetOfTargetLevel:SetText(text);
        if skull then
            TargetOfTargetLevelSkull:Show();
        else
            TargetOfTargetLevelSkull:Hide();
        end
    end

    -- Depends on the player's level as well.
    local color = UnitLevel_GetColor(unit);
    if HasChanged("levelColor", color) then
        TargetOfTargetLevel:SetProperty("TextColor", color);
    end
end

-- The bar of another unit than before snaps to its value instead of moving there from the old one.
local function UpdateHealth(unit, isNewUnit)
    local maxHealth = unit:GetMaxHealth();
    local progress = maxHealth > 0 and unit:GetHealth() / maxHealth or 0;
    if not HasChanged("health", progress) then
        return;
    end

    if isNewUnit then
        TargetOfTargetHealthBar:SetProgressInstant(progress);
    else
        TargetOfTargetHealthBar:SetProgress(progress);
    end
    TargetOfTargetHealthBar:SetText(math.floor(progress * 100) .. "%");
end

-- Runs every frame: there is no event for a unit changing its target, nor for changes of a unit that
-- is not the player's own target.
function TargetOfTargetFrame_Update()
    local target = IsSwitchedOn() and GetUnit("target") or nil;
    local unit = FindUnit(target);
    if unit == nil then
        if shown ~= nil then
            shown = nil;
            TargetOfTargetFrame:Hide();
        end
        return;
    end

    local guid = unit:GetGuidString();
    local isNewUnit = shown == nil or shown.guid ~= guid;
    if isNewUnit then
        shown = { guid = guid };
    end

    if GameUITheme and GameUITheme.Wayfinder then
        local elite = target:IsElite();
        if HasChanged("targetElite", elite) then
            Wayfinder_LayoutTargetOfTargetFrame(elite);
        end
    end

    local name = unit:GetName();
    if HasChanged("name", name) then
        TargetOfTargetName:SetTruncatedText(name);
    end

    if HasChanged("reaction", unit:IsHostile() and "hostile" or (unit:IsFriendly() and "friendly" or "neutral")) then
        UnitReaction_ApplyColors(unit, TargetOfTargetName, TargetOfTargetHealthBar);
    end

    UpdateLevel(unit);
    UpdateHealth(unit, isNewUnit);

    if isNewUnit then
        TargetOfTargetFrame:Show();
    end
end

-- A left click selects the unit the frame shows. If that unit is gone, or the target selected another
-- one since the last update, the player keeps the current target.
function TargetOfTargetFrame_OnClick(button)
    if button ~= "LEFT" or shown == nil then
        return;
    end

    local unit = GetUnit("targettarget");
    if unit ~= nil and unit:GetGuidString() == shown.guid then
        TargetUnit("targettarget");
    end
end
