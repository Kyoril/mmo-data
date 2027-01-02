-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- The GameUI side of the shared options dialog and combo box popup (Interface/SharedUI): where they
-- sit in the frame tree, and how the dialog opens, closes, shows its tooltips and reports back.
-- The GlueUI counterpart is GlueUI/GlueOptions.lua.

local TOOLTIP_WIDTH = 760;

-- Settings the UI has to apply itself, by cvar: the engine only watches its own console variables.
local APPLY_CVAR = {
	ShowActionBar2 = function() ActionBar_UpdateSecondBarVisibility(); end,
	ActionBarShowCost = function() ActionBar_UpdateButtons(); end,
	PerformanceDisplay = function() PerformanceDisplay_UpdateSettings(); end,
	PerformanceShowFps = function() PerformanceDisplay_UpdateSettings(); end,
	PerformanceShowLatency = function() PerformanceDisplay_UpdateSettings(); end,
	PerformanceShowTraffic = function() PerformanceDisplay_UpdateSettings(); end,
};

OptionsHost.Show = function(frame)
	ShowUIPanel(frame);
end

OptionsHost.Hide = function(frame)
	HideUIPanel(frame);
end

OptionsHost.ShowRestartNotice = function()
	StaticDialog_Show("RESTART_REQUIRED");
end

OptionsHost.OnOptionChanged = function(opt)
	local apply = opt.cvar and APPLY_CVAR[opt.cvar];
	if apply then
		apply();
	end
end

-- Both are stored with the account, not in a cvar.
OptionsHost.values = {
	TutorialEnabled = {
		get = function() return IsTutorialEnabled() and "1" or "0"; end,
		set = function(value) SetTutorialEnabled(value == "1"); end,
		isAvailable = function() return IsTutorialStateKnown(); end,
	},
	-- The server puts the loot there. Without a realm bag slot there is nothing to choose.
	LootToRealmBags = {
		get = function() return IsLootToRealmBags() and "1" or "0"; end,
		set = function(value) SetLootToRealmBags(value == "1"); end,
		isAvailable = function() return GetNumRealmBagSlots() > 0; end,
	},
};

OptionsHost.actions = {
	TutorialReset = {
		run = function()
			StaticDialog_Show("RESET_TUTORIAL");
			-- The options dialog was added after it and would cover it.
			StaticDialog:BringToFront();
		end,
		isAvailable = function() return IsTutorialStateKnown(); end,
	},
};

-- Places the tooltip right of the options window, level with the hovered row: the rows span the
-- whole window, so anchoring to the row itself would cover the settings.
local function AnchorOptionTooltip(row)
	GameTooltip_AnchorToFrame(OptionsFrame, "RIGHT");

	local scale = GetUIScale();
	local parent = GameTooltip:GetParent();
	local parentHeight = parent:GetHeight() / scale.y;
	local top = row:GetRect().top / scale.y;
	local maxTop = parentHeight - GameTooltip:GetHeight() - 8;
	if top > maxTop then top = maxTop; end
	if top < 8 then top = 8; end

	GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, parent, top);
end

OptionsHost.ShowTooltip = function(row, lines)
	GameTooltip_Clear();
	GameTooltip:SetWidth(TOOLTIP_WIDTH);

	for _, line in ipairs(lines) do
		GameTooltip_AddLine(line.text, TOOLTIP_LINE_LEFT, line.color);
	end

	AnchorOptionTooltip(row);
	GameTooltip:Show();
end

OptionsHost.HideTooltip = function()
	GameTooltip:Hide();
end

-- Both shared frames come without a parent. Adding the dialog runs its OnLoad, which reads
-- OptionsHost, so this comes last. ComboBox::Open brings the popup to the front whenever it opens.
GameParent:AddChild(ComboBoxDropdownFrame);
GameParent:AddChild(OptionsFrame);
