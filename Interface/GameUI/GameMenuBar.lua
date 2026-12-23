
MENUBAR_H_PADDING = 8.0
MENUBAR_V_PADDING = 4.0

local menuBarOffset = MENUBAR_H_PADDING + 0.0

-- Labeled experience bars sit above the action slots. At max character level,
-- the class bar occupies the lower position. Tooltips provide further details.
function GameMenuBar_UpdateExperienceBarLayout()
	local barHeight = (GameUITheme and GameUITheme.ExperienceBarHeight) or 44;
	local barSpacing = (GameUITheme and GameUITheme.ExperienceBarSpacing) or 4;
	local barStep = barHeight + barSpacing;
	local dockBottom = (GameUITheme and GameUITheme.ExperienceDockBottomOffset) or 8;
	local dockSide = (GameUITheme and GameUITheme.ExperienceDockSideOffset) or 56;
	local enclosed = GameUITheme and GameUITheme.EncloseExperienceBars;
	local baseHeight = (GameUITheme and GameUITheme.MenuBarBaseHeight) or 156;
	ExperienceDock:SetAnchor(AnchorPoint.BOTTOM, enclosed and AnchorPoint.BOTTOM or AnchorPoint.TOP, GameMenuBar, dockBottom);
	ExperienceDock:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, GameMenuBar, -dockSide);
	ExperienceDock:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, GameMenuBar, dockSide);
	PlayerExperienceBar:SetHeight(barHeight);
	PlayerClassExperienceBar:SetHeight(barHeight);
	local visibleBars = 0;
	if (PlayerExperienceBar:IsVisible()) then
		visibleBars = visibleBars + 1;
	end
	if (PlayerClassExperienceBar:IsVisible()) then
		visibleBars = visibleBars + 1;
	end
	GameMenuBar:SetHeight(baseHeight + (enclosed and visibleBars * barStep or 0));
	if GameUITheme then
		if ActionBar and GameUITheme.ActionBarBottomOffset then
			ActionBar:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, GameMenuBar, GameUITheme.ActionBarBottomOffset);
			ActionBar:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, GameMenuBar, GameUITheme.ActionBarLeftOffset or 16);
		end
		if MenuBarButtons and GameUITheme.MenuButtonsBottomOffset then
			MenuBarButtons:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, GameMenuBar, GameUITheme.MenuButtonsBottomOffset);
			MenuBarButtons:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, GameMenuBar, GameUITheme.MenuButtonsRightOffset or -16);
		end
	end
	ExperienceDock:SetHeight(visibleBars * barStep);
	if (visibleBars > 0) then
		ExperienceDock:Show();
	else
		ExperienceDock:Hide();
	end
	local ornamentHeight = 156;
	AlestiaOakLeft:SetHeight(ornamentHeight);
	AlestiaOakRight:SetHeight(ornamentHeight);
	AlestiaOakLeft:SetWidth(ornamentHeight / 2);
	AlestiaOakRight:SetWidth(ornamentHeight / 2);
	if (PlayerExperienceBar:IsVisible()) then
		PlayerClassExperienceBar:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, ExperienceDock, -barStep);
	else
		PlayerClassExperienceBar:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, ExperienceDock, 0);
	end

	-- The second action bar stacks on top of the experience bars. ActionBar.lua loads after this
	-- file, so the function may not exist yet during the menu bar's own OnLoad.
	if ActionBar_UpdateSecondBarLayout ~= nil then
		ActionBar_UpdateSecondBarLayout();
	end
end

function GameMenuBar_OnPlayerXpChanged(self)
	local xp = PlayerXp();
	local nextLevelXp = PlayerNextLevelXp();

	-- If next level xp <= 0, this means that we can't get any experience points at the moment
	-- So we also hide the XP bar to signal this to the player.
	if (nextLevelXp <= 0) then
		PlayerExperienceBar:Hide();
	else
		local percent = xp / nextLevelXp;

		PlayerExperienceBar:SetProgress(percent);
		PlayerExperienceBar:SetText(string.format(Localize("HUD_EXPERIENCE_FORMAT"), Localize("XPBAR_TOOLTIP_TITLE"), xp, nextLevelXp));
		PlayerExperienceBar:Show();
	end

	GameMenuBar_UpdateExperienceBarLayout();
end

function GameMenuBar_OnClassXpChanged(self)
	local player = GetUnit("player");
	if (player == nil) then
		PlayerClassExperienceBar:Hide();
		GameMenuBar_UpdateExperienceBarLayout();
		return;
	end

	local count = player:GetKnownClassCount();
	for i = 0, count - 1 do
		if (player:IsKnownClassActive(i)) then
			local classXp = player:GetKnownClassXp(i);
			local xpToNextLevel = player:GetKnownClassXpToNextLevel(i);

			-- A max rank class can no longer gain class experience, so hide the bar
			-- just like the character xp bar does at max level.
			if (xpToNextLevel > 0) then
				PlayerClassExperienceBar:SetProgress(math.min(1.0, classXp / xpToNextLevel));
				PlayerClassExperienceBar:SetText(string.format(Localize("HUD_EXPERIENCE_FORMAT"), Localize("CLASSXPBAR_TOOLTIP_TITLE"), classXp, xpToNextLevel));
				PlayerClassExperienceBar:Show();
			else
				PlayerClassExperienceBar:Hide();
			end

			GameMenuBar_UpdateExperienceBarLayout();
			return;
		end
	end

	PlayerClassExperienceBar:Hide();
	GameMenuBar_UpdateExperienceBarLayout();
end

-- Only one handler can be registered per event and frame, so both bars share
-- a single enter world handler.
function GameMenuBar_OnEnterWorld(self)
	GameMenuBar_OnPlayerXpChanged(self);
	GameMenuBar_OnClassXpChanged(self);
end

function PlayerExperienceBar_OnEnter(self)
	local player = GetUnit("player");
	if (player == nil) then
		return;
	end

	local xp = PlayerXp();
	local nextLevelXp = PlayerNextLevelXp();
	if (nextLevelXp <= 0) then
		return;
	end

	GameTooltip_Clear();
	GameTooltip:ClearAnchors();
	GameTooltip:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.TOP, self, -16);
	GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

	GameTooltip_AddLine(Localize("XPBAR_TOOLTIP_TITLE"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
	GameTooltip_AddLine(string.format(Localize("XPBAR_TOOLTIP_LEVEL"), player:GetLevel()), TOOLTIP_LINE_LEFT);
	GameTooltip_AddLine(string.format(Localize("XPBAR_TOOLTIP_XP"), xp, nextLevelXp, xp / nextLevelXp * 100.0), TOOLTIP_LINE_LEFT);
	GameTooltip_AddLine(Localize("XPBAR_TOOLTIP_DESC"), TOOLTIP_LINE_LEFT, "FFFFD100", "description");

	GameTooltip:Show();
end

function PlayerClassExperienceBar_OnEnter(self)
	local player = GetUnit("player");
	if (player == nil) then
		return;
	end

	local count = player:GetKnownClassCount();
	for i = 0, count - 1 do
		if (player:IsKnownClassActive(i)) then
			local className = player:GetKnownClassName(i) or "";
			local classLevel = player:GetKnownClassLevel(i);
			local maxClassLevel = player:GetKnownClassMaxLevel(i);
			local classXp = player:GetKnownClassXp(i);
			local xpToNextLevel = player:GetKnownClassXpToNextLevel(i);

			GameTooltip_Clear();
			GameTooltip:ClearAnchors();
			GameTooltip:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.TOP, self, -16);
			GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, self, 0);

			GameTooltip_AddLine(Localize("CLASSXPBAR_TOOLTIP_TITLE"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
			GameTooltip_AddDualLine(className, string.format(Localize("CLASS_RANK_FORMAT"), classLevel, maxClassLevel), "FFFFFFFF", "FF808080");
			if (xpToNextLevel > 0) then
				GameTooltip_AddLine(string.format(Localize("XPBAR_TOOLTIP_XP"), classXp, xpToNextLevel, classXp / xpToNextLevel * 100.0), TOOLTIP_LINE_LEFT);
			else
				GameTooltip_AddLine(Localize("CLASS_RANK_MAX"), TOOLTIP_LINE_LEFT);
			end
			GameTooltip_AddLine(Localize("CLASSXPBAR_TOOLTIP_DESC"), TOOLTIP_LINE_LEFT, "FFFFD100", "description");

			GameTooltip:Show();
			return;
		end
	end
end

function ExperienceBar_OnLeave(self)
	GameTooltip:Hide();
end

function GameMenuBar_OnLoad(self)
	self:RegisterEvent("PLAYER_XP_CHANGED", GameMenuBar_OnPlayerXpChanged)
	self:RegisterEvent("PLAYER_ENTER_WORLD", GameMenuBar_OnEnterWorld)
	self:RegisterEvent("PLAYER_CHANGED_SHARD", GameMenuBar_OnEnterWorld)
	self:RegisterEvent("PLAYER_KNOWN_CLASSES_CHANGED", GameMenuBar_OnClassXpChanged)

	PlayerExperienceBar:SetOnEnterHandler(PlayerExperienceBar_OnEnter);
	PlayerExperienceBar:SetOnLeaveHandler(ExperienceBar_OnLeave);
	PlayerClassExperienceBar:SetOnEnterHandler(PlayerClassExperienceBar_OnEnter);
	PlayerClassExperienceBar:SetOnLeaveHandler(ExperienceBar_OnLeave);
end

-- Shared hover handler for every menu bar button. Shows a one-line tooltip naming the
-- window the button toggles, with the currently bound shortcut key appended in white
-- (e.g. "Repertoire (S)") when a binding exists for it.
function MenuBarButton_OnEnter(self)
	-- Custom data is stored in the C++-backed userData property (not arbitrary Lua fields),
	-- because this button is a Clone() and the handler receives a fresh wrapper for it.
	local data = self.userData;
	if (data == nil or data.tooltipKey == nil) then
		return;
	end

	-- All coloring is inline. The tooltip line's own color is white, so the label needs an
	-- explicit gold run; only then does the key's white run register as a color change (an inline
	-- color equal to the line's default color is treated as a no-op and would not render).
	local gold = "|cFFFFD100";
	local text = gold .. Localize(data.tooltipKey);

	if (data.bindingName ~= nil) then
		local keys = GetKeysForBinding(data.bindingName);
		if (keys ~= nil and keys[1] ~= nil and keys[1] ~= "") then
			text = text .. " (|cFFFFFFFF" .. keys[1] .. gold .. ")";
		end
	end

	GameTooltip_Clear();
	GameTooltip_AddLine(text, TOOLTIP_LINE_LEFT);

	-- While the attention badge is up, say what is waiting behind the button. The badge itself is
	-- non-clickable, so hovering it lands here on the button.
	if (data.badgeTooltipKey ~= nil) then
		local badge = self:GetChild(0);
		if (badge ~= nil and badge:IsVisible()) then
			GameTooltip_AddLine(Localize(data.badgeTooltipKey), TOOLTIP_LINE_LEFT, "FFF3CF50");
		end
	end

	GameTooltip_ShrinkToTextWidth();

	-- Anchor above the button and right-aligned to it. The menu bar sits in the bottom-right
	-- corner, so growing up and to the left keeps the tooltip clear of both screen edges.
	GameTooltip:ClearAnchors();
	GameTooltip:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.TOP, self, -16);
	GameTooltip:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, self, 0);
	GameTooltip:Show();
end

function MenuBarButton_OnLeave(self)
	GameTooltip:Hide();
end

-- What every digit after the first adds to the width of a badge.
local MENU_BAR_BADGE_DIGIT_WIDTH = 18;

-- Shows an attention badge with a count in the top right corner of a menu bar button, so the
-- player keeps seeing that the window behind the button has something waiting for them (e.g.
-- unspent talent or attribute points). A count of zero or less hides the badge again.
function MenuBarButton_SetBadge(button, count)
	if button == nil then
		return;
	end

	-- The badge is the button template's only child, so Clone() carried it into this button.
	local badge = button:GetChild(0);
	if badge == nil then
		return;
	end

	if count == nil or count <= 0 then
		badge:Hide();
		return;
	end

	-- A square for one digit, wider for every further one: text that does not fit breaks between its
	-- digits. Based on the height, which the theme may change.
	local text = tostring(count);
	badge:SetWidth(badge:GetHeight() + MENU_BAR_BADGE_DIGIT_WIDTH * (#text - 1));
	badge:SetText(text);
	badge:Show();
end

-- Returns the menu bar button with this tooltip key, or nil. The buttons are clones of a template and
-- have no name of their own.
function MenuBarButton_Find(tooltipKey)
	for i = 0, MenuBarButtons:GetChildCount() - 1 do
		local button = MenuBarButtons:GetChild(i);
		local data = button.userData;
		if data ~= nil and data.tooltipKey == tooltipKey then
			return button;
		end
	end
	return nil;
end

-- tooltipKey (optional): localization key for the hover label.
-- bindingName (optional): keybinding action name to query for the displayed shortcut key.
-- badgeTooltipKey (optional): localization key of an extra tooltip line shown only while the
--                  attention badge set by MenuBarButton_SetBadge is visible.
function AddMenuBarButton(icon, callback, tooltipKey, bindingName, badgeTooltipKey)
	-- Create a new button from the template and add it to the window
	local button = GameMenuBarImageButton:Clone();
	button:SetText(Localize(icon));
	button:SetProperty("Icon", GameUITheme and GameUITheme.Wayfinder and Wayfinder_MenuIcon(icon) or icon);
	button:SetClickedHandler(callback);

	-- Remember tooltip metadata for the shared hover handler. Uses userData (C++-backed) so
	-- it survives being read from the handler's frame wrapper.
	button.userData = { tooltipKey = tooltipKey, bindingName = bindingName, badgeTooltipKey = badgeTooltipKey };
	button:SetOnEnterHandler(MenuBarButton_OnEnter);
	button:SetOnLeaveHandler(MenuBarButton_OnLeave);

	MenuBarButtons:AddChild(button);

	-- Increase offset
	menuBarOffset = menuBarOffset + button:GetWidth() + MENUBAR_H_PADDING;
	
	local childCount = MenuBarButtons:GetChildCount();
	local menuWidth = childCount * (button:GetWidth() + MENUBAR_H_PADDING) + 24;
	MenuBarButtons:SetWidth(menuWidth);
	if not (GameUITheme and GameUITheme.Wayfinder) then
		GameMenuBar:SetWidth(1488 + menuWidth);
	end
	for i = 0, childCount - 1 do
		local child = MenuBarButtons:GetChild(i);
		child:ClearAnchors();
		child:SetAnchor(AnchorPoint.BOTTOM, AnchorPoint.BOTTOM, nil, -8);
		local rightInset = (GameUITheme and GameUITheme.MenuButtonRightInset) or 16;
		child:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -rightInset - (childCount - i - 1) * (child:GetWidth() + MENUBAR_H_PADDING));
	end

	return button;
end
