-- Which random enchantments ("of the Bear") are up for sale, and for how much. EyeKneed reads the whole auction house when you
-- open it and keeps prices by item alone; the game still has that list then, so the items with a random enchantment are read
-- from it once more, with the enchantment (a bonus id in the auction's link). Nothing is asked of the auction house itself.
-- Q.db.ahsuf[EyeKneed's key of the house] = { t = time of the scan, items = { [item] = "suffix:copper,..." } }
local Q = Questicus
local GV, GL = Q.GearLevel, Q.GearList
local floor, min = math.floor, math.min
-- (rows a frame: as many as fit in BUDGET ms, asked every STEP rows, PER_FRAME without a clock; WAIT s for items the game hasn't loaded - EyeKneed has asked for them already.
-- Jeffrey 2026-12-26: "Auction house scans need to be faster")
local PER_FRAME, STEP, BUDGET, WAIT, TRIES, HOUSES = 2500, 250, 20, 0.4, 10, 4

local random
local function isRandom(id)
  if not random then
    random = {}
    for _, line in ipairs(type(GL.LOW) == "table" and GL.LOW or { GL.LOW }) do
      for rec in line:gmatch("[^|]+") do
        local i = rec:match("^(%d+),[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,%d+:%d+,")
        if i then random[tonumber(i)] = true end
      end
    end
  end
  return random[id]
end
GV.IsRandom = isRandom
-- the suffix in an item link: one of its bonus ids
function GV.SuffixOf(link)
  local s = type(link) == "string" and link:match("item:([%-%d:]+)")
  if not s then return nil end
  local n = 0
  for f in (s .. ":"):gmatch("([^:]*):") do
    n = n + 1
    local id = n > 13 and tonumber(f)
    if id and GL.SUFFIX[id] then return id end
  end
end

local job
-- is it still the list the job began with? (closing the auction house may empty it, another full scan changes it: half a list
-- would say that things aren't for sale)
local function same()
  local ok, n = pcall(C_AuctionHouse.GetNumReplicateItems)
  return ok and not Q.Secret(n) and n == job.total
end
local worker = Q.Worker()
worker:Hide()
local function finish()
  local j = job
  job = nil
  worker:Hide()
  local items = {}
  for id, l in pairs(j.found) do
    local t = {}
    for sid, p in pairs(l) do t[#t + 1] = sid .. ":" .. p end
    table.sort(t)
    items[id] = table.concat(t, ",")
  end
  Q.db.ahsuf = Q.db.ahsuf or {}
  Q.db.ahsuf[j.key] = { t = j.t, items = items }
  -- (the houses you scanned last)
  local all = {}
  for k, h in pairs(Q.db.ahsuf) do all[#all + 1] = { k, type(h) == "table" and tonumber(h.t) or 0 } end
  table.sort(all, function(a, b) return a[2] > b[2] end)
  for i = HOUSES + 1, #all do Q.db.ahsuf[all[i][1]] = nil end
  GV.saleCache = nil
  GV.sales = (GV.sales or 0) + 1
  if Q.Hub and Q.Hub.Soon then Q.Hub.Soon(0.3) end
end
local function row(i)
  local A = C_AuctionHouse
  local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = pcall(A.GetReplicateItemInfo, i)
  if not ok or Q.Secret(id) or type(id) ~= "number" or not isRandom(id) or Q.Secret(buyout) or type(buyout) ~= "number" or buyout <= 0 then return end
  local okL, link = pcall(A.GetReplicateItemLink, i)
  if not okL or Q.Secret(link) then return end
  if not link then
    -- (the game hasn't loaded the item: asked for, and looked at again)
    job.miss[#job.miss + 1] = i
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return
  end
  local sid = GV.SuffixOf(link)
  if not sid then return end
  count = not Q.Secret(count) and type(count) == "number" and count > 0 and count or 1
  local p = floor(buyout / count)
  local l = job.found[id] or {}
  job.found[id] = l
  if not l[sid] or p < l[sid] then l[sid] = p end
end
worker:SetScript("OnUpdate", function()
  if not job then worker:Hide() return end
  if not same() then job = nil; worker:Hide() return end
  local clock = debugprofilestop
  local t0 = clock and clock()
  local rows = t0 and STEP or PER_FRAME
  repeat
    local last = min(job.n, job.i + rows - 1)
    for k = job.i, last do row(job.list and job.list[k] or k) end
    job.i = last + 1
  until job.i > job.n or not t0 or clock() - t0 >= BUDGET
  if job.i <= job.n then return end
  if #job.miss == 0 or job.try >= TRIES then finish() return end
  worker:Hide()
  local j = job
  Q.After(WAIT, function()
    if job ~= j then return end
    j.list, j.miss, j.try = j.miss, {}, j.try + 1
    j.i, j.n = 1, #j.list
    worker:Show()
  end)
end)
-- after a full scan of house `key`
function GV.ReadSale(key)
  local A = C_AuctionHouse
  local ah = _G.EyeKneedCollect
  local h = type(ah) == "table" and type(ah.ah) == "table" and ah.ah[key]
  if not (type(h) == "table" and type(h.scanned) == "number" and Q.db and A and A.GetNumReplicateItems and A.GetReplicateItemInfo and A.GetReplicateItemLink) then return false end
  local mine = Q.db.ahsuf and Q.db.ahsuf[key]
  if mine and mine.t == h.scanned or job and job.t == h.scanned then return false end      -- (a single search: prices changed, no new list)
  local ok, n = pcall(A.GetNumReplicateItems)
  if not ok or Q.Secret(n) or type(n) ~= "number" or n <= 0 then return false end
  -- (an older list than the scan says nothing about today: only right after it)
  if time and time() - h.scanned > 120 then return false end
  job = { key = key, t = h.scanned, i = 0, n = n - 1, total = n, found = {}, miss = {}, try = 1 }
  worker:Show()
  return true
end
-- { [suffix] = lowest price } of an item at the last scan of your house (empty: none was up), true; nil, nil: nobody has looked
function GV.OnSale(id)
  local at, key = Q.ProfGuide.LastScan()
  local s = key and Q.db and Q.db.ahsuf and Q.db.ahsuf[key]
  if not (at and type(s) == "table" and s.t == at and type(s.items) == "table") then return nil, nil end
  if not GV.saleCache or GV.saleCache.s ~= s then GV.saleCache = { s = s } end
  local c = GV.saleCache[id]
  if not c then
    c = {}
    for sid, p in tostring(s.items[id] or ""):gmatch("(%d+):(%d+)") do c[tonumber(sid)] = tonumber(p) end
    GV.saleCache[id] = c
  end
  return c, true
end
Q:On("QC_READY", function()
  local E = _G.EyeKneed
  if type(E) == "table" and E.On and E.Prices then pcall(E.On, E, "IN_PRICES", function(key) GV.ReadSale(key) end) end
end)
