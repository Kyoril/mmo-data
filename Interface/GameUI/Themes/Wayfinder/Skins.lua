-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Gives the shared appearance prototypes (Theme...Visual) Wayfinder's flat look. This runs before
-- GameTemplates.xml, so every window that inherits a prototype, including new ones, follows the theme
-- without an entry in Layout.lua.
local function Replace(skin, names)
	for name in names:gmatch("%S+") do
		(skin or _G["Wayfinder" .. name .. "Skin"]):CopyVisuals(_G["Theme" .. name .. "Visual"]);
	end
end

Replace(WayfinderPanel, [[
	DialogBorderFrame BugReportFrame CraftingFrame InventoryFrame LootFrame GameMenu DamageMeterFrame
	ComboBoxDropdownFrame LootRollItemTemplate
]]);

Replace(WayfinderInsetWell, [[
	CharacterAttributesPage CharacterModelFrameBorder CraftingOverview CraftingList CraftingDetails
	CraftingReagentPanel CraftingSummaryPanel CraftingFilterPanel EmoteListPaper FriendListFrame
	GuildInfoFrame MailListFrame MailDetailFrame OptionsCategoryPanel OptionsContentPanel
	OptionsKeyWarningFrame QuestLogQuestList TrainerSpellList VendorCardTemplate
]]);

-- Footers and second frames around something that already has one.
Replace(WayfinderEmpty, [[
	BankBuySlotPanel CraftingActionPanel EmoteListPaperBorder FriendActionButtonsFrame GameMenuBorder
	GameMenuButtons LootButtonBorderTemplate PlayerMoney TradeSlotBorderTemplate VendorStockSurface
]]);

Replace(WayfinderTitle, "TitleBar CharacterWindowTitle GameMenuTitleBar");
Replace(WayfinderRule, "OptionsSeparator CharacterWindowTitleDivider LootMethodDividerTemplate");
Replace(WayfinderBookIcon, "EmoteListButtonTemplate");
Replace(WayfinderMenuRow, "ContextMenuButtonTemplate");
Replace(WayfinderTooltip, "GameTooltip");

Replace(WayfinderSelectedTab, [[
	CharacterWindowTabButtonTemplate MailFrameTabButtonTemplate OptionsCatButtonTemplate
	SpellBookTabButtonTemplate TalentFrameTabButtonTemplate
]]);

Replace(WayfinderButton, [[
	DamageMeterSmallButtonTemplate FriendInviteGroupButton
	KeyBindSlot1Button LootRollChoiceButtonTemplate MailActionButtonTemplate
]]);

-- Controls with their own layout of icon, caption or progress, see Skins.xml.
Replace(nil, [[
	AuraBarButtonTemplate BugReportIconTemplate CharacterAttributeButtonTemplate
	CharacterClassButtonTemplate ClassRowExperience
	ComboBoxItemTemplate CraftingBar CraftingButton CraftingCategoryButton CraftingProfessionCard
	CraftingReagentIconTemplate CraftingRecipeButton DamageMeterRowTemplate GameTextField GlueButton
	IconButton InventoryBuyBagSlot InventoryHint InventorySectionTitle LootButtonTemplate LootComboBoxTemplate LootMethodDetailIcon
	LootMethodRowTemplate MailListRowTemplate NameplateCastBarTemplate NameplateHealthBarTemplate
	NameplateHighlightTemplate OptionsCheckboxTemplate
	OptionsComboBoxWidget OptionsSliderTemplate PlayerCastBar QuestRewardSlotTemplate Rank
	RoundIconButton TalentFrameCanvasViewport TalentFrameHubTemplate TalentFramePointsCounter
	TalentFrameTalentTemplate ThumbButtonTemplate TradeOtherMoneyRow
	TrainerFilterTemplate TrainerIconTemplate TrainerRowTemplate TutorialOutline VendorItemIconTemplate
]]);
