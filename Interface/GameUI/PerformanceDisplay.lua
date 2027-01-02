-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Performance display in the lower right corner: a dot coloured by the latency and, if wanted, frame
-- rate, latency and traffic as text. The tooltip always shows everything. Off unless the player
-- switches it on (Options, Interface); the client measures the network only while it is on.

local PERFORMANCE_CVAR = "PerformanceDisplay";
local TEXT_CVARS = { fps = "PerformanceShowFps", latency = "PerformanceShowLatency", traffic = "PerformanceShowTraffic" };

-- Seconds between two updates of the numbers, which would flicker otherwise. The frame rate is the
-- average of this time.
local UPDATE_INTERVAL = 0.5;

-- Latencies in milliseconds up to which the dot is green or yellow.
local GOOD_LATENCY = 100;
local FAIR_LATENCY = 250;

local COLOR_UNKNOWN = "FF9A9A9A";
local COLOR_GOOD = "FF58C96B";
local COLOR_FAIR = "FFE8C04A";
local COLOR_BAD = "FFE0533F";

local TOOLTIP_WIDTH = 460;

-- Width of the dot and its distance to the texts, width of an arrow with its distances, and the
-- distance between the traffic and the text left of it.
local DOT_SPACE = 30;
local ARROW_SPACE = 34;
local TRAFFIC_GAP = 24;

-- Ways to the world node, as GetNetworkStatistics names them.
local ROUTE_NONE = 0;
local ROUTE_THROUGH_REALM = 2;

-- State lives here, not on self: every handler call gets a new frame wrapper.
local shownTexts = {};
local isHovered = false;
local frames, seconds = 0, 0;
local framesPerSecond = nil;

local function IsCvarOn(value)
	return value ~= nil and value ~= "" and value ~= "0" and value ~= "false";
end

local function LatencyColor(latency)
	if latency < 0 then
		return COLOR_UNKNOWN;
	elseif latency <= GOOD_LATENCY then
		return COLOR_GOOD;
	elseif latency <= FAIR_LATENCY then
		return COLOR_FAIR;
	end
	return COLOR_BAD;
end

local function LatencyNumber(latency)
	return latency < 0 and "-" or tostring(latency);
end

local function FormatLatency(latency)
	if latency < 0 then
		return Localize("PERFORMANCE_MEASURING");
	end
	return string.format(Localize("PERFORMANCE_MS_FORMAT"), tostring(latency));
end

-- Kilobytes with one decimal place, written as the language does.
local function FormatKilobytes(bytes)
	return (string.format("%.1f", bytes / 1024):gsub("%.", Localize("PERFORMANCE_DECIMAL_SEPARATOR")));
end

-- Returns the width of the text, which becomes the width of the frame.
local function SetFittedText(frame, text)
	frame:SetText(text);
	local width = text ~= "" and frame:GetTextWidth() + 2 or 0;
	frame:SetWidth(width);
	return width;
end

local function UpdateText(realm, node, received, sent)
	local parts = {};
	if shownTexts.fps and framesPerSecond then
		parts[#parts + 1] = string.format(Localize("PERFORMANCE_FPS_FORMAT"), framesPerSecond);
	end
	if shownTexts.latency then
		parts[#parts + 1] = string.format(Localize("PERFORMANCE_MS_FORMAT"), LatencyNumber(realm) .. " / " .. LatencyNumber(node));
	end

	local width = DOT_SPACE;
	for _, frame in ipairs({ PerformanceDisplayReceivedArrow, PerformanceDisplayReceived, PerformanceDisplaySentArrow, PerformanceDisplaySent }) do
		if shownTexts.traffic then
			frame:Show();
		else
			frame:Hide();
		end
	end
	if shownTexts.traffic then
		width = width + SetFittedText(PerformanceDisplaySent, string.format(Localize("PERFORMANCE_RATE_FORMAT"), FormatKilobytes(sent)))
			+ SetFittedText(PerformanceDisplayReceived, FormatKilobytes(received)) + 2 * ARROW_SPACE + TRAFFIC_GAP;
	end

	-- The text stands left of the traffic, or next to the dot without it.
	PerformanceDisplayText:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, -width);
	width = width + SetFittedText(PerformanceDisplayText, table.concat(parts, "    "));
	PerformanceDisplayFrame:SetWidth(width);
	PerformanceDisplayDot:SetProperty("GlyphTint", LatencyColor(math.max(realm, node)));
end

local function ShowTooltip(realm, node, route, received, sent)
	local nodeText = FormatLatency(node);
	local nodeLabel = Localize("PERFORMANCE_NODE");
	if route == ROUTE_NONE then
		nodeText = Localize("PERFORMANCE_NOT_CONNECTED");
	elseif route == ROUTE_THROUGH_REALM then
		nodeLabel = Localize("PERFORMANCE_NODE_THROUGH_REALM");
	end

	GameTooltip_Clear();
	GameTooltip:SetWidth(TOOLTIP_WIDTH);
	GameTooltip_AddLine(Localize("PERFORMANCE_TITLE"), TOOLTIP_LINE_LEFT, "FFFFD100", "title");
	if framesPerSecond then
		local frameTime = string.format("%.1f", 1000 / framesPerSecond):gsub("%.", Localize("PERFORMANCE_DECIMAL_SEPARATOR"));
		GameTooltip_AddDualLine(Localize("PERFORMANCE_FRAME_RATE"), string.format(Localize("PERFORMANCE_FPS_FORMAT"), framesPerSecond));
		GameTooltip_AddDualLine(Localize("PERFORMANCE_FRAME_TIME"), string.format(Localize("PERFORMANCE_MS_FORMAT"), frameTime));
	end
	GameTooltip_AddDualLine(Localize("PERFORMANCE_REALM"), FormatLatency(realm), nil, LatencyColor(realm));
	GameTooltip_AddDualLine(nodeLabel, nodeText, nil, LatencyColor(node));
	GameTooltip_AddDualLine(Localize("PERFORMANCE_RECEIVED"), string.format(Localize("PERFORMANCE_RATE_FORMAT"), FormatKilobytes(received)));
	GameTooltip_AddDualLine(Localize("PERFORMANCE_SENT"), string.format(Localize("PERFORMANCE_RATE_FORMAT"), FormatKilobytes(sent)));
	GameTooltip_AnchorToFrame(PerformanceDisplayFrame, "LEFT");
	GameTooltip:Show();
end

local function Refresh()
	local realm, node, route, received, sent = GetNetworkStatistics();
	UpdateText(realm, node, received, sent);
	if isHovered then
		ShowTooltip(realm, node, route, received, sent);
	end
end

-- Applies the options. Called by OptionsHost when one of them changes.
function PerformanceDisplay_UpdateSettings()
	for name, cvar in pairs(TEXT_CVARS) do
		shownTexts[name] = IsCvarOn(GetCVar(cvar));
	end

	local enabled = IsCvarOn(GetCVar(PERFORMANCE_CVAR));
	SetNetworkMeasuring(enabled);
	if enabled then
		if not PerformanceDisplayFrame:IsVisible() then
			frames, seconds, framesPerSecond = 0, 0, nil;
			PerformanceDisplayFrame:Show();
		end
		Refresh();
	else
		if isHovered then
			PerformanceDisplay_OnLeave();
		end
		PerformanceDisplayFrame:Hide();
	end
end

function PerformanceDisplay_OnUpdate(self, elapsed)
	frames = frames + 1;
	seconds = seconds + elapsed;
	if seconds < UPDATE_INTERVAL then
		return;
	end

	framesPerSecond = math.max(1, math.floor(frames / seconds + 0.5));
	frames, seconds = 0, 0;
	Refresh();
end

function PerformanceDisplay_OnEnter(self)
	isHovered = true;
	Refresh();
end

function PerformanceDisplay_OnLeave(self)
	isHovered = false;
	GameTooltip:Hide();
end
