
NUM_BACKPACK_SLOTS = 16
NUM_BAG_SLOTS = 4
INVENTORY_SLOTS_PER_ROW = 8

local inventoryDragOffset = nil;
local INVENTORY_SCALE = 0.8;
local searchHeight = GameUITheme and GameUITheme.Wayfinder and 72 or 0;
local searchQuery = "";
local searchMatches = {};

function InventoryFrame_SetSearch(query)
    searchQuery = query;
    searchMatches = {};
    GameTooltip:Hide();
end

function InventoryFrame_ApplySearch(slot, item)
    local parent = slot:GetParent();
    if parent ~= ItemSlotContainer and parent ~= BagContainer then
        return;
    end

    local opacity = 1;
    if searchQuery ~= "" then
        local name = item and item:GetName();
        if name and searchMatches[name] == nil then
            searchMatches[name] = Wayfinder_SearchText(name):find(searchQuery, 1, true) ~= nil;
        end
        opacity = name and searchMatches[name] and 1 or 0.24;
    end
    if math.abs(slot:GetOpacity(false) - opacity) > 0.001 then
        slot:SetOpacity(opacity);
    end
end

function InventoryFrame_OnTitleMouseDown(self, button)
    if CursorHasItem() then
        HandleInvalidItemDrop();
        return true;
    end

    if button == 1 then
        local cursor = GetCursorPosition();
        local scale = GetUIScale();
        local rect = InventoryFrame:GetRect();
        inventoryDragOffset = {
            x = cursor.x - rect.left / scale.x,
            y = cursor.y - rect.top / scale.y
        };
        InventoryFrame:BringToFront();
    end

    return true;
end

function InventoryFrame_OnTitleMouseMove(self)
    if not inventoryDragOffset or not InventoryFrame:IsVisible() then
        return;
    end

    local cursor = GetCursorPosition();
    local scale = GetUIScale();
    local parent = InventoryFrame:GetParent();
    local parentRect = parent:GetRect();
    local rect = InventoryFrame:GetRect();
    -- Mouse coordinates and anchors use UI units; frame rectangles use screen pixels.
    local parentWidth = (parentRect.right - parentRect.left) / scale.x;
    local parentHeight = (parentRect.bottom - parentRect.top) / scale.y;
    local width = (rect.right - rect.left) / scale.x;
    local height = (rect.bottom - rect.top) / scale.y;
    local maxLeft = math.max(0, parentWidth - width);
    local maxTop = math.max(0, parentHeight - height);
    local left = math.max(0, math.min(maxLeft, cursor.x - inventoryDragOffset.x - parentRect.left / scale.x));
    local top = math.max(0, math.min(maxTop, cursor.y - inventoryDragOffset.y - parentRect.top / scale.y));

    InventoryFrame:ClearAnchors();
    InventoryFrame:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, parent, left);
    InventoryFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, parent, top);
end

function InventoryFrame_StopMoving(self, button)
    if button == nil or button == 1 then
        inventoryDragOffset = nil;
    end
end

function InventoryFrame_UpdateSlots(this)
    local buttonSize = InventoryItemButtonTemplate:GetWidth() * INVENTORY_SCALE;
    local numSlots = NUM_BACKPACK_SLOTS;
    local slotsAdded = 0;

    ItemSlotContainer:RemoveAllChildren();

    -- Ensure backpack slots are created
    for i = 1, NUM_BACKPACK_SLOTS do
        local slot = InventoryItemButtonTemplate:Clone();
        slot:SetSize(buttonSize, buttonSize);
        slot:SetProperty("Font", "InventoryCountFont");
        InventoryItemButton_EnableQualityBorder(slot);
        slot.id = GetBackpackSlot(i - 1);
        ItemSlotContainer:AddChild(slot);
        slot:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, this, 40 * INVENTORY_SCALE + buttonSize + math.fmod((i - 1), INVENTORY_SLOTS_PER_ROW) * buttonSize);
        slot:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, InventoryTitleBar, searchHeight + math.floor((i - 1) / INVENTORY_SLOTS_PER_ROW) * buttonSize);
        slotsAdded = slotsAdded + 1;
    end

    for i = 1, NUM_BAG_SLOTS do
        local bagSlots = GetContainerNumSlots(i - 1);
        numSlots = numSlots + bagSlots;

        for j = 1, bagSlots do
            local slot = InventoryItemButtonTemplate:Clone();
            slot:SetSize(buttonSize, buttonSize);
            slot:SetProperty("Font", "InventoryCountFont");
        InventoryItemButton_EnableQualityBorder(slot);
            slot.id = ((i - 1 + 19) * 256) + (j - 1);    -- pack bag slot
            ItemSlotContainer:AddChild(slot);

            slot:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, this, 40 * INVENTORY_SCALE + buttonSize + math.fmod(slotsAdded, INVENTORY_SLOTS_PER_ROW) * buttonSize);
            slot:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, InventoryTitleBar, searchHeight + math.floor(slotsAdded / INVENTORY_SLOTS_PER_ROW) * buttonSize);

            slotsAdded = slotsAdded + 1;
        end
    end
    
    local minRowCount = math.max(math.ceil(numSlots / INVENTORY_SLOTS_PER_ROW), 4);

    this:SetWidth(64 * INVENTORY_SCALE + (INVENTORY_SLOTS_PER_ROW + 1) * buttonSize);
    this:SetHeight(48 * INVENTORY_SCALE + minRowCount * buttonSize + PlayerMoney:GetHeight() + InventoryTitleBar:GetHeight() + searchHeight);
end

function InventoryFrame_Load(this)
    local buttonSize = InventoryItemButtonTemplate:GetWidth() * INVENTORY_SCALE;

    InventoryTitleBar:SetOnMouseDownHandler(InventoryFrame_OnTitleMouseDown);
    InventoryTitleBar:SetOnMouseMoveHandler(InventoryFrame_OnTitleMouseMove);
    InventoryTitleBar:SetOnMouseUpHandler(InventoryFrame_StopMoving);

    local closeButton = InventoryTitleBar:GetChild(0);
    closeButton:SetWidth(64 * INVENTORY_SCALE);
    closeButton:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, InventoryTitleBar, 8 * INVENTORY_SCALE);
    closeButton:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, InventoryTitleBar, -18 * INVENTORY_SCALE);

    for _, denomination in ipairs({"Gold", "Silver", "Copper"}) do
        _G["PlayerMoneyFrame_" .. denomination .. "Button"]:SetProperty("Font", "InventoryCountFont");
    end

    for i = 1, NUM_BAG_SLOTS do
        local slot = InventoryItemButtonTemplate:Clone();
        slot:SetSize(buttonSize, buttonSize);
        slot:SetProperty("Font", "InventoryCountFont");
        InventoryItemButton_EnableQualityBorder(slot);
        slot.id = 65299 + i - 1;

        BagContainer:AddChild(slot);
        slot:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, this, 24 * INVENTORY_SCALE);
        slot:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, InventoryTitleBar, searchHeight + (i - 1) * buttonSize);
        slot:SetProperty("Background", "Interface/Icons/ItemSlots/icons_01_bag.htex");
    end

    InventoryFrame_UpdateSlots(this);

    this:RegisterEvent("EQUIPMENT_CHANGED", InventoryFrame_UpdateSlots);

	InventoryFrame:GetChild(0):GetChild(0):SetClickedHandler(ToggleInventory);
	AddMenuBarButton("Interface/GameUI/Alestia/MenuIcons/Inventory.htex", ToggleInventory, "MENUBAR_TOOLTIP_INVENTORY", "TOGGLEINVENTORY");

    this:RegisterEvent("MONEY_CHANGED", InventoryFrame_UpdateMoney);
end

function InventoryFrame_OnShow(this)
    for i = 1, NUM_BAG_SLOTS do
        local slotCount = GetContainerNumSlots(i - 1);
    end
end

function InventoryFrame_Update(this, delta)
end

function InventoryFrame_UpdateMoney(self)
    local money = UnitMoney("player");
    RefreshMoneyFrame("PlayerMoneyFrame", money, false, false, true, INVENTORY_SCALE);
end

-- Sorting moves items to other slots. Everything that remembers an item by its slot has to let go
-- first, or it would act on whatever lies there afterwards.
function InventoryFrame_Sort()
    if StaticDialog:IsVisible() and (StaticDialog.which == "DESTROY_ITEM" or StaticDialog.which == "SPLIT_ITEM") then
        StaticDialog_Hide();
    end
    if CursorHasItem() then
        ClearCursorItem();
    end
    MailFrame_ClearAttachment();

    SortInventory();
end

local splitSlot = nil;
local splitItemId = nil;

-- Asks how much of the stack in a slot to split off.
function SplitItemStack_Show(slotId)
    local item = GetInventorySlotItem("player", slotId);
    if not item or item:GetStackCount() < 2 then
        return;
    end

    splitSlot = slotId;
    splitItemId = item:GetId();
    if StaticDialog_Show("SPLIT_ITEM", item:GetName(), item:GetStackCount() - 1) then
        StaticDialog.editBox:SetText(tostring(math.floor(item:GetStackCount() / 2)));
    end
end

-- Moves the entered amount into a free slot, in the bank if the stack lies there.
function SplitItemStack_Accept(text)
    local slotId = splitSlot;
    splitSlot = nil;

    -- The slot may hold something else by now.
    local item = slotId and GetInventorySlotItem("player", slotId);
    if not item or item:GetId() ~= splitItemId then
        return;
    end

    local count = tonumber(text);
    if not count or count ~= math.floor(count) or count < 1 or count >= item:GetStackCount() then
        UIErrorFrame_AddMessage(string.format(Localize("SPLIT_ITEM_INVALID"), item:GetStackCount() - 1), "FFFF1900");
        return;
    end

    local freeSlot;
    if BankFrame_IsBankSlot(slotId) then
        freeSlot = BankFrame_FindFreeBankSlot();
    else
        freeSlot = BankFrame_FindFreeInventorySlot();
    end
    if not freeSlot then
        UIErrorFrame_AddMessage(Localize("SPLIT_ITEM_NO_SPACE"), "FFFF1900");
        return;
    end

    SplitContainerItem(slotId, count, freeSlot);
end

function OpenInventory()
    if ( not CanOpenPanels() ) then
        return;
    end    
    InventoryFrame:Show();
end

function ToggleInventory()
    if (InventoryFrame:IsVisible()) then    
        InventoryFrame:Hide();
    else
        OpenInventory();
    end
end
