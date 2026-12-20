-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Behaviour of the control templates in GlueTemplates.xml. Loaded with the templates, before any
-- screen: a frame inheriting a template runs the template's OnLoad the moment it is created, so
-- these functions have to exist by then.

-- Fits a link button to its caption.
function GlueLink_Fit(button)
	button:SetWidth(button:GetTextWidth() + 48);
end

-- Sets up a GlueSystemButtons frame (GlueTemplates.xml): Settings and Quit, lined up from the right
-- edge. The frame shrinks to the two links, so it never covers more of the screen than they do.
local SYSTEM_BUTTON_GAP = 24;

function GlueSystemButtons_OnLoad(this)
	local settings = this:GetChild(0);
	local quit = this:GetChild(1);
	GlueLink_Fit(settings);
	GlueLink_Fit(quit);

	local quitWidth = quit:GetTextWidth() + 48;
	local settingsWidth = settings:GetTextWidth() + 48;
	settings:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -(quitWidth + SYSTEM_BUTTON_GAP));
	this:SetWidth(settingsWidth + SYSTEM_BUTTON_GAP + quitWidth);

	settings:SetClickedHandler(function() GlueOptions_Show(); end);
	quit:SetClickedHandler(function() RunConsoleCommand("quit"); end);
end
