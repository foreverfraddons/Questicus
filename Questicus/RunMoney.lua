-- What a dungeon run brings in (user 2026-12-24: "include sellable loot value in the money total but provide a break down of all income sources
-- upon overing over the amount"): coins, quest rewards, trades, and what a vendor pays for everything you picked up. Runs.lua records it.
-- Loot sold to a vendor on the way counts once, as loot; what you put on isn't for sale and doesn't count.
local Q = Questicus
local L = Q.L
local R, D, T = Q.Runs, Q.Data, Q.T
local max, floor = math.max, math.floor

-- what a vendor pays for one; nil: not known yet (asked for)
local function sell(id)
  local v = select(11, Q.GetItemInfo(id))
  if type(v) == "number" and not Q.Secret(v) then return v end
  local p = D.db and D.db.iprice and D.db.iprice[id]
  if type(p) == "table" and tonumber(p[2]) then return tonumber(p[2]) end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end
R.SellPrice = sell
-- everything you picked up: { [item] = how many }. Runs from before this was counted: the green and better items of their loot list. 2nd: is
-- it all of it?
local function picked(run)
  if run.got then return run.got, not run.part end
  local me, got = Q.UnitName and Q.UnitName("player"), {}
  for _, l in ipairs(run.loot or {}) do if l.id and l.who == me then got[l.id] = (got[l.id] or 0) + (l.n or 1) end end
  return got, false
end
-- what you've put on of what you picked up (not what you wore before): { [item] = true }
local function wornOf(run)
  local out = {}
  if not (Q.Gear and Q.Gear.IsWornID) then return out end
  for id in pairs(run.got or {}) do if not (run.had and run.had[id]) and Q.Gear.IsWornID(id) then out[id] = true end end
  return out
end
-- where the money comes from: { total, coins, quest, trade, junk, junkN, items, itemsN, list = { { id, n, v }, best first }, wait = items
-- whose price isn't known yet, worn = pieces you put on, whole = every item was counted }. run.quest / run.trade: coins, run.qgot /
-- run.tgot: items they gave
function R.Income(run)
  local t = { total = 0, coins = 0, quest = 0, trade = 0, junk = 0, junkN = 0, items = 0, itemsN = 0, list = {}, wait = 0, worn = 0, whole = true }
  if not run then return t end
  local m = run.money or 0
  t.quest = math.min(m, run.quest or 0)
  t.trade = math.min(m - t.quest, run.trade or 0)
  t.coins = m - t.quest - t.trade
  local got, whole = picked(run)
  t.whole = whole
  -- (over: what you wore then; a run from before this was written down: nothing left out)
  local worn = run.ended and (run.wornEnd or {}) or wornOf(run)
  local function add(id, n, kind)
    if n <= 0 then return end
    local v = sell(id)
    if not v then t.wait = t.wait + 1 return end
    if v <= 0 then return end
    v = v * n
    t.list[#t.list + 1] = { id = id, n = n, v = v }
    if kind then t[kind] = t[kind] + v return end
    local q = select(3, Q.GetItemInfo(id)) or (D:Item(id) or {})[2]
    if q == 0 then t.junk, t.junkN = t.junk + v, t.junkN + n else t.items, t.itemsN = t.items + v, t.itemsN + n end
  end
  for id, n in pairs(got) do
    if worn[id] then n = n - 1; t.worn = t.worn + 1 end
    local q = math.min(n, run.qgot and run.qgot[id] or 0)
    add(id, q, "quest"); add(id, n - q)
  end
  for id, n in pairs(run.tgot or {}) do add(id, n, "trade") end
  table.sort(t.list, function(a, b) if a.v ~= b.v then return a.v > b.v end if a.id ~= b.id then return a.id < b.id end return a.n > b.n end)
  t.total = t.coins + t.quest + t.trade + t.junk + t.items
  return t
end
-- the sum alone, for lists and averages: kept once a run is over and every price is known
function R.Earned(run)
  if not run then return 0 end
  if run.sum then return run.sum end
  local t = R.Income(run)
  if run.ended and t.wait == 0 then run.sum = t.total end
  return t.total
end
-- a run that ends: what you wear of it now is what counts for it later
function R.CloseBooks(run)
  run.wornEnd = wornOf(run)
  if next(run.wornEnd) == nil then run.wornEnd = nil end
  R.Earned(run)
end

-- the breakdown, as lines of a tooltip
function R.IncomeTip(run)
  local t, M = R.Income(run), R.Money
  local out = { L("Earned in this run: %s", M(t.total)) }
  local function row(text, v) out[#out + 1] = text .. ":  |cffffd100" .. M(v) .. "|r" end
  row(L["Coins"], t.coins)
  if t.quest > 0 then row(L["Quest rewards"], t.quest) end
  if t.trade > 0 then row(L["Trades"], t.trade) end
  row(L("Grey items (%d)", t.junkN), t.junk)
  row(L("Other loot (%d)", t.itemsN), t.items)
  if #t.list > 0 then
    out[#out + 1] = " "
    out[#out + 1] = "|cffffd100" .. L["Worth the most"] .. "|r"
    for i = 1, math.min(5, #t.list) do
      local x = t.list[i]
      local name, _, q = Q.GetItemInfo(x.id)
      local k = Q.T.Kit.Qual(q or (D:Item(x.id) or {})[2])
      out[#out + 1] = "  " .. Q.Color(T.ToHex(k), name or D:Name("i" .. x.id) or "?") .. (x.n > 1 and " x" .. x.n or "") .. "  " .. M(x.v)
    end
  end
  out[#out + 1] = " "
  out[#out + 1] = L["Loot counts at what a vendor pays for it, whether you sold it yet or not."]
  -- (what others pay, when some of it was for sale at the last scan: told, not added)
  local ah, any = 0, false
  for _, x in ipairs(t.list) do
    local p = Q.GearGuide and Q.GearGuide.OnSale and Q.GearGuide.OnSale(x.id)
    if p and p * x.n > x.v then ah, any = ah + p * x.n, true else ah = ah + x.v end
  end
  if any then out[#out + 1] = L("At the auction house it could bring about %s.", M(ah)) end
  if t.worn > 0 then out[#out + 1] = L["What you put on isn't counted."] end
  if t.wait > 0 then out[#out + 1] = L("Not counted yet, the game is still loading them: %d", t.wait) end
  if not t.whole then out[#out + 1] = L["Grey and white items weren't written down for all of this run."] end
  return out
end

-- ------------------------------------------------------------------ what new money is
-- at a vendor or the mailbox: nothing the run brought in now (sold loot is counted as loot); from a trade: a source of its own
local open, shut = {}, {}
local function at(kind) return function() open[kind] = true end end
local function gone(kind) return function() open[kind] = nil; shut[kind] = GetTime and GetTime() or 0 end end
for kind, ev in pairs({ sold = { "MERCHANT_SHOW", "MERCHANT_CLOSED" }, mail = { "MAIL_SHOW", "MAIL_CLOSED" }, trade = { "TRADE_SHOW", "TRADE_CLOSED" } }) do
  Q:On(ev[1], at(kind)); Q:On(ev[2], gone(kind))
end
-- a trade that went through: what you gave of your loot is gone, what you got is income of its own. Both sides are noted at every accept
-- (the game tells the other's only when he was first), and booked when it says the trade is complete - before or after the window closes
local deal
local function side(link, info)
  local out = {}
  for i = 1, 6 do
    local ok, l = pcall(link, i)
    local id = ok and type(l) == "string" and not Q.Secret(l) and tonumber(l:match("item:(%d+)"))
    if id then
      local ok2, _, _, n = pcall(info, i)
      out[id] = (out[id] or 0) + (ok2 and type(n) == "number" and not Q.Secret(n) and n > 0 and n or 1)
    end
  end
  return out
end
Q:On("TRADE_ACCEPT_UPDATE", function(me, other)
  if me ~= 1 and other ~= 1 or not (R:Current() and R.Inside()) then return end
  if not (GetTradePlayerItemLink and GetTradeTargetItemLink and GetTradePlayerItemInfo and GetTradeTargetItemInfo) then return end
  deal = { gave = side(GetTradePlayerItemLink, GetTradePlayerItemInfo), got = side(GetTradeTargetItemLink, GetTradeTargetItemInfo) }
end)
Q:On("TRADE_SHOW", function() deal = nil end)
Q:On("TRADE_CLOSED", function() if deal then deal.shut = GetTime and GetTime() or 0 end end)
Q:On("UI_INFO_MESSAGE", function(_, text)
  if not deal or type(text) ~= "string" or Q.Secret(text) or text ~= (_G.ERR_TRADE_COMPLETE or "Trade complete.") then return end
  local cur, d = R:Current(), deal
  deal = nil
  if not cur or d.shut and (GetTime and GetTime() or 0) - d.shut > 3 then return end
  for id, n in pairs(d.gave) do
    for _, k in ipairs({ "got", "tgot" }) do
      local have = cur[k] and cur[k][id] or 0
      local x = math.min(have, n)
      if x > 0 then cur[k][id] = have > x and have - x or nil; n = n - x end
    end
  end
  for id, n in pairs(d.got) do cur.tgot = cur.tgot or {}; cur.tgot[id] = (cur.tgot[id] or 0) + n end
  Q:Send("QC_RUN_CHANGED")
end)
-- (an item a quest gave: told apart from loot, whichever is told first)
Q:On("QUEST_LOOT_RECEIVED", function(_, link, n)
  local cur = R:Current()
  local id = cur and R.Inside() and type(link) == "string" and not Q.Secret(link) and tonumber(link:match("item:(%d+)"))
  if id then cur.qgot = cur.qgot or {}; cur.qgot[id] = (cur.qgot[id] or 0) + (type(n) == "number" and not Q.Secret(n) and n > 0 and n or 1) end
end)
Q:On("PLAYER_ENTERING_WORLD", function() open = {}; deal = nil end)
function R.MoneyFrom()
  local t = GetTime and GetTime() or 0
  for _, k in ipairs({ "sold", "mail", "trade" }) do if open[k] or shut[k] and t - shut[k] < (k == "trade" and 3 or 1) then return k end end
end
-- (the gold a quest gives is told with the hand-in)
Q:On("QUEST_TURNED_IN", function(_, _, money)
  local cur = R:Current()
  if cur and R.Inside() and type(money) == "number" and not Q.Secret(money) and money > 0 then cur.quest = (cur.quest or 0) + money end
end)
