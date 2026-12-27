-- Questicus marks: a skull over the mobs of the step you're on, an X over other mobs you still need for a quest in your log (kills and the mobs that
-- drop your quest items); over NPCs with a quest for you their step, in words (GiverMarks.lua). Drawn on nameplates (the game's
-- real raid markers can't be set by addons in WoW Forever).
local Q = Questicus
local L = Q.L
local D, QS, P = Q.Data, Q.Quests, Q.Planner
local M = {}
Q.Marks = M

local CROSS, STAR, SKULL = 7, 1, 8
local ICON = { [CROSS] = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7",
  [SKULL] = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" }
M.ICON, M.SKULL = ICON, SKULL
local need, givers, main = {}, {}, {}   -- npc id -> quest title; givers: GiverMarks.lua's lists
M.need, M.givers, M.main = need, givers, main
local overlays = {}               -- nameplate -> texture frame

local function npcID(unit)
  local guid = Q.UnitGUID(unit)
  local kind, id = Q.ParseGUID(guid)
  if kind == "Creature" or kind == "Vehicle" then return id, guid end
end

function M.NPC(unit) return npcID(unit) end
function M.EachOverlay(fn) for _, o in pairs(overlays) do fn(o) end end

-- what to mark, rebuilt when the quest log or the route changes
M.ver = 0
function M:Rebuild()
  M.ver = M.ver + 1
  wipe(need); wipe(givers)
  if not (D:Ready() and QS.pool) then return end
  for id, e in pairs(QS.log) do
    if not e.complete then
      local info = QS:Info(id)
      local title = (info and info.title) or e.title or ""
      local x = info and info.x or (D:QuestExtra(id) or {})
      local m = P.Meta(id)
      if m and m.lines then
        -- only objectives that aren't finished yet: done with the entrails = no more X on those mobs
        local open = P.OpenLines(id, m)
        for li, l in ipairs(m.lines) do
          if open[li] then
            if l.kind == "kill" then need[tonumber(l.key:sub(2))] = title end
            if l.kind == "loot" then
              -- every mob that can drop it (not those an object of the item's own name pushes out - T-0031)
              local it = tonumber(l.key:sub(2))
              for _, s in ipairs(P.ItemOnGround and P.ItemOnGround(it, D:ItemSources(it)) or D:ItemSources(it)) do
                if s.key:sub(1, 1) == "c" and not s.vendor then need[tonumber(s.key:sub(2))] = title end
              end
            end
          end
        end
        if open[0] or #m.lines == 0 then
          for _, k in ipairs(D:QuestSources(id)) do
            if k:sub(1, 1) == "c" then need[tonumber(k:sub(2))] = title end
          end
        end
      else
        for _, c in ipairs(x[8] or {}) do need[c] = title end
        for _, it in ipairs(x[10] or {}) do
          for _, s in ipairs(P.ItemOnGround and P.ItemOnGround(it, D:ItemSources(it)) or D:ItemSources(it)) do
            if s.key:sub(1, 1) == "c" and not s.vendor then need[tonumber(s.key:sub(2))] = title end
          end
        end
      end
    end
  end
  local ok, by = pcall(Q.GiverMarks.Collect)
  if ok then for npc, l in pairs(by) do givers[npc] = l end elseif geterrorhandler then geterrorhandler()(by) end
  M:RebuildMain(true)
  M:RefreshPlates()
end

-- the mobs of the step you're on (the guide's current step): skull instead of X
local mainSig
function M:RebuildMain(force)
  local s = P.steps and P.steps[(Q.Guide and Q.Guide.focus) or 1]
  local sig = s and (s.type .. ":" .. table.concat(s.quests or {}, ",") .. (s.run and s.key or "")) or ""
  if sig == mainSig and not force then return end
  mainSig = sig
  M.ver = (M.ver or 0) + 1
  wipe(main)
  if s and s.type == "complete" then
    for _, e in ipairs(P.StepPoints(s)) do
      local k = e.p.key
      if type(k) == "string" and k:sub(1, 1) == "c" then main[tonumber(k:sub(2))] = (QS:Info(e.id) or {}).title or "" end
    end
  end
  -- (the run guide's boss or quest mob)
  if s and s.run and s.point and type(s.point.key) == "string" and s.point.key:sub(1, 1) == "c" and (s.stop.kind == "boss" or s.stop.kind == "quest") then
    main[tonumber(s.point.key:sub(2))] = s.titles[1] or s.task.short
  end
  if not force then M:RefreshPlates() end
end

function M:Kind(unit)
  local id = npcID(unit)
  if not id then return end
  -- attackable or not: some objectives are friendly NPCs (heal the Injured Deathguard)
  local dead = UnitIsDead and UnitIsDead(unit)
  if Q.Grind and not dead and not P.Paused() and Q.Grind.IsMob(id) then return SKULL, L["Grind mode"] end
  if main[id] and not dead then return SKULL, main[id] .. L[" (current step)"] end
  if need[id] and not dead then return CROSS, need[id] end
  if givers[id] and Q.Data:RightPlace("c" .. id) and not (UnitCanAttack and UnitCanAttack("player", unit)) then return STAR, Q.GiverMarks.Line(givers[id]), givers[id], id end
end

-- ------------------------------------------------------------------ nameplates
local function overlay(plate)
  local o = overlays[plate]
  if not o then
    o = CreateFrame("Frame", nil, plate)
    o:SetSize(22, 22)
    o.giver = false
    o:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    o.tex = o:CreateTexture(nil, "OVERLAY")
    o.tex:SetAllPoints()
    overlays[plate] = o
  end
  return o
end

-- above the plate's own name: nameplate addons (EllesmereUI, Plater ...) write the name above the
-- bar, outside the plate's box, so the mark hangs on the name's text itself. Nothing on the plate is
-- MEASURED (GetTop / GetRect ... on an enemy's plate is a blocked action on WoW Forever, reported
-- even inside pcall) - the mark is only anchored to the name, which needs no measuring.
-- (bug job T-0035: a plate can hold parts of the game's own that addons may not touch at all - reading one is
-- an error - and since 1.60.1 71542 "is it shown" can be a secret on an enemy's plate, which can't be tested. Such a
-- part is passed over, and so is everything inside it)
local LETTER = "%a"
local function usable(o)
  if o == nil or type(o) ~= "table" then return false end
  local okF, no = pcall(function() return o.IsForbidden and o:IsForbidden() end)
  if not okF or Q.Secret(no) or no then return false end
  local okS, on = pcall(function() return o:IsShown() end)
  if not okS or Q.Secret(on) then return false end
  return on and true or false
end
local function nameText(f, depth, skip, want)
  if not f or f == skip or depth > 4 then return end
  local ok, regions = pcall(function() return { f:GetRegions() } end)
  local any
  for _, r in ipairs(ok and regions or {}) do
    if usable(r) and r.GetObjectType and r:GetObjectType() == "FontString" then
      local okT, txt = pcall(r.GetText, r)
      if okT and type(txt) == "string" and not Q.Secret(txt) and txt ~= "" then
        if want and txt == want then return r, true end
        -- a name has letters (not "100%" or a level number)
        if not any and txt:find(LETTER) and not txt:find("%%") then any = r end
      end
    end
  end
  local okC, kids = pcall(function() return { f:GetChildren() } end)
  for _, k in ipairs(okC and kids or {}) do
    if k ~= skip and usable(k) then
      local r, exact = nameText(k, depth + 1, skip, want)
      if exact then return r, true end
      any = any or r
    end
  end
  return any
end
-- on a plate Toque draws, a kill mark goes where Toque puts the raid mark, beside one that's already there (user 2026-12-26: "the raid marker isn't
-- lining up with the one from ever arrow, these addons should talk so they match up"). It hangs on Toque's own spot, so it moves along with it
local function toqueSpot(plate, o)
  local TA = rawget(_G, "ToqueAPI")
  local fn = type(TA) == "table" and TA.MarkAnchor
  if type(fn) ~= "function" then return false end
  local ok, region, dx, size = pcall(fn, plate)
  if not ok or type(region) ~= "table" then return false end
  dx, size = tonumber(dx) or 0, tonumber(size) or 22
  if o.anchor == region and o.dx == dx and o.size == size then return true end
  o.anchor, o.dx, o.size = region, dx, size
  o:SetSize(size, size)
  o:ClearAllPoints()
  o:SetPoint("CENTER", region, "CENTER", dx, 0)
  return true
end
local function place(plate, o, unit)
  if o.kill and toqueSpot(plate, o) then return end
  if o.size then o.size, o.dx, o.anchor = nil, nil, nil; o:SetSize(22, 22) end
  local want
  if unit and UnitName then
    local ok, n = pcall(UnitName, unit)
    if ok and type(n) == "string" and not Q.Secret(n) then want = n end
  end
  local fs = nameText(plate, 1, o, want)
  if o.anchor == (fs or plate) then return end
  o.anchor = fs or plate
  o:ClearAllPoints()
  if fs then
    -- (a name's box can be much taller than its letters: sit just over the letters, from the box's
    -- middle and the font's size - read from the font, nothing measured)
    local ok, _, size = pcall(fs.GetFont, fs)
    size = ok and tonumber(size) or 12
    o:SetPoint("BOTTOM", fs, "CENTER", 0, size * 0.5 + 2)
  else
    o:SetPoint("BOTTOM", plate, "TOP", 0, 2)
  end
end
M.PlaceOn = place

function M:Plate(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
  local plate = C_NamePlate.GetNamePlateForUnit(unit)
  if not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
  local kind, _, list, npc
  if Q.db.marks.plates and not (Q.CollectOnly and Q.CollectOnly()) then kind, _, list, npc = M:Kind(unit) end
  local o = overlays[plate]
  if not kind then if o then o:Hide(); Q.GiverMarks.Hide(o) end return end
  o = overlay(plate)
  o.tex:SetShown(kind ~= STAR)
  o.kill = kind ~= STAR
  if kind == STAR then Q.GiverMarks.Show(o, npc, list, unit) else Q.GiverMarks.Hide(o); o.tex:SetTexture(ICON[kind]) end
  o:Show()
  place(plate, o, unit)
  -- (the plate's addon writes its text a moment after the plate appears)
  Q.After(0.05, function() if o:IsShown() then place(plate, o, unit) end end)
end
Q:On("PLAYER_TARGET_CHANGED", function()
  Q.After(0.05, function()
    for plate, o in pairs(overlays) do
      if o:IsShown() then place(plate, o, plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)) end
    end
  end)
end)

function M:RefreshPlates()
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    if unit then M:Plate(unit) elseif overlays[plate] then overlays[plate]:Hide() end
  end
end

-- Real raid markers are NOT possible: SetRaidTarget is protected in WoW Forever (ADDON_ACTION_FORBIDDEN
-- when an addon calls it), so Questicus only draws its own marks.

Q:On("NAME_PLATE_UNIT_ADDED", function(unit) M:Plate(unit) end)
Q:On("NAME_PLATE_UNIT_REMOVED", function(unit)
  local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
  if plate and overlays[plate] then overlays[plate]:Hide(); Q.GiverMarks.Hide(overlays[plate]) end
end)
-- a mob dies: its skull / X goes at once (the plate itself can stay a moment while the game lets you loot it)
Q:On("UNIT_HEALTH", function(unit)
  if type(unit) ~= "string" or unit:sub(1, 9) ~= "nameplate" then return end
  if UnitIsDead and UnitIsDead(unit) then M:Plate(unit) end
end)
-- (a raid mark set or cleared: Toque makes room for it beside ours)
Q:On("RAID_TARGET_UPDATE", function() if rawget(_G, "ToqueAPI") then Q.Throttle("marksraid", 0.1, function() M:RefreshPlates() end) end end)
Q:On("QC_QUESTS_CHANGED", function() Q.Throttle("marks", 0.5, function() M:Rebuild() end) end)
Q:On("QC_PLAN_UPDATED", function() Q.Throttle("marks", 0.5, function() M:Rebuild() end) end)
Q:On("QC_TARGET_CHANGED", function() Q.Throttle("marksmain", 0.3, function() M:RebuildMain() end) end)

-- ------------------------------------------------------------------ mob info (ForeverDB, from Drop Tables)
-- gold = {[npc] = {average copper per kill, smallest, largest, kills}}; skin = {[item] = {npc, chance, ...}}
local skinBy                      -- [npc] = { {item, chance}, ... } built once
local function skinsOf(npc)
  local db = Q.Data and Q.Data.db
  if not (db and db.skin) then return nil end
  if not skinBy then
    skinBy = {}
    for item, t in pairs(db.skin) do
      for k = 1, #t - 1, 2 do
        local l = skinBy[t[k]] or {}
        l[#l + 1] = { item, t[k + 1] }
        skinBy[t[k]] = l
      end
    end
    for _, l in pairs(skinBy) do table.sort(l, function(x, y) return x[2] > y[2] end) end
  end
  return skinBy[npc]
end
local SKINNING_LINE = 393
local function canSkin()
  if GetProfessions and GetProfessionInfo then
    local ok, a, b = pcall(GetProfessions)
    for _, i in ipairs(ok and { a, b } or {}) do
      local ok2, _, _, _, _, _, _, line = pcall(GetProfessionInfo, i)
      if ok2 and line == SKINNING_LINE then return true end
    end
  end
  if IsSpellKnown then
    for _, s in ipairs({ 8613, 8617, 8618, 10768 }) do if IsSpellKnown(s) then return true end end
  end
  return false
end
-- (through Q.UnitGUID / Q.ParseGUID: a GUID can be a secret value on this client)
local function npcOf(unit) return (npcID(unit)) end
local function money(c)
  if GetCoinTextureString then return GetCoinTextureString(c) end
  return c .. "c"
end
-- money per kill (and what skinning gives, if you can skin) on mobs you can fight
local function mobInfo(tt, unit)
  if Q.db.marks.mobInfo == false then return end
  if not (UnitCanAttack and UnitCanAttack("player", unit)) or UnitIsPlayer(unit) then return end
  local npc = npcOf(unit)
  local db = npc and Q.Data and Q.Data.db
  if not db then return end
  local g = db.gold and db.gold[npc]
  if g and g[1] and g[1] > 0 then
    tt:AddLine(L["Questicus: about "] .. money(g[1]) .. L[" per kill"], 0.25, 0.82, 0.79)
  end
  local sk = canSkin() and skinsOf(npc)
  if sk and #sk > 0 then
    local parts = {}
    for k = 1, math.min(3, #sk) do
      local id, ch = sk[k][1], sk[k][2]
      local name = Q.GetItemInfo(id) or (Q.Data.Name and Q.Data:Name("i" .. id)) or ("item " .. id)
      parts[#parts + 1] = name .. " " .. math.floor(ch / 100 + 0.5) .. "%"
    end
    tt:AddLine(L["Skinning: "] .. table.concat(parts, ", "), 0.85, 0.7, 0.45)
  end
end

-- tooltip line on units we mark (modern tooltip API; never in combat, never on forbidden tooltips)
local function tipLine(tt)
  if Q.off then return end
  if (Q.CollectOnly and Q.CollectOnly()) then return end        -- collection mode: Questicus adds nothing
  if not tt or (tt.IsForbidden and tt:IsForbidden()) or (InCombatLockdown and InCombatLockdown()) then return end
  local ok, _, unit = pcall(tt.GetUnit, tt)
  if not ok or type(unit) ~= "string" then return end
  local ok2, kind, why, list = pcall(M.Kind, M, unit)
  if ok2 and kind then tt:AddLine("|T" .. (list and Q.GiverMarks.SIGN[list[1].kind] or ICON[kind]) .. L[":12|t Questicus: "] .. why, 0.25, 0.82, 0.79, list ~= nil) end
  pcall(mobInfo, tt, unit)
end
Q:Command("mobinfo", "money per kill and skinning on mob tooltips on / off", function()
  Q.db.marks.mobInfo = Q.db.marks.mobInfo == false
  Q:Print(L["mob tooltips: "] .. (Q.db.marks.mobInfo and L["on"] or L["off"]))
end)
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, tipLine)
elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetUnit") then
  GameTooltip:HookScript("OnTooltipSetUnit", tipLine)
end
