-- The end of a dungeon run: what to do before everybody is gone (user 2026-12-24: "suggest hearthing if not on cooldown or if there is
-- a mage that is level 40 or higher to ask the mage for a portal" ... "thank everyone for the run and to have a goodnight or day" ...
-- "if you looted a lockedbox and there is a rogue 18 or higher add another button to ask rogue for a lockpick before they go").
-- Nothing is said by itself: only a click writes to the group, and the button's tooltip shows the words. Drawn by the dungeon window
-- in every size (RunWindow.lua) and by the quick look of the tucked one (TuckRun.lua).
local Q = Questicus
local L = Q.L
local T, P, RG, RW = Q.T, Q.Planner, Q.RunGuide, Q.RunWindow
local ceil = math.ceil
local RO = {}
Q.RunOut = RO

RO.MAGE, RO.ROGUE, RO.AGAIN = 40, 18, 20
local ROW, HEAD = 25, 24
local HS = "Interface\\Icons\\INV_Misc_Rune_01"

-- is it over? the "head out" step, or all are dead; not in a dungeon nobody has died in
function RO.Over(board)
  if not (board and (board.dead or 0) > 0) then return false end
  if board.dead >= (board.all or 0) then return true end
  for _, s in ipairs(P.steps or {}) do if s.run and s.stop and s.stop.kind == "leave" then return true end end
  return false
end

-- ------------------------------------------------------------------ who is with you
local function plain(v) return v ~= nil and not Q.Secret(v) and v or nil end
-- the member of this class with the highest level (from `least` on), who is online: name, level
local function member(class, least)
  local raid = IsInRaid and IsInRaid()
  local n = raid and (GetNumGroupMembers and GetNumGroupMembers() or 0) or 4
  local who, top
  for i = 1, n do
    local u = (raid and "raid" or "party") .. i
    if UnitExists and UnitExists(u) and not (UnitIsUnit and plain(UnitIsUnit(u, "player"))) then
      local ok, _, cls = pcall(UnitClass, u)
      local lv = plain(UnitLevel(u))
      local on = not UnitIsConnected or plain(UnitIsConnected(u))
      local name = Q.Party.Short(UnitName(u))
      if ok and plain(cls) == class and on and name and type(lv) == "number" and lv >= least and lv > (top or 0) then who, top = name, lv end
    end
  end
  return who, top
end

-- ------------------------------------------------------------------ locked boxes in your bags
-- (the game's tooltip says "Locked" until somebody opened it; these are the ones known, for a client without that tooltip)
local BOX = {}
for _, id in ipairs({ 4632, 4633, 4634, 4636, 4637, 4638, 5758, 5759, 5760, 16882, 16883, 16884, 16885 }) do BOX[id] = true end
local boxes, stale, looked = {}, true, 0
-- true / false, nil: the game doesn't say (yet)
local function locked(bag, slot)
  if not (C_TooltipInfo and C_TooltipInfo.GetBagItem and type(LOCKED) == "string") then return nil end
  local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
  local lines = ok and type(data) == "table" and data.lines
  if type(lines) ~= "table" or #lines == 0 then return nil end
  for _, l in ipairs(lines) do
    local t = plain(l.leftText)
    if type(t) == "string" and t == LOCKED then return true end
  end
  return false
end
-- -> { { id, link }, ... }: every kind once
local function lockboxes()
  -- (an opened box may not count as a change of your bags: looked at again now and then)
  local t = GetTime and GetTime() or 0
  if not stale and t - looked < 5 then return boxes end
  stale, looked = false, t
  local out, seen = {}, {}
  local C = C_Container
  if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
    for bag = 0, 4 do
      for slot = 1, plain(C.GetContainerNumSlots(bag)) or 0 do
        local ok, i = pcall(C.GetContainerItemInfo, bag, slot)
        local id = ok and type(i) == "table" and plain(i.itemID)
        if id and not seen[id] and (BOX[id] or plain(i.hasLoot) == true) then
          local is = locked(bag, slot)
          if is or is == nil and BOX[id] then seen[id] = true; out[#out + 1] = { id = id, link = plain(i.hyperlink) } end
        end
      end
    end
  end
  boxes = out
  return out
end
Q:On("BAG_UPDATE_DELAYED", function() stale = true end)

-- ------------------------------------------------------------------ what is said
-- the group's chat; true = sent
local function say(text)
  local ch = Q.Party.Channel()
  local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
  if not (ch and send) then return false end
  local shut = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  if shut and shut() == true then Q:Print(L["The game doesn't let addons write in chat right now - try again in a moment."]); return false end
  return (pcall(send, text, ch))
end
RO.Say = say
-- 18:00 to 5:00 on your clock
function RO.Night()
  local h = date and tonumber(date("%H"))
  return h ~= nil and (h >= 18 or h < 5)
end
function RO.ThanksText()
  return RO.Night() and L["Thanks for the run, everyone! Have a good night!"] or L["Thanks for the run, everyone! Have a good day!"]
end
function RO.PortalText(who, city) return L("%s, could you open a portal to %s for me before you go, please?", who, city) end
function RO.LockText(who, list)
  if #list > 1 then return L("%s, could you pick the locks of a few lockboxes for me before you go, please?", who) end
  local text = L("%s, could you pick the lock of %s for me before you go, please?", who, list[1].link or T.Kit.ItemLook(list[1].id))
  -- (a chat line holds 255 bytes)
  if #text > 255 then text = L("%s, could you pick the lock of %s for me before you go, please?", who, (T.Kit.ItemLook(list[1].id))) end
  return text
end

-- when somebody was asked for something: the button rests a while
local asked = {}
local function now() return GetTime and GetTime() or 0 end
local function rests(k) return asked[k] ~= nil and now() - asked[k] < RO.AGAIN end
-- drawn again where it is
local function again()
  RW.Soon(0.05)
  if Q.Tuck.RunAgain then Q.Tuck.RunAgain() end
end
local function ask(k, text) if not rests(k) and say(text) then asked[k] = now(); again() end end

-- ------------------------------------------------------------------ the cities a mage of your side can send you to
local LATE = 50
function RO.Cities(level)
  local out = {}
  for _, c in ipairs(Q.Flight.PORTS[Q.player and Q.player.faction] or {}) do
    if level >= (c.late and LATE or RO.MAGE) then
      local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(c[1])
      out[#out + 1] = info and type(info.name) == "string" and info.name or c[3]
    end
  end
  return out
end

-- once a run (a dungeon with wings has a run for each of them)
local function runKey() local r = Q.Runs and Q.Runs:Current(); return r and r.start or 0 end
function RO.Thanked() return RG.State().thanked == runKey() end

-- ------------------------------------------------------------------ the lines
-- -> { { key, text, tip, fn, icon, hearth = true (the secure button), dim = true (only a text),
--      home = true (under "Head home", the last of them) }, ... }
local function tipOf(head, text) return { head, L("Writes to your group: \"%s\"", text) } end
function RO.Items()
  local out = {}
  local class = Q.player and Q.player.class
  local group = Q.Party.Channel() ~= nil
  -- the lockbox first: the rogue is gone soonest
  local rogue = group and class ~= "ROGUE" and member("ROGUE", RO.ROGUE)
  local list = rogue and lockboxes() or {}
  if #list > 0 then
    local k, text = "lock" .. rogue, RO.LockText(rogue, list)
    local tip = tipOf(L["Pick the lock"], text)
    tip[3] = L["Then open a trade and put the box in the bottom slot (\"will not be traded\")."]
    out[1] = { key = k, icon = 134344, text = rests(k) and L("%s was asked", rogue) or L("Ask %s to open your lockbox", rogue), dim = rests(k), tip = tip,
      fn = function() ask(k, text) end }
  end
  if group then
    local said = RO.Thanked()
    local text = RO.ThanksText()
    out[#out + 1] = { key = "thanks", icon = "Interface\\Icons\\INV_Misc_Note_01", dim = said, tip = tipOf(L["Thank everyone"], text),
      text = said and L["You thanked everyone"] or RO.Night() and L["Say thanks and good night"] or L["Say thanks and have a good day"],
      fn = function() if not RO.Thanked() and say(RO.ThanksText()) then RG.State().thanked = runKey(); again() end end }
  end
  local mage, level = nil, nil
  if group and class ~= "MAGE" then mage, level = member("MAGE", RO.MAGE) end
  local cities = mage and RO.Cities(level) or {}
  if #cities > 0 then
    local k = "port" .. mage
    out[#out + 1] = { key = k .. #cities, icon = "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar", dim = rests(k), text = rests(k) and L("%s was asked", mage) or L("Ask %s for a portal", mage),
      tip = { L["Portal"], L["Click: pick the city. Questicus asks in your group's chat."], L["Have the gold ready: a portal costs the mage a rune."] },
      fn = function(b)
        local items = {}
        for i, city in ipairs(cities) do
          local text = RO.PortalText(mage, city)
          items[i] = { city, L("Writes to your group: \"%s\"", text), function() ask(k, text) end }
        end
        RW.Popup(b, items)
      end }
  end
  -- (under 2 seconds: what every spell leaves on it)
  local cd = Q.Flight:HearthCooldown()
  if cd then
    local h = Q.Flight:Hearth()
    local inn = h and h.name or GetBindLocation and plain(GetBindLocation()) or L["your inn"]
    if cd < 2 then out[#out + 1] = { key = "hearth", icon = HS, home = true, hearth = true, text = L("Hearth to %s", inn) }
    else out[#out + 1] = { key = "hearth" .. ceil(cd / 60), icon = HS, home = true, dim = true, text = L("Hearthstone ready in %d min", ceil(cd / 60)) } end
  end
  return out
end
local function sigOf(items)
  local t = {}
  for i, it in ipairs(items) do t[i] = it.key .. (it.dim and "-" or "+") .. it.text end
  return table.concat(t, "|")
end

-- the game's own button lies over this one: only a real click may use an item
local made = 0
local function hearthButton(c)
  made = made + 1
  local b = T.Button(c.body, "", 100, 21)
  b.tip = "Use your Hearthstone"
  if Q.SecureOverlay then
    Q.SecureOverlay(b, "QuesticusRunHearth" .. made, function() return "/use item:" .. (Q.Flight.HS_ITEM or 6948) end,
      L["Can't use it from here in combat - use your Hearthstone from your bags."])
  end
  return b
end
-- the headline over line i, nil: it goes on. The hearthstone is the way out, nothing to do before it (user 2026-12-24: "this
-- shouldn't be in the before you go")
local function headOf(items, i)
  local home = items[i].home or false
  if i > 1 and (items[i - 1].home or false) == home then return nil end
  return home and L["Head home"] or L["Before you go"]
end
function RO.Height()
  local items = RO.Items()
  local h = #items * ROW
  for i = 1, #items do if headOf(items, i) then h = h + HEAD end end
  return h > 0 and h + 5 or 0
end
-- draws them from y on; returns where they end
function RO.Draw(c, y, w)
  local items = RO.Items()
  RO.sig, RO.shown = sigOf(items), true
  if #items == 0 then return y end
  y = y + 2
  for i, it in ipairs(items) do
    local head = headOf(items, i)
    if head then c:Text(12, y + 5, w - 24, head, 12, "gold"); y = y + HEAD end
    c:Icon(12, y + 2, 17, it.icon, nil, it.dim and { grey = true, alpha = 0.6 } or nil)
    if it.dim then c:Text(37, y + 4, w - 47, it.text, 12, "dim")
    elseif it.hearth then
      local b = c:Take("hearth", hearthButton)
      b:SetFrameLevel(c.lv + 12)
      b:SetSize(w - 45, 21)
      b:SetPoint("TOPLEFT", c.body, "TOPLEFT", 35, -y)
      b.label:SetWidth(w - 55); b.label:SetWordWrap(false)
      b.label:SetText(it.text)
    else c:Button(35, y, w - 45, 21, it.text, it.fn, { tip = it.tip }) end
    y = y + ROW
  end
  return y + 3
end
-- once a second while the window or the quick look shows them: somebody left, the hearthstone is ready, a box is open
function RO.Check(repaint)
  if RO.shown and sigOf(RO.Items()) ~= RO.sig then repaint(0.05) end
end
