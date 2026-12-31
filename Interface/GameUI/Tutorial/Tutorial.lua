-- Shows what TutorialEngine decides: fills and places the panel, draws the outline around the UI element a
-- hint is about, and feeds the engine with client events, open windows and time.
--
-- State lives in this file, not on the frames: fields set on a frame from Lua do not survive between
-- handler calls.

local UPDATE_INTERVAL = 100;  -- ms between two decisions of the engine
local ENTER_DELAY = 1500;     -- ms after entering the world without a hint, so that nothing flashes up
                              -- before an intro cutscene or the title card
local FADE_TIME = 250;        -- ms

-- Everything below is in UI units, like anchor offsets.
local SCREEN_MARGIN = 24;     -- between the panel and the edge of the screen
local TARGET_GAP = 28;        -- between the panel and what it points at
local OUTLINE_INSET = 20;     -- how far the outline and its glow reach around the target
-- Without a target the panel stands beside the character. Straight ahead is what the hints talk about:
-- the quest giver, the enemy, the corpse.
local UNTARGETED_LEFT = 0.6;
local UNTARGETED_TOP = 0.42;
local PANEL_PADDING_BOTTOM = 28;
local TEXT_TOP = 80;
local TEXT_BUTTON_GAP = 24;
local TITLE_WIDTH = 608;        -- the panel less its margins
local TITLE_WIDTH_WITH_STEP = 500;

-- Windows the lessons ask about.
local WATCHED_WINDOWS = {
	"QuestFrame", "WorldMapFrame", "CharacterWindow", "TalentFrame", "SpellBook", "CraftingFrame", "VendorFrame", "TrainerFrame",
	"InventoryFrame",
	"EmoteList",
};

-- Windows a hint would cover or distract from. Hints wait until they are closed.
local BLOCKING_WINDOWS = { "OptionsFrame", "GameMenu", "WorldMapFrame" };

-- Client events the engine and the lessons listen to.
local EVENTS = {
	"PLAYER_ENTER_WORLD", "TUTORIAL_STATE_CHANGED",
	"QUEST_ABANDONED", "LOOT_ITEM_RECEIVED", "LOOT_MONEY_NOTIFY", "PLAYER_SPELL_CAST_FINISH",
	"SPELL_LEARNED", "EQUIPMENT_CHANGED",
};

-- The tooltip of whatever is under the mouse in the world appears in the lower right corner, above the menu
-- bar. A panel pointing at a menu bar button goes above that place, or the tooltip would cover its text.
local TOOLTIP_AREA_WIDTH = 640;
local TOOLTIP_AREA_TOP = 560;   -- from the bottom of the screen

local openWindows = {};
local lastUpdate = 0;
local enteredAt = nil;
local shownKey = nil;    -- identifies the hint the panel is filled with
local shownSince = 0;
local announcedKey = nil; -- title of the hint that was last heard appearing

-- The frame a hint points at, or nil if there is none on screen right now.
local function FindTarget(name)
	if name == nil then
		return nil;
	end

	-- Menu bar buttons are clones without a name of their own. Their tooltip keys come first: a
	-- localization key is a Lua global too, holding its text.
	local frame = MenuBarButton_Find(name) or _G[name];
	if frame == nil or not frame:IsVisible() then
		return nil;
	end
	return frame;
end

-- GetRect() and the size of GameParent are screen pixels, anchor offsets are UI units.
local function GetUiRect(frame)
	local scale = GetUIScale();
	local rect = frame:GetRect();
	return {
		left = rect.left / scale.x, right = rect.right / scale.x,
		top = rect.top / scale.y, bottom = rect.bottom / scale.y,
	};
end

local function Clamp(value, size, screenSize)
	return math.max(SCREEN_MARGIN, math.min(value, screenSize - size - SCREEN_MARGIN));
end

local function PlaceFrame(frame, left, top)
	frame:ClearAnchors();
	frame:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, GameParent, left);
	frame:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, GameParent, top);
end

-- Puts the panel on the side of the target with the most room, or beside the character without one.
local function PlacePanel(target)
	local screen = GetUiRect(GameParent);
	local width, height = TutorialPanel:GetWidth(), TutorialPanel:GetHeight();
	if not target then
		PlaceFrame(TutorialPanel, Clamp(screen.right * UNTARGETED_LEFT, width, screen.right), screen.bottom * UNTARGETED_TOP);
		return;
	end

	-- Room that would be left beside the panel, as a part of the screen, so that a wide screen does not
	-- always favour the sides.
	local room = {
		{ side = "LEFT", value = (target.left - TARGET_GAP - width) / screen.right },
		{ side = "RIGHT", value = (screen.right - target.right - TARGET_GAP - width) / screen.right },
		{ side = "TOP", value = (target.top - TARGET_GAP - height) / screen.bottom },
		{ side = "BOTTOM", value = (screen.bottom - target.bottom - TARGET_GAP - height) / screen.bottom },
	};
	local best = room[1];
	for _, candidate in ipairs(room) do
		if candidate.value > best.value then
			best = candidate;
		end
	end

	local left = (target.left + target.right - width) / 2;
	local top = (target.top + target.bottom - height) / 2;
	if best.side == "LEFT" then
		left = target.left - TARGET_GAP - width;
	elseif best.side == "RIGHT" then
		left = target.right + TARGET_GAP;
	elseif best.side == "TOP" then
		top = target.top - TARGET_GAP - height;
	else
		top = target.bottom + TARGET_GAP;
	end

	left = Clamp(left, width, screen.right);
	if left + width > screen.right - TOOLTIP_AREA_WIDTH then
		local tooltipTop = screen.bottom - TOOLTIP_AREA_TOP;
		if target.top > tooltipTop and top + height > tooltipTop then
			top = tooltipTop - height;
		end
	end
	PlaceFrame(TutorialPanel, left, Clamp(top, height, screen.bottom));
end

local function PlaceOutline(target)
	TutorialOutline:SetWidth(target.right - target.left + 2 * OUTLINE_INSET);
	TutorialOutline:SetHeight(target.bottom - target.top + 2 * OUTLINE_INSET);
	PlaceFrame(TutorialOutline, target.left - OUTLINE_INSET, target.top - OUTLINE_INSET);
end

local function GetHintText(hint)
	if hint.binding == nil then
		return Localize(hint.textKey);
	end

	local key = TutorialEngine.PickKey(GetKeysForBinding(hint.binding));
	if not key then
		return Localize(hint.noKeyTextKey);
	end
	-- No colour code: text with inline markup is drawn on a single line.
	return string.format(Localize(hint.textKey), "[" .. key .. "]");
end

local function FillPanel(hint, text)
	-- Set before the text, which wraps at the width.
	TutorialPanelTitle:SetWidth(hint.step and TITLE_WIDTH_WITH_STEP or TITLE_WIDTH);
	TutorialPanelTitle:SetText(Localize(hint.titleKey));
	TutorialPanelStep:SetText(hint.step and string.format(Localize("TUTORIAL_STEP"), hint.step, hint.stepCount) or "");
	TutorialPanelButton:SetText(Localize(hint.button == "skip" and "TUTORIAL_SKIP" or "TUTORIAL_GOT_IT"));

	TutorialPanelText:SetText(text);
	local textHeight = TutorialPanelText:GetTextHeight();
	TutorialPanelText:SetHeight(textHeight);
	TutorialPanel:SetHeight(TEXT_TOP + textHeight + TEXT_BUTTON_GAP + TutorialPanelButton:GetHeight() + PANEL_PADDING_BOTTOM);
end

local function HideHint()
	shownKey = nil;
	TutorialPanel:Hide();
	TutorialPanelButton:Hide();
	TutorialOutline:Hide();
end

local function ShowHint(hint, now)
	local text = GetHintText(hint);
	local key = hint.titleKey .. text;
	if key ~= shownKey then
		shownKey = key;
		shownSince = now;
		FillPanel(hint, text);

		-- Not a SoundSet of the panel: it hides behind every blocking window and comes back afterwards.
		if hint.titleKey ~= announcedKey then
			announcedKey = hint.titleKey;
			PlayUISound("DIALOG_SHOW");
		end
	end

	local target = FindTarget(hint.target);
	local rect = target and GetUiRect(target) or nil;
	PlacePanel(rect);

	local opacity = math.min(1, (now - shownSince) / FADE_TIME);
	TutorialPanel:SetOpacity(opacity);
	TutorialPanelButton:SetOpacity(opacity);
	TutorialPanel:Show();
	TutorialPanelButton:Show();

	if rect then
		PlaceOutline(rect);
		TutorialOutline:SetOpacity(opacity * (0.65 + 0.35 * math.sin((now - shownSince) / 260)));
		TutorialOutline:Show();
	else
		TutorialOutline:Hide();
	end
end

-- True while something else has the player's attention.
local function IsBlocked(now)
	for _, name in ipairs(BLOCKING_WINDOWS) do
		if _G[name]:IsVisible() then
			return true;
		end
	end

	return enteredAt == nil or now - enteredAt < ENTER_DELAY or ArrivalTitleActive or IsCutscenePlaying()
		or ChatInput:HasInputCaptured();
end

-- Tells the engine about windows that were opened or closed, whichever way that happened.
local function WatchWindows()
	for _, name in ipairs(WATCHED_WINDOWS) do
		local frame = _G[name];
		local open = frame ~= nil and frame:IsVisible();
		if open ~= (openWindows[name] == true) then
			openWindows[name] = open;
			TutorialEngine.OnEvent(open and "WINDOW_SHOWN" or "WINDOW_HIDDEN", name);
		end
	end
end

function Tutorial_OnLoad(frame)
	HideHint();
	for _, event in ipairs(EVENTS) do
		frame:RegisterEvent(event, function(_, ...)
			if event == "PLAYER_ENTER_WORLD" then
				enteredAt = GetTime();
			end
			if event == "PLAYER_ENTER_WORLD" or event == "TUTORIAL_STATE_CHANGED" then
				-- The engine forgets its session with these, so windows that are open are reported again.
				openWindows = {};
			end
			TutorialEngine.OnEvent(event, ...);
		end);
	end
end

function Tutorial_OnUpdate()
	local now = GetTime();
	if now - lastUpdate >= UPDATE_INTERVAL then
		lastUpdate = now;
		WatchWindows();
		TutorialEngine.Update(now, IsBlocked(now));
	end

	local hint = TutorialEngine.GetCurrent();
	if hint then
		ShowHint(hint, now);
	elseif shownKey then
		HideHint();
	end
end

function Tutorial_OnButtonClicked()
	local hint = TutorialEngine.GetCurrent();
	if not hint then
		return;
	end

	if hint.button == "skip" then
		TutorialEngine.Skip();
		ChatFrame:AddMessage(Localize("TUTORIAL_SKIPPED_MESSAGE"), 1.0, 1.0, 0.0);
	else
		TutorialEngine.Acknowledge();
	end
	HideHint();
end
