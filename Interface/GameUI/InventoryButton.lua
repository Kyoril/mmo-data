
-- Tint applied to an equipped item's icon when the active class can no longer use it (lost
-- weapon/armor proficiency or dual-wield after a class switch). Plain white means "usable".
INVENTORY_ICON_COLOR_NORMAL = "FFFFFFFF";
INVENTORY_ICON_COLOR_DISABLED = "FFFF4040";

-- White preserves the authored frame for ordinary inventory buttons.
INVENTORY_QUALITY_COLOR_NONE = "FFFFFFFF";
INVENTORY_QUALITY_COLOR_EMPTY = (GameUITheme and GameUITheme.EmptySlotQualityColor) or "FF505050";

-- Child indices of InventoryItemButtonTemplate (see InventoryButton.xml).
INVENTORY_BUTTON_CHILD_COOLDOWN = 0;
INVENTORY_BUTTON_CHILD_COOLDOWN_TEXT = 1;
INVENTORY_BUTTON_CHILD_COOLDOWN_COUNT = 2;

-- Recolors the button frame to the item's quality color. Only slots whose "QualityBorder"
-- property is enabled participate; every other inventory button keeps its plain frame.
function InventoryItemButton_UpdateQualityBorder(this, item)
    if this:GetProperty("QualityBorder") ~= "true" then
        return;
    end

    local color = INVENTORY_QUALITY_COLOR_EMPTY;
    if item then
        color = ItemQualityColors[item:GetQuality()] or INVENTORY_QUALITY_COLOR_NONE;
        if GameUITheme and GameUITheme.ItemQualityBorderColors then
            color = GameUITheme.ItemQualityBorderColors[item:GetQuality()] or color;
        end
    end

    this:SetProperty("QualityColor", color);
    -- Keep the empty-slot silhouette subdued; hide it beneath equipped item artwork.
    this:SetProperty("BackgroundColor", item and "00FFFFFF" or "FF909090");
end

-- Turns quality-colored borders on for an inventory button, e.g. the paperdoll slots.
function InventoryItemButton_EnableQualityBorder(this)
    this:SetProperty("QualityBorder", "true");
end

-- The slot each mouse button was pressed on. The release goes to the pressed frame, which can stand for another slot
-- by then: the inventory and the bank give their buttons other slots when they scroll or the bags change.
local MOUSE_BUTTON_NAMES = { [1] = "LEFT", [2] = "RIGHT" };
local pressedSlots = {};

local function InventoryItemButton_OnMouseDown(this, button)
    local name = MOUSE_BUTTON_NAMES[button];
    if name then
        pressedSlots[name] = this.id;
    end
end

local function HasSlotChangedSincePress(this, button)
    local slot = pressedSlots[button];
    return slot ~= nil and slot ~= this.id;
end

function InventoryItemButton_OnLoad(this)
    this:SetOnMouseDownHandler(InventoryItemButton_OnMouseDown);
    this:SetOnEnterHandler(InventoryItemButton_OnEnter);
    this:SetOnLeaveHandler(ActionButton_OnLeave);
    this:SetClickedHandler(InventoryItemButton_OnClick);
    this:SetProperty("IconColor", INVENTORY_ICON_COLOR_NORMAL);
end

function InventoryItemButton_OnDrag(this, button, position)
    if HasSlotChangedSincePress(this, button) then
        return;
    end
    PickupContainerItem(this.id);
end

function InventoryItemButton_OnDrop(this, button, position)
    -- A drag that started on an empty slot carries nothing; releasing it must
    -- not pick up the item under the mouse.
    if not CursorHasItem() then
        return;
    end
    PickupContainerItem(this.id);
end

function InventoryItemButton_OnEnter(this)
    local item = GetInventorySlotItem("player", this.id);
    if not item then
        return;
    end

    -- Fill the tooltip first so its final height is known for anchoring below
    GameTooltip_SetItem(item);

    -- Warn when the active class can't use this equipped item (revoked proficiency / dual-wield).
    if not item:IsUsable() then
        GameTooltip_AddLine(Localize("ITEM_DISABLED_WRONG_CLASS"), TOOLTIP_LINE_LEFT, "FFFF2020");
    end

    GameTooltip:ClearAnchors();

    if (this:GetX() >= 300) then
        GameTooltip:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, this, 0);
    else
        GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, this, 0);
    end

    -- Show the tooltip above the button if it fits on screen, below otherwise, and keep it
    -- inside the screen vertically. GetRect() reports screen pixels while the tooltip size and
    -- anchor offsets are UI units, so convert first (see GameTooltip_AnchorToFrame).
    local scale = GetUIScale();
    local parent = GameTooltip:GetParent();
    local parentHeight = parent:GetHeight() / scale.y;
    local rect = this:GetRect();
    local tooltipHeight = GameTooltip:GetHeight();
    local gap = 16.0;
    local margin = 8.0;

    local top = rect.top / scale.y - gap - tooltipHeight;
    if (top < margin) then
        top = rect.bottom / scale.y + gap;
    end

    local maxTop = parentHeight - tooltipHeight - margin;
    if (top > maxTop) then
        top = maxTop;
    end
    if (top < margin) then
        top = margin;
    end

    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, parent, top);

    GameTooltip:Show();
end

function InventoryItemButton_OnClick(this, button)
    if HasSlotChangedSincePress(this, button) then
        return;
    end

    if (button == "LEFT") then        
        if (IsShiftKeyDown()) then
            local item = GetInventorySlotItem("player", this.id);
            if not item then
                return;
            end

            if (ChatInputFrame:IsVisible()) then
                local hyperlink = "|c" .. ItemQualityColors[item:GetQuality()] .. "|Hitem:" .. item:GetId() .. "|h[" .. item:GetName() .. "]|h|r";
                ChatInput:SetText(ChatInput:GetText() .. hyperlink);
                ChatInput:CaptureInput();
            elseif not CursorHasItem() then
                SplitItemStack_Show(this.id);
            end
        else
            -- Activate item swap action
            PickupContainerItem(this.id);
        end
    elseif (button == "RIGHT") then
        if IsTrading() then
            -- Trade window is open: put the item into the next free trade slot
            TradeFrame_AddFromInventory(this.id);
        elseif (MailFrame_IsSendPanelVisible()) then
            -- Mail send panel is open: attach the item to the mail draft
            MailFrame_AttachItem(this.id);
        elseif (BankFrame:IsVisible()) then
            -- Bank window is open: move the item between inventory and bank
            BankFrame_OnItemRightClicked(this.id);
        elseif (VendorFrame:IsVisible()) then
            -- Vendor window is open: UseContainerItem sells the item, so the coin sound belongs here.
            UseContainerItem(this.id);
            PlayUISound("COINS");
        else
            -- No merchant involved: use or equip the item without the money sound.
            UseContainerItem(this.id);
        end
    end
end

function InventoryItemButton_OnLeave(this)
    GameTooltip:Hide();
end

-- Returns the spell an item casts when it is used, or nil. Spells without the "On Use" trigger are procs.
local function GetItemUseSpell(item)
    for i = 0, 4 do
        local spell = item:GetSpell(i);
        if not spell then
            return nil;
        end
        if item:GetSpellTriggerType(i) == "ON_USE" then
            return spell;
        end
    end
    return nil;
end

-- Returns the progress (0 to 1) and the remaining seconds of the cooldown to show for an item, or nil. The global
-- cooldown does not count, otherwise the bags would flicker with every spell that is cast.
local function GetItemCooldown(item)
    local spell = item and GetItemUseSpell(item);
    if not spell then
        return nil;
    end

    local remaining = GetSpellOwnCooldownRemaining(spell.id);
    if remaining <= 0 then
        return nil;
    end

    -- After a login the server only reports the time that is left, so the duration alone can make the rest of a
    -- long cooldown look like a short one.
    local duration = GetSpellOwnCooldownDuration(spell.id);
    if duration <= ACTION_COOLDOWN_GLOBAL_MAX and GetSpellEffectiveCooldown(spell.id) / 1000 <= ACTION_COOLDOWN_GLOBAL_MAX then
        return nil;
    end

    return 1.0 - remaining / duration, remaining;
end

-- Shows the running cooldown of the item in the slot like the action bar does. Nothing is remembered between two
-- calls, so the display always belongs to the item that is in the slot now.
function InventoryItemButton_UpdateCooldown(this, item)
    local sweep = this:GetChild(INVENTORY_BUTTON_CHILD_COOLDOWN);
    local text = this:GetChild(INVENTORY_BUTTON_CHILD_COOLDOWN_TEXT);
    local count = this:GetChild(INVENTORY_BUTTON_CHILD_COOLDOWN_COUNT);

    local progress, remaining = GetItemCooldown(item);
    if not progress then
        sweep:Hide();
        text:Hide();
        count:Hide();
        return;
    end

    sweep:SetProgress(progress);
    sweep:Show();

    text:SetText(ActionButton_FormatCooldown(remaining));
    text:SetProperty("TextColor", remaining < ACTION_COOLDOWN_SOON and ACTION_COOLDOWN_SOON_COLOR or ACTION_COOLDOWN_TEXT_COLOR);
    text:Show();

    count:SetText(this:GetText());
    count:Show();
end

function InventoryItemButton_OnUpdate(this, elapsed)
    local item = GetInventorySlotItem("player", this.id);
    if GameUITheme and GameUITheme.Wayfinder then
        InventoryFrame_ApplySearch(this, item);
    end
    if not item then
        this:SetText("");
        this:SetProperty("Icon", "");
        InventoryItemButton_UpdateQualityBorder(this, nil);
        InventoryItemButton_UpdateCooldown(this, nil);
        return;
    end

    InventoryItemButton_UpdateQualityBorder(this, item);

    local icon = item:GetIcon();
    if not icon then
        this:SetText("");
        this:SetProperty("Icon", "");
        InventoryItemButton_UpdateCooldown(this, nil);
        return;
    end

    local count = item:GetStackCount();
    if count > 1 then
        this:SetText(tostring(count));
    else
        this:SetText("");
    end

    this:SetProperty("Icon", icon);
    InventoryItemButton_UpdateCooldown(this, item);

    -- Tint the icon red when the item is equipped but the active class can no longer use it.
    if item:IsUsable() then
        this:SetProperty("IconColor", INVENTORY_ICON_COLOR_NORMAL);
    else
        this:SetProperty("IconColor", INVENTORY_ICON_COLOR_DISABLED);
    end
end
