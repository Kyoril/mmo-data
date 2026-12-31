-- Trainer rows store source indices and spell IDs independently of visible slots.
local trainerOffset = 0;
local trainerHideLearned = true;
local trainerHideUnavailable = false;
local trainerUpdating = false;
local trainerRows = {};
local trainerVisibleRows = 5;
-- The spell bought last, until the server confirms the purchase.
local trainerPurchaseId = nil;
-- Paid for confirmed purchases, but still part of UnitMoney: the server sends the new amount of money
-- after the confirmation.
local trainerSpentMoney = 0;

local function TrainerSpellState(index)
	local id, name, icon, cost, known = GetTrainerSpellInfo(index);
	local requiredLevel = GetTrainerSpellReqLevel(index) or 0;
	local talentName, talentLearned = GetTrainerSpellRequiredTalent(index);
	local reqSkillId, reqSkillValue, reqSkillName = GetTrainerSpellReqSkill(index);
	local player = GetUnit("player");
	local level = 0;
	if player then
		level = IsTrainerClassTrainer() and player:GetActiveClassLevel() or player:GetLevel();
	end
	local state = "TRAINER_STATE_AVAILABLE";
	if known then
		state = "TRAINER_STATE_LEARNED";
	elseif talentName ~= "" and not talentLearned then
		state = "TRAINER_STATE_TALENT";
	elseif reqSkillId ~= 0 and (GetTradeSkillValue(reqSkillId)) < reqSkillValue then
		-- Also covers professions the player has not learned (value 0).
		state = "TRAINER_STATE_SKILL";
	elseif not player or level < requiredLevel then
		state = "TRAINER_STATE_LOCKED";
	elseif UnitMoney("player") - trainerSpentMoney < cost then
		state = "TRAINER_STATE_MONEY";
	end
	local stateText = Localize(state);
	if state == "TRAINER_STATE_TALENT" then
		stateText = string.format(Localize("TRAINER_REQUIRES_TALENT"), talentName);
	end
	local requirementText;
	if reqSkillId ~= 0 then
		requirementText = string.format(Localize("TRAINER_REQUIRES_SKILL"), reqSkillName, reqSkillValue);
	else
		requirementText = string.format(Localize(IsTrainerClassTrainer() and "TRAINER_CLASS_LEVEL" or "TRAINER_REQUIRED_LEVEL"), requiredLevel);
	end
	return { index = index, id = id, name = name, icon = icon, cost = cost,
		known = known, requiredLevel = requiredLevel, requirementText = requirementText, state = state, stateText = stateText,
		available = id > 0 and state == "TRAINER_STATE_AVAILABLE" };
end

function TrainerFrame_CanBuySpell(index)
	return index ~= nil and TrainerSpellState(index).available;
end

local function TrainerUpdatePreview(entry)
	TrainerBuyButton:Disable();
	TrainerSpellDescContent:Hide();
	TrainerSelectionHint:Show();
	TrainerFrame.selectedSpellIndex = nil;
	if not entry then
		TrainerFrame.selectedSpellId = nil;
		return;
	end
	TrainerFrame.selectedSpellId = entry.id;
	TrainerFrame.selectedSpellIndex = entry.index;
	TrainerSpellPreviewButton:SetProperty("Icon", entry.icon);
	TrainerSpellPreviewName:SetText(entry.name);
	TrainerSpellPreviewButton.userData = gameData.spells:GetById(entry.id);
	TrainerSpellDescriptionText:SetText(GetSpellDescription(TrainerSpellPreviewButton.userData));
	RefreshMoneyFrame("TrainerSpellCostMoney", entry.cost, false, false, true);
	-- A missing skill is explained by the concrete requirement ("Requires Tailoring 15").
	TrainerPreviewState:SetText(entry.state == "TRAINER_STATE_SKILL" and entry.requirementText or entry.stateText);
	TrainerPreviewState:SetProperty("TextColor", entry.available and "FF86DE56" or (entry.known and "FFAAA396" or "FFFF8770"));
	TrainerSpellDescContent:Show();
	TrainerSelectionHint:Hide();
	TrainerBuyButton:SetEnabled(entry.available);
end

function TrainerSpellButton_OnClick(row)
	local entry = row.userData;
	if not entry then
		return;
	end
	TrainerFrame.selectedSpellId = entry.id;
	TrainerList_Update();
end

function TrainerBuyButton_OnClick(self)
	-- Resolve again at click time: network updates may have reordered the list.
	for index = 0, GetNumTrainerSpells() - 1 do
		local entry = TrainerSpellState(index);
		if entry.id == TrainerFrame.selectedSpellId and entry.available then
			trainerPurchaseId = entry.id;
			BuyTrainerSpell(index);
			return;
		end
	end
end

local function TrainerFindSpell(spellId)
	for index = 0, GetNumTrainerSpells() - 1 do
		local entry = TrainerSpellState(index);
		if entry.id == spellId then
			return entry;
		end
	end
end

local function TrainerCollectRows()
	trainerRows = {};
	for index = 0, GetNumTrainerSpells() - 1 do
		local entry = TrainerSpellState(index);
		if entry.id > 0 and not (trainerHideLearned and entry.known)
			and not (trainerHideUnavailable and not entry.known and not entry.available) then
			table.insert(trainerRows, entry);
		end
	end
end

function TrainerList_Update(self)
	if trainerUpdating then
		return;
	end
	trainerUpdating = true;
	TrainerCollectRows();
	local maximum = math.max(0, #trainerRows - trainerVisibleRows);
	trainerOffset = math.max(0, math.min(trainerOffset, maximum));
	TrainerSpellListScrollBar:SetMaximum(maximum);
	TrainerSpellListScrollBar:SetValue(trainerOffset);
	TrainerSpellListScrollBar:SetEnabled(maximum > 0);
	if maximum > 0 then
		TrainerSpellListScrollBar:Show();
	else
		TrainerSpellListScrollBar:Hide();
	end
	TrainerSpellListContent:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, TrainerSpellList, maximum > 0 and -96 or -12);
	TrainerListSummary:SetText(string.format(Localize("TRAINER_FILTER_COUNT"), #trainerRows, GetNumTrainerSpells()));
	if #trainerRows == 0 then
		TrainerEmptyLabel:Show();
	else
		TrainerEmptyLabel:Hide();
	end
	local selected;
	for _, entry in ipairs(trainerRows) do
		if entry.id == TrainerFrame.selectedSpellId then
			selected = entry;
			break;
		end
	end
	-- Never silently substitute a different spell here: only a confirmed purchase moves the selection on.
	local selectedId = TrainerFrame.selectedSpellId;
	TrainerUpdatePreview(selected);
	if not selected and selectedId and selectedId == trainerPurchaseId then
		-- The bought spell leaves the list of unlearned spells just before the purchase is confirmed.
		local bought = TrainerFindSpell(selectedId);
		TrainerFrame.selectedSpellId = bought and bought.known and selectedId or nil;
	end
	for slot = 1, trainerVisibleRows do
		local row = _G["TrainerSpellButton" .. slot];
		local entry = trainerRows[trainerOffset + slot];
		row.userData = entry;
		row:SetChecked(entry ~= nil and entry.id == TrainerFrame.selectedSpellId);
		if entry then
			local color = entry.available and "FFF3CF50" or (entry.known and "FFAAA396" or "FFD5C5B6");
			_G["TrainerRowIcon" .. slot]:SetProperty("Icon", entry.icon);
			_G["TrainerRowIcon" .. slot]:SetProperty("IconTint", entry.available and "FFFFFFFF" or "FF888888");
			_G["TrainerRowName" .. slot]:SetText(entry.name);
			_G["TrainerRowName" .. slot]:SetProperty("TextColor", color);
			_G["TrainerRowLevel" .. slot]:SetText(entry.requirementText);
			_G["TrainerRowState" .. slot]:SetText(entry.stateText);
			_G["TrainerRowState" .. slot]:SetProperty("TextColor", entry.available and "FF86DE56" or (entry.known and "FFAAA396" or "FFFF8770"));
			RefreshMoneyFrame("TrainerRowMoney" .. slot, entry.cost, false, false, true);
			_G["TrainerRowState" .. slot]:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.LEFT, _G["TrainerRowMoney" .. slot], -12);
			row:Show();
		else
			row:Hide();
		end
	end
	RefreshMoneyFrame("TrainerPlayerMoneyFrame", UnitMoney("player"), false, false, true);
	trainerUpdating = false;
end

function TrainerFilters_Changed()
	trainerHideLearned = TrainerHideLearned:IsChecked();
	trainerHideUnavailable = TrainerHideUnavailable:IsChecked();
	trainerOffset = 0;
	TrainerList_Update();
end

function TrainerFrame_OnTrainerShow(self)
	trainerOffset = 0;
	trainerPurchaseId = nil;
	trainerSpentMoney = 0;
	TrainerFrame.selectedSpellId = nil;
	local target = GetUnit("target");
	if target then
		SidePanel_SetUnitTitle(self, target);
	else
		SidePanel_SetTitle(self, GetTrainerTitle());
	end
	ShowUIPanel(self);
	TrainerList_Update();
end

function TrainerFrame_OnTrainerUpdate(self)
	TrainerList_Update();
end

function TrainerFrame_OnMoneyChanged(self)
	trainerSpentMoney = 0;
	TrainerList_Update();
end

-- Selects the next visible spell below the bought one which can be learned right now, or else the topmost.
function TrainerFrame_OnTrainerBuySucceeded(self, spellId)
	local bought = TrainerFindSpell(spellId);
	if bought then
		trainerSpentMoney = trainerSpentMoney + bought.cost;
	end
	if trainerPurchaseId == spellId then
		trainerPurchaseId = nil;
	end
	-- The player may have selected another spell while the purchase was under way.
	if not bought or TrainerFrame.selectedSpellId ~= spellId then
		TrainerList_Update();
		return;
	end
	TrainerCollectRows();
	local nextRow;
	for row, entry in ipairs(trainerRows) do
		if entry.available and entry.id ~= spellId then
			if entry.index > bought.index then
				nextRow = row;
				break;
			end
			nextRow = nextRow or row;
		end
	end
	TrainerFrame.selectedSpellId = nextRow and trainerRows[nextRow].id or nil;
	if nextRow then
		trainerOffset = math.max(nextRow - trainerVisibleRows, math.min(trainerOffset, nextRow - 1));
	end
	TrainerList_Update();
end

local TRAINER_BUY_ERROR_MESSAGES = {
	[0] = "TRAINER_ERROR_LEVEL_TOO_LOW",
	[1] = "TRAINER_ERROR_NOT_ENOUGH_MONEY",
	[2] = "TRAINER_ERROR_WRONG_CLASS",
	[3] = "TRAINER_ERROR_SKILL_TOO_LOW"
};
function TrainerFrame_OnTrainerBuyError(self, code)
	if TRAINER_BUY_ERROR_MESSAGES[code] then
		UIErrorFrame_OnErrorMessage(ErrorFrame, Localize(TRAINER_BUY_ERROR_MESSAGES[code]));
	end
end
function TrainerFrame_OnTrainerClosed(self)
	TrainerFrame.selectedSpellId = nil;
	TrainerFrame.selectedSpellIndex = nil;
	HideUIPanel(self);
end

function TrainerFrame_OnLoad(self)
	SidePanel_OnLoad(self);
	TrainerSpellCostLabel:SetWidth(TrainerSpellCostLabel:GetTextWidth() + 8);
	TrainerHideLearned:SetChecked(true);
	TrainerHideUnavailable:SetChecked(false);
	TrainerHideLearned:SetClickedHandler(TrainerFilters_Changed);
	TrainerHideUnavailable:SetClickedHandler(TrainerFilters_Changed);
	local scroll = TrainerSpellListScrollBar;
	scroll:SetMinimum(0);
	scroll:SetMaximum(0);
	scroll:SetStep(1);
	scroll:SetValue(0);
	scroll:SetOnValueChangedHandler(function(self, value)
		if not trainerUpdating then
			trainerOffset = math.floor(value + 0.5);
			TrainerList_Update();
		end
	end);
	TrainerSpellList:SetOnMouseWheelHandler(function(self, delta)
		if scroll:IsEnabled(true) then
			scroll:SetValue(scroll:GetValue() - delta);
		end
	end);
	TrainerSpellPreviewButton:SetOnEnterHandler(function(button)
		if button.userData then
			GameTooltip:ClearAnchors();
			GameTooltip:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, button, 0);
			GameTooltip:SetAnchor(AnchorPoint.LEFT, AnchorPoint.RIGHT, button, 16);
			GameTooltip_SetSpell(button.userData);
			GameTooltip:Show();
		end
	end);
	TrainerSpellPreviewButton:SetOnLeaveHandler(function() GameTooltip:Hide(); end);
	-- Forward child clicks and hover to the selectable row, including price coins.
	local function WireRowChild(child, row)
		child:SetProperty("Clickable", "false");
		child:SetOnEnterHandler(function() row:SetButtonState(ButtonState.HOVERED); end);
		child:SetOnLeaveHandler(function() row:SetButtonState(ButtonState.NORMAL); end);
		for i = 0, child:GetChildCount() - 1 do
			WireRowChild(child:GetChild(i), row);
		end
	end
	for slot = 1, trainerVisibleRows do
		local row = _G["TrainerSpellButton" .. slot];
		row:SetClickedHandler(TrainerSpellButton_OnClick);
		for i = 0, row:GetChildCount() - 1 do
			WireRowChild(row:GetChild(i), row);
		end
	end
	self:RegisterEvent("TRAINER_SHOW", TrainerFrame_OnTrainerShow);
	self:RegisterEvent("TRAINER_UPDATE", TrainerFrame_OnTrainerUpdate);
	self:RegisterEvent("TRAINER_CLOSED", TrainerFrame_OnTrainerClosed);
	self:RegisterEvent("TRAINER_BUY_ERROR", TrainerFrame_OnTrainerBuyError);
	self:RegisterEvent("TRAINER_BUY_SUCCEEDED", TrainerFrame_OnTrainerBuySucceeded);
	self:RegisterEvent("MONEY_CHANGED", TrainerFrame_OnMoneyChanged);
	for _, event in ipairs({"SPELL_LEARNED", "PLAYER_LEVEL_CHANGED", "PLAYER_KNOWN_CLASSES_CHANGED", "PLAYER_TALENT_UPDATE", "TRADE_SKILL_UPDATE", "TRADE_SKILLS_CHANGED"}) do
		self:RegisterEvent(event, TrainerList_Update);
	end
end
function TrainerFrame_OnShow(self)
	TrainerList_Update();
end
function TrainerFrame_Toggle()
	if TrainerFrame:IsVisible() then
		HideUIPanel(TrainerFrame);
	else
		ShowUIPanel(TrainerFrame);
	end
end
