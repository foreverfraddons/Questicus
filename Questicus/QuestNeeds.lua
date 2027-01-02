-- What a quest needs you to bring along, though its own list of objectives doesn't say so (bug job T-0049, a player at the lava lake in Un'Goro: "Doing
-- Fire Plume Forged and needed 2 Thorium bars before I went to the mountain fire pit area. Would be nice to be routed to auction house or something
-- first"). While something is missing the quest's own step waits, and the route goes where it can be had first: your mailbox, your bank, somebody who sells it, the
-- auction house of your side. "Skip for now" on that step: on without it. Nothing is bought here.
local Q = Questicus
local L = Q.L
local D, QS, P, PG = Q.Data, Q.Quests, Q.Planner, Q.ProfGuide
local max = math.max
local QN = {}
Q.QuestNeeds = QN
local function now() return GetTime and GetTime() or 0 end

-- [quest] = "item:how many ...": checked by hand with the quest's own text. ("You need two bars of thorium": 5801 is the Alliance's, 5802 the Horde's)
QN.LIST = { [5801] = "12359:2", [5802] = "12359:2" }

-- ------------------------------------------------------------------ what it needs
local listed = {}
-- { { item, how many }, ... } or nil
function QN.Of(id)
  local s = QN.LIST[id]
  if s and not listed[id] then listed[id] = {}; for it, n in s:gmatch("(%d+):(%d+)") do table.insert(listed[id], { tonumber(it), tonumber(n) }) end end
  return s and listed[id] or nil
end
-- nil: the game doesn't tell
local function count(item, bank)
  local f = C_Item and C_Item.GetItemCount or GetItemCount
  local ok, n = pcall(f or error, item, bank)
  return ok and not Q.Secret(n) and type(n) == "number" and n or nil
end
-- what isn't in your bags: { { item, need, have, bank, mail, left = to be got after both }, ... } or nil
function QN.Missing(id)
  local list = QN.Of(id)
  local e = QS.log[id]
  if not list or e and e.complete or QS.done[id] then return nil end
  local out
  for _, x in ipairs(list) do
    local have, all = count(x[1], false), count(x[1], true)
    if not (have and all) then return nil end
    if have < x[2] then
      local bank = max(0, all - have)
      local mail = Q.MailWatch.In(x[1])
      out = out or {}
      out[#out + 1] = { item = x[1], need = x[2], have = have, bank = bank, mail = mail, left = max(0, x[2] - have - bank - mail) }
    end
  end
  return out
end

-- ------------------------------------------------------------------ where to get it
-- (the mailbox last: one trip, when all of it is bought)
local STAGES = { "bank", "vendor", "auction", "mail" }
local function key(id, stage) return "bring:" .. id .. ":" .. stage end
-- you said "without it"
local function off(id)
  local no = Q.char.noTask
  for _, s in ipairs(STAGES) do local k = key(id, s); if P.later["task" .. k] or no and no[k] then return true end end
  return false
end
local function fromVendor(item, n)
  local _, how = PG.Price(item)
  if how ~= "vendor" then return nil end
  local who, p = PG.Seller(item, n)
  return who, p
end
-- the nearest mailbox on this continent that isn't the other side's
local function mailbox(from)
  local list = D.db.spf and D.db.spf.Mailboxes
  if not from or type(list) ~= "table" then return nil end
  local foe = Q.player.faction == "H" and "a" or Q.player.faction == "A" and "h" or "?"
  local best, bd
  for _, r in pairs(list) do
    if type(r) == "table" and r.map == from.i and tonumber(r.x) and tonumber(r.y) and (D.db.mside and D.db.mside[r.id] or "") ~= foe then
      local d = (r.x - from.x) ^ 2 + (r.y - from.y) ^ 2
      if not bd or d < bd or d == bd and (r.id or 0) < (best.id or 0) then best, bd = r, d end
    end
  end
  return best and { i = best.map, x = best.x, y = best.y } or nil
end
-- (the same place is asked for many times while a route is worked out)
local memo, kept = {}, 0
local function place(stage, from)
  local k = stage .. (Q.player.faction or "") .. (from and (from.i .. ":" .. math.floor(from.x / 50) .. ":" .. math.floor(from.y / 50)) or "")
  local m = memo[k]
  if m and now() - m.t < 60 then return m.p, m.name end
  local p, name
  if stage == "mail" then p = mailbox(from)
  elseif stage == "bank" then
    local l = {}
    for _, q in ipairs(Q.Books.BankerPoints()) do if q.i and q.x and not q.dungeon then l[#l + 1] = { p = q } end end
    local e = P.NearestOfList(l, from)
    p = e and e.p
  else
    local who
    p, who = P.NearestOf(Q.Desk.Auctioneers(), D.Open, from)
    name = who and D:Name(who)
  end
  kept = kept + 1
  if kept > 200 then wipe(memo); kept = 0 end
  memo[k] = { t = now(), p = p, name = name }
  return p, name
end
local function amounts(l, f)
  local t = {}
  for _, x in ipairs(l) do t[#t + 1] = f(x) end
  return table.concat(t, ", ")
end
-- The next place to go for it: the task of the route's step, its spot; nil: nothing is missing, you go without, or nobody knows where.
-- st: the route as it is worked out (what is got there counts as got)
function QN.Next(id, st)
  if off(id) then return nil end
  local miss = QN.Missing(id)
  if not miss then return nil end
  local got = st and st.tasks or {}
  local at = { mail = {}, bank = {}, vendor = {}, auction = {} }
  for _, x in ipairs(miss) do
    local still = x.need - x.have
    if x.mail > 0 then table.insert(at.mail, { item = x.item, n = math.min(x.mail, still) }); still = max(0, still - x.mail) end
    if x.bank > 0 and still > 0 then table.insert(at.bank, { item = x.item, n = math.min(x.bank, still) }) end
    if x.left > 0 then
      local who, p = fromVendor(x.item, x.left)
      table.insert(who and at.vendor or at.auction, { item = x.item, n = x.left, who = who, p = p })
    end
  end
  local title = (QS:Info(id) or {}).title or "?"
  for _, stage in ipairs(STAGES) do
    local l = at[stage]
    local k = key(id, stage)
    if #l > 0 and not got[k] then
      local p, name
      if stage == "vendor" then
        -- (one of them after the other)
        p, name = l[1].p, D:Name("c" .. l[1].who)
        for i = #l, 2, -1 do if l[i].who ~= l[1].who then table.remove(l, i) end end
      else p, name = place(stage, st and st.pos) end
      if p then
        local function say(color)
          local what = amounts(l, function(x) local s = x.n .. " x " .. D:Name("i" .. x.item); return color and "|cff" .. Q.T.HEX.gold .. s .. "|r" or s end)
          if stage == "mail" then return L("Take out of your mailbox: %s", what) end
          if stage == "bank" then return L("Take out of your bank: %s", what) end
          return stage == "vendor" and L("Buy from %s: %s", name or "?", what) or L("Auction house: get %s", what)
        end
        -- (just bought: the mailbox is the next step)
        local fresh = false
        for _, x in ipairs(stage == "mail" and l or {}) do fresh = fresh or Q.MailWatch.Fresh(x.item) end
        return { key = k, bring = id, now = fresh or nil, sync = "complete:" .. id, text = say(true), short = say(), icon = "buy", quests = {}, items = l,
          tex = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(l[1].item) or nil,
          why = { L("%s can't be done without it, and your quest log doesn't count it.", title) },
          lines = { "  |cff" .. Q.T.HEX.dim .. L("For %s. Right-click the step: other ways to get it, or go on without it.", title) .. "|r" } }, p
      end
    end
  end
  return nil
end

-- what of it a vendor is to sell you: { { item, need, left }, ... } (VendorHelp.lua)
function QN.ToBuy(id)
  local out = {}
  for _, x in ipairs(not off(id) and QN.Missing(id) or {}) do if x.left > 0 and fromVendor(x.item, x.left) then out[#out + 1] = x end end
  return out
end

-- ------------------------------------------------------------------ on the route
local function tip(id, miss)
  return L("Bring these with you, %s needs them: %s.", (QS:Info(id) or {}).title or "?",
    amounts(miss, function(x) return x.need .. " x " .. D:Name("i" .. x.item) .. " (" .. L("%d of %d", x.have, x.need) .. ")" end))
end
-- On the step that takes the quest, and on its own step when you go without: "2 x Thorium Bar (0 of 2)". While it waits for them, also on every
-- other step in the zone where its work is: you are there, and it isn't among the next ones
function QN.Tip(s)
  if not (s and s.quests and D:Ready()) or s.task and s.task.bring then return nil end
  if s.type == "accept" or s.type == "complete" then
    for _, id in ipairs(s.quests) do
      local miss = QN.Missing(id)
      if miss then return tip(id, miss) end
    end
  end
  for id in pairs(QN.LIST) do
    local miss = s.point and QS.log[id] and not off(id) and not Q.char.skipped[id] and QN.Missing(id)
    if miss then
      local m = P.Meta(id)
      local at = m and m.lc and select(2, next(m.lc))
      local za = at and P.AreaOf(at)
      if za and P.AreaOf(s.point) == za then return tip(id, miss) end
    end
  end
end
-- your bags, bank or mail changed something about it since the route was worked out (QN.Mark)?
local last
local function sign()
  local t = {}
  for id in pairs(QN.LIST) do
    for _, x in ipairs(QS.log[id] and QN.Missing(id) or {}) do t[#t + 1] = id .. ":" .. x.item .. ":" .. x.have .. ":" .. x.bank .. ":" .. x.mail end
  end
  table.sort(t)
  return table.concat(t, " ")
end
function QN.Mark() last = sign() end
function QN.Changed() return last ~= nil and last ~= sign() end
-- (bought, or taken out: the bags may say so before the route knew what was missing, the mailbox never says it there)
local function again() if D:Ready() and Q.char and QN.Changed() then P:Replan(0.3) end end
for _, ev in ipairs({ "AUCTION_HOUSE_CLOSED", "MAIL_CLOSED", "BANKFRAME_CLOSED" }) do Q:On(ev, function() Q.After(0.5, again) end) end
-- (bought: on to the mailbox at once, with the auction house still open)
Q:On("QC_AH_BOUGHT", again)
