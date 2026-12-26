-- Where your gold comes from and where it goes, of every character (design "Your gold", user 2026-12-26: "a full breakdown of how you made all
-- your money, the sources, when, etc", "the totals from all your other characters"). Only writes down: the page is HubLedger.lua.
-- Q.db.gold[character] = { name, realm, class, level, money, t (seen last), days = { ["2026-12-26"] = { i = { source = copper }, o = { cost = copper },
--   p = seconds played } }, log = { { t, source or cost, copper (minus: spent), what, how many times }, ... newest last } }
local Q = Questicus
local L = Q.L
local D = Q.Data
local LE = {}
Q.Ledger = LE
LE.DAYS, LE.LOG, LE.JOIN = 60, 200, 600        -- days and entries kept; seconds in which the same thing is one entry
LE.IN = { { "quest", "Quests" }, { "coin", "Coins from mobs" }, { "vendor", "Sold to vendors" }, { "ah", "Auction house" }, { "other", "Mail and trades" } }
LE.OUT = { { "repair", "Repairs" }, { "train", "Trainers" }, { "buy", "Bought from vendors" }, { "ahbuy", "Auction purchases" }, { "fly", "Flights" }, { "fee", "Auction fees" }, { "rest", "Mail and the rest" } }

local function now() return GetTime and GetTime() or 0 end
local function clock() return time and time() or 0 end
local function plain(v) if v == nil or Q.Secret(v) then return nil end return v end
local dayOf, nDay = {}, 0
function LE.Day(t)
  if not t then return date and date("%Y-%m-%d", clock()) or "0" end
  local d = dayOf[t]
  if not d then
    if nDay > 5000 then dayOf, nDay = {}, 0 end
    d = date and date("%Y-%m-%d", t) or "0"
    dayOf[t], nDay = d, nDay + 1
  end
  return d
end
local function money()
  local ok, m = pcall(GetMoney or function() end)
  return ok and tonumber(plain(m)) or nil
end
LE.Money = money

-- ------------------------------------------------------------------ the book
local function all()
  if type(Q.db) ~= "table" then return nil end
  if type(Q.db.gold) ~= "table" then Q.db.gold = {} end
  return Q.db.gold
end
function LE.Key()
  local name, realm = plain(UnitName and UnitName("player")), plain(GetRealmName and GetRealmName())
  if type(name) ~= "string" or name == "" or name == (UNKNOWNOBJECT or "Unknown") then return nil end
  return name .. "-" .. (type(realm) == "string" and realm or ""), name, realm
end
local function same(who, name, realm)
  local n, r = who:match("^([^%-]+)%-?(.*)$")
  return n ~= nil and n:lower() == name:lower() and (r == "" or r:gsub("[%s%-]", "") == tostring(realm):gsub("[%s%-]", ""))
end
-- a character seen for the first time: what the others sent it, or got from it, before that was between your own
function LE.Found(g, new, name, realm)
  for _, e in pairs(g) do
    if type(e) == "table" and e ~= new and e.realm == realm and type(e.log) == "table" then
      for i = #e.log, 1, -1 do
        local l = e.log[i]
        if type(l) == "table" and l[4] == "Mail" and type(l[6]) == "string" and type(l[3]) == "number" and same(l[6], name, realm) and (l[2] == "rest" or l[2] == "other") then
          local d = type(e.days) == "table" and type(l[1]) == "number" and e.days[LE.Day(l[1])]
          local t = type(d) == "table" and d[l[3] > 0 and "i" or "o"]
          if type(t) == "table" then t[l[2]] = math.max(0, (tonumber(t[l[2]]) or 0) - math.abs(l[3])) end
          table.remove(e.log, i)
        end
      end
    end
  end
end
local mine
local function me()
  local g = all()
  if not g then return nil end
  local key, name, realm = LE.Key()
  if not key then return nil end
  local e = g[key]
  if type(e) ~= "table" then e = {}; g[key] = e; LE.Found(g, e, name, realm) end
  if e ~= mine then
    if Q.char then Q.char.purse = nil end        -- (the first version's: a sum a day of this character only)
    e.name, e.realm = name, realm
    if type(e.days) ~= "table" then e.days = {} end
    if type(e.log) ~= "table" then e.log = {} end
    mine = e
    -- (old days and entries go)
    local old = LE.Day(clock() - LE.DAYS * 86400)
    for d, v in pairs(e.days) do if type(d) ~= "string" or d < old or type(v) ~= "table" then e.days[d] = nil end end
    for i = #e.log, 1, -1 do if type(e.log[i]) ~= "table" or type(e.log[i][3]) ~= "number" or type(e.log[i][1]) ~= "number" then table.remove(e.log, i) end end
  end
  e.class = plain(select(2, UnitClass("player"))) or e.class
  e.level = Q.player and Q.player.level or e.level
  return e
end
LE.Me = me
local function today(e)
  local d = LE.Day()
  local v = e.days[d]
  if not v then v = {}; e.days[d] = v end
  if type(v.i) ~= "table" then v.i = {} end
  if type(v.o) ~= "table" then v.o = {} end
  return v
end
-- one thing: kind (LE.IN / LE.OUT), copper (minus: spent), what (a phrase to translate, or a name), a second word (a name, a zone)
function LE.Add(kind, v, what, name)
  local e = me()
  if not e or not v or v == 0 then return end
  local d = today(e)
  -- (outbid: your own money comes back, it was never spent)
  local back = kind == "back"
  if back then
    kind = "ahbuy"
    -- (bid today or some days ago: the newest first)
    local left, ds = v, {}
    for k, x in pairs(e.days) do if type(x) == "table" and type(x.o) == "table" and (tonumber(x.o.ahbuy) or 0) > 0 then ds[#ds + 1] = k end end
    table.sort(ds, function(a, b) return a > b end)
    for _, k in ipairs(ds) do local o = e.days[k].o; local n = math.min(left, tonumber(o.ahbuy)); o.ahbuy = o.ahbuy - n; left = left - n; if left <= 0 then break end end
  else
    local side = v > 0 and d.i or d.o
    side[kind] = (tonumber(side[kind]) or 0) + math.abs(v)
  end
  if kind == "ah" and what == "Sold" and v > 0 then Q:Send("QC_AH_SOLD", name, v, LE.sale and LE.sale[1], LE.sale and LE.sale[2]) end      -- (the trading desk's: Desk.lua)
  local log, t = e.log, clock()
  -- (coin after coin in one place, thing after thing at one vendor: one line)
  for k = #log, math.max(1, #log - 3), -1 do
    local l = log[k]
    if l[2] == kind and l[4] == what and l[6] == name and (l[3] > 0) == (v > 0) and t - l[1] < LE.JOIN and LE.Day(l[1]) == LE.Day(t) then
      l[1], l[3], l[5] = t, l[3] + v, (l[5] or 1) + 1
      table.insert(log, table.remove(log, k))
      return
    end
  end
  log[#log + 1] = { t, kind, v, what, 1, name }
  while #log > LE.LOG do table.remove(log, 1) end
end

-- ------------------------------------------------------------------ what a change of money is
local open, shut = {}, {}
local who = {}                                 -- whose window it is
local function npc() return plain(UnitName and UnitName("npc")) end
for kind, ev in pairs({ vendor = { "MERCHANT_SHOW", "MERCHANT_CLOSED" }, mail = { "MAIL_SHOW", "MAIL_CLOSED" }, trade = { "TRADE_SHOW", "TRADE_CLOSED" },
  train = { "TRAINER_SHOW", "TRAINER_CLOSED" }, ah = { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }, bank = { "BANKFRAME_OPENED", "BANKFRAME_CLOSED" } }) do
  Q:On(ev[1], function() open[kind] = true; who[kind] = kind == "trade" and plain(UnitName and UnitName("NPC")) or npc() end)
  Q:On(ev[2], function() open[kind] = nil; shut[kind] = now() end)
end
-- (the money often moves a moment after the window closed)
local function at(kind) return open[kind] or shut[kind] and now() - shut[kind] < 1.5 end
local marks = {}                               -- what you just did: { kind, copper or nil, what, name, t }
local function mark(kind, v, what, name) marks[#marks + 1] = { kind, v, what, name, now() }; while #marks > 40 do table.remove(marks, 1) end end
LE.Mark = mark
-- the thing done that fits: the same amount first, then one without an amount (fresh ones only)
local LIFE = { loot = 4, quest = 5, repair = 3, fly = 6, fee = 6, send = 15, take = 15, own = 6 }
-- (t: when the money changed. What you do costs after you did it: something done later isn't it; the oldest of them first)
local AFTER = { repair = true, fly = true, fee = true, send = true, own = true }
local function take(v, kinds, t)
  local best
  for k = #marks, 1, -1 do
    local m = marks[k]
    if now() - m[5] > (LIFE[m[1]] or 5) or m[5] > now() then table.remove(marks, k); if best then best = best - 1 end
    elseif kinds[m[1]] and not (AFTER[m[1]] and t and m[5] > t) and (m[2] == nil or m[2] == math.abs(v)) and (not best or m[2] or not marks[best][2]) then best = k end
  end
  return best and table.remove(marks, best) or nil
end
-- one of your own characters? (the game leaves the realm out for your own)
function LE.Own(name)
  if type(name) ~= "string" then return false end
  local n, r = name:match("^([^%-]+)%-?(.*)$")
  local _, _, realm = LE.Key()
  for _, e in pairs(all() or {}) do
    if type(e) == "table" and type(e.name) == "string" and n and e.name:lower() == n:lower() and (r ~= "" and tostring(e.realm):gsub("[%s%-]", "") == r:gsub("[%s%-]", "") or r == "" and e.realm == realm) then return true end
  end
  return false
end
local function zone() local z = plain(GetRealZoneText and GetRealZoneText()); return type(z) == "string" and z ~= "" and z or nil end
local function sort(v, ctx, t)
  if v > 0 then
    local m = take(v, { quest = true, take = true, own = true }, t)
    if m then
      if m[1] == "own" then return nil end
      if m[1] == "quest" then return "quest", nil, m[4] end
      LE.sale = m[9]
      return m[3], m[6] or "Mail", m[4]
    end
    if ctx.trade then return "other", "Trade", ctx.who end
    if ctx.ah then return "ah", "Auction house" end
    if ctx.mail then return "other", "Mail" end
    if ctx.vendor then return "vendor", "Sold", ctx.who end
    if ctx.bank then return nil end                -- (from the bank all your characters share)
    -- (the game says "You loot 5 Copper" for coins; what comes without that is a purse, a box, a reward of another kind)
    if take(v, { loot = true }, t) or not LE.said then return "coin", nil, ctx.zone end
    return "other", "Something else"
  end
  local m = take(v, { repair = true, fly = true, fee = true, send = true, own = true }, t)
  if m then
    if m[1] == "own" then return nil end
    if m[1] == "repair" then return "repair", nil, m[4] end
    if m[1] == "fly" then return "fly", nil, m[4] end
    if m[1] == "fee" then return "fee" end
    return "rest", "Mail", m[4]
  end
  if ctx.trade then return "rest", "Trade", ctx.who end
  if ctx.ah then return "ahbuy" end
  if ctx.train then return "train", nil, ctx.who end
  if ctx.vendor then return ctx.repair and "repair" or "buy", nil, ctx.who end
  if ctx.mail then return "rest", "Mail" end
  return "rest"
end
local last
local wait = {}
local came = 0                                 -- how often money came in: the next mail stands in the same place as the one before
-- is there another change waiting that is exactly this much?
local function awaited(v, but) for _, x in ipairs(wait) do if x ~= but and not x.done and x[1] == v then return true end end return false end
local function part(kind, v, x, exact)
  for k = #marks, 1, -1 do
    local m = marks[k]
    if m[1] == kind and m[2] and now() - m[5] < 5 and (kind == "quest" or m[5] <= x[3]) and (exact and m[2] == v or not exact and m[2] ~= v and not awaited(kind == "quest" and m[2] or -m[2], x)) then return k, m end
  end
end
local function book(x)
  local v, ctx = x[1], x[2]
  -- (a quest's money and a coin looted at once are one change: the quest's part is known, when none fits as a whole)
  if v > 0 and not (ctx.vendor or ctx.mail or ctx.trade or ctx.ah) and not part("quest", v, x, true) then
    for k = #marks, 1, -1 do
      local m = marks[k]
      if m[1] == "quest" and m[2] and m[2] < v and now() - m[5] < 5 and not awaited(m[2], x) then LE.Add("quest", m[2], nil, m[4]); v = v - m[2]; table.remove(marks, k) end
    end
  end
  -- (sold and repaired at once)
  if ctx.vendor and not part("repair", -v, x, true) then
    local k, m = part("repair", -v, x)
    if k then
      table.remove(marks, k)
      -- (more came in than it cost: both; else the repair was all of it, a coin more or less than said)
      if v > 0 then LE.Add("repair", -m[2], nil, m[4]); v = v + m[2] else LE.Add("repair", v, nil, m[4]); v = 0 end
    end
  end
  if v ~= 0 then
    local kind, what, name = sort(v, ctx, x[3])
    if kind then LE.Add(kind, v, what, name) end
    LE.sale = nil
  end
end
-- each change a second after it came: what it was is often said a moment later (the quest handed in, the mail opened)
local function settle(everything)
  local n = 0
  for i = 1, #wait do
    local x = wait[i]
    if not everything and now() - x[3] < 0.95 then break end
    x.done = true; n = i
    book(x)
  end
  for _ = 1, n do table.remove(wait, 1) end
  if n > 0 then Q:Send("QC_GOLD") end
end
local function look()
  local m = money()
  if not m then return end
  local e = me()
  if e then e.money, e.t = m, clock() end
  if last and m ~= last then
    local ctx = { zone = zone() }
    for _, k in ipairs({ "trade", "ah", "mail", "train", "vendor", "bank" }) do if at(k) then ctx[k] = true; ctx.who = ctx.who or who[k] end end
    -- (one piece mended with the hammer)
    if ctx.vendor and InRepairMode and InRepairMode() then ctx.repair = true end
    if m > last then came = came + 1 end
    wait[#wait + 1] = { m - last, ctx, now() }
    Q.After(1, function() settle() end)
  end
  last = m
end
LE.Look, LE.Settle = look, settle
Q:On("PLAYER_MONEY", look)
Q:On("PLAYER_ENTERING_WORLD", function() if not last then last = money() end; Q.After(2, look) end)
Q:On("PLAYER_LOGOUT", function() pcall(look); pcall(settle, true) end)
Q:On("CHAT_MSG_MONEY", function() LE.said = true; mark("loot") end)

Q:On("QUEST_TURNED_IN", function(id, _, v)
  id, v = plain(id), tonumber(plain(v))
  if type(id) ~= "number" or not v or v <= 0 then return end
  local i = D:Ready() and Q.Quests:Info(id)
  mark("quest", v, nil, i and i.title or plain(C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)))
end)

-- what you do at the windows. Only listened to, after the game did it
local function hook(t, name, fn)
  if type(hooksecurefunc) ~= "function" then return end
  local where = t and _G[t] or _G
  if type(where) ~= "table" or type(where[name]) ~= "function" then return end
  local function f(...) if not Q.off then pcall(fn, ...) end end
  if t then pcall(hooksecurefunc, where, name, f) else pcall(hooksecurefunc, name, f) end
end
-- (what a full repair costs: read at the vendor before too, the game may have it at nothing right after)
local due = 0
local function cost() local ok, c = pcall(GetRepairAllCost or function() end); return ok and tonumber(plain(c)) or 0 end
Q:On("MERCHANT_SHOW", function() due = cost() end)
Q:On("UPDATE_INVENTORY_DURABILITY", function() if open.vendor then Q.After(2, function() due = cost() end) end end)
hook(nil, "RepairAllItems", function(guild)
  if guild and not Q.Secret(guild) then return end
  local c = cost()
  if c <= 0 then c = due end
  -- (more than you have: the game does nothing)
  if c > 0 and c <= (money() or 0) then mark("repair", c, nil, npc()); due = 0 end
end)
hook(nil, "TakeTaxiNode", function(i) mark("fly", nil, nil, plain(TaxiNodeName and TaxiNodeName(i))) end)
for _, f in ipairs({ "PostItem", "PostCommodity", "ConfirmPostItem", "ConfirmPostCommodity", "CancelAuction" }) do hook("C_AuctionHouse", f, function() mark("fee") end) end
hook(nil, "PostAuction", function() mark("fee") end)
hook("C_Bank", "DepositMoney", function() mark("own") end); hook("C_Bank", "WithdrawMoney", function() mark("own") end)
local function subject(fmt) return type(fmt) == "string" and "^" .. fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%%?%d?%$?s", "(.+)") .. "$" or nil end
local function mail(i)
  i = tonumber(plain(i))
  if not (i and GetInboxHeaderInfo) then return end
  local _, _, sender, subj, v = GetInboxHeaderInfo(i)
  sender, subj, v = plain(sender), plain(subj), tonumber(plain(v))
  if not v or v <= 0 then return end
  local kind, item, sale
  if GetInboxInvoiceInfo then
    local a, b, _, _, _, dep, _, _, _, _, cnt = GetInboxInvoiceInfo(i)
    kind, item, sale = plain(a), plain(b), { tonumber(plain(cnt)), tonumber(plain(dep)) }        -- (how many, and the deposit that came back)
  end
  local m
  if kind == "seller" or kind == "seller_temp_invoice" then m = { "take", v, "ah", item, nil, "Sold" }
  else
    for _, f in ipairs({ AUCTION_SOLD_MAIL_SUBJECT or "Auction successful: %s", AUCTION_OUTBID_MAIL_SUBJECT or "Outbid on %s" }) do
      local p = subject(f)
      local it = p and type(subj) == "string" and subj:match(p)
      -- (outbid: your own money back)
      if it then m = f == (AUCTION_OUTBID_MAIL_SUBJECT or "Outbid on %s") and { "take", v, "back", it, nil, "Bid given back" } or { "take", v, "ah", it, nil, "Sold" } break end
    end
  end
  if not m then m = LE.Own(sender) and { "own", v } or { "take", v, "other", sender, nil, "Mail" } end
  m[5] = now()
  -- (asked for twice before the game answered: still one)
  for _, x in ipairs(marks) do if x[7] == i and x[2] == v and x[8] == came and now() - x[5] < 2 then return end end
  m[7], m[8], m[9] = i, came, sale
  marks[#marks + 1] = m
end
hook(nil, "TakeInboxMoney", mail); hook(nil, "AutoLootMailItem", mail)
-- (cash on delivery, from another one of yours)
hook(nil, "TakeInboxItem", function(i)
  i = tonumber(plain(i))
  if not (i and GetInboxHeaderInfo) then return end
  local _, _, sender, _, _, cod = GetInboxHeaderInfo(i)
  cod = tonumber(plain(cod))
  if cod and cod > 0 and LE.Own(plain(sender)) then mark("own", cod) end
end)
hook(nil, "SendMail", function(to) to = plain(to); mark(LE.Own(to) and "own" or "send", nil, nil, to) end)

-- time played, a minute at a time
local function minute()
  if Q.off then return end
  local e = me()
  if e then local d = today(e); d.p = (tonumber(d.p) or 0) + 60 end
  Q.After(60, minute)
end
Q:On("PLAYER_LOGIN", function() if C_Timer and C_Timer.After then Q.After(60, minute) end end)

-- ------------------------------------------------------------------ read back
-- every character, richest first: { key, e = its entry, mine }
function LE.Chars()
  local out, key = {}, LE.Key()
  local e = me()
  if e then e.money = money() or e.money end
  for k, x in pairs(all() or {}) do if type(x) == "table" and type(x.money) == "number" and type(x.name) == "string" then out[#out + 1] = { key = k, e = x, mine = k == key } end end
  table.sort(out, function(a, b) if a.e.money ~= b.e.money then return a.e.money > b.e.money end return a.key < b.key end)
  return out
end
-- what a character made (or spent: side "o") on a day; kind = only this source
function LE.Sum(e, day, side, kind)
  local d = type(e.days) == "table" and e.days[day]
  local t = type(d) == "table" and d[side or "i"]
  if type(t) ~= "table" then return 0 end
  if kind then return tonumber(t[kind]) or 0 end
  local s = 0
  for _, v in pairs(t) do s = s + (tonumber(v) or 0) end
  return s
end
function LE.Played(e, day) local d = type(e.days) == "table" and e.days[day]; return type(d) == "table" and tonumber(d.p) or 0 end
-- forget a character (deleted, given away): never the one you play
function LE.Forget(key) local g = all(); if g and key ~= LE.Key() then g[key] = nil; Q:Send("QC_GOLD") end end
