-- The emote window: all emotes the character knows, below a header per category that folds it in or out,
-- with a search. EmoteCatalog.lua decides which rows there are, this file draws them.

-- Buttons declared in EmoteList.xml, enough for a window full of emote rows.
local BUTTON_COUNT = 18;

-- Layout of the list inside of EmoteListBackground, in UI units.
local LIST_TOP = (GameUITheme and GameUITheme.EmoteListTop) or 20;
local LIST_BOTTOM = 1176;
local LIST_PADDING = 24;
local LIST_HEIGHT = LIST_BOTTOM - LIST_TOP - 2 * LIST_PADDING;
local HEADER_LEFT = 24;
local HEADER_WIDTH = 772;
local COLUMN_LEFT = { 32, 444 };

-- Emote id to visually highlight in the list (set when following an emote chat link).
EmoteList_HighlightEmoteId = nil;

-- The search field, if the theme has one (Themes/Wayfinder/Layout.lua).
EmoteList_SearchField = nil;

-- Theme label color, with the original parchment ink as the Legacy fallback.
EMOTELIST_NAME_COLOR = (GameUITheme and GameUITheme.IconListNameColor) or "FF4A3620";
EMOTELIST_NAME_COLOR_HIGHLIGHT = "FFFFD100";

-- Fallback icon for emotes without an authored icon (shared with ActionBar.lua).
EMOTE_FALLBACK_ICON = EMOTE_FALLBACK_ICON or "Interface/Icons/fg4_iconsFlat_dialogue.htex";

local emotes = {};         -- every emote the character knows, in catalog order
local rows = {};           -- what is listed right now, see EmoteCatalog
local collapsed = {};      -- category id -> true, until logout
local searchQuery = "";
local offset = 0;          -- rows scrolled past
local headers = {};        -- category id -> its button
local buttonEmotes = {};   -- index of a button -> the emote it shows
local updatingScroll = false;

local function GetButton(index)
    return _G["EmoteListButton" .. string.format("%02d", index)];
end

local function GetButtonEmote(button)
    return buttonEmotes[tonumber(button.userData)];
end

local function UpdateButton(button, emote, left, top)
    button:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, left);
    button:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);

    local name, detail = button:GetChild(0), button:GetChild(1);
    local command = emote.command or "";
    name:SetText(emote.name);
    detail:SetText(command ~= "" and "/" .. command or "");
    detail:SetProperty("Color", (GameUITheme and GameUITheme.IconListDetailColor) or "FF656565");
    if GameUITheme and GameUITheme.IconListLabelWidth then
        name:SetWidth(GameUITheme.IconListLabelWidth);
        detail:SetWidth(GameUITheme.IconListLabelWidth);
        local labelTop = (command ~= "" and GameUITheme.IconListLabelWithDetailTop or GameUITheme.IconListLabelTop) or 0;
        -- The theme centers the labels beside the larger icons of the repertoire.
        name:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, math.max(0, labelTop - 8));
    end

    -- Highlight the entry the player jumped to via an emote chat link.
    name:SetProperty("Color", emote.id == EmoteList_HighlightEmoteId and EMOTELIST_NAME_COLOR_HIGHLIGHT or EMOTELIST_NAME_COLOR);

    local icon = emote.icon or "";
    button:SetProperty("Icon", icon ~= "" and icon or EMOTE_FALLBACK_ICON);
    button:Show();
end

local function UpdateHeader(row, top)
    local header = headers[row.category.id];
    local text = string.format(Localize("EMOTELIST_CATEGORY_FORMAT"), Localize(row.category.label), row.count);
    if GameUITheme and GameUITheme.Wayfinder then
        header:SetProperty("StatusIcon", Wayfinder_Art(row.collapsed and "GlyphPlus" or "GlyphMinus"));
    else
        text = (row.collapsed and "+ " or "- ") .. text;
    end
    header:SetText(text);
    header:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);
    header:Show();
end

local function UpdateScrollBar()
    local maxOffset = EmoteCatalog.GetMaxOffset(rows, LIST_HEIGHT);
    offset = math.max(0, math.min(offset, maxOffset));

    updatingScroll = true;
    EmoteListScrollBar:SetMaximum(maxOffset);
    EmoteListScrollBar:SetValue(offset);
    updatingScroll = false;
    EmoteListScrollBar:SetEnabled(maxOffset > 0);
    EmoteListScrollBar:SetProperty("Visible", maxOffset > 0 and "true" or "false");
end

-- Draws the visible part of the list.
function EmoteList_Update()
    rows = EmoteCatalog.BuildRows(emotes, searchQuery, collapsed);
    UpdateScrollBar();

    for _, header in pairs(headers) do
        header:Hide();
    end

    buttonEmotes = {};
    local top = LIST_TOP + LIST_PADDING;
    local used = 0;
    for index = offset + 1, offset + EmoteCatalog.CountVisible(rows, offset, LIST_HEIGHT) do
        local row = rows[index];
        if row.category then
            UpdateHeader(row, top);
        else
            for column, emote in ipairs(row.emotes) do
                used = used + 1;
                buttonEmotes[used] = emote;
                UpdateButton(GetButton(used), emote, COLUMN_LEFT[column], top + 4);
            end
        end
        top = top + EmoteCatalog.GetRowHeight(row);
    end

    for index = used + 1, BUTTON_COUNT do
        GetButton(index):Hide();
    end

    EmoteListEmptyLabel:SetText(Localize(#emotes == 0 and "EMOTELIST_EMPTY" or "EMOTELIST_NO_RESULTS"));
    EmoteListEmptyLabel:SetProperty("TextColor", (GameUITheme and GameUITheme.IconListEmptyColor) or "FF776A58");
    EmoteListEmptyLabel:SetProperty("Visible", #rows == 0 and "true" or "false");
end

-- Reads the emotes of the character again and redraws the list.
function EmoteList_Reload()
    emotes = {};
    for index = 1, GetNumEmotes() do
        table.insert(emotes, GetEmoteInfo(index));
    end
    EmoteList_Update();
end

function EmoteList_SetSearch(query)
    if query == searchQuery then
        return;
    end

    searchQuery = query;
    offset = 0;
    EmoteList_Update();
end

local function ToggleCategory(id)
    -- A search shows its hits whether the category is folded or not.
    if searchQuery == "" then
        collapsed[id] = not collapsed[id];
        EmoteList_Update();
    end
end

function EmoteButton_OnClick(self, button)
    local emote = GetButtonEmote(self);
    if (emote == nil) then
        return;
    end

    -- Mirrors the spellbook convention: left click picks the emote up for
    -- drag & drop onto the action bar, right click performs it.
    if button == "LEFT" then
        PickupEmote(emote.id);
    else
        DoEmote(emote.id);
    end
end

function EmoteButton_OnEnter(self)
    local emote = GetButtonEmote(self);
    if (emote == nil) then
        return;
    end

    GameTooltip:ClearAnchors();
    GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, self, 0);
    GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.RIGHT, self, 16);

    GameTooltip_SetEmote(emote);

    GameTooltip:Show();
end

function EmoteButton_OnLeave(self)
    GameTooltip:Hide();
end

function EmoteButton_OnDrag(self)
    local emote = GetButtonEmote(self);
    if (emote ~= nil) then
        -- Pick up a copy of the emote for drag-and-drop onto the action bar.
        PickupEmote(emote.id);
    end
end

function EmoteList_Toggle()
    if (EmoteList:IsVisible()) then
        EmoteList_HighlightEmoteId = nil;
        HideUIPanel(EmoteList);
    else
        EmoteList_Update();
        ShowUIPanel(EmoteList);
    end
end

-- Opens the window at the given emote and highlights its entry (used by emote chat links, e.g. "You have
-- learned a new emote: [Wave]"). A search or a folded category that hides the emote is undone.
function EmoteList_FocusEmote(emoteId)
    local category = nil;
    for _, emote in ipairs(emotes) do
        if emote.id == emoteId then
            category = EmoteCatalog.GetCategory(emote);
            break;
        end
    end
    if (category == nil) then
        return;
    end

    if EmoteList_SearchField then
        EmoteList_SearchField:SetText("");
    end
    searchQuery = "";
    collapsed[category.id] = nil;
    EmoteList_HighlightEmoteId = emoteId;

    -- One row above it, so that a header right before the emote is visible as well.
    offset = math.max(0, EmoteCatalog.FindRow(EmoteCatalog.BuildRows(emotes, "", collapsed), emoteId) - 2);

    EmoteList_Update();
    if (not EmoteList:IsVisible()) then
        ShowUIPanel(EmoteList);
    end
end

local function CreateHeaders()
    local template = GameUITheme and GameUITheme.Wayfinder and WayfinderQuestLogCategory or CraftingCategoryButton;
    for _, category in ipairs(EmoteCatalog.CATEGORIES) do
        local id = category.id;
        local header = template:Clone();
        header:SetSize(HEADER_WIDTH, EmoteCatalog.HEADER_HEIGHT);
        header:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, HEADER_LEFT);
        header:SetClickedHandler(function()
            ToggleCategory(id);
        end);
        EmoteListBackground:AddChild(header);
        headers[id] = header;
    end
end

function EmoteList_OnLoad(self)
    -- Rebuild the list whenever the known emote set changes (login sync, new unlock).
    self:RegisterEvent("EMOTES_CHANGED", EmoteList_Reload);
    self:RegisterEvent("PLAYER_ENTER_WORLD", EmoteList_Reload);
    self:RegisterEvent("PLAYER_CHANGED_SHARD", EmoteList_Reload);

    CreateHeaders();
    for i = 1, BUTTON_COUNT do
        local button = GetButton(i);
        button.userData = i;
        button:SetClickedHandler(EmoteButton_OnClick);
        button:SetOnEnterHandler(EmoteButton_OnEnter);
        button:SetOnLeaveHandler(EmoteButton_OnLeave);
        button:SetOnDragHandler(EmoteButton_OnDrag);
    end

    EmoteListScrollBar:SetMinimum(0);
    EmoteListScrollBar:SetMaximum(0);
    EmoteListScrollBar:SetStep(1);
    EmoteListScrollBar:SetOnValueChangedHandler(function(_, value)
        local row = math.floor(value + 0.5);
        if not updatingScroll and row ~= offset then
            offset = row;
            EmoteList_Update();
        end
    end);
    -- The wheel is handed up from whatever is under the mouse.
    QuestScroll_AttachMouseWheel(EmoteListBackground, EmoteListScrollBar, 1);

    EmoteListTitleBar:GetChild(0):SetClickedHandler(EmoteList_Toggle);

    EmoteListPaper:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, LIST_TOP);
    EmoteListPaperBorder:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, LIST_TOP - 8);
    EmoteListScrollBar:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, LIST_TOP + 12);
    EmoteListScrollBar:SetHeight(LIST_BOTTOM - LIST_TOP - 24);
    EmoteList_Update();

    AddMenuBarButton("Interface/GameUI/Alestia/MenuIcons/Emotes.htex", EmoteList_Toggle, "MENUBAR_TOOLTIP_EMOTES");
end
