-- Questicus + Spoken (the addon that reads quests aloud): Spoken puts a play button on the game's
-- quest tracker and quest log, but Questicus hides the game's tracker for its own, so Questicus puts
-- the same button in its own places:
--  * the quest tracker: a play button on each quest Spoken has a voice for (stop while it speaks),
--  * the guide: one on the current step's card, for that step's quest.
-- Only Spoken's Public API (Spoken:IsCompatible(1), HasStory / PlayStory / IsPlayingStory, Skip,
-- IsPartOn, RegisterCallback "AUDIO_CHANGED") - nothing that can change from one Spoken to the next.
-- With Ellesmere mode and EllesmereUI's tracker the game's tracker shows, and Spoken dresses it itself.
local Q = Questicus
local L = Q.L
local SP = {}
Q.Spoken = SP

local PLAY = "Interface\\AddOns\\Spoken_Quests\\Textures\\QuestLogPlayButton"
local STOP = "Interface\\AddOns\\Spoken_Quests\\Textures\\QuestLogStopButton"

local function S()
  local s = _G.Spoken
  if type(s) == "table" and s.IsCompatible and s.HasStory then
    local ok, yes = pcall(s.IsCompatible, s, 1)
    if ok and yes then return s end
  end
end
function SP.On()
  local s = S()
  if not s or Q.db.spoken == false then return false end
  if s.IsPartOn then local ok, on = pcall(s.IsPartOn, s, "quests"); if ok and on == false then return false end end
  return true
end
-- Spoken's own setting "play button in the objective tracker" (Spoken > Quests): Questicus' tracker
-- and guide follow it - off there, no buttons here either. (Spoken_Quests keeps it in its AceDB
-- profile, TrackerPlayButton, unset = on; read through its VoiceOver environment.)
local function quests()
  local vo = rawget(_G, "VoiceOver")
  return type(vo) == "table" and vo or nil
end
function SP.TrackerButtonsOn()
  local vo = quests()
  local addon = vo and rawget(vo, "Addon")
  local db = type(addon) == "table" and rawget(addon, "db")
  local prof = type(db) == "table" and db.profile
  if type(prof) == "table" and prof.TrackerPlayButton == false then return false end
  return true
end
function SP.Has(id)
  local s = SP.On() and SP.TrackerButtonsOn() and S()
  if not (s and type(id) == "number") then return false end
  local ok, has = pcall(s.HasStory, s, "quest", id)
  return ok and has and true or false
end
function SP.Playing(id)
  local s = S()
  if not (s and s.IsPlayingStory and type(id) == "number") then return false end
  local ok, on = pcall(s.IsPlayingStory, s, "quest", id)
  return ok and on and true or false
end
-- play the quest's lines, or stop them when they're speaking
function SP.Toggle(id)
  local s = S()
  if not s then return end
  if SP.Playing(id) then
    if s.Skip then pcall(s.Skip, s) end
  else
    pcall(s.PlayStory, s, "quest", id)
  end
  Q.After(0.1, SP.Repaint)
end

-- ------------------------------------------------------------------ the button
local buttons = {}
local function button(parent, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetAllPoints()
  b.tex:SetTexture(PLAY)
  b:SetHighlightTexture("Interface\\BUTTONS\\UI-Panel-MinimizeButton-Highlight")
  b:SetScript("OnClick", function(self) if self.quest then SP.Toggle(self.quest) end end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Spoken", 0.71, 0.55, 1)
    GameTooltip:AddLine(SP.Playing(self.quest) and L["Click: stop"] or L["Click: hear this quest"], 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Hide()
  buttons[#buttons + 1] = b
  return b
end
local function paint(b)
  if b.quest then b.tex:SetTexture(SP.Playing(b.quest) and STOP or PLAY) end
end
function SP.Repaint() for _, b in ipairs(buttons) do if b:IsShown() then paint(b) end end end

-- a tracker row (Tracker.lua put): the button on a quest's title row, its number / "done" moved left
function SP.DressRow(r, id)
  local has = id and SP.Has(id)
  local spk = rawget(r, "spk")
  if not has then
    if spk then
      spk:Hide()
      if rawget(r, "spkMoved") then r.right:ClearAllPoints(); r.right:SetPoint("RIGHT", -4, 0); r.spkMoved = nil end
    end
    return
  end
  if not spk then r.spk = button(r, 16) end
  r.spk.quest = id
  r.spk:ClearAllPoints()
  r.spk:SetPoint("RIGHT", -2, 0)
  r.right:ClearAllPoints()
  r.right:SetPoint("RIGHT", r.spk, "LEFT", -2, 0)
  r.spkMoved = true
  paint(r.spk)
  r.spk:Show()
end

-- a row of EllesmereUI's Custom Quest Tracker (Ellesmere.lua hands Questicus' slot over): the button
-- at the slot's right end; true when it shows
local slotBtn = {}
-- EllesmereUI's tracker puts Spoken's own Play button on its rows itself (EllesmereUIQuestTracker's
-- QuestAudio bridge, WoW Forever): then Questicus adds none, or every row has two.
local function loaded(name)
  local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
  return f and f(name) and true or false
end
function SP.EllesmereDressesRows()
  local eui, vo, s = rawget(_G, "EllesmereUI"), rawget(_G, "VoiceOver"), rawget(_G, "Spoken")
  local ui = type(vo) == "table" and rawget(vo, "QuestOverlayUI")
  return type(eui) == "table" and eui.IS_FOREVER and type(ui) == "table" and type(ui.ShowsTrackerButton) == "function"
    and type(ui.BindPlayButton) == "function" and type(s) == "table" and type(s.DressBoxButton) == "function"
    and loaded("EllesmereUIQuestTracker") and true or false
end
function SP.DressSlot(slot, id)
  local b = slotBtn[slot]
  if not (id and SP.Has(id)) or SP.EllesmereDressesRows() then
    if b then b:Hide() end
    return false
  end
  if not b then
    b = button(slot, 14)
    b:SetPoint("RIGHT", slot, "RIGHT", 0, 0)
    b:SetFrameLevel((slot:GetFrameLevel() or 1) + 3)   -- (above Questicus' route-step mark)
    slotBtn[slot] = b
  end
  b.quest = id
  paint(b)
  b:Show()
  return true
end

-- the guide's current step card: the button at its bottom left, for the step's quest
local guideBtn
-- the voice button in the step box, while it is there
function SP.GuideButton() return guideBtn and guideBtn:IsShown() and guideBtn or nil end
function SP.DressGuide()
  local f = Q.Guide and Q.Guide.Frame and Q.Guide.Frame()
  local cur = f and Q.Guide.Card and Q.Guide.Card()
  if not cur then return end
  local _, s = Q.Guide:Target()
  local id = s and ({ accept = true, complete = true, turnin = true })[s.type] and (s.quests and s.quests[1] or s.id)
  id = tonumber(id)
  if not (id and SP.Has(id)) then if guideBtn then guideBtn:Hide() end return end
  if not guideBtn then
    guideBtn = button(cur, 18)
    guideBtn:SetPoint("BOTTOMLEFT", 6, 5)
  end
  guideBtn.quest = id
  paint(guideBtn)
  guideBtn:Show()
end

-- ------------------------------------------------------------------ keeping up
local hooked
local function hook()
  if hooked then return end
  local s = S()
  if not (s and s.RegisterCallback) then return end
  hooked = true
  pcall(s.RegisterCallback, s, "AUDIO_CHANGED", function() Q.Throttle("spoken", 0.2, SP.Repaint) end)
  pcall(s.RegisterCallback, s, "PART_SWITCHED", function()
    Q.After(0, function()
      if Q.Tracker and Q.Tracker.Refresh then Q.Tracker:Refresh() end
      if Q.Ellesmere and Q.Ellesmere.RefreshRows then Q.Ellesmere.RefreshRows() end
      SP.DressGuide()
    end)
  end)
  -- Spoken's tracker button setting switched: Spoken re-sweeps its own buttons, Questicus its own
  local vo = quests()
  local ui = vo and rawget(vo, "QuestOverlayUI")
  if type(ui) == "table" and type(ui.UpdateTrackerButtons) == "function" and hooksecurefunc then
    pcall(hooksecurefunc, ui, "UpdateTrackerButtons", function()
      Q.After(0, function()
        if Q.Tracker and Q.Tracker.Refresh then Q.Tracker:Refresh() end
        SP.DressGuide()
      end)
    end)
  end
  -- Spoken_Quests loads its voice packs after login: the buttons come once they're there
  pcall(s.RegisterCallback, s, "VOICE_PACKS_LOADED", function()
    Q.After(0, function()
      if Q.Tracker and Q.Tracker.Refresh then Q.Tracker:Refresh() end
      if Q.Ellesmere and Q.Ellesmere.RefreshRows then Q.Ellesmere.RefreshRows() end
      SP.DressGuide()
    end)
  end)
end
Q:On("PLAYER_LOGIN", function()
  Q.After(2, function()
    hook()
    if S() then
      if Q.Tracker and Q.Tracker.Refresh then pcall(Q.Tracker.Refresh, Q.Tracker) end
      SP.DressGuide()
    end
  end)
end)
Q:On("QC_TARGET_CHANGED", function() if S() then Q.After(0, SP.DressGuide) end end)
Q:On("QC_PLAN_UPDATED", function() if S() then Q.After(0, SP.DressGuide) end end)
Q:Command("spoken", "Spoken's play buttons in Questicus on / off", function()
  Q.db.spoken = Q.db.spoken == false
  Q:Print(L["Spoken buttons: "] .. (Q.db.spoken == false and L["off"] or L["on"]))
  if Q.Tracker and Q.Tracker.Refresh then Q.Tracker:Refresh() end
  SP.DressGuide()
end)
