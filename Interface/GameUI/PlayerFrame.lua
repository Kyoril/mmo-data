
ResourceBarColors = {}
ResourceBarColors[0] = "FF328FEA"; -- Mana
ResourceBarColors[1] = "FFE94B38"; -- Rage
ResourceBarColors[2] = "FFF0C632"; -- Energy

function PlayerFrame_Update(self)
    local player = GetUnit("player");
    PlayerName:SetText(player:GetName());
    PlayerPortraitLevel:SetText(tostring(player:GetLevel()));

    local health = player:GetHealth();
    local maxHealth = player:GetMaxHealth();
    PlayerHealthBar:SetProgress(health / maxHealth);
    PlayerHealthBar:SetText(health .. " / " .. maxHealth);

    -- Get power type
    local powerType = player:GetPowerType();
    PlayerManaBar:SetProperty("ProgressColor", ResourceBarColors[powerType]);

    local power = player:GetPower(powerType);
    local maxPower = player:GetMaxPower(powerType);
    PlayerManaBar:SetProgress(power / maxPower);
    PlayerManaBar:SetText(power .. " / " .. maxPower);
end

function PlayerFrame_OnUnitNameUpdate(self, unit)
    if (unit == "player") then
        local player = GetUnit(unit);
        PlayerName:SetText(player:GetName());
    end
end

function PlayerFrame_UpdateLeader(self)
    if (IsPartyLeader()) then
        self:GetChild(4):Show();
    else
        self:GetChild(4):Hide();
    end
end

function PlayerFrame_OnEnterWorld(self)
    PlayerFrame_Update(self);
    PlayerPortraitModel:SetUnit("player");
end

function PlayerFrame_OnCombatModeChanged(self, inCombat)
    if (inCombat) then
        PlayerPortraitCombat:Show();
    else
        PlayerPortraitCombat:Hide();
    end

end

function PlayerFrame_OnLoad(self)
    self:RegisterEvent("PLAYER_ENTER_WORLD", PlayerFrame_OnEnterWorld);
    self:RegisterEvent("PLAYER_CHANGED_SHARD", PlayerFrame_Update);
    self:RegisterEvent("COMBAT_MODE_CHANGED", PlayerFrame_OnCombatModeChanged);
    self:RegisterEvent("PLAYER_HEALTH_CHANGED", PlayerFrame_Update);
    self:RegisterEvent("PLAYER_POWER_CHANGED", PlayerFrame_Update);
    self:RegisterEvent("PLAYER_LEVEL_CHANGED", PlayerFrame_Update);
    self:RegisterEvent("UNIT_NAME_UPDATE", PlayerFrame_OnUnitNameUpdate);
    self:RegisterEvent("PARTY_MEMBERS_CHANGED", PlayerFrame_UpdateLeader);
    self:RegisterEvent("PARTY_LEADER_CHANGED", PlayerFrame_UpdateLeader);
end

function PlayerFrame_OnClick(self, button, x, y)
    if button == "LEFT" then
        TargetUnit("player")
    elseif button == "RIGHT" then
        ContextMenu_Show("PLAYER_FRAME", x, y, nil)
    end
end
