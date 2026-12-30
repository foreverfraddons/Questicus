-- The profession guide's Craft buttons (user 2026-12-23: "build in a craft button to each item in the list so it just start
-- crafting the amount you need and automatically adjusting how many you need if you didn't get a skill up").
-- How many: the points still missing to the step's goal. A craft gives one point at most, so that is never too many - the game
-- has no way to stop a batch halfway. From yellow on some crafts give none: then the button stands there again with what is
-- still missing. Parts: for as many as the step plans (they give points themselves). A batch only ever starts with your click,
-- and never while another one runs.
local Q = Questicus
local L = Q.L
local PG = Q.ProfGuide
local D = Q.Data
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local function api() return C_TradeSkillUI and C_TradeSkillUI.CraftRecipe and C_TradeSkillUI.OpenTradeSkill and true or false end
-- in your bags (what's in the bank can't be used for crafting)
local function bags(item)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, item)
  return ok and not Q.Secret(n) and tonumber(n) or 0
end
PG.InBags = bags
-- how many one craft makes
local yields = {}
local function yield(spell)
  if yields[spell] then return yields[spell] end
  local C = C_TradeSkillUI
  if C and C.GetRecipeSchematic then
    local ok, s = pcall(C.GetRecipeSchematic, spell, false)
    local n = ok and type(s) == "table" and s.quantityMin
    if type(n) == "number" and not Q.Secret(n) and n >= 1 then yields[spell] = n; return n end
  end
  return 1
end
PG.Yield = yield
-- how many crafts your bags hold the materials for; 2nd: what's short for one: { item, n }
local function can(r)
  local n, short
  for item, c in pairs(type(r.re) == "table" and r.re or {}) do
    local h = bags(item)
    n = min(n or 9999, floor(h / c))
    if h < c and (not short or item < short[1]) then short = { item, c - h } end
  end
  return n or 0, short
end
PG.CanMake = can

-- the profession whose window is open (yours: not a linked one, the guild's or an NPC's)
local open
local function openLine()
  -- (from one profession to the next, the old one's "closed" may come after the new one's "open")
  local f = _G.ProfessionsFrame
  if not open and not (f and f.IsShown and f:IsShown() == true) then return nil end
  local C = C_TradeSkillUI
  for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
    if C[f] then
      local ok, v = pcall(C[f])
      if not ok or Q.Secret(v) or v then return nil end
    end
  end
  if not C.GetBaseProfessionInfo then return nil end
  local ok, info = pcall(C.GetBaseProfessionInfo)
  return ok and type(info) == "table" and not Q.Secret(info.professionID) and info.professionID or nil
end
local function casting() return UnitCastingInfo ~= nil and UnitCastingInfo("player") ~= nil end
-- what runs now: { spell, left, key = whose button started it, t }
local run
-- (nothing being cast any more and nobody told us - no anvil near, say: over)
local function running()
  if run and (GetTime and GetTime() or 0) - run.t > 2.5 and not casting() then run = nil end
  return run
end
PG.Running = running
-- anything being made or cast, also from the game's own window
local function busy()
  if running() or casting() then return true end
  local f = C_TradeSkillUI.GetRemainingRecasts
  if not f then return false end
  local ok, n = pcall(f)
  return ok and type(n) == "number" and not Q.Secret(n) and n > 0
end
local function look() if Q.Hub and Q.Hub.Soon and Q.Hub.Shown("prof") then Q.Hub.Soon(0.1) end end
local sawBusy

-- the button for a recipe you don't have yet (user 2026-12-25: "if the next step requires crafting something they don't have learn put a
-- button on that, guides them to the nearest trainer"): to the trainer, or the vendor of the recipe; nil: neither has it.
-- of = the thing it is a part of
local function learnState(spell, line, of)
  local r = D.db.recipe and D.db.recipe[spell]
  if not r or PG.Known(spell) then return nil end
  local how, item = PG.Learn(spell, r)
  if how ~= "known" and how ~= "trainer" and how ~= "vendor" and how ~= "auction" then return nil end
  -- (nobody is sent off to learn what he has: until this character's window was open once Questicus can't tell)
  if (how == "known" or not PG.HasRead(line)) and api() and openLine() ~= line then return { kind = "open", n = 1, spell = spell, line = line, read = true } end
  if how == "trainer" then return { kind = "train", spell = spell, line = line, of = of, at = PG.SkillAt(spell, r) } end
  -- (bought already: the step says to use it)
  if (how == "vendor" or how == "auction") and bags(item) > 0 then return nil end
  if how == "auction" then
    return { kind = "recipe", spell = spell, line = line, of = of, item = item, auction = true, on = PG.Listed(item) or nil }
  end
  if how == "vendor" then return { kind = "recipe", spell = spell, line = line, of = of, item = item } end
end
PG.LearnState = learnState
-- the button for a recipe of yours: { kind, n, spell, line, key }; nil: none. want = crafts still to do; o = { key = whose
-- button it is, plan = for how many the parts are made (want, when not given) }
-- kinds: "train" / "recipe" (a part's recipe to learn first), "craft", "part" (a part first), "open" (the window first), "enchant" (picks its item there), "run", "busy", "short"
function PG.CraftState(spell, line, want, have, o, depth)
  local r = D.db.recipe and D.db.recipe[spell]
  o = o or {}
  if not (r and api() and have[line] and PG.Known(spell)) or want < 1 then return nil end
  if running() and run.key ~= nil and run.key == o.key then return { kind = "run", n = run.left, spell = run.spell } end
  local n, short = can(r)
  if n < 1 then
    -- (a part you make yourself: that first)
    local lack
    if (depth or 0) < 3 then
      for item, c in pairs(type(r.re) == "table" and r.re or {}) do
        local mk = PG.Maker(line, item)
        local miss = c * max(1, min(want, o.plan or want)) - bags(item)
        if mk and mk ~= spell and bags(item) < c and miss > 0 and not PG.Known(mk) then
          if not lack or mk < lack then lack = mk end
        elseif mk and mk ~= spell and bags(item) < c and miss > 0 then
          local p = PG.CraftState(mk, line, ceil(miss / yield(mk)), have, { key = o.key }, (depth or 0) + 1)
          if p and p.kind ~= "short" then
            if p.kind == "craft" then p.kind, p.item = "part", item end
            return p
          end
        end
      end
    end
    -- (a part you can't make yet)
    return lack and learnState(lack, line, spell) or { kind = "short", n = want, spell = spell, short = short }
  end
  if busy() then sawBusy = true; return { kind = "busy", n = min(want, n), spell = spell } end
  n = min(want, n)
  if openLine() ~= line then return { kind = "open", n = n, spell = spell, line = line, key = o.key, enchant = not r.m or nil } end
  if not r.m then return { kind = "enchant", n = 1, spell = spell, line = line, key = o.key } end
  return { kind = "craft", n = n, spell = spell, line = line, key = o.key }
end
-- the button for a step: the points from here to its goal, as far as your rank lets you go
function PG.StepCraft(line0, st, skill, cap, have)
  if not (have[line0] and st) then return nil end
  local want = min(st.to, cap) - max(skill, st.from)
  if want > 0 and st.how ~= "known" and not PG.Known(st.spell) then return learnState(st.spell, line0) end
  if not api() then return nil end
  -- (a recipe that comes with the profession, and the window hasn't told us yet that you have it: a look at the window does)
  if want > 0 and skill >= st.from and st.how == "known" and not PG.Known(st.spell) then
    return openLine() ~= line0 and { kind = "open", n = want, spell = st.spell, line = line0, read = true } or nil
  end
  return PG.CraftState(st.spell, line0, want, have, { key = st.spell .. ":" .. st.to, plan = st.crafts })
end
-- the button for a material you can make yourself: with this profession, or smelted
function PG.MatCraft(line0, item, miss, have)
  if miss < 1 then return nil end
  for _, l in ipairs(line0 == 186 and { 186 } or { line0, 186 }) do
    local mk = have[l] and PG.Maker(l, item)
    if mk then
      local s = PG.CraftState(mk, l, ceil(miss / yield(mk)), have, { key = "i" .. item })
      -- (not learned: only what your skill is up to - the list holds the whole way to 300)
      if not s and type(have[l]) == "number" and PG.SkillAt(mk, D.db.recipe[mk]) <= have[l] then s = learnState(mk, l) end
      if s then return s end
    end
  end
end
function PG.CraftText(s)
  if s.kind == "run" then return L("%d left", s.n) end
  if s.kind == "open" or s.kind == "enchant" then return L["Open"] end
  if s.kind == "part" then return L("Make %d parts", s.n) end
  if s.kind == "train" then return L["Find trainer"] end
  if s.kind == "recipe" then return s.on and L["On the list"] or L["Buy the recipe"] end
  if s.kind == "short" then return L["Craft"] end
  return L("Craft %d", s.n)
end
function PG.CraftTip(s, line0, mat)
  if s.kind == "train" then
    local r, have = D.db.recipe[s.spell], nil
    local t = L("The arrow leads you to the nearest trainer who teaches %s: %s.", PG.RecipeName(s.spell, r), PG.TrainerText(s.spell) or "?")
    have = select(2, PG.Mine())[s.line]
    if s.at and type(have) == "number" and s.at > have then t = t .. " " .. L("As far as Questicus knows that takes skill %d.", s.at) end
    return t
  end
  if s.kind == "recipe" and s.auction then return s.on and L["Click: EyeKneed's shopping list"] or PG.RecipeTip(s.item) end
  if s.kind == "recipe" then
    -- (the click goes to its vendor, whatever the auction house has)
    local _, _, cost, npc, lim = PG.Learn(s.spell, D.db.recipe[s.spell])
    npc = PG.Seller(s.item, 1) or npc
    local why = npc and PG.HIDDEN[npc]
    return L["The arrow leads you to the nearest vendor who has it"] .. ". " .. L("The recipe costs %s%s.", PG.Coin(cost or 0), lim and " " .. L["(limited stock - it can be sold out for a while)"] or "")
      .. (why and " " .. L[why] or "")
  end
  if s.kind == "open" and s.read then return L("Opens %s, so Questicus sees which recipes you have.", L[PG.NAME[s.line or line0]]) end
  if s.kind == "run" then return L["Being crafted now"] end
  if s.kind == "busy" then return L["Once you're done with what you're making or casting now."] end
  if s.kind == "short" then return s.short and L("Not enough in your bags yet: %d %s missing.", s.short[2], D:Name("i" .. s.short[1])) or L["Not enough in your bags yet."] end
  if s.kind == "enchant" or s.enchant then return L["An enchant needs the item it goes on: opens the recipe, pick the item there."] end
  if s.kind == "open" then return L("Opens %s: the game only crafts with that window open. Then click again to craft %d.", L[PG.NAME[s.line or line0]], s.n) end
  if s.kind == "part" then return L("First the parts: %d %s", s.n * yield(s.spell), D:Name("i" .. s.item)) end
  if mat then return L("Crafts %d in one go.", s.n) end
  return L("Crafts %d in one go: the points still missing here. When a craft gives no point, the button shows how many are left to do.", s.n)
end
-- an anvil, a fire, a hammer you'd need and don't have here: its name; true: it stands somewhere, false: a tool, nil: the game doesn't tell
local function unmet(spell)
  local f = C_TradeSkillUI.GetRecipeRequirements
  if not f then return nil end
  local ok, list = pcall(f, spell)
  for _, q in ipairs(ok and type(list) == "table" and list or {}) do
    if type(q) == "table" and not Q.Secret(q.met) and q.met == false and type(q.name) == "string" and not Q.Secret(q.name) then
      -- (0 = something that has to stand near you, 1 = a tool you carry)
      local t = not Q.Secret(q.type) and type(q.type) == "number" and q.type or nil
      return q.name, t and t == 0
    end
  end
end
-- s: the button as it was drawn; again: works it out anew (your skill and bags may have moved on since)
function PG.Craft(s, again)
  if not s then return end
  local HB = Q.Hub
  local function say(t) if not (HB and HB.Say and HB.Say(t)) then Q:Print(t) end end
  if s.kind == "train" then
    local npc, p = PG.Trainer(s.spell, true)
    local name = npc and D:Name("c" .. npc)
    if npc and Q.GearGuide.WayTo(p, L("%s: learn %s", name, PG.RecipeName(s.spell, D.db.recipe[s.spell]))) then say(L("The arrow leads you to %s.", name)) end
    look()
    return
  end
  if s.kind == "recipe" and s.auction then PG.BuyRecipe(s.item, s.spell); look() return end
  if s.kind == "recipe" then PG.BuyMat(s.item, 1, "recipe"); look() return end
  if InCombatLockdown and InCombatLockdown() then say(L["Not in combat."]) return end
  if again then
    local now = again()
    if not now or now.kind ~= s.kind or now.spell ~= s.spell then look() return end
    s = now
  end
  if s.kind == "short" or s.kind == "busy" then say(PG.CraftTip(s)) return end
  if s.kind == "run" then return end
  local C = C_TradeSkillUI
  if s.kind == "open" then
    pcall(C.OpenTradeSkill, s.line)
    look()
  elseif s.kind == "enchant" then
    if C.OpenRecipe then pcall(C.OpenRecipe, s.spell) end
  else
    local n = min(s.n, (can(D.db.recipe[s.spell])))
    if n < 1 or busy() or openLine() ~= s.line then look() return end
    local miss, place = unmet(s.spell)
    if miss then
      -- (the arrow leads to the nearest one)
      local kind = Q.Places.Kind(s.spell, miss, place)
      if not (kind and Q.Places.Go(kind)) then say(L("You need this near you first: %s", miss)) end
      return
    end
    run = { spell = s.spell, left = n, key = s.key, t = GetTime and GetTime() or 0 }
    local ok, err = pcall(C.CraftRecipe, s.spell, n)
    if not ok then run = nil; if geterrorhandler then geterrorhandler()(err) end end
    look()
    Q.After(3, look)
  end
end

Q:On("TRADE_SKILL_SHOW", function() open = true; look() end)
Q:On("TRADE_SKILL_CLOSE", function() open = nil; run = nil; look() end)
local function stop() if run or sawBusy then run, sawBusy = nil, nil; look() end end
Q:On("UPDATE_TRADESKILL_CAST_STOPPED", function(scrapping) if not scrapping then stop() end end)
-- (one done: the skill, the bags and with them the number are looked at again)
Q:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  -- (a recipe was made, by our button or in the game's own window: MyCraft.lua counts)
  if unit == "player" and not Q.Secret(spell) and type(spell) == "number" and D.db and D.db.recipe and D.db.recipe[spell] then
    Q:Send("QC_CRAFTED", spell, run and run.key or nil)
  end
  if unit ~= "player" or not run or Q.Secret(spell) or spell ~= run.spell then return end
  run.left, run.t = run.left - 1, GetTime and GetTime() or 0
  if run.left < 1 then run = nil else Q.After(3, look) end
  look()
end)
Q:On("UNIT_SPELLCAST_INTERRUPTED", function(unit, _, spell) if unit == "player" and run and not Q.Secret(spell) and spell == run.spell then stop() end end)
-- (a second try that is refused while the first still casts is no end)
Q:On("UNIT_SPELLCAST_FAILED", function(unit, _, spell) if unit == "player" and run and not Q.Secret(spell) and spell == run.spell and not casting() then stop() end end)
Q:On("UNIT_SPELLCAST_STOP", function(unit) if unit == "player" and sawBusy and not run then sawBusy = nil; look() end end)
