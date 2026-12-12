-- The Group finder button of a dungeon step: an invisible secure button over it presses the game's own group
-- finder button (addon code opening the group finder breaks it). Q.SecureOverlay: the same for any macro.
local Q = Questicus
local L = Q.L
local T = Q.T
local LF = {}
Q.LFG = LF
local cfg = function()
  Q.db.lfg = type(Q.db.lfg) == "table" and Q.db.lfg or {}
  local c = Q.db.lfg
  if c.playstyle == nil then c.playstyle = "relaxed" end
  if c.role == nil then c.role = "ask" end
  return c
end
LF.cfg = cfg

-- (the old "list me in the group finder" code - activity lookup, role prompt, 9 secure step buttons - is gone:
-- nothing used it, and addon code driving the group finder taints it. What's left: the Group finder button
-- over the guide's own one, and Q.SecureOverlay.)
local function microBtn() return _G.LFGMicroButton or _G.LFDMicroButton end
local function finderShown() return LFGParentFrame and LFGParentFrame:IsShown() end

-- ------------------------------------------------------------------ the Group finder button
-- Opens the game's group finder. Addon code can't open it itself without breaking it (its searches
-- then hang until /reload), so an invisible secure button lies over ours and presses the game's own
-- group finder (eye) button. It sits on UIParent and is moved / hidden only out of combat.
function LF.Overlay(btn)
  if btn.qcOverlay then return end
  local o = CreateFrame("Button", "QuesticusGroupFinderButton", UIParent, "SecureActionButtonTemplate")
  btn.qcOverlay = o
  -- (secure buttons act on the press or the release depending on the ActionButtonUseKeyDown setting:
  -- registered for both, the game uses the one that setting says)
  o:RegisterForClicks("AnyUp", "AnyDown")
  o:SetAttribute("type", "macro")
  o:Hide()
  o:SetScript("PreClick", function(self, _, down)
    if InCombatLockdown and InCombatLockdown() then return end
    local m = microBtn()
    -- (only one of press / release may run it, or the window opens and shuts again)
    local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
    local mine = (down and true or false) == (keyDown and true or false)
    self:SetAttribute("macrotext", (mine and m and m:GetName()) and ("/click " .. m:GetName()) or "")
  end)
  o:SetScript("PostClick", function(_, _, down)
    if not microBtn() then Q:Print(L["Couldn't find the game's group finder button - open it from the micro menu."]) end
    if down then return end
    C_Timer.After(0.4, function()
      if not finderShown() then
        local m = microBtn()
        Q:Print(L("The group finder didn't open (button %s, key-down %s).", tostring(m and m:GetName()),
          tostring(GetCVarBool and GetCVarBool("ActionButtonUseKeyDown"))))
      end
    end)
  end)
  o:SetScript("OnEnter", function() local f = btn:GetScript("OnEnter"); if f then f(btn) end end)
  o:SetScript("OnLeave", function() local f = btn:GetScript("OnLeave"); if f then f(btn) end end)
  local function place()
    if InCombatLockdown and InCombatLockdown() then return end
    if not btn:IsVisible() then if o:IsShown() then o:Hide() end; return end
    local l, b, w, h = btn:GetLeft(), btn:GetBottom(), btn:GetWidth(), btn:GetHeight()
    if not l then return end
    local s = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    o:ClearAllPoints()
    o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
    o:SetSize(w * s, h * s)
    -- (just above the button, whatever window it's in)
    if o:GetFrameStrata() ~= btn:GetFrameStrata() then o:SetFrameStrata(btn:GetFrameStrata()) end
    if o:GetFrameLevel() <= btn:GetFrameLevel() then o:SetFrameLevel(btn:GetFrameLevel() + 5) end
    if not o:IsShown() then o:Show() end
  end
  btn:HookScript("OnUpdate", place)
  btn:HookScript("OnHide", function() if not (InCombatLockdown and InCombatLockdown()) then o:Hide() end end)
  -- (in combat the overlay is hidden; a click then lands on the button itself)
  btn:SetScript("OnClick", function() Q:Print(L["The group finder can't be opened by Questicus in combat - try after the fight."]) end)
end

-- ------------------------------------------------------------------ any secure button over one of ours
-- Q.SecureOverlay(btn, name, macroFn, combatMsg): an invisible secure button lies over btn and runs the
-- macro text macroFn() returns (e.g. "/use item:6948") - things only a real click may do. Placed
-- and hidden only out of combat; in combat a click lands on btn itself and prints combatMsg.
function Q.SecureOverlay(btn, name, macroFn, combatMsg)
  if btn.qcOverlay then return btn.qcOverlay end
  local o = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
  btn.qcOverlay = o
  o:RegisterForClicks("AnyUp", "AnyDown")
  o:SetAttribute("type", "macro")
  o:Hide()
  o:SetScript("PreClick", function(self, _, down)
    if InCombatLockdown and InCombatLockdown() then return end
    local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
    local mine = (down and true or false) == (keyDown and true or false)
    self:SetAttribute("macrotext", mine and (macroFn() or "") or "")
  end)
  o:SetScript("OnEnter", function() local f = btn:GetScript("OnEnter"); if f then f(btn) end end)
  o:SetScript("OnLeave", function() local f = btn:GetScript("OnLeave"); if f then f(btn) end end)
  local function place()
    if InCombatLockdown and InCombatLockdown() then return end
    if not btn:IsVisible() then if o:IsShown() then o:Hide() end; return end
    local l, b, w, h = btn:GetLeft(), btn:GetBottom(), btn:GetWidth(), btn:GetHeight()
    if not l then return end
    local s = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    o:ClearAllPoints()
    o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
    o:SetSize(w * s, h * s)
    if o:GetFrameStrata() ~= btn:GetFrameStrata() then o:SetFrameStrata(btn:GetFrameStrata()) end
    if o:GetFrameLevel() <= btn:GetFrameLevel() then o:SetFrameLevel(btn:GetFrameLevel() + 5) end
    if not o:IsShown() then o:Show() end
  end
  btn:HookScript("OnUpdate", place)
  btn:HookScript("OnHide", function() if not (InCombatLockdown and InCombatLockdown()) then o:Hide() end end)
  btn:SetScript("OnClick", function() Q:Print(combatMsg or "Not in combat - try after the fight.") end)
  return o
end
