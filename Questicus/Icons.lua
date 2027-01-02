-- Questicus map icons: every icon Questicus draws on the world map and the minimap, in themes
-- (Questicus, Blizzard, Questie, ...) and each kind on its own - five pictures to pick from, and a size.
-- Options > Icons. Pins.lua asks here for each icon: IC.Set(texture, kind) dresses a texture.
--
-- The "Questie style" theme: Questicus' own pictures in that style (Media\qi_*.tga, drawn for
-- Questicus - no Questie files are used or needed).
local Q = Questicus
local IC = {}
Q.Icons = IC

local QI = Q.MEDIA .. "qi_"
local RT = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local GOSSIP = "Interface\\GossipFrame\\"
local TRACK = "Interface\\Minimap\\Tracking\\"

-- themes: the variation every kind takes (1-5); `ring` = the coloured ring under route step icons,
-- `area` = the shade of the area objectives can be in ("route" = each step's own colour, or a colour)
IC.THEMES = {
  { "questicus", "Questicus", "Questicus' own icons and coloured route highlights.", 1, ring = true, area = "route" },
  { "blizzard", "Blizzard", "The game's own quest icons (! to pick up, ? to hand in), its raid marks and tracking icons, and gold quest-area highlights like the game's.", 2, ring = false, area = { 1, 0.82, 0.1 } },
  { "questie", "Questie style", "Bold outlined icons in the style Questie players know: ! and ?, a sword, a sack, a cog, a magnifying glass.", 3, ring = false, area = "route" },
  { "marks", "Raid marks", "Raid target marks for every kind of objective - easy to tell apart at a glance.", 4, ring = true, area = "route" },
  { "items", "Pictures", "A picture of the thing for each kind of objective: a sword, a box, a hand, a spyglass, a coin.", 5, ring = true, area = "route" },
}

-- each kind: { key, label, about, five pictures }. A picture: a texture path, "@atlas|fallback path",
-- or false (the Questicus picture). "Q:" = Questicus' Questie-style pictures (Media\qi_<name>).
IC.KINDS = {
  { "accept", "Quest to pick up", "A route step where you pick up a quest.", {
    GOSSIP .. "AvailableQuestIcon", "@QuestNormal|" .. GOSSIP .. "AvailableQuestIcon", "Q:available",
    RT .. "1", GOSSIP .. "DailyQuestIcon" } },
  { "turnin", "Quest to hand in", "Where a finished quest is handed in.", {
    GOSSIP .. "ActiveQuestIcon", "@QuestTurnin|" .. GOSSIP .. "ActiveQuestIcon", "Q:complete",
    "Interface\\RaidFrame\\ReadyCheck-Ready", GOSSIP .. "DailyActiveQuestIcon" } },
  { "kill", "Mobs to kill", "Objectives where you kill something (and route steps that do objectives).", {
    "Interface\\Icons\\Ability_DualWield", "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", "Q:slay",
    RT .. "8", "Interface\\Icons\\INV_Sword_04" } },
  { "loot", "Items to collect", "Objectives where you loot or pick something up.", {
    "Interface\\Icons\\INV_Misc_Bag_08", TRACK .. "Reagents", "Q:loot",
    RT .. "3", "Interface\\Icons\\INV_Box_01" } },
  { "use", "Things to use", "Objectives where you use or click something.", {
    "Interface\\Icons\\INV_Misc_Gear_01", "Interface\\CURSOR\\Interact", "Q:object",
    RT .. "4", "Interface\\CURSOR\\Pickup" } },
  { "explore", "Places to explore", "Objectives where you go somewhere.", {
    "@Waypoint-MapPin-Tracked|Interface\\Icons\\INV_Misc_Map_01", "Interface\\WorldMap\\WorldMap-Icon", "Q:event",
    RT .. "6", "Interface\\Icons\\INV_Misc_Spyglass_02" } },
  { "buy", "Things to buy", "Objectives where you buy something from a vendor.", {
    "Interface\\Icons\\INV_Misc_Coin_02", GOSSIP .. "VendorGossipIcon", "Q:coin",
    RT .. "2", TRACK .. "Banker" } },
  { "travel", "Travel", "Flight masters, flights, boats and your hearthstone on the route.", {
    false, TRACK .. "FlightMaster", "Q:wing",
    GOSSIP .. "TaxiGossipIcon", "Interface\\Icons\\Ability_Mount_Gryphon_01" } },
  { "available", "Other quests", "Every other quest you can pick up (Map & minimap > Every quest you can pick up).", {
    RT .. "1", "@QuestNormal|" .. GOSSIP .. "AvailableQuestIcon", "Q:available_gray",
    GOSSIP .. "AvailableQuestIcon", GOSSIP .. "DailyQuestIcon" } },
  { "mob", "Mobs of your step", "The mobs to kill for the step you're on.", {
    RT .. "8", "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", "Q:slay",
    RT .. "7", "Interface\\Icons\\Ability_Hunter_SniperShot" } },
  { "mobOther", "Other mobs", "On the minimap: mobs of your other quests.", {
    RT .. "7", "Interface\\COMMON\\Indicator-Red", "Q:slay_red",
    RT .. "2", Q.MEDIA .. "dot" } },
  { "rare", "Rares", "Rare mobs and their notable drops (Map & minimap > Rares and notable drops).", {
    "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", "Interface\\Tooltips\\EliteNameplateIcon", "Q:slay_red",
    RT .. "1", "Interface\\Icons\\INV_Misc_Head_Dragon_01" } },
  { "spot", "Objective spots", "The spots of each step's objectives, in the step's colour.", {
    Q.MEDIA .. "dot", "Interface\\COMMON\\Indicator-Yellow", "Q:node",
    Q.MEDIA .. "ring", "Interface\\QuestFrame\\UI-Quest-BulletPoint" } },
}
local BY = {}
for _, k in ipairs(IC.KINDS) do BY[k[1]] = k end
-- spots keep their step colour; these kinds are tinted only when their picture is a plain shape
IC.TINTED = { spot = true, mobOther = true }

local function cfg()
  Q.db.icons = Q.db.icons or {}
  local c = Q.db.icons
  c.pick = c.pick or {}
  c.size = c.size or {}
  c.mini = c.mini or {}          -- (sizes on the minimap, where they aren't the map's)
  return c
end
IC.Cfg = cfg

function IC.Theme()
  local t = cfg().theme or "questicus"
  for _, th in ipairs(IC.THEMES) do if th[1] == t then return th end end
  return IC.THEMES[1]
end
function IC.SetTheme(key)
  local c = cfg()
  c.theme = key
  wipe(c.pick)                   -- a theme sets every kind; pick one by hand afterwards to change it
  IC.Changed()
end
-- the variation (1-5) a kind shows
function IC.Pick(kind)
  local c = cfg()
  return c.pick[kind] or IC.Theme()[4]
end
function IC.SetPick(kind, v)
  cfg().pick[kind] = v
  IC.Changed()
end
function IC.Scale(kind, mini)
  local c = cfg()
  return mini and c.mini[kind] or c.size[kind] or 1
end
-- where: "map", "mini", else both
function IC.SetScale(kind, v, where)
  local c = cfg()
  if where == "mini" then c.mini[kind] = v
  elseif where == "map" then
    c.mini[kind] = IC.Scale(kind, true)        -- (the minimap keeps what it has)
    c.size[kind] = (v ~= 1) and v or nil
  else
    c.size[kind], c.mini[kind] = (v ~= 1) and v or nil, nil
  end
  IC.Changed()
end
function IC.Custom()
  return next(cfg().pick) ~= nil       -- (a size doesn't change the theme)
end
function IC.Ring()
  local c = cfg()
  if c.ring ~= nil then return c.ring end
  return IC.Theme().ring ~= false
end
-- nil: each step's own colour; else { r, g, b } for every objective area
function IC.AreaColor()
  local a = IC.Theme().area
  return type(a) == "table" and a or nil
end

-- the picture a variation stands for: path or atlas, and whether it's usable here
local function resolve(kind, v)
  local k = BY[kind]
  local p = k and k[4][v]
  if p == false or p == nil then return nil end
  if p:sub(1, 2) == "Q:" then return QI .. p:sub(3) end
  return p
end
IC.Resolve = resolve

local atlasOK = {}
local function hasAtlas(a)
  local ok = atlasOK[a]
  if ok == nil then
    ok = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a) and true or false
    atlasOK[a] = ok
  end
  return ok
end

-- dress texture `tex` as kind `kind`; `default` = the Questicus picture (when the kind's picture is
-- "the Questicus one", or isn't there). Returns the size factor for the kind.
function IC.Set(tex, kind, default, mini)
  local p = resolve(kind, IC.Pick(kind)) or default or resolve(kind, 1)
  if p and p:sub(1, 1) == "@" then
    local atlas, fallback = p:match("^@([^|]+)|?(.*)$")
    if atlas and hasAtlas(atlas) and tex.SetAtlas then
      tex:SetAtlas(atlas)
      return IC.Scale(kind, mini)
    end
    p = (fallback ~= "" and fallback) or default
  end
  tex:SetTexture(p)
  tex:SetTexCoord(0, 1, 0, 1)
  return IC.Scale(kind, mini)
end

-- the picture to show for a variation in the options (path, atlas)
function IC.Preview(kind, v)
  local p = resolve(kind, v)
  if not p then
    if kind == "travel" and v == 1 then return "Interface\\Icons\\Ability_Mount_Wyvern_01" end
    return nil
  end
  if p:sub(1, 1) == "@" then
    local atlas, fallback = p:match("^@([^|]+)|?(.*)$")
    if atlas and hasAtlas(atlas) then return nil, atlas end
    return fallback
  end
  return p
end

function IC.Changed()
  if Q.Pins and Q.Pins.RefreshWorld then Q.Pins:RefreshWorld(true) end
  if Q.Pins then Q.Pins.mmVer = (Q.Pins.mmVer or 0) + 1 end
end

function IC.Reset()
  Q.db.icons = nil
  IC.Changed()
end
