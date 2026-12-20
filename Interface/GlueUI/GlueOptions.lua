-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- The GlueUI side of the shared options dialog and combo box popup (Interface/SharedUI): where they
-- sit (GlueOptionsLayer), which categories the Glue screens offer, and how the dialog opens, closes,
-- shows its tooltips and reports back. The GameUI counterpart is GameUI/OptionsHost.lua.

local TOOLTIP_GAP = 24;				-- between the dialog and the tooltip
local TOOLTIP_PADDING = 36;			-- above and below the tooltip text
local TOOLTIP_INSET = 40;			-- left and right of it
local TOOLTIP_LINE_GAP = 6;
local KEY_ESCAPE = 0x1B;
local TOOLTIP_MARGIN = 16;			-- kept free at the screen edges
local DIALOG_RISE = 36;				-- the dialog rises this far into place when it opens

-- No character is in the world yet: gameplay settings and key bindings stay with the GameUI.
OptionsHost.categories = { "Graphics", "Sound", "Interface" };

-- Opens the options dialog. Called by the Settings link of every GlueSystemButtons frame.
function GlueOptions_Show()
	OptionsHost.Show(OptionsFrame);
end

-- True while the dialog is up: the screens behind it then leave the keyboard alone.
function GlueOptions_IsOpen()
	return GlueOptionsLayer:IsVisible();
end

OptionsHost.Show = function(frame)
	if GlueOptionsLayer:IsVisible() then
		return;
	end

	-- A login field that still held the keyboard would log in on Enter behind the dialog.
	AccountLogin_ReleaseFields();

	GlueOptionsLayer:Show();
	GlueOptionsDim:SetOpacity(0);
	GlueMotion.Fade(GlueOptionsDim, 1, 0.25);

	frame:Show();
	GlueMotion.Enter(frame, AnchorPoint.V_CENTER, AnchorPoint.V_CENTER, nil, 0, DIALOG_RISE, 0, 0.4);
end

OptionsHost.Hide = function(frame)
	frame:Hide();
	GlueOptionsTooltip:Hide();
	GlueOptionsLayer:Hide();

	if AccountLogin:IsVisible() then
		AccountLogin_FocusFields();
	end
end

OptionsHost.ShowRestartNotice = function()
	GlueDialog_Show("RESTART_REQUIRED");
end

-- Shows the description of a setting right of the dialog, level with the hovered row: one wrapped
-- text frame per line, each in its own colour.
OptionsHost.ShowTooltip = function(row, lines)
	GlueOptionsTooltip:RemoveAllChildren();

	local height = TOOLTIP_PADDING;
	for _, line in ipairs(lines) do
		local frame = GlueOptionsTooltipLine:Clone();
		frame:SetProperty("TextColor", line.color);
		frame:SetText(line.text);
		GlueOptionsTooltip:AddChild(frame);
		frame:ClearAnchors();
		frame:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, TOOLTIP_INSET);
		frame:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -TOOLTIP_INSET);
		frame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, height);

		local textHeight = frame:GetTextHeight();
		frame:SetHeight(textHeight);
		height = height + textHeight + TOOLTIP_LINE_GAP;
	end
	height = height - TOOLTIP_LINE_GAP + TOOLTIP_PADDING;
	GlueOptionsTooltip:SetHeight(height);

	-- GetRect and GetHeight report screen pixels; anchor offsets are UI units.
	local scale = GetUIScale();
	local screenHeight = GlueOptionsLayer:GetHeight() / scale.y;
	local top = row:GetRect().top / scale.y;
	top = math.max(TOOLTIP_MARGIN, math.min(top, screenHeight - height - TOOLTIP_MARGIN));

	GlueOptionsTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, OptionsFrame:GetRect().right / scale.x + TOOLTIP_GAP);
	GlueOptionsTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, top);
	GlueOptionsTooltip:Show();
end

OptionsHost.HideTooltip = function()
	GlueOptionsTooltip:Hide();
end

-- A changed setting that needs a restart (the language): say so once the dialog has closed.
GlueDialogs["RESTART_REQUIRED"] = {
	text = "OPTIONS_RESTART_REQUIRED",
	button1 = "OKAY",
	button2 = nil,
	OnAccept = function()
	end,
	OnCancel = function()
	end
};

-- The combo boxes of the dialog are sized for the GameUI's body text, which is smaller than the Glue
-- one: their values and popup entries get a font that fits. The entries are ivory here, not the
-- GameUI's yellow. Set on the templates, before the dialog clones its first row from them.
OptionsComboRowTemplate:GetChild(1):SetProperty("Font", "GlueOptionsValueFont");
ComboBoxItemTemplate:SetProperty("Font", "GlueOptionsValueFont");
ComboBoxItemTemplate:SetProperty("TextColor", "FFE6DAC2");

-- The same goes for the two places whose text has to fit a fixed width in every language: the
-- category buttons and the button of the hardware row.
OptionsCatButtonTemplate:SetProperty("Font", "SmallLabelFont");
OptionsHardwareRowButton:SetProperty("Font", "GlueOptionsValueFont");

-- The Glue display face (Cinzel) has no Cyrillic letters, and the options are the one part of the
-- Glue UI that is translated to Russian: there the title, the section headers and the footer
-- buttons use the body face, or they would stay blank.
if GetCVar("locale") == "ruRU" then
	OptionsTitleBar:SetProperty("Font", "DefaultHeader");
	OptionsHeaderRowTemplate:GetChild(0):SetProperty("Font", "DefaultHeader");
	OptionsDefaultsButton:SetProperty("Font", "SmallLabelFont");
	OptionsOkayButton:SetProperty("Font", "DefaultSmall");
	OptionsCancelButton:SetProperty("Font", "DefaultSmall");
end

-- Escape closes the dialog like Cancel does.
GlueOptionsLayer:RegisterEvent("GLUE_KEY_DOWN", function(frame, key, isRepeat)
	if key == KEY_ESCAPE and not isRepeat and GlueOptionsLayer:IsVisible() and not GlueDialog:IsVisible() then
		OptionsFrame_Cancel();
	end
end);

-- Both shared frames come without a parent. Adding the dialog runs its OnLoad, which reads
-- OptionsHost, so this comes last. ComboBox::Open brings the popup to the front whenever it opens.
GlueOptionsLayer:AddChild(OptionsFrame);
GlueOptionsLayer:AddChild(ComboBoxDropdownFrame);
