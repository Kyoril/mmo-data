
NUM_BACKPACK_SLOTS = 16
INVENTORY_SLOTS_PER_ROW = 8
-- The window grows until this many rows of items are visible below the first heading and its bags.
INVENTORY_MAX_ITEM_ROWS = 10

local INVENTORY_SCALE = 0.8;
local searchHeight = GameUITheme and GameUITheme.Wayfinder and 72 or 0;

-- Measures in UI units. The size of a slot follows from the button template.
local TITLE_HEIGHT = 48;
local SECTION_GAP = 20;             -- above the heading of the second section
local BAG_ROW_GAP = 12;             -- below a row of bags
local SIDE_MARGIN = 28;
local TOP_MARGIN = 12;
local BOTTOM_MARGIN = 24;
local SCROLL_BAR_WIDTH = 60;        -- what the visible part of the scroll bar adds to the window
local SCREEN_BOTTOM_OFFSET = 128;   -- distance of the window from the bottom of the screen, see InventoryFrame.xml

-- The window is a list of rows. A fixed number of buttons moves over it; scrolling and changed bags only
-- give them other slots.
local inventoryRows = {};
local scrollOffset = 0;             -- index of the first visible row, from 0
local slotSize = 0;
local itemButtons = {};
local bagButtons = {};

local inventoryDragOffset = nil;
-- Where the player moved the window to, nil while it is at its place at the edge of the screen.
local movedPosition = nil;

local searchQuery = "";
local searchMatches = {};

function InventoryFrame_SetSearch(query)
    searchQuery = query;
    searchMatches = {};
    GameTooltip:Hide();
end

function InventoryFrame_ApplySearch(slot, item)
    if slot:GetParent() ~= ItemSlotContainer then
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

-- Puts the window at a position, as near as it can be there without leaving the screen.
local function MoveWindowTo(left, top, width, height)
    local scale = GetUIScale();
    local parent = InventoryFrame:GetParent();
    local parentRect = parent:GetRect();
    -- Mouse coordinates and anchors use UI units; frame rectangles use screen pixels.
    local parentWidth = (parentRect.right - parentRect.left) / scale.x;
    local parentHeight = (parentRect.bottom - parentRect.top) / scale.y;
    left = math.max(0, math.min(math.max(0, parentWidth - width), left));
    top = math.max(0, math.min(math.max(0, parentHeight - height), top));
    movedPosition = { left = left, top = top };

    InventoryFrame:ClearAnchors();
    InventoryFrame:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, parent, left);
    InventoryFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, parent, top);
end

function InventoryFrame_OnTitleMouseMove(self)
    if not inventoryDragOffset or not InventoryFrame:IsVisible() then
        return;
    end

    local cursor = GetCursorPosition();
    local scale = GetUIScale();
    local parentRect = InventoryFrame:GetParent():GetRect();
    MoveWindowTo(cursor.x - inventoryDragOffset.x - parentRect.left / scale.x,
        cursor.y - inventoryDragOffset.y - parentRect.top / scale.y,
        InventoryFrame:GetWidth(), InventoryFrame:GetHeight());
end

function InventoryFrame_StopMoving(self, button)
    if button == nil or button == 1 then
        inventoryDragOffset = nil;
    end
end

-- The slots of the unlocked bags of a section (BAG_SLOT_CHARACTER or BAG_SLOT_REALM).
local function GetBagSlots(section)
    local isRealm = section == BAG_SLOT_REALM;
    local slots = {};
    for index = 0, (isRealm and GetNumRealmBagSlots() or GetNumBagSlots()) - 1 do
        table.insert(slots, isRealm and GetRealmBagSlotId(index) or GetBagSlotId(index));
    end
    return slots;
end

-- All slots of a section that hold items: the backpack and bags of the character, or the realm bags.
function InventoryFrame_GetItemSlots(section)
    local slots = {};
    if section == BAG_SLOT_CHARACTER then
        for index = 0, NUM_BACKPACK_SLOTS - 1 do
            table.insert(slots, GetBackpackSlot(index));
        end
    end

    for _, bagSlot in ipairs(GetBagSlots(section)) do
        for index = 0, GetSlotContainerSize(bagSlot) - 1 do
            table.insert(slots, (bagSlot % 256) * 256 + index);
        end
    end
    return slots;
end

-- The first empty slot of a section, or nil if it is full.
function InventoryFrame_FindFreeSlot(section)
    for _, slotId in ipairs(InventoryFrame_GetItemSlots(section)) do
        if not GetInventorySlotItem("player", slotId) then
            return slotId;
        end
    end
    return nil;
end

-- Whether a slot is one that bags are put into, unlocked or not.
function InventoryFrame_IsBagSlot(slotId)
    for _, getSlotId in ipairs({ GetBagSlotId, GetRealmBagSlotId }) do
        local index = 0;
        while getSlotId(index) >= 0 do
            if getSlotId(index) == slotId then
                return true;
            end
            index = index + 1;
        end
    end
    return false;
end

-- Whether a slot is inside one of the realm bags.
local function IsInRealmBag(slotId)
    for _, bagSlot in ipairs(GetBagSlots(BAG_SLOT_REALM)) do
        if math.floor(slotId / 256) == bagSlot % 256 then
            return true;
        end
    end
    return false;
end

-- What the window shows from top to bottom. Each row is { kind = "header" | "bags" | "items" | "hint",
-- section = BAG_SLOT_CHARACTER | BAG_SLOT_REALM, slots = {...} }.
function InventoryFrame_BuildRows()
    local rows = {};
    for _, section in ipairs({ BAG_SLOT_CHARACTER, BAG_SLOT_REALM }) do
        table.insert(rows, { kind = "header", section = section, slots = {} });

        local bagSlots = GetBagSlots(section);
        if #bagSlots == 0 then
            table.insert(rows, { kind = "hint", section = section, slots = {} });
        else
            table.insert(rows, { kind = "bags", section = section, slots = bagSlots });
        end

        local itemRow;
        for index, slotId in ipairs(InventoryFrame_GetItemSlots(section)) do
            if (index - 1) % INVENTORY_SLOTS_PER_ROW == 0 then
                itemRow = { kind = "items", section = section, slots = {} };
                table.insert(rows, itemRow);
            end
            table.insert(itemRow.slots, slotId);
        end
    end
    return rows;
end

local function GetRowHeight(index)
    local kind = inventoryRows[index].kind;
    if kind == "header" then
        return TITLE_HEIGHT + (index > 1 and SECTION_GAP or 0);
    elseif kind == "bags" then
        return slotSize + BAG_ROW_GAP;
    end
    return slotSize;
end

-- What the window needs besides the rows.
local function GetFrameHeight()
    return 48 * INVENTORY_SCALE + InventoryTitleBar:GetHeight() + searchHeight + TOP_MARGIN + BOTTOM_MARGIN + PlayerMoney:GetHeight();
end

-- The height of the visible part: that of all rows, but not more than ten rows of items need and the screen has.
local function GetViewHeight()
    local contentHeight = 0;
    for index = 1, #inventoryRows do
        contentHeight = contentHeight + GetRowHeight(index);
    end

    local parentRect = InventoryFrame:GetParent():GetRect();
    local screenHeight = (parentRect.bottom - parentRect.top) / GetUIScale().y;
    return math.min(contentHeight,
        TITLE_HEIGHT + slotSize + BAG_ROW_GAP + INVENTORY_MAX_ITEM_ROWS * slotSize,
        screenHeight - SCREEN_BOTTOM_OFFSET - GetFrameHeight());
end

-- The first offset at which the last row is visible in full, and the height of the rows from there on.
local function GetMaxScroll(viewHeight)
    local offset, height = #inventoryRows, 0;
    while offset > 0 and height + GetRowHeight(offset) <= viewHeight + 0.01 do
        height = height + GetRowHeight(offset);
        offset = offset - 1;
    end
    return offset, height;
end

local function PlaceInRow(frame, column, top)
    frame:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, ItemSlotContainer, column * slotSize);
    frame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, ItemSlotContainer, top);
    frame:Show();
end

-- Gives the buttons of a pool from index 'used' on to the slots of a row and returns how many are in use then.
local function PlaceSlots(buttons, used, slots, top)
    for column, slotId in ipairs(slots) do
        local button = buttons[used + column];
        button.id = slotId;
        PlaceInRow(button, column - 1, top);
    end
    return used + #slots;
end

local function HideUnusedButtons(buttons, used)
    for index = used + 1, #buttons do
        buttons[index].id = -1;
        buttons[index]:Hide();
    end
end

-- Moves the buttons, headings and texts to the visible rows.
local function PlaceRows()
    local viewHeight = ItemSlotContainer:GetHeight();
    local maxScroll, endHeight = GetMaxScroll(viewHeight);
    local usedItems, usedBags = 0, 0;

    for _, frame in ipairs({ InventoryBagsTitle, InventoryRealmBagsTitle, InventoryRealmBagsHint,
        InventoryBuyBagSlotButton, InventoryBuyRealmBagSlotButton }) do
        frame:Hide();
    end

    -- The last rows stand on the lower edge. What is left above them shows a part of the row before.
    local index, top = scrollOffset + 1, 0;
    if scrollOffset > 0 and scrollOffset == maxScroll and viewHeight - endHeight > 0.01 then
        index = scrollOffset;
        top = viewHeight - endHeight - GetRowHeight(index);
    end

    while index <= #inventoryRows and top < viewHeight - 0.01 do
        local row = inventoryRows[index];
        local isRealm = row.section == BAG_SLOT_REALM;
        if row.kind == "header" then
            PlaceInRow(isRealm and InventoryRealmBagsTitle or InventoryBagsTitle, 0, top + GetRowHeight(index) - TITLE_HEIGHT);
        elseif row.kind == "items" then
            usedItems = PlaceSlots(itemButtons, usedItems, row.slots, top);
        else
            usedBags = PlaceSlots(bagButtons, usedBags, row.slots, top);
            if GetNextBagSlotPrice(row.section) > 0 then
                PlaceInRow(isRealm and InventoryBuyRealmBagSlotButton or InventoryBuyBagSlotButton, #row.slots, top);
            end
            if row.kind == "hint" then
                PlaceInRow(InventoryRealmBagsHint, 1, top);
            end
        end
        top = top + GetRowHeight(index);
        index = index + 1;
    end

    HideUnusedButtons(itemButtons, usedItems);
    HideUnusedButtons(bagButtons, usedBags);
end

-- A bag slot can be bought as long as the player has the money for it.
local function UpdateBuyButtons()
    local money = UnitMoney("player") or 0;
    for section, button in pairs({ [BAG_SLOT_CHARACTER] = InventoryBuyBagSlotButton, [BAG_SLOT_REALM] = InventoryBuyRealmBagSlotButton }) do
        if money >= GetNextBagSlotPrice(section) then
            button:Enable();
        else
            button:Disable();
        end
    end
end

-- Rebuilds the tooltip of the button the mouse rests on: it may stand for another slot, or its slot hold another
-- item. The engine does not enter a button again that stays under the mouse. Other windows keep their tooltips.
local function RefreshTooltip()
    for _, buttons in ipairs({ itemButtons, bagButtons }) do
        for _, button in ipairs(buttons) do
            if button:IsHovered() then
                GameTooltip:Hide();
                if button:IsVisible() then
                    InventoryItemButton_OnEnter(button);
                end
                return;
            end
        end
    end
end

-- Shows the rows from an offset on.
local function ScrollTo(offset)
    if offset == scrollOffset then
        return;
    end

    scrollOffset = offset;
    PlaceRows();
    RefreshTooltip();
end

-- Scrolls so that a row is the first visible one, 0 being the top.
function InventoryFrame_SetScroll(row)
    local offset = math.max(0, math.min(math.floor(row + 0.5), InventoryScrollBar:GetMaximum()));
    ScrollTo(offset);
    InventoryScrollBar:SetValue(offset);
end

-- Reads which bags there are and fits the window to them. The scroll position stays where it is, if it still exists.
function InventoryFrame_UpdateSlots()
    inventoryRows = InventoryFrame_BuildRows();

    local viewHeight = GetViewHeight();
    local maxScroll = GetMaxScroll(viewHeight);
    scrollOffset = math.min(scrollOffset, maxScroll);
    ItemSlotContainer:SetHeight(viewHeight);
    PlaceRows();
    UpdateBuyButtons();

    InventoryScrollBar:SetMaximum(maxScroll);
    if maxScroll > 0 then
        InventoryScrollBar:Show();
    else
        InventoryScrollBar:Hide();
    end

    local width = 2 * SIDE_MARGIN + INVENTORY_SLOTS_PER_ROW * slotSize + (maxScroll > 0 and SCROLL_BAR_WIDTH or 0);
    local height = GetFrameHeight() + viewHeight;
    InventoryFrame:SetWidth(width);
    InventoryFrame:SetHeight(height);
    if movedPosition then
        MoveWindowTo(movedPosition.left, movedPosition.top, width, height);
    end

    RefreshTooltip();
end

local function CreateSlotButton()
    local slot = InventoryItemButtonTemplate:Clone();
    slot:SetSize(slotSize, slotSize);
    slot:SetProperty("Font", "InventoryCountFont");
    slot:SetProperty("ClippedByParent", "true");
    InventoryItemButton_EnableQualityBorder(slot);
    slot.id = -1;
    ItemSlotContainer:AddChild(slot);
    slot:Hide();
    return slot;
end

function InventoryFrame_Load(this)
    slotSize = InventoryItemButtonTemplate:GetWidth() * INVENTORY_SCALE;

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

    -- Once the first heading is scrolled away, more than ten rows of items have room, two of them in part.
    for index = 1, (INVENTORY_MAX_ITEM_ROWS + 3) * INVENTORY_SLOTS_PER_ROW do
        itemButtons[index] = CreateSlotButton();
    end
    for index = 1, 2 * INVENTORY_SLOTS_PER_ROW do
        bagButtons[index] = CreateSlotButton();
        bagButtons[index]:SetProperty("Background", "Interface/Icons/ItemSlots/icons_01_bag.htex");
    end

    local rowWidth = INVENTORY_SLOTS_PER_ROW * slotSize;
    ItemSlotContainer:SetWidth(rowWidth);
    ItemSlotContainer:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, this, SIDE_MARGIN);
    ItemSlotContainer:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, InventoryTitleBar, searchHeight + TOP_MARGIN);
    InventoryScrollBar:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, ItemSlotContainer, -16);
    InventoryScrollBar:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, ItemSlotContainer, 16);
    InventoryBagsTitle:SetSize(rowWidth, TITLE_HEIGHT);
    InventoryRealmBagsTitle:SetSize(rowWidth, TITLE_HEIGHT);
    InventoryRealmBagsHint:SetSize(rowWidth - slotSize, slotSize);
    InventoryBuyBagSlotButton:SetSize(slotSize, slotSize);
    InventoryBuyRealmBagSlotButton:SetSize(slotSize, slotSize);

    InventoryScrollBar:SetMinimum(0);
    InventoryScrollBar:SetMaximum(0);
    InventoryScrollBar:SetValue(0);
    InventoryScrollBar:SetStep(1);
    InventoryScrollBar:SetOnValueChangedHandler(function(self, value)
        ScrollTo(math.floor(value + 0.5));
    end);
    this:SetOnMouseWheelHandler(function(self, delta)
        InventoryFrame_SetScroll(scrollOffset - delta);
    end);

    InventoryFrame_UpdateSlots();

    -- A bag that is put in, taken out or replaced changes the equipment, a bought slot the number of slots.
    this:RegisterEvent("EQUIPMENT_CHANGED", InventoryFrame_UpdateSlots);
    this:RegisterEvent("BAG_SLOTS_CHANGED", InventoryFrame_UpdateSlots);

    -- The buttons read their item every frame, only the tooltip has to be told: about the backpack, and about items
    -- that change, disappear or move inside a bag.
    this:RegisterEvent("INVENTORY_CHANGED", RefreshTooltip);
    this:RegisterEvent("ITEM_COUNT_CHANGED", RefreshTooltip);

	InventoryFrame:GetChild(0):GetChild(0):SetClickedHandler(ToggleInventory);
	AddMenuBarButton("Interface/GameUI/Alestia/MenuIcons/Inventory.htex", ToggleInventory, "MENUBAR_TOOLTIP_INVENTORY", "TOGGLEINVENTORY");

    this:RegisterEvent("MONEY_CHANGED", InventoryFrame_UpdateMoney);
end

function InventoryFrame_UpdateMoney()
    local money = UnitMoney("player");
    RefreshMoneyFrame("PlayerMoneyFrame", money, false, false, true, INVENTORY_SCALE);
    UpdateBuyButtons();
end

local buySection = nil;
local buyPrice = 0;

-- Asks whether to buy the next bag slot of a section.
function InventoryFrame_BuyBagSlot(section)
    local price = GetNextBagSlotPrice(section);
    if price > 0 then
        buySection, buyPrice = section, price;
        StaticDialog_Show(section == BAG_SLOT_REALM and "BUY_REALM_BAG_SLOT" or "BUY_BAG_SLOT");
    end
end

-- The price the question shows.
function InventoryFrame_GetBuyPrice()
    return buyPrice;
end

function InventoryFrame_ConfirmBuyBagSlot()
    -- A purchase before this one may have been confirmed in the meantime. The next slot costs more.
    if GetNextBagSlotPrice(buySection) ~= buyPrice then
        InventoryFrame_BuyBagSlot(buySection);
        return;
    end
    BuyBagSlot(buySection);
end

function InventoryBuyBagSlot_OnClick(this)
    GameTooltip:Hide();
    InventoryFrame_BuyBagSlot(this:GetName() == "InventoryBuyRealmBagSlotButton" and BAG_SLOT_REALM or BAG_SLOT_CHARACTER);
end

function InventoryBuyBagSlot_OnEnter(this)
    local isRealm = this:GetName() == "InventoryBuyRealmBagSlotButton";
    local price = GetNextBagSlotPrice(isRealm and BAG_SLOT_REALM or BAG_SLOT_CHARACTER);

    GameTooltip_Clear();
    GameTooltip_AddLine(Localize(isRealm and "BUY_REALM_BAG_SLOT_TOOLTIP" or "BUY_BAG_SLOT_TOOLTIP"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
    if (UnitMoney("player") or 0) < price then
        GameTooltip_AddLine(Localize("ERR_BAG_SLOT_NOT_ENOUGH_MONEY"), TOOLTIP_LINE_LEFT, "FFFF2020");
    end
    GameTooltip_SetMoney(price, "TRAINER_SPELL_COST", true);
    GameTooltip_AnchorToFrame(this, "LEFT", SIDE_MARGIN + 12);
    GameTooltip:Show();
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

-- Moves the entered amount into a free slot: in the bank if the stack lies there, and from a realm bag into the
-- realm bags as long as they have room.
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
        freeSlot = IsInRealmBag(slotId) and InventoryFrame_FindFreeSlot(BAG_SLOT_REALM) or InventoryFrame_FindFreeSlot(BAG_SLOT_CHARACTER);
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
