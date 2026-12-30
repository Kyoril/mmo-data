-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.

-- Breath bar: how long the own character can stay under water (UnitBreath). The client raises
-- PLAYER_BREATH_CHANGED at most 10 times per second while the breath changes. A maximum of 0 means the
-- character does not need to breathe.

-- Seconds the full bar stays visible before it fades, and how long the fade takes.
local BREATH_FULL_HOLD = 0.8;
local BREATH_FADE_TIME = 0.4;

-- Below this fraction the bar turns red.
local BREATH_LOW_FRACTION = 0.2;

local BREATH_TINT_NORMAL = "FF3F8FE0";
local BREATH_TINT_LOW = "FFD9483B";

-- Handler state lives here, not on self: every handler call gets a new frame wrapper.
local breathState = {
	tint = BREATH_TINT_NORMAL,
	-- Seconds since the breath became full while the bar is shown, nil while it is not full.
	fullTime = nil,
};

local function BreathBar_SetTint(tint)
	if breathState.tint ~= tint then
		breathState.tint = tint;
		BreathBar:SetProperty("FillMaterialTint", tint);
	end
end

function BreathBar_Refresh()
	local maxBreath = UnitBreathMax("player");
	if maxBreath == nil or maxBreath <= 0 then
		breathState.fullTime = nil;
		BreathBar:Hide();
		return;
	end

	local fraction = math.max(0, math.min(1, (UnitBreath("player") or 0) / maxBreath));
	BreathBar:SetProgress(fraction);
	BreathBar_SetTint(fraction < BREATH_LOW_FRACTION and BREATH_TINT_LOW or BREATH_TINT_NORMAL);

	if fraction < 1 then
		breathState.fullTime = nil;
		BreathBar:SetOpacity(1.0);
		BreathBar:Show();
	elseif BreathBar:IsVisible() and breathState.fullTime == nil then
		-- Just became full: keep it visible for a moment, then fade (BreathBar_OnUpdate).
		breathState.fullTime = 0;
	end
end

function BreathBar_OnUpdate(self, elapsed)
	if breathState.fullTime == nil then
		return;
	end

	breathState.fullTime = breathState.fullTime + elapsed;

	local fadeProgress = (breathState.fullTime - BREATH_FULL_HOLD) / BREATH_FADE_TIME;
	if fadeProgress >= 1 then
		breathState.fullTime = nil;
		BreathBar:Hide();
		BreathBar:SetOpacity(1.0);
	elseif fadeProgress > 0 then
		BreathBar:SetOpacity(1.0 - fadeProgress);
	end
end

function BreathBar_OnLoad(self)
	self:RegisterEvent("PLAYER_ENTER_WORLD", BreathBar_Refresh);
	self:RegisterEvent("PLAYER_CHANGED_SHARD", BreathBar_Refresh);
	self:RegisterEvent("PLAYER_BREATH_CHANGED", BreathBar_Refresh);
end
