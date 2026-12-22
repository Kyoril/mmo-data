-- Tells the player that the world is about to be merged with another one: the time that is left and the
-- way to switch early. The state lives in the client (WorldMergeClient), so it survives a UI reload.
-- Only the collapsed state and an open group question are forgotten by one.

local TEXT_TOP = 64;
local GAP = 16;
local PADDING_BOTTOM = 24;
local COLLAPSED_HEIGHT = 60;

-- The chat repeats the notice when this many minutes are left.
local CHAT_MINUTES = { 10, 5, 1 };

local isCollapsed = false;
local groupMember = nil;     -- the group member who switches already, while the question is open
local shownSeconds = nil;    -- what the notice shows
local lastSeconds = nil;     -- the time at the last update, to notice when a chat message is due

local function FormatTime(seconds)
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60);
end

local function UpdateToggle()
	local style = GameUITheme and GameUITheme.QuestTracker;
	if style and style.icons then
		WorldMergeToggle:SetProperty("StatusIcon", isCollapsed and style.icons.expand or style.icons.collapse);
		WorldMergeToggle:SetText("");
	else
		WorldMergeToggle:SetText(isCollapsed and "+" or "-");
	end
end

local function SetShown(frame, isShown)
	if isShown then
		frame:Show();
	else
		frame:Hide();
	end
end

local function UpdateLayout(seconds)
	local isPending = IsWorldSwitchPending();
	local canSwitch = seconds > 0 and not isPending;
	local isAsking = canSwitch and groupMember ~= nil;

	local text = Localize("WORLD_MERGE_TEXT");
	if seconds == 0 then
		text = Localize("WORLD_MERGE_NOW");
	elseif isPending then
		text = Localize("WORLD_MERGE_PENDING");
	elseif isAsking then
		text = string.format(Localize("WORLD_MERGE_GROUP"), groupMember);
	end

	UpdateToggle();
	SetShown(WorldMergeText, not isCollapsed);
	SetShown(WorldMergeSwitchButton, not isCollapsed and canSwitch);
	SetShown(WorldMergeLaterButton, not isCollapsed and isAsking);

	if isCollapsed then
		WorldMergeFrame:SetHeight(COLLAPSED_HEIGHT);
		return;
	end

	WorldMergeText:SetText(text);
	WorldMergeSwitchButton:SetText(Localize(isAsking and "WORLD_MERGE_COME_ALONG" or "WORLD_MERGE_SWITCH"));

	local textHeight = WorldMergeText:GetTextHeight();
	WorldMergeText:SetHeight(textHeight);
	local height = TEXT_TOP + textHeight + PADDING_BOTTOM;
	if canSwitch then
		local buttonHeight = WorldMergeSwitchButton:GetHeight();
		WorldMergeSwitchButton:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, WorldMergeFrame, TEXT_TOP + textHeight + GAP);
		height = height + GAP + buttonHeight;
		if isAsking then
			WorldMergeLaterButton:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, WorldMergeFrame, TEXT_TOP + textHeight + 2 * GAP + buttonHeight);
			height = height + GAP + buttonHeight;
		end
	end
	WorldMergeFrame:SetHeight(height);
end

local function AnnounceTime(seconds)
	-- The notice has just appeared: say how much time there is. Later only when one of the marks is passed.
	local minutes = nil;
	if lastSeconds == nil then
		minutes = math.max(1, math.ceil(seconds / 60));
	else
		for _, mark in ipairs(CHAT_MINUTES) do
			if lastSeconds > mark * 60 and seconds <= mark * 60 then
				minutes = mark;
			end
		end
	end
	lastSeconds = seconds;

	if minutes ~= nil and seconds > 0 then
		local info = ChatTypeInfo["SYSTEM"];
		local text = minutes == 1 and Localize("WORLD_MERGE_CHAT_ONE") or string.format(Localize("WORLD_MERGE_CHAT"), minutes);
		ChatFrame:AddMessage(text, info.r, info.g, info.b);
	end
end

function WorldMerge_Refresh()
	local seconds = GetWorldMergeTime();
	if seconds < 0 then
		groupMember = nil;
		lastSeconds = nil;
		isCollapsed = false;
		if WorldMergeFrame:IsVisible() then
			WorldMergeFrame:Hide();
			QuestTracker_UpdateAnchor();
		end
		return;
	end

	AnnounceTime(seconds);
	shownSeconds = seconds;
	WorldMergeTime:SetText(FormatTime(seconds));
	UpdateLayout(seconds);
	if not WorldMergeFrame:IsVisible() then
		WorldMergeFrame:Show();
		QuestTracker_UpdateAnchor();
	end
end

function WorldMerge_OnLoad(self)
	if WayfinderTrackerGlyph then
		WayfinderTrackerGlyph:CopyVisuals(WorldMergeToggle);
	end

	self:RegisterEvent("WORLD_MERGE_CHANGED", WorldMerge_Refresh);
	self:RegisterEvent("PLAYER_ENTER_WORLD", WorldMerge_Refresh);
	self:RegisterEvent("WORLD_MERGE_GROUP_SWITCH", function(this, name)
		groupMember = name;
		isCollapsed = false;
		WorldMerge_Refresh();
	end);
end

function WorldMerge_OnUpdate()
	local seconds = GetWorldMergeTime();
	if seconds == shownSeconds or (seconds < 0 and not WorldMergeFrame:IsVisible()) then
		return;
	end

	-- The layout only changes when the time is up.
	if seconds > 0 then
		AnnounceTime(seconds);
		shownSeconds = seconds;
		WorldMergeTime:SetText(FormatTime(seconds));
	else
		WorldMerge_Refresh();
	end
end

function WorldMerge_Toggle()
	isCollapsed = not isCollapsed;
	WorldMerge_Refresh();
end

function WorldMerge_Later()
	groupMember = nil;
	WorldMerge_Refresh();
end
