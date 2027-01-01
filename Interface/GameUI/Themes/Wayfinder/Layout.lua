-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
local A = AnchorPoint;
local slotSize = 112;
local slotStride = 120;
local claspWidth = 128;
local bankWidth = 5 * slotStride + slotSize;
local barWidth = 2 * bankWidth + claspWidth;
local menuGlyphs = {
	["Character.htex"] = "Character",
	["Repertoire.htex"] = "Book",
	["Professions.htex"] = "Craft",
	["Emotes.htex"] = "Emotes",
	["Inventory.htex"] = "Bag",
	["Quests.htex"] = "Quests",
	["Talents.htex"] = "Talents",
	["Menu.htex"] = "Settings",
	["BugReport.htex"] = "Report",
};

function Wayfinder_Art(name)
	return "Interface/GameUI/Themes/Wayfinder/Textures/" .. name .. ".htex";
end

function Wayfinder_MenuIcon(icon)
	local glyph = menuGlyphs[icon:match("[^/]+$")];
	return glyph and Wayfinder_Art("Glyph" .. glyph) or icon;
end

local function Span(frame, parent, inset)
	frame:SetAnchor(A.LEFT, A.LEFT, parent, inset);
	frame:SetAnchor(A.RIGHT, A.RIGHT, parent, -inset);
end

local function Center(frame, parent, width, height)
	frame:ClearAnchors();
	frame:SetSize(width, height);
	frame:SetAnchor(A.H_CENTER, A.H_CENTER, parent, 0);
end

local function LayoutSlots(bar, firstId)
	bar:SetSize(barWidth, slotSize);
	for i = 0, 11 do
		local x = i < 6 and i * slotStride or bankWidth + claspWidth + (i - 6) * slotStride;
		local button = _G["ActionButton" .. (firstId + i)];
		button:SetAnchor(A.LEFT, A.LEFT, bar, x);
		WayfinderActionSlot:CopyVisuals(button);
		local shortcut = button:GetChild(1);
		WayfinderShortcut:CopyVisuals(shortcut);
		shortcut:ClearAnchor(A.TOP);
		shortcut:SetAnchor(A.BOTTOM, A.BOTTOM, button, -3);
	end
end

local function ApplyTitle(title)
	WayfinderTitle:CopyVisuals(title);
	for i = 0, title:GetChildCount() - 1 do
		local child = title:GetChild(i);
		local name = child:GetName();
		if name:match("TitleTrim$") or name:match("TitleDivider$") then
			child:Hide();
		end
	end
	local close = title:GetChild(0);
	if close and close:GetProperty("Icon") == "Interface/Icons/fg4_iconsGold_close_result.htex" then
		WayfinderUtility:CopyVisuals(close);
		close:SetProperty("Icon", Wayfinder_Art("GlyphClose"));
	end
	Wayfinder_AddTitleRule(title, title, 0, -2);
end

function Wayfinder_UpdateActionBarLayout(bar)
	bar:SetAnchor(A.BOTTOM, A.TOP, ActionBar, -12);
	local topBar = bar:IsVisible() and bar or ActionBar;
	-- The vigor bar (Dash, Glider) sits on top of the action bars while shown; the rest stacks above it.
	if VigorBar then
		VigorBar:SetAnchor(A.BOTTOM, A.TOP, topBar, -12);
		if VigorBar:IsVisible() then
			topBar = VigorBar;
		end
	end
	if PetActionBar then
		PetActionBar:SetAnchor(A.BOTTOM, A.TOP, topBar, -16);
	end
	if PlayerCastBar then
		-- Centred like the pet bar's right half, so it goes above that bar while a pet is out.
		local petBarShown = PetActionBar and PetActionBar:IsVisible();
		PlayerCastBar:SetAnchor(A.BOTTOM, A.TOP, petBarShown and PetActionBar or topBar, -16);
	end
end

local targetNameHeight = 46;
local targetHealthHeight = 31;
local targetPowerHeight = 24;
local targetCastHeight = 24;
local targetBarGap = 4;

-- How far the lower corners of a WayfinderMeter lie inside its pointed ends. The bars hanging
-- below a meter (WayfinderTailMeter) start there and carry the diagonal on at 45 degrees, so each
-- one is inset by this plus the height and gaps above it.
local meterCornerInset = 14;

-- Hangs a tail bar below a meter: inset so that its ends meet the diagonal coming from above.
-- leftInset is where the meter starts inside parent (it ends at parent's right edge); drop is the
-- distance from the meter's bottom edge to the bar's top edge.
local function HangBelow(bar, parent, leftInset, drop)
	bar:SetAnchor(A.LEFT, A.LEFT, parent, leftInset + meterCornerInset + drop);
	bar:SetAnchor(A.RIGHT, A.RIGHT, parent, -(meterCornerInset + drop));
end

-- Stacks the target's bars below its name and sizes the frame to them, so that the debuff row
-- below the frame follows. Called by TargetFrame.lua when the resource or cast bar appears or goes.
function Wayfinder_LayoutTargetFrame(hasPower, casting)
	local healthBottom = targetNameHeight + 2 + targetHealthHeight;
	local y = healthBottom;
	if hasPower then
		TargetManaBar:SetAnchor(A.TOP, A.TOP, TargetFrame, y + targetBarGap);
		HangBelow(TargetManaBar, TargetFrame, 0, y + targetBarGap - healthBottom);
		y = y + targetBarGap + targetPowerHeight;
	end
	if casting then
		TargetCastBar:SetAnchor(A.TOP, A.TOP, TargetFrame, y + targetBarGap);
		HangBelow(TargetCastBar, TargetFrame, 0, y + targetBarGap - healthBottom);
		y = y + targetBarGap + targetCastHeight;
	end
	TargetFrame:SetHeight(y);
end

local function SetupTargetFrame()
	WayfinderEmpty:CopyVisuals(TargetFrame);
	Center(TargetFrame, GameParent, 598, 108);
	TargetFrame:SetAnchor(A.TOP, A.TOP, GameParent, 38);
	TargetPortrait:Hide();
	TargetName:ClearAnchors();
	Span(TargetName, TargetFrame, 0);
	TargetName:SetAnchor(A.TOP, A.TOP, TargetFrame, 0);
	TargetName:SetHeight(targetNameHeight);
	TargetName:SetProperty("HorzAlign", "CENTER");

	local heights = { targetHealthHeight, targetPowerHeight, targetCastHeight };
	for i, rail in ipairs({ TargetHealthBar, TargetManaBar, TargetCastBar }) do
		rail:ClearAnchors();
		Span(rail, TargetFrame, 0);
		rail:SetHeight(heights[i]);
		rail:SetProperty("ProgressInset", i == 1 and "4" or "3");
		rail:SetProperty("FillMaterialTint", "FFFFFFFF");
	end
	TargetHealthBar:SetAnchor(A.TOP, A.TOP, TargetFrame, targetNameHeight + 2);
	WayfinderMeter:CopyVisuals(TargetHealthBar);
	for _, rail in ipairs({ TargetManaBar, TargetCastBar }) do
		WayfinderTailLabelMeter:CopyVisuals(rail);
		rail:SetProperty("Font", "WayfinderXPFont");
	end
	Wayfinder_LayoutTargetFrame(true, false);
end

local targetOfTargetBarInset = 52;

-- Keeps the target's target 24 units away from the target frame, whose level diamond or elite crest
-- sticks out to the left of it. Called by TargetOfTargetFrame.lua when the one replaces the other.
function Wayfinder_LayoutTargetOfTargetFrame(targetIsElite)
	TargetOfTargetFrame:SetAnchor(A.RIGHT, A.LEFT, targetIsElite and TargetEliteLevelBadge or TargetLevelBadge, -24);
end

-- As the target frame, at half its width: the name and the health bar are level with the target's.
local function SetupTargetOfTargetFrame()
	WayfinderEmpty:CopyVisuals(TargetOfTargetFrame);
	TargetOfTargetFrame:SetHeight(targetNameHeight + 2 + targetHealthHeight);

	TargetOfTargetName:SetAnchor(A.LEFT, A.LEFT, TargetOfTargetFrame, targetOfTargetBarInset);
	TargetOfTargetName:SetAnchor(A.RIGHT, A.RIGHT, TargetOfTargetFrame, 0);
	TargetOfTargetName:SetAnchor(A.TOP, A.TOP, TargetOfTargetFrame, 0);
	TargetOfTargetName:SetHeight(targetNameHeight);
	TargetOfTargetName:SetProperty("HorzAlign", "CENTER");

	TargetOfTargetHealthBar:SetAnchor(A.LEFT, A.LEFT, TargetOfTargetFrame, targetOfTargetBarInset);
	TargetOfTargetHealthBar:SetAnchor(A.RIGHT, A.RIGHT, TargetOfTargetFrame, 0);
	TargetOfTargetHealthBar:SetAnchor(A.TOP, A.TOP, TargetOfTargetFrame, targetNameHeight + 2);
	TargetOfTargetHealthBar:SetHeight(targetHealthHeight);
	TargetOfTargetHealthBar:SetProperty("ProgressInset", "4");
	WayfinderMeter:CopyVisuals(TargetOfTargetHealthBar);

	TargetLevelBadge:CopyVisuals(TargetOfTargetLevel);
	TargetOfTargetLevel:ClearAnchors();
	TargetOfTargetLevel:SetSize(64, 64);
	TargetOfTargetLevel:SetAnchor(A.LEFT, A.LEFT, TargetOfTargetFrame, 0);
	TargetOfTargetLevel:SetAnchor(A.V_CENTER, A.V_CENTER, TargetOfTargetHealthBar, 0);
	Wayfinder_LayoutTargetOfTargetFrame(false);
end

local petFrameWidth = 440;
local petBarInset = 40;

local function SetupPetFrame()
	WayfinderEmpty:CopyVisuals(PetFrame);
	PetFrame:SetSize(petFrameWidth, 92);
	PetPortrait:Hide();

	PetName:ClearAnchors();
	PetName:SetAnchor(A.LEFT, A.LEFT, PetFrame, petBarInset + 14);
	PetName:SetAnchor(A.RIGHT, A.RIGHT, PetFrame, 0);
	PetName:SetAnchor(A.TOP, A.TOP, PetFrame, 0);
	PetName:SetHeight(38);
	PetName:SetProperty("TextColor", "FFF3EAD8");

	local tops = { 40, 72, 82 };
	local heights = { 30, 8, 8 };
	for i, rail in ipairs({ PetHealthBar, PetManaBar, PetExperienceBar }) do
		rail:ClearAnchors();
		rail:SetAnchor(A.LEFT, A.LEFT, PetFrame, petBarInset);
		rail:SetAnchor(A.RIGHT, A.RIGHT, PetFrame, 0);
		rail:SetAnchor(A.TOP, A.TOP, PetFrame, tops[i]);
		rail:SetHeight(heights[i]);
		rail:SetProperty("ProgressInset", i == 1 and "4" or "2");
		rail:SetProperty("FillMaterialTint", "FFFFFFFF");
	end
	WayfinderMeter:CopyVisuals(PetHealthBar);
	PetHealthBar:SetProperty("Font", "WayfinderXPFont");
	PetHealthBar:SetProperty("ProgressColor", "FF76BC93");
	WayfinderTailMeter:CopyVisuals(PetManaBar);
	WayfinderTailMeter:CopyVisuals(PetExperienceBar);
	HangBelow(PetManaBar, PetFrame, petBarInset, tops[2] - tops[1] - heights[1]);
	HangBelow(PetExperienceBar, PetFrame, petBarInset, tops[3] - tops[1] - heights[1]);
	PetExperienceBar:SetProperty("ProgressColor", "FFB48AE0");

	TargetLevelBadge:CopyVisuals(PetLevelBadge);
	PetLevelBadge:Show();
end

local partyNameHeight = 38;
local partyHealthHeight = 28;
local partyPowerHeight = 8;

local function SetupPartyFrame()
	WayfinderEmpty:CopyVisuals(PartyFrame);
	PartyFrame:SetWidth(340);
	for i = 1, 4 do
		local member = _G["PartyMember" .. i];
		member:SetHeight(GameUITheme.PartyMemberHeight);

		local name, health, power, leader = member:GetChild(0), member:GetChild(1), member:GetChild(2), member:GetChild(3);
		name:SetHeight(partyNameHeight);
		name:SetProperty("TextColor", "FFF3EAD8");
		name:SetProperty("Font", "CombatHudNameFont");
		leader:SetSize(26, 26);
		leader:SetAnchor(A.TOP, A.TOP, member, 2);

		health:SetHeight(partyHealthHeight);
		health:SetProperty("ProgressInset", "4");
		health:SetProperty("ProgressColor", "FF76BC93");
		health:SetProperty("FillMaterialTint", "FFFFFFFF");
		health:SetProperty("Font", "WayfinderXPFont");
		WayfinderMeter:CopyVisuals(health);

		power:SetHeight(partyPowerHeight);
		power:SetAnchor(A.TOP, A.BOTTOM, health, 2);
		HangBelow(power, member, 0, 2);
		power:SetProperty("ProgressInset", "2");
		power:SetProperty("FillMaterialTint", "FFFFFFFF");
		WayfinderTailMeter:CopyVisuals(power);
	end
end

function Wayfinder_UpdateMinimapLayout()
	local expanded = MinimapContent:IsVisible();
	MinimapTitleBar:SetAnchor(A.TOP, A.TOP, Minimap, expanded and 432 or 0);
	Minimap:SetHeight(expanded and 490 or 50);
	MinimapCloseButton:SetProperty("Icon", Wayfinder_Art(expanded and "GlyphMinus" or "GlyphPlus"));
end

local function SetupMinimap()
	Minimap:SetAnchor(A.TOP, A.TOP, GameParent, 28);
	Minimap:SetAnchor(A.RIGHT, A.RIGHT, GameParent, -20);
	MinimapContent:SetAnchor(A.TOP, A.TOP, Minimap, 0);

	WayfinderMinimapRing:CopyVisuals(MinimapBorder);
	WayfinderMinimapCaption:CopyVisuals(MinimapTitleBar);
	MinimapTitleBar:SetHeight(50);
	WayfinderUtility:CopyVisuals(MinimapCloseButton);
	MinimapCloseButton:SetSize(44, 50);

	WayfinderMinimapClock:CopyVisuals(MinimapTime);
	MinimapTime:SetAnchor(A.TOP, A.BOTTOM, MinimapContent, 2);
	MinimapTime:SetHeight(42);

	-- Match the centers of the sockets painted into MapRing.htex.
	local function MountControl(frame, x, y, size)
		WayfinderMinimapControl:CopyVisuals(frame);
		frame:ClearAnchors();
		frame:SetSize(size, size);
		frame:SetAnchor(A.LEFT, A.LEFT, MinimapContent, x - size / 2);
		frame:SetAnchor(A.TOP, A.TOP, MinimapContent, y - size / 2);
	end

	MountControl(MinimapDayNight, 324, 61, 58);
	MinimapDayNight:SetProperty("Clickable", "false");
	MinimapDayNight:SetProperty("MousePassThrough", "true");
	MountControl(MinimapZoomIn, 334, 304, 48);
	MountControl(MinimapZoomOut, 278, 351, 48);
	Wayfinder_UpdateMinimapLayout();
end

local function SetupQuestTracker()
	QuestTrackerFrame:SetWidth(600);
	QuestTrackerHeading:SetProperty("TextColor", "FFE4C38A");
	QuestTrackerHeading:SetProperty("Font", "WayfinderTrackerHeadingFont");
	QuestTrackerHeadingRule:SetHeight(3);
	WayfinderTrackerRule:CopyVisuals(QuestTrackerHeadingRule);
	GameUITheme.QuestTracker.icons = {
		active = Wayfinder_Art("GlyphQuest"),
		completed = Wayfinder_Art("GlyphQuestDone"),
		failed = Wayfinder_Art("GlyphQuestFailed"),
		expand = Wayfinder_Art("GlyphPlus"),
		collapse = Wayfinder_Art("GlyphMinus"),
	};
end

local function SetupGuild()
	WayfinderPanel:CopyVisuals(GuildFrame);
	WayfinderEmpty:CopyVisuals(GuildActionButtonsFrame);
	for _, well in ipairs({ GuildInfoFrame, GuildRosterFrame, GuildDetailsPanel }) do
		WayfinderInsetWell:CopyVisuals(well);
	end
	for _, button in ipairs({
		GuildEditMOTDButton, GuildInviteButton, GuildWhisperButton, GuildGroupButton,
		UserPromoteButton, UserDemoteButton, UserKickButton,
	}) do
		WayfinderButton:CopyVisuals(button);
	end
	local columnLeft = { 28, 268, 362, 632 };
	for i, heading in ipairs({ GuildHeaderName, GuildHeaderLevel, GuildHeaderRank, GuildHeaderStatus }) do
		WayfinderMenuRow:CopyVisuals(heading);
		heading:SetProperty("Font", "SmallLabelFont");
		heading:SetWidth(heading:GetWidth() + 18);
		-- The Wayfinder menu caption has a left inset. Match it to the roster columns.
		heading:SetAnchor(A.LEFT, A.LEFT, GuildRosterFrame, columnLeft[i] - 18);
	end
	for i = 0, GuildRosterListContent:GetChildCount() - 1 do
		WayfinderFriendRow:CopyVisuals(GuildRosterListContent:GetChild(i));
	end
	GuildMOTDHeader:SetProperty("TextColor", "FFDFBF85");
	UserName:SetProperty("TextColor", "FFF1DFBE");
	local divider = WayfinderRule:Clone();
	GuildActionButtonsFrame:AddChild(divider);
	Span(divider, GuildActionButtonsFrame, 20);
	divider:SetAnchor(A.TOP, A.TOP, GuildActionButtonsFrame, 0);
	divider:SetHeight(2);
end

local function SetupQuestWindows()
	QuestLogFrame:SetWidth(1584);
	WayfinderEmpty:CopyVisuals(QuestLogFooter);
	WayfinderEmpty:CopyVisuals(QuestLogQuestList);
	WayfinderQuestLogReading:CopyVisuals(QuestLogQuestDetailsFrame);

	QuestLogQuestList:ClearAnchor(A.RIGHT);
	QuestLogQuestList:SetWidth(620);
	QuestLogQuestList:SetAnchor(A.TOP, A.BOTTOM, QuestLogFrame_SidePanelTitleBar, 12);
	QuestLogQuestList:SetAnchor(A.BOTTOM, A.TOP, QuestLogFooter, -8);
	QuestLogQuestDetailsFrame:SetAnchor(A.LEFT, A.RIGHT, QuestLogQuestList, 12);
	QuestLogQuestDetailsFrame:SetAnchor(A.TOP, A.TOP, QuestLogQuestList, 0);
	QuestLogQuestDetailsFrame:SetAnchor(A.BOTTOM, A.BOTTOM, QuestLogQuestList, 0);
	QuestLogQuestDetailObjectivesHeader:SetAnchor(A.TOP, A.BOTTOM, QuestLogQuestDetailDetails, 32);
	QuestLogObjectiveList:SetAnchor(A.TOP, A.BOTTOM, QuestLogQuestDetailObjectives, 16);
	QuestLogQuestDetailRewards:SetAnchor(A.TOP, A.BOTTOM, QuestLogObjectiveList, 32);

	local divider = WayfinderTrackerSpine:Clone();
	QuestLogFrame:AddChild(divider);
	divider:SetAnchor(A.LEFT, A.RIGHT, QuestLogQuestList, 4);
	divider:SetAnchor(A.TOP, A.TOP, QuestLogQuestList, 0);
	divider:SetAnchor(A.BOTTOM, A.BOTTOM, QuestLogQuestList, 0);
	divider:SetWidth(2);
	divider:Show();

	for _, page in ipairs({ QuestFrameDetailPanel, QuestFrameRequestItemsPanel, QuestFrameRewardsPanel }) do
		WayfinderQuestReading:CopyVisuals(page);
	end
	WayfinderEmpty:CopyVisuals(QuestFrameGreetingPanel);
	WayfinderInsetWell:CopyVisuals(ThemeNpcGreetingPanelTemplate);
	WayfinderInsetWell:CopyVisuals(ThemeNpcGreetingCardTemplate);
	WayfinderNpcChoice:CopyVisuals(ThemeNpcGreetingChoiceTemplate);
	for _, button in ipairs({ QuestLogAbandonButton, QuestDetailAcceptButton, QuestRewardCompleteButton }) do
		WayfinderButton:CopyVisuals(button);
	end
	if QuestLogReportButton then
		WayfinderButton:CopyVisuals(QuestLogReportButton);
	end
end

local function SetupSearchWindows()
	Wayfinder_CreateSearch(InventoryFrame, 104, 24, "WAYFINDER_ITEM_SEARCH", InventoryFrame_SetSearch);
	WayfinderEmpty:CopyVisuals(PlayerMoney);
	WayfinderButton:CopyVisuals(InventorySortButton);

	SpellBook:SetHeight(1344);
	Wayfinder_CreateSearch(SpellBookBackground, 103, 40, "WAYFINDER_SPELL_SEARCH", SpellBook_SetSearch);
	WayfinderInsetWell:CopyVisuals(SpellBookPaper);
	WayfinderEmpty:CopyVisuals(SpellBookPaperBorder);
	SpellBookPaper:SetAnchor(A.TOP, A.TOP, SpellBookBackground, 172);
	SpellBookButton01:SetAnchor(A.TOP, A.TOP, SpellBookBackground, 208);
	for i = 1, SPELLBOOK_MAX_TABS do
		WayfinderSelectedTab:CopyVisuals(_G["SpellBookTab" .. i]);
	end
	for i = 1, SPELLS_PER_PAGE do
		WayfinderBookIcon:CopyVisuals(_G[string.format("SpellBookButton%02d", i)]);
	end
	EmoteList_SearchField = Wayfinder_CreateSearch(EmoteListBackground, 24, 12, "EMOTELIST_SEARCH", EmoteList_SetSearch);
	WayfinderInsetWell:CopyVisuals(EmoteListPaper);
	WayfinderEmpty:CopyVisuals(EmoteListPaperBorder);
	WayfinderInsetWell:CopyVisuals(CharacterAttributesPage);
	WayfinderInsetWell:CopyVisuals(CharacterClassesPage);
	WayfinderInsetWell:CopyVisuals(CharacterModelFrameBorder);
	for _, tab in ipairs({ CharacterWindowTab1, CharacterWindowTab2 }) do
		WayfinderSelectedTab:CopyVisuals(tab);
	end
	for i, button in ipairs({ SpellBookPrevPageButton, SpellBookNextPageButton }) do
		WayfinderUtility:CopyVisuals(button);
		button:SetProperty("Icon", Wayfinder_Art(i == 1 and "GlyphChevronLeft" or "GlyphChevronRight"));
		button:SetSize(56, 62);
		button:SetAnchor(A.BOTTOM, A.BOTTOM, SpellBookBackground, -32);
	end
	SpellBookPageLabel:SetProperty("TextColor", "FFCCB58D");
end

-- Labels that get the bright classic gold from the shared XML, which Wayfinder replaces by its own.
local function SoftenGoldLabels(frame)
	if frame:GetProperty("TextColor") == "FFFFD100" then
		frame:SetProperty("TextColor", "FFE4C38A");
	end
	for i = 0, frame:GetChildCount() - 1 do
		SoftenGoldLabels(frame:GetChild(i));
	end
end

-- Windows that mostly get their look from Skins.lua and only need a detail changed.
local function SetupRemainingWindows()
	SoftenGoldLabels(GameParent);
	for _, template in ipairs({ TextSmall, ComboBoxItemTemplate }) do
		template:SetProperty("TextColor", "FFE4C38A");
	end
	WayfinderEmpty:CopyVisuals(VendorFooter);
	WayfinderEmpty:CopyVisuals(TrainerFooter);
	WayfinderButton:CopyVisuals(VendorBuybackTabButton);
	for i = 1, 11 do
		WayfinderPetActionSlot:CopyVisuals(_G["PetActionButton" .. i]);
	end
	WayfinderLevelXP:CopyVisuals(VigorBar);
	VigorBar:SetProperty("Font", "WayfinderXPFont");
	WayfinderLevelXP:CopyVisuals(BreathBar);
	BreathBar:SetProperty("Font", "WayfinderXPFont");
end

-- The one dialog all prompts share (invitations, destroying items, splitting stacks, ...).
local function SetupStaticDialog()
	WayfinderPanel:CopyVisuals(StaticDialog);
	StaticDialogLabel:SetProperty("TextColor", "FFF1DFBE");
	WayfinderSearchField:CopyVisuals(StaticDialogEditBox);
	StaticDialogEditBox:SetProperty("EnabledTextColor", "FFF0E5D1");
	StaticDialogEditBox:SetTextAreaOffset(Rect(20, 0, 20, 0));
	for _, button in ipairs({ StaticDialogButton1, StaticDialogButton2, StaticDialogButton3 }) do
		WayfinderButton:CopyVisuals(button);
	end
end

local function SetupSystemWindows()
	WayfinderPanel:CopyVisuals(GameMenu);
	WayfinderEmpty:CopyVisuals(GameMenuButtons);
	GameMenuBorder:Hide();
	WayfinderButton:CopyVisuals(GameMenuButtonTemplate);
	WayfinderInsetWell:CopyVisuals(OptionsCategoryPanel);
	WayfinderInsetWell:CopyVisuals(OptionsContentPanel);
	WayfinderSelectedTab:CopyVisuals(OptionsCatButtonTemplate);
	for _, button in ipairs({
		OptionsDefaultsButton, OptionsOkayButton, OptionsCancelButton,
		OptionsHardwareRowTemplate:GetChild(1),
	}) do
		WayfinderButton:CopyVisuals(button);
	end
end

local function SetupShortcutToggle()
	local toggle = ChatButton:Clone();
	WayfinderMinimapControl:CopyVisuals(toggle);
	GameMenuBar:AddChild(toggle);
	toggle:SetSize(54, 62);
	toggle:SetAnchor(A.RIGHT, A.RIGHT, GameMenuBar, -18);
	toggle:SetAnchor(A.BOTTOM, A.BOTTOM, GameMenuBar, -13);
	local function UpdateToggle()
		local expanded = MenuBarButtons:IsVisible();
		toggle:SetProperty("Icon", Wayfinder_Art(expanded and "GlyphChevronRight" or "GlyphChevronLeft"));
		toggle.userData = { tooltipKey = expanded and "WAYFINDER_SHORTCUTS_COLLAPSE" or "WAYFINDER_SHORTCUTS_EXPAND" };
	end
	toggle:SetClickedHandler(function()
		if MenuBarButtons:IsVisible() then MenuBarButtons:Hide(); else MenuBarButtons:Show(); end
		GameTooltip:Hide();
		UpdateToggle();
	end);
	toggle:SetOnEnterHandler(MenuBarButton_OnEnter);
	toggle:SetOnLeaveHandler(MenuBarButton_OnLeave);
	UpdateToggle();
end

function Wayfinder_ApplyLayout()
	local titleFonts = { AlestiaWindowTitleFont = true, CharacterTitleFont = true, InventoryTitleFont = true };
	for index = 0, GameParent:GetChildCount() - 1 do
		local window = GameParent:GetChild(index);
		for childIndex = 0, window:GetChildCount() - 1 do
			local child = window:GetChild(childIndex);
			if titleFonts[child:GetProperty("Font")] then
				ApplyTitle(child);
				break;
			end
		end
	end
	for _, name in ipairs({
		"FriendsFrame", "CharacterWindow", "QuestLogFrame", "QuestFrame", "SpellBook",
		"InventoryFrame", "EmoteList", "CraftingFrame", "BankFrame", "MailFrame",
		"VendorFrame", "TrainerFrame", "TradeFrame", "LootFrame", "LootMethodFrame",
		"TalentFrame", "OptionsFrame", "BugReportFrame",
	}) do
		local panel = _G[name];
		if panel then WayfinderPanel:CopyVisuals(panel); end
	end
	SetupGuild();
	SetupQuestWindows();
	SetupSearchWindows();
	SetupSystemWindows();
	SetupStaticDialog();
	SetupRemainingWindows();
	SetupMinimap();
	SetupQuestTracker();
	for _, tooltip in ipairs({ GameTooltip, ItemCompareTooltip }) do
		WayfinderTooltip:CopyVisuals(tooltip);
		tooltip:SetWidth(580);
	end
	TooltipMoneyText:SetProperty("TextColor", "FFB5A78B");
	ItemCompareTooltipMoneyText:SetProperty("TextColor", "FFB5A78B");

	WayfinderEmpty:CopyVisuals(GameMenuBar);
	WayfinderEmpty:CopyVisuals(MenuBarButtons);
	GameMenuBar:SetProperty("Clickable", "false");
	MenuBarButtons:SetProperty("Clickable", "false");
	GameMenuBar:SetAnchor(A.BOTTOM, A.BOTTOM, GameParent, -22);
	GameMenuBar:SetWidth(barWidth + 2 * GameUITheme.ActionBarLeftOffset);
	for _, ornament in ipairs({ ActionBackingLeft, ActionBackingRight, AlestiaOakLeft, AlestiaOakRight, ActionMenuDivider }) do
		ornament:Hide();
	end
	WayfinderUtility:CopyVisuals(GameMenuBarImageButton);
	GameMenuBarImageButton:SetSize(61, 65);
	local badge = GameMenuBarImageButton:GetChild(0);
	WayfinderBadge:CopyVisuals(badge);
	badge:SetSize(25, 25);
	badge:SetAnchor(A.TOP, A.TOP, nil, 0);
	badge:SetAnchor(A.RIGHT, A.RIGHT, nil, -1);
	SetupShortcutToggle();

	LayoutSlots(ActionBar, 1);
	LayoutSlots(ActionBar2, 13);

	local clasp = IconTemplate:Clone();
	clasp:SetProperty("Clickable", "false");
	clasp:SetProperty("MousePassThrough", "true");
	clasp:SetProperty("Icon", "Interface/GameUI/Themes/Wayfinder/Textures/Compass.htex");
	ActionBar:AddChild(clasp);
	Center(clasp, ActionBar, claspWidth, claspWidth);
	clasp:SetAnchor(A.TOP, A.TOP, ActionBar, -8);

	WayfinderEmpty:CopyVisuals(PlayerFrame);
	Center(PlayerFrame, GameParent, barWidth, 36);
	PlayerFrame:SetAnchor(A.BOTTOM, A.BOTTOM, GameMenuBar, -57);
	PlayerPortrait:Hide();
	PlayerName:Hide();

	for i, rail in ipairs({ PlayerHealthBar, PlayerManaBar }) do
		rail:ClearAnchors();
		rail:SetSize(bankWidth, 36);
		local edge = i == 1 and A.LEFT or A.RIGHT;
		rail:SetAnchor(edge, edge, PlayerFrame, 0);
		rail:SetAnchor(A.TOP, A.TOP, PlayerFrame, 0);
		WayfinderMeter:CopyVisuals(rail);
		rail:SetProperty("ProgressInset", "4");
	end
	PlayerHealthBar:SetProperty("ProgressColor", "FF76BC93");

	-- The page number of the main bar is a small plate in the rails' style, left of the health rail.
	WayfinderPageTab:CopyVisuals(ActionBarPageIndicator);
	ActionBarPageIndicator:ClearAnchors();
	ActionBarPageIndicator:SetSize(52, 36);
	ActionBarPageIndicator:SetAnchor(A.RIGHT, A.LEFT, PlayerHealthBar, -6);
	ActionBarPageIndicator:SetAnchor(A.TOP, A.TOP, PlayerHealthBar, 0);

	SetupTargetFrame();
	SetupTargetOfTargetFrame();
	SetupPetFrame();
	SetupPartyFrame();
	WayfinderLevelXP:CopyVisuals(PlayerExperienceBar);
	WayfinderClassXP:CopyVisuals(PlayerClassExperienceBar);
	PlayerExperienceBar:SetProperty("Font", "WayfinderXPFont");
	PlayerClassExperienceBar:SetProperty("Font", "WayfinderXPFont");
	WayfinderMeter:CopyVisuals(PlayerCastBar);
	PlayerCastBar:SetWidth(540);
	PlayerCastBar:SetHeight(40);
	PlayerCastBar:SetProperty("ProgressInset", "4");
	PlayerCastBar:SetProperty("ProgressColor", "FFD8B677");

	WayfinderChat_Setup();
	Wayfinder_UpdateActionBarLayout(ActionBar2);
end
