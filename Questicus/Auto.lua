-- Questicus helpers at quest NPCs: turn in every finished quest, accept the quests on your route, take the best reward, and keep going until the NPC has nothing left.
-- Hold Shift while talking to an NPC to do it yourself.
local Q = Questicus
local L = Q.L
local QS, G = Q.Quests, Q.Gear

local function paused() return (IsShiftKeyDown and IsShiftKeyDown()) or (Q.CollectOnly and Q.CollectOnly()) end

-- only quests the route has you pick up: an "accept" step for it anywhere in the planned route (60 steps),
-- or one you added yourself. (It used to take any quest the survey allows, so NPCs handed you quests
-- the route had left out - too far, too slow, grey, another zone - and they sat in your log.)
local function onRoute(id)
  local P = Q.Planner
  local steps = P and P.steps
  if not steps then return nil end                     -- no route worked out yet
  for _, s in ipairs(steps) do
    if s.type == "accept" or s.stop and s.stop.kind == "accept" then
      for _, q in ipairs(s.quests or {}) do if q == id then return true end end
    end
    -- (a dungeon run's pick-ups inside: Returning the Lost Satchel from Maur Grimtotem's body)
    for _, part in ipairs(s.inside or {}) do
      if part.step.type == "accept" then
        for _, q in ipairs(part.step.quests or {}) do if q == id then return true end end
      end
    end
  end
  return false
end
Q.AutoOnRoute = onRoute

local function wanted(id)
  if not id or id == 0 then return false end
  if Q.char.skipped[id] then return false end
  if QS:Info(id) == nil then return false end
  -- library books: the one you carry, the reward you've earned
  if Q.Books and Q.Books.Handles(id) then return Q.Books.AutoWanted(id) end
  if Q.char.forced and Q.char.forced[id] then return true end   -- you added it yourself
  -- left out by your settings (dungeon quests off, elites with solo only, escort / PvP off ...)
  local P = Q.Planner
  -- an unsolved secret's quest (off the route because its giver rarely shows up - T-0025 / T-0028): you found
  -- the giver, so take it like any quest your settings allow
  if Q.Secrets and Q.Secrets.HiddenGiver and Q.Secrets.HiddenGiver(id) then
    return not (P and P.Excluded and P.Excluded(id))
  end
  if P and P.OptedOut and P.OptedOut(id) then return false end
  if P and P.Excluded and P.Excluded(id) then return false end
  local r = onRoute(id)
  if r == nil then return true end                      -- (before the first route: the survey decides)
  return r
end

local function after(fn) Q.After(0.05, function() if not paused() then fn() end end) end

-- ------------------------------------------------------------------ gossip (modern NPC dialog)
local function npcKey()
  return Q.UnitKey("npc")
end

local function gossip()
  if not C_GossipInfo then return end
  local pr = Q.prefs
  -- learn which route quests this NPC does NOT offer (missing prerequisites in the data)
  if C_GossipInfo.GetAvailableQuests then
    local offered = {}
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
      offered[q.questID] = true
      if not Q.ENGLISH then Q.Data.LearnName("q", q.questID, q.title) end
    end
    QS:NotOffered(npcKey(), offered)
  end
  if pr.autoTurnIn and C_GossipInfo.GetActiveQuests then
    for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
      if q.isComplete then return C_GossipInfo.SelectActiveQuest(q.questID) end
    end
  end
  if pr.autoAccept and C_GossipInfo.GetAvailableQuests then
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
      if wanted(q.questID) then return C_GossipInfo.SelectAvailableQuest(q.questID) end
    end
  end
end

-- ------------------------------------------------------------------ greeting (old quest-list dialog)
local function greeting()
  local pr = Q.prefs
  if GetAvailableQuestInfo then
    local offered = {}
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
      local id = select(5, GetAvailableQuestInfo(i))
      if id then offered[id] = true end
    end
    QS:NotOffered(npcKey(), offered)
  end
  if pr.autoTurnIn then
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
      local _, complete = GetActiveTitle(i)
      if complete then return SelectActiveQuest(i) end
    end
  end
  if pr.autoAccept then
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
      local id = GetAvailableQuestInfo and select(5, GetAvailableQuestInfo(i))
      if wanted(id) then return SelectAvailableQuest(i) end
    end
  end
end

Q:On("GOSSIP_SHOW", function() if not paused() then after(gossip) end end)
Q:On("QUEST_GREETING", function() if not paused() then after(greeting) end end)

-- an escort: the NPC sets off as soon as it's accepted
-- The data's flags ("party accept" + "scripted event") also fit quests that aren't escorts at all
-- (Scarlet Diversions: burn a tent, plant a banner). So on an English client the quest's own text
-- decides: an escort / event that starts on accept talks about escorting, protecting, keeping
-- someone alive, an escape ... The verdict is remembered per quest (P.LearnEscort) for the route.
local ESCORT_WORDS = { "escort", "accompan", "protect", "keep me alive", "keep him alive", "keep her alive",
  "keep them alive", "keep us alive", "escape", "safely", "guard me", "guard us", "defend", "follow me",
  "lead me", "lead us", "get me out", "get us out", "watch my back", "ambush", "see me to", "see us to" }
local function escortText()
  local d = GetQuestText and GetQuestText()
  local o = GetObjectiveText and GetObjectiveText()
  if type(d) ~= "string" or type(o) ~= "string" or Q.Secret(d) or Q.Secret(o) then return nil end
  local t = (d .. " " .. o):lower()
  if t:gsub("%s", "") == "" then return nil end
  for _, w in ipairs(ESCORT_WORDS) do if t:find(w, 1, true) then return true, t end end
  return false, t
end
local function isEscort(id)
  local P = Q.Planner
  local flagged = id and P and P.StaticKind and P.StaticKind(id) == "escort"
  if Q.ENGLISH then
    local ev, t = escortText()
    if ev ~= nil then
      if flagged then
        if P.LearnEscort then P.LearnEscort(id, ev) end
        return ev
      end
      return t:find("escort", 1, true) ~= nil
    end
  end
  if id and P and P.Kind and P.Kind(id) == "escort" then return true end
  return false
end
Q.IsEscortDetail = isEscort

Q:On("QUEST_DETAIL", function()
  local id = GetQuestID and GetQuestID()
  if Q.CollectOnly and Q.CollectOnly() then return end
  -- an escort is never accepted on its own: a card beside the quest window asks first
  if id and isEscort(id) then
    Q.After(0.05, function() Q.ConfirmEscort(id) end)
    return
  end
  if paused() or not Q.prefs.autoAccept then return end
  if wanted(id) then after(function() AcceptQuest() end) end
end)

-- (an escort a group member started: the game asks you itself - Questicus never confirms it for you)

-- ------------------------------------------------------------------ confirm an escort
local escCard
function Q.ConfirmEscort(id)
  local T = Q.T
  if not escCard then
    escCard = T.Window("QuesticusEscortConfirm", 300, 124, "Escort quest", nil)
    escCard:SetFrameStrata("DIALOG")
    escCard.text = T.Text(escCard, 12, T.c.text)
    escCard.text:SetPoint("TOPLEFT", 14, -32)
    escCard.text:SetPoint("RIGHT", -14, 0)
    escCard.text:SetJustifyH("LEFT")
    escCard.go = T.Button(escCard, L["Start escort"], 104, 22)
    escCard.go:SetPoint("BOTTOMLEFT", 14, 12)
    escCard.go:SetScript("OnClick", function()
      escCard:Hide()
      if QuestFrame and QuestFrame:IsShown() and AcceptQuest then AcceptQuest() end
    end)
    escCard.no = T.Button(escCard, L["Not now"], 90, 22)
    escCard.no:SetPoint("LEFT", escCard.go, "RIGHT", 8, 0)
    escCard.no:SetScript("OnClick", function()
      escCard:Hide()
      if DeclineQuest then DeclineQuest() end
    end)
    escCard:RegisterEvent("QUEST_FINISHED")
    escCard:SetScript("OnEvent", function(self) self:Hide() end)
  end
  local info = QS:Info(id)
  escCard.text:SetText(Q.Color("5cff6a", (info and info.title) or L["This escort"]) .. "\n" ..
    Q.Color("c0c0c0", L["Starts as soon as you accept: follow them and keep them alive. Ready?"]))
  escCard:ClearAllPoints()
  if QuestFrame and QuestFrame:IsShown() then
    escCard:SetPoint("TOPLEFT", QuestFrame, "TOPRIGHT", 8, -40)
  else
    escCard:SetPoint("CENTER", 0, 120)
  end
  escCard:Show()
end

-- (one that costs money: the game's own button asks first)
local function costs() local ok, n = pcall(GetQuestMoneyToGet or function() return 0 end); return ok and not Q.Secret(n) and (tonumber(n) or 0) > 0 end
Q:On("QUEST_PROGRESS", function()
  if paused() or not Q.prefs.autoTurnIn or costs() then return end
  if IsQuestCompletable and IsQuestCompletable() then after(function() CompleteQuest() end) end
end)

-- does the reward choice teach a profession? Forever's starting quests offer "Mining for Dummies",
-- "Wild Harvest", "Pelt Collecting for Beginners" ...: the book's name, its tooltip ("Use: Teaches you
-- Mining") or its kind (recipe / profession item) gives it away
local PROFS = { "mining", "herbalism", "skinning", "alchemy", "blacksmithing", "enchanting", "engineering",
  "leatherworking", "tailoring", "jewelcrafting", "inscription", "cooking", "fishing", "first aid", "archaeology" }
local function teaches(text)
  if type(text) ~= "string" or Q.Secret(text) then return false end
  local t = text:lower()
  if t:find("for dummies", 1, true) or t:find("for beginners", 1, true) then return true end
  if t:find("teaches you", 1, true) or t:find("learn ", 1, true) then
    for _, p in ipairs(PROFS) do if t:find(p, 1, true) then return true end end
  end
  return false
end
local function choiceTeaches(i)
  local name = GetQuestItemInfo and GetQuestItemInfo("choice", i)
  if teaches(name) then return true end
  local link = GetQuestItemLink and GetQuestItemLink("choice", i)
  local id = type(link) == "string" and not Q.Secret(link) and tonumber(link:match("item:(%d+)"))
  if not id then return false end
  if teaches(Q.GetItemInfo and Q.GetItemInfo(id)) then return true end
  local cls = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
  if cls == 9 then return true end                       -- recipes / profession books
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    for _, l in ipairs(ok and data and data.lines or {}) do
      if teaches(l.leftText) then return true end
    end
  end
  return false
end
function Q.ProfessionChoice(n)
  for i = 1, n or 0 do
    if choiceTeaches(i) then return true end
  end
  return false
end

local rewardOpen = false          -- (a quest's reward page is up)
Q:On("QUEST_COMPLETE", function()
  if paused() or not Q.prefs.autoTurnIn or costs() then return end
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  if n <= 1 then return after(function() GetQuestReward(n) end) end
  if not Q.prefs.autoReward then return end
  -- a choice of professions (Forever's starting quests: "Mining for Dummies", "Herbalism for
  -- Dummies" ...): yours to pick, never picked for you
  if Q.ProfessionChoice and Q.ProfessionChoice(n) then
    Q:Print(L["pick the profession you want from the rewards - Questicus leaves that choice to you"])
    return
  end
  local quest, tries = GetQuestID and GetQuestID() or 0, 0
  rewardOpen = true
  local function pick()
    -- (closed, or another quest, while a reward was loading)
    if tries > 0 and (not rewardOpen or (GetQuestID and GetQuestID() or 0) ~= quest or not Q.prefs.autoReward or paused()) then return end
    local i, isUpgrade, _, loading, gain = G:BestChoice()
    -- (the game is still fetching a reward or something you wear: ask again a few times, then it's yours to choose)
    if loading and tries < 6 then tries = tries + 1; Q.After(0.4, pick); return end
    if not i then return end
    -- never handed in on its own: you confirm the pick (or choose another in the quest window)
    Q.ConfirmReward(i, isUpgrade, gain)
  end
  pick()
end)
Q:On("QUEST_FINISHED", function() rewardOpen = false end)

-- ------------------------------------------------------------------ confirm the reward
-- A small card beside the quest window: the reward Questicus would pick, why, and two buttons.
-- "Take it" hands the quest in with it; "I'll choose" leaves the quest window to you.
local confirm
function Q.ConfirmReward(i, isUpgrade, gain)
  local T = Q.T
  if not confirm then
    confirm = T.Window("QuesticusRewardConfirm", 300, 118, "Quest reward", nil)
    confirm:SetFrameStrata("DIALOG")
    confirm.item = CreateFrame("Button", nil, confirm)
    confirm.item:SetSize(34, 34)
    confirm.item:SetPoint("TOPLEFT", 14, -34)
    confirm.item.tex = confirm.item:CreateTexture(nil, "ARTWORK")
    confirm.item.tex:SetAllPoints()
    confirm.item:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetQuestItem then GameTooltip:SetQuestItem("choice", confirm.index) end
      GameTooltip:Show()
    end)
    confirm.item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    confirm.text = T.Text(confirm, 12, T.c.text)
    confirm.text:SetPoint("TOPLEFT", confirm.item, "TOPRIGHT", 8, 0)
    confirm.text:SetPoint("RIGHT", -14, 0)
    confirm.text:SetJustifyH("LEFT")
    confirm.take = T.Button(confirm, L["Take it"], 96, 22)
    confirm.take:SetPoint("BOTTOMLEFT", 14, 12)
    confirm.take:SetScript("OnClick", function()
      local idx = confirm.index
      confirm:Hide()
      if idx and QuestFrame and QuestFrame:IsShown() then GetQuestReward(idx) end
    end)
    confirm.mine = T.Button(confirm, L["I'll choose"], 96, 22)
    confirm.mine:SetPoint("LEFT", confirm.take, "RIGHT", 8, 0)
    confirm.mine:SetScript("OnClick", function() confirm:Hide() end)
    -- (gone with the quest window)
    confirm:RegisterEvent("QUEST_FINISHED")
    confirm:SetScript("OnEvent", function(self) self:Hide() end)
  end
  confirm.index = i
  local name, tex = GetQuestItemInfo("choice", i)
  local link = GetQuestItemLink("choice", i)
  confirm.item.tex:SetTexture(tex or 134400)
  confirm.text:SetText((link or name or L["This reward"]) .. "\n" ..
    (isUpgrade and Q.Color("40ff40", L("An upgrade: %s", Q.Gear.Points(gain)))
      or Q.Color("c0c0c0", L["No upgrade among the rewards - this one sells for the most"])))
  confirm:ClearAllPoints()
  if QuestFrame and QuestFrame:IsShown() then
    confirm:SetPoint("TOPLEFT", QuestFrame, "TOPRIGHT", 8, -40)
  else
    confirm:SetPoint("CENTER", 0, 120)
  end
  confirm:Show()
end

-- after a quest is accepted or handed in the NPC often still has more: carry on with the list
Q:On("QUEST_FINISHED", function()
  Q.After(0.25, function()
    if paused() then return end
    if GossipFrame and GossipFrame:IsShown() then gossip()
    elseif QuestFrameGreetingPanel and QuestFrameGreetingPanel:IsShown() then greeting() end
  end)
end)

-- two quest-automation addons fight over the same NPC window (one accepts, the other closes it)
Q:On("QC_READY", function()
  local others = { "SmartQuestAutomation", "AutoTurnIn", "QuickQuest" }
  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  for _, name in ipairs(others) do
    if isLoaded and isLoaded(name) and (Q.prefs.autoAccept or Q.prefs.autoTurnIn) then
      Q:Print("|cffff6152" .. L("%s is also automating quests.", name) .. "|r " ..
        L("Two of them at once fight over the NPC window, so quests get picked up or handed in only sometimes. Turn one off: disable %s, or Questicus' auto accept / turn-in in /qc options.", name))
    end
  end
end)
