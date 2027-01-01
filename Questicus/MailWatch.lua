-- What you bought in the auction house and haven't taken out of your mailbox yet, whoever's window you bought it in (user 2027-01-01: "Is there a way to
-- detect the purchase from auction house when they buy it then direct them to mailbox then to next step, that seems like the most logical way").
-- A purchase counts when the game says it went through, not on the click. Looking into the mailbox puts it right: what is really in there counts, also
-- what somebody sent you (never what you would have to pay for). Nothing is pressed or taken here, it only listens.
local Q = Questicus
local PG = Q.ProfGuide
local MW = {}
Q.MailWatch = MW
local max, min = math.max, math.min
local function now() return GetTime and GetTime() or 0 end
local function clock() return GetServerTime and GetServerTime() or time and time() or 0 end
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local FRESH = 1800                       -- (seconds: just bought, so the mailbox is the next thing to do)
local KEEP = 25 * 86400                  -- (mail is sent back or gone after 30 days)

-- Q.char.mailWatch = { got = { [item] = bought, still in the mail }, t = { [item] = when }, box = { [item] = in the mailbox when you last closed it }, at = when,
--   miss = { [item] = visits it wasn't seen on, with more mail there than the game shows } }
local function book()
  local b = Q.char.mailWatch
  if type(b) ~= "table" or type(b.got) ~= "table" or type(b.t) ~= "table" or type(b.box) ~= "table" then b = { got = {}, t = {}, box = {} }; Q.char.mailWatch = b end
  if type(b.miss) ~= "table" then b.miss = {} end
  return b
end
function MW.Bought(item)
  if not Q.char then return 0 end
  local b = book()
  return clock() - (tonumber(b.t[item]) or 0) < KEEP and tonumber(b.got[item]) or 0
end
-- in the mailbox, as far as is known
function MW.In(item)
  if not Q.char then return 0 end
  local b = book()
  local box = clock() - (tonumber(b.at) or 0) < KEEP and tonumber(b.box[item]) or 0
  return max(box, MW.Bought(item), PG.InMail(item) or 0)
end
function MW.Fresh(item) return MW.Bought(item) > 0 and clock() - (tonumber(book().t[item]) or 0) < FRESH end

-- ------------------------------------------------------------------ bought
local goods                              -- { item, n, t }: the game knows one purchase of goods at a time
local bids = {}                          -- { [auction] = { item, n, t } }
local WAIT = 300
local function bought(x)
  if not (x and Q.char) or now() - x.t > WAIT then return end
  local b = book()
  b.miss[x.item] = nil
  b.got[x.item], b.t[x.item] = MW.Bought(x.item) + x.n, clock()
  -- (what was known to be in there stays in there)
  if b.box[x.item] then b.box[x.item] = b.box[x.item] + x.n end
  Q:Send("QC_AH_BOUGHT", x.item, x.n)
end
local hooked
local function hooks()
  local A = C_AuctionHouse
  if hooked or type(hooksecurefunc) ~= "function" or type(A) ~= "table" then return end
  hooked = true
  local function on(name, fn) if type(A[name]) == "function" then pcall(hooksecurefunc, A, name, fn) end end
  on("ConfirmCommoditiesPurchase", function(item, n)
    item, n = num(item), num(n)
    goods = item and n and n > 0 and { item = item, n = n, t = now() } or nil
  end)
  -- (a bid that isn't the whole price: the game never says that one is bought)
  on("PlaceBid", function(id)
    id = num(id)
    local ok, i = pcall(A.GetAuctionInfoByID or error, id)
    local key = ok and type(i) == "table" and not Q.Secret(i) and i.itemKey
    local item = type(key) == "table" and num(key.itemID)
    if not (id and item) then return end
    -- (how many are in it: only the list of offers says that)
    local n
    local ok2, all = pcall(A.GetNumItemSearchResults or error, key)
    for k = 1, ok2 and num(all) or 0 do
      local ok3, r = pcall(A.GetItemSearchResultInfo or error, key, k)
      if ok3 and type(r) == "table" and num(r.auctionID) == id then n = num(r.quantity) break end
    end
    bids[id] = { item = item, n = max(1, n or 1), t = now() }
  end)
end
hooks()
Q:On("AUCTION_HOUSE_SHOW", hooks)
Q:On("COMMODITY_PURCHASE_SUCCEEDED", function() local x = goods; goods = nil; bought(x) end)
Q:On("COMMODITY_PURCHASE_FAILED", function() goods = nil end)
Q:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(id) id = num(id); local x = id and bids[id]; if x then bids[id] = nil; bought(x) end end)

-- ------------------------------------------------------------------ the mailbox
local open, shut, since = false, -10, 0
local EARLY = 1.5                        -- (just opened, it can say it's empty before its letters come)
local bare                               -- it said so, and nothing else yet
local snap, all                          -- what is in it now; false: the game doesn't show all of it
local seen = {}                          -- { [item] = true }: was in it on this visit
local function look()
  if not (GetInboxNumItems and GetInboxItem and GetInboxHeaderInfo) then return end
  local ok, n, total = pcall(GetInboxNumItems)
  n, total = ok and num(n), ok and num(total)
  if not n then return end
  local out = {}
  for i = 1, n do
    local ok2, _, _, _, _, _, cod = pcall(GetInboxHeaderInfo, i)
    if ok2 and not Q.Secret(cod) and (tonumber(cod) or 0) == 0 then
      for k = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
        local ok3, _, item, _, c = pcall(GetInboxItem, i, k)
        item, c = ok3 and num(item) or nil, ok3 and num(c) or nil
        if item then out[item] = (out[item] or 0) + max(1, c or 1); seen[item] = true end
      end
    end
  end
  if n == 0 and open and not snap and now() - since < EARLY then bare = true return end
  snap, all, bare = out, (total or n) <= n, nil
end
local function settle()
  if not Q.char then return end
  local b = book()
  -- (a client that can't tell: as before, an opened mailbox counts as emptied)
  if not (GetInboxNumItems and GetInboxItem and GetInboxHeaderInfo) then b.got, b.t, b.box = {}, {}, {} return end
  if not snap and bare and shut - since >= EARLY then snap, all = {}, true end
  if not snap then return end
  for item, n in pairs(b.got) do
    local there = snap[item] or 0
    -- (bought a moment ago and it never showed up in there: still on its way; more mail than the game shows: it can be further down)
    -- (on two visits at most: who has that much mail for days isn't sent there for ever)
    if seen[item] then b.miss[item] = nil elseif not all then b.miss[item] = (tonumber(b.miss[item]) or 0) + 1 end
    local late = not seen[item] and (not all and b.miss[item] < 2 or clock() - (tonumber(b.t[item]) or 0) < 90)
    if not late then
      b.got[item] = there > 0 and min(n, there) or nil
      if not b.got[item] then b.t[item], b.miss[item] = nil, nil end
    end
  end
  b.box, b.at = snap, clock()
end
Q:On("MAIL_SHOW", function() open, snap, bare, since, seen = true, nil, nil, now(), {} end)
Q:On("MAIL_INBOX_UPDATE", function()
  -- (the last thing taken out can be told a moment after it was closed)
  if open then look() elseif now() - shut < 3 and snap then look(); settle() end
end)
Q:On("MAIL_CLOSED", function()
  if not open then return end
  open, shut = false, now()
  settle()
end)
