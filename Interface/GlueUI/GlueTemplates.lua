-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Behaviour of the control templates in GlueTemplates.xml. Loaded with the templates, before any
-- screen: a frame inheriting a template runs the template's OnLoad the moment it is created, so
-- these functions have to exist by then.

-- Fits a link button to its caption. Returns the new width.
function GlueLink_Fit(button)
	local width = button:GetTextWidth() + 48;
	button:SetWidth(width);
	return width;
end
