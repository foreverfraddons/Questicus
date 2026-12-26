-- Setup as you play (user 2026-12-26: "I like the idea of setting up things as the player interacts with something that has a related
-- feature", "Yes build it like this"). What Questicus can ask, what every answer sets, and which one holds now: read from the settings
-- themselves, so Options, the Mode page and this always say the same. When it asks: Ask.lua. The page: HubSetup.lua. The first login: First.lua.
local Q = Questicus
local L = Q.L
local P, G, QS, T = Q.Planner, Q.Gear, Q.Quests, Q.T
local MO, TK = Q.Modes, Q.Tuck
local SU = {}
Q.Setup = SU

-- ------------------------------------------------------------------ where a setting lives
-- "P" the character's (a mode's own go through Modes.lua), "N" the pins, "G" the guide, "T" the tucked guide, "A" what tucks it, "H" the big window, "R" the dungeon window, "C" what the character is doing, "D" the account
local function copy(t) if type(t) ~= "table" then return t end local o = {}; for k, v in pairs(t) do o[k] = copy(v) end return o end
local INMODE = {}
for _, k in ipairs(MO.KEYS) do INMODE[k] = true end
local DEF = { flights = true, autoFly = false, gearTip = true, partySync = true, runGuide = true, bossTracker = true, objectives = true, others = false,
  gather = false, fight = false, locked = false, todayMenu = true, enchHint = false }
local function box(w)
  if w == "P" then return Q.prefs elseif w == "N" then return Q.db.pins elseif w == "G" then return Q.db.guide elseif w == "T" then return TK.Cfg()
  elseif w == "A" then return TK.Cfg().auto elseif w == "H" then return Q.Hub.Cfg() elseif w == "C" then return Q.char elseif w == "R" then return Q.RunWindow.Cfg() end
  return Q.db
end
local function read(w, k)
  if w == "P" and INMODE[k] then return MO.Get(MO.Cur(), k) end
  local v = box(w)[k]
  if v == nil then v = DEF[k] end
  return v
end
local function write(w, k, v)
  -- (the mode you play lives in the prefs: it keeps the change)
  box(w)[k] = v
end
SU.Read = read

-- ------------------------------------------------------------------ everything it can ask
-- { key, group, name, moment (when it asks), size "C" card / "L" small, level, question, text, answers, say = what the line in the guide says }
-- an answer: { name, text, { place, setting, value } ... ; fn = does more, on = says whether it holds (without it: when all its settings do), when = is there to choose now }
SU.GROUPS = { "Quests", "Gear", "Travel", "Around you", "Groups", "The guide", "How you play", "Level 60" }
local function spec(role) return { G.RoleName(role), "", { "P", "autoReward", true }, on = function() return G.SpecPicked() and Q.prefs.role == role end, fn = function() G.PickSpec(role) end } end
local function gather(on) return function() if Q.Gather then Q.Gather.SetOn(on) end end end
local function hearth(on) return function() Q.Flight.SetHearth(on) end end
local function prof(m) return function(live) Q.prefs.profMethod = m; if live and Q.Data:Ready() then Q.ProfGuide.Show(SU.line) end end end
local function bar(v) return function() local c = Q.Hub.Cfg(); c.bar, c.barWas = v, v end end
local function noEvent() if Q.char.emode then Q.Events.Mode(nil) end end
-- an endgame goal (Endgame.lua). page: the plan opens as well, when it was asked while playing
local function goal(k, page) return function(live) Q.End.Set(k, true); if live and page then Q.Hub.Show("end") end end end
local function has(k) return function() return Q.End.Has(k) ~= nil end end
local function hasNot(k) return function() return Q.End.Has(k) == nil end end
local function never() return false end
-- (several goals picked: the one that counts most)
local function firstGoal(k) return function() return Q.End.List()[1] == k end end
-- what a habit asks (Habits.lua): the mode you play, or another one
local function mode(k, v) return function() MO.Set(MO.Cur(), k, v) end end
local function modeIs(k, v) return function() return MO.Get(MO.Cur(), k) == v end end
local function pick(m) return function() MO.Pick(m) end end
local function playing(m) return function() return MO.Cur() == m end end
local function repOn() return Q.char.farm ~= nil and Q.char.farm.kind == "rep" end
-- the holiday that is on, with quests for you
function SU.Event()
  for _, e in ipairs(Q.Events.LIST) do if e.key ~= "other" and Q.Events.Active(e.key) and (Q.Events.Counts()[e.key] or 0) > 0 then return e.key end end
end
local function running() return read("P", "runGuide") ~= false and read("D", "bossTracker") ~= false end
local function size(v) return function() if (v == "small") ~= (Q.RunWindow.Size() == "small") then Q.RunWindow.SetSize(v) end end end
SU.ITEMS = {
  { "clicks", "Quests", "Take and hand in quests", "Your third quest by hand", "C", 2, "Want me to click these for you?", "You have taken and handed in a few quests yourself. I can do it when you talk to someone on your route.", {
    { "Take and hand in", "Hold Shift to do one yourself", { "P", "autoAccept", true }, { "P", "autoTurnIn", true } },
    { "Only hand in", "I read new quests first", { "P", "autoAccept", false }, { "P", "autoTurnIn", true } },
    { "No", "I click everything", { "P", "autoAccept", false }, { "P", "autoTurnIn", false } } } },
  { "elite", "Quests", "Elite quests", "The first elite quest somebody offers you", "C", 8, "This one has elites. Do you want quests like it?", "Elite quests pay well, but most need a friend or two.", {
    { "Easy ones", "Those I can do alone or with one friend", { "P", "elite", "some" } },
    { "Yes, I play with others", "Group quests are planned in", { "P", "elite", "group" } },
    { "Leave them out", "No elites on my route", { "P", "elite", "solo" } } } },
  { "escort", "Quests", "Escort quests", "Your first escort quest", "L", 5, "Escort quests on your route?", "They start as soon as you accept, so I always ask before one begins.", {
    { "Yes", "Always with a warning first", { "P", "escort", true } }, { "No", "Never routed", { "P", "escort", false } } } },
  { "craft", "Quests", "Cooking and profession quests", "Your first cooking or profession quest", "L", 5, "Profession quests too?", "They cost time and materials, and raise your skill.", {
    { "Yes", "Route them in", { "P", "cooking", true }, { "P", "profQuests", true } },
    { "Only cooking", "Food is always useful", { "P", "cooking", true }, { "P", "profQuests", false } },
    { "No", "Leave them out", { "P", "cooking", false }, { "P", "profQuests", false } } } },
  { "pvp", "Quests", "PvP and battleground quests", "Your first battleground or PvP quest", "L", 10, "PvP quests on your route?", "They send you into battlegrounds or contested ground.", {
    { "Yes", "Plan them in", { "P", "pvp", true } }, { "No", "Stay with normal quests", { "P", "pvp", false } } } },
  { "repeats", "Quests", "Repeatable quests", "Your first repeatable quest", "L", 10, "Hand these in for reputation?", "You can repeat this one. I can route turn-ins like it.", {
    { "Yes", "When it is on the way", { "P", "repeatable", true }, { "P", "rep", true } }, { "No", "Never routed", { "P", "repeatable", false }, { "P", "rep", false } } } },
  { "holiday", "Quests", "Holiday quests", "A holiday begins", "C", 1, "A holiday is on. Want its quests?", "Its quests are only here for a few days.", {
    { "Do the event now", "Just for now, then back to your mode", { "P", "seasonal", false }, on = function() return Q.char.emode ~= nil end, fn = function() local e = SU.Event(); if e then Q.Events.Mode(e) end end, when = function() return SU.Event() ~= nil end },
    { "Mix them in", "When they are on the way", { "P", "seasonal", true }, on = function() return not Q.char.emode and read("P", "seasonal") == true end, fn = noEvent },
    { "Leave them out", "The mode button still has them", { "P", "seasonal", false }, on = function() return not Q.char.emode and read("P", "seasonal") ~= true end, fn = noEvent } } },
  { "spec", "Gear", "Your spec", "Your first choice of rewards", "C", 1, "Which spec are you playing?", "You pick it, I don't guess. With it I can mark the best reward and find you upgrades.", function()
      local out = {}
      for i, r in ipairs(G.ROLES[Q.player.class] or { "melee" }) do out[i] = spec(r) end
      return out
    end },
  { "gear", "Gear", "Upgrades", "Somebody sells an upgrade for you", "C", 4, "There is an upgrade here. Should I look out for those?", "I compare what vendors and quests offer with what you wear.", {
    { "Yes, take me to them", "Worth a short detour", { "P", "gear", "route" } }, { "Only on the way", "No extra walking", { "P", "gear", "onway" } }, { "No", "I find my own gear", { "P", "gear", "off" } } } },
  { "score", "Gear", "Scores on item tooltips", "You compare two items", "L", 5, "Keep the score on item tooltips?", "One line that says how much better or worse it is for you.", {
    { "Yes", "On every item", { "P", "gearTip", true } }, { "No", "Keep tooltips clean", { "P", "gearTip", false } } } },
  { "fly", "Travel", "Flights", "Your first flight master", "C", 1, "Should I take flights for you?", "When the route says fly, I can pick the place as soon as you talk to a flight master.", {
    { "Yes", "One click and you are off", { "P", "flights", true }, { "P", "autoFly", true } }, { "I pick the flight", "The route still plans with them", { "P", "flights", true }, { "P", "autoFly", false } },
    { "No flights", "Walk everywhere", { "P", "flights", false }, { "P", "autoFly", false } } } },
  { "hearth", "Travel", "Your hearthstone", "An innkeeper asks about your home", "C", 1, "Can I plan with your hearthstone?", "I use it where it saves the most walking, and tell you when to set a new home.", {
    { "Yes", "Plan with it", on = function() return not Q.Flight.HearthOff() end, fn = hearth(true) }, { "No", "I keep it for myself", on = function() return Q.Flight.HearthOff() and true or false end, fn = hearth(false) } } },
  { "map", "Travel", "The world map", "You open the world map", "C", 3, "What do you want to see on the map?", "Your route is on it already. You can have more, or less.", {
    { "Route and objectives", "Where to go and what to do there", { "N", "world", true }, { "N", "objectives", true }, { "N", "others", false } },
    { "Every quest too", "Also those I would skip", { "N", "world", true }, { "N", "objectives", true }, { "N", "others", true } },
    { "Only the next steps", "A quiet map", { "N", "world", true }, { "N", "objectives", false }, { "N", "others", false } } } },
  { "zone", "Travel", "Zone by zone", "The last quests of a zone", "L", 10, "Finish this zone before moving on?", "Only a few quests are left here, and the next steps lead somewhere else.", {
    { "Finish it first", "Zone by zone", { "P", "stayInZone", true } }, { "Best first", "Go where it pays", { "P", "stayInZone", false }, { "P", "allInZone", false } } } },
  { "gather", "Around you", "Herbs and ore", "You can gather", "C", 3, "Gather along the way?", "You have a gathering skill. I can lead you past herbs and ore that lie close to your route.", {
    { "Yes", "Short bends only", on = function() return Q.Gather and Q.Gather.On() or false end, fn = gather(true) }, { "No", "Just quests", on = function() return not (Q.Gather and Q.Gather.On()) end, fn = gather(false) } } },
  { "prof", "Around you", "Profession guide", "You open a profession", "C", 5, "Want a plan from here to 300?", "Step by step, the fast way or the cheap way, with a shopping list for every step.", {
    { "Fast", "Fewest crafts", on = function() return Q.ProfGuide.Method() == "fast" end, fn = prof("fast") }, { "Cheap", "Least gold", on = function() return Q.ProfGuide.Method() == "cheap" end, fn = prof("cheap") } } },
  { "books", "Around you", "Library books", "You find a library book", "L", 5, "Collect these books?", "There are more of them, and a librarian who pays for each set.", {
    { "Yes", "Pick them up on the way", { "P", "books", true } }, { "No", "Leave them", { "P", "books", false } } } },
  { "secrets", "Around you", "Secrets", "You come near a secret", "L", 10, "Secrets on your route?", "Hidden quest chains and collectibles, solved ones only.", {
    { "Yes", "When I'm close", { "P", "secrets", true } }, { "Leave them out", "The mode button still has them", { "P", "secrets", false } } } },
  { "pets", "Around you", "Companions from vendors", "Somebody sells a pet", "L", 5, "Collect companions?", "I can take you past vendors with pets you don't have, when you can afford them.", {
    { "Yes", "On the way", { "P", "companions", true } }, { "No", "Not for me", { "P", "companions", false } } } },
  { "explore", "Around you", "New places", "You uncover new ground", "L", 4, "Uncover the whole map as you go?", "Every new place gives a little experience.", {
    { "Yes", "Short bends to new places", { "P", "explore", true } }, { "No", "Only where quests go", { "P", "explore", false } } } },
  { "rares", "Around you", "Rares on the map", "You meet a rare", "L", 8, "Show rares on the map?", "With what they drop.", {
    { "Yes", "On the world map", { "P", "collectibles", true } }, { "No", "Leave them out", { "P", "collectibles", false } } } },
  { "dungeon", "Groups", "Dungeon quests", "A dungeon is in reach", "C", 10, "Plan dungeons in?", "Their quests give good gear but need a group. I can collect them before you go.", {
    { "Yes", "Collect the quests first", { "P", "dungeons", true } }, { "Only when I ask", "They are on the Dungeons page", { "P", "dungeons", false } } } },
  { "run", "Groups", "Inside a dungeon", "You enter your first dungeon", "C", 10, "Guide you through?", "Bosses in order, your quests, the loot that is better for you, and the time.", {
    { "Yes, all of it", "The full window", { "P", "runGuide", true }, { "D", "bossTracker", true }, on = function() return running() and Q.RunWindow.Size() ~= "small" end, fn = size("normal") },
    { "One line", "Small, at the top", { "P", "runGuide", true }, { "D", "bossTracker", true }, on = function() return running() and Q.RunWindow.Size() == "small" end, fn = size("small") },
    { "No", "I know the way", { "P", "runGuide", false }, { "D", "bossTracker", false } } } },
  { "party", "Groups", "Follow the party leader", nil, "C", 1, "Follow your leader's route?", "You both see the same steps in the same order.", {
    { "Always ask", "In every party whose leader uses Questicus", { "P", "partySync", true } }, { "Never", "Keep my own route", { "P", "partySync", false } } } },
  { "tuck", "The guide", "The guide tucked away", "You close the guide", "C", 1, "Where should it go?", "A click on the small thing brings the guide back. You can drag it to any edge, or anywhere.", {
    { "Edge tab", "At any side of the screen", on = function() return TK.Picked() == "edge" end, fn = function() TK.SetStyle("edge") end }, { "Round button", "Anywhere", on = function() return TK.Picked() == "round" end, fn = function() TK.SetStyle("round") end },
    { "Tracker", "On top of the quest tracker", on = function() return TK.Picked() == "tracker" end, fn = function() TK.SetStyle("tracker") end }, { "One line", "Where the guide stands", on = function() return TK.Picked() == "line" end, fn = function() TK.SetStyle("line") end } } },
  { "fight", "The guide", "The guide in fights", "After a few fights", "L", 3, "Make way in fights?", "I can tuck the guide away when a fight starts and bring it back after.", {
    { "Yes", "By itself", { "A", "fight", true } }, { "No", "It stays", { "A", "fight", false } } } },
  { "lock", "The guide", "The guide's place", "You move the guide again", "L", 1, "Lock it here?", "So a stray click doesn't move it.", {
    { "Lock it", "Options, General unlocks it", { "G", "locked", true } }, { "No", "I move it a lot", { "G", "locked", false } } } },
  { "bar", "The guide", "The page icons", "You click your first page icon", "L", 1, "Where do you want these icons?", "They are the pages of the big window.", {
    { "In the guide", "A row under the title", on = function() return Q.Hub.Bar() == "inside" end, fn = bar("inside") }, { "Beside it", "A column as long as the guide", on = function() return Q.Hub.Bar() == "beside" end, fn = bar("beside") },
    { "On mouse-over", "Hidden until then", on = function() return Q.Hub.Bar() == "hover" end, fn = bar("hover") } } },
  { "h_skip", "How you play", "Quests you skip", "You skip three quests on one day", "H", 4, "Leave out quests like these?", "You skipped three today. Fast keeps only the quests that are worth the walk.", {
    { "Leave them out", "One change to the mode you play", on = function() return MO.Cur() ~= "fast" and MO.Get(MO.Cur(), "style") == "speed" end, fn = mode("style", "speed") },
    { "Switch to Fast", "A whole new pace", on = playing("fast"), fn = pick("fast") }, { "No, just those three", "", on = function() return MO.Get(MO.Cur(), "style") ~= "speed" end, fn = function() end } } },
  { "h_extra", "How you play", "Quests you take yourself", "You take three quests that aren't on your route", "H", 4, "You seem to want them all. Switch to Everything?", "It keeps every quest on the route and finishes a zone before moving on.", {
    { "Switch to Everything", "Every quest, zone by zone", on = playing("all"), fn = pick("all") }, { "Only finish zones first", "One change to the mode you play", on = function() return MO.Cur() ~= "all" and MO.Get(MO.Cur(), "allInZone") == true end, fn = mode("allInZone", true) },
    { "No", "What you take is on the route anyway", on = function() return MO.Cur() ~= "all" and MO.Get(MO.Cur(), "allInZone") ~= true end, fn = function() end } } },
  { "h_gear", "How you play", "Upgrades you skip", "You skip three upgrades on one day", "H", 5, "Stop walking to upgrades?", "I can still show them when they are on the way.", {
    { "Only on the way", "No extra walking", on = modeIs("gear", "onway"), fn = mode("gear", "onway") }, { "No gear at all", "I find my own", on = modeIs("gear", "off"), fn = mode("gear", "off") },
    { "Keep them", "I was in a hurry", on = modeIs("gear", "route"), fn = function() end } } },
  { "h_own", "How you play", "Pick-ups you skip", "You skip three quests to pick up on one day", "H", 4, "Rather only your own quests?", "I stop suggesting new ones and help you finish what you have.", {
    { "Yes, My quests", "Only what you pick up yourself", on = playing("mine"), fn = function() MO.Mine(true) end }, { "No", "I didn't want those three", on = function() return MO.Cur() ~= "mine" end, fn = function() end } } },
  { "h_group", "How you play", "Group quests", "You finish three group quests with others", "H", 8, "Plan group quests while you're together?", "They leave the route again when the party ends.", {
    { "Yes, in this party", "Until it ends", when = function() return Q.Habits.Together() end, on = function() return Q.char.groupNow ~= nil end, fn = function() Q.Habits.PartyOn() end },
    { "Always", "One change to the mode you play", on = function() return Q.char.groupNow == nil and MO.Get(MO.Cur(), "elite") == "group" end, fn = function() Q.char.groupNow = nil; MO.Set(MO.Cur(), "elite", "group") end },
    { "No", "I pick them myself", on = function() return MO.Get(MO.Cur(), "elite") ~= "group" end, fn = function() end } } },
  { "h_camp", "How you play", "Farming without a quest", "You fight in one place for ten minutes, for no quest", "H", 5, "Farming? I know a better place.", "More enemies of your level, close together, with few casters. The Farming page has them all.", {
    { "Take me there", "Just for now", page = function() Q.Hub.Show("farm") end, when = function() return Q.Habits.Better() ~= nil end, on = function() return Q.char.gmode ~= nil end, fn = function(live) local s = live and Q.Habits.Better(); if s then Q.Grind.Start(s) end end },
    { "I'm fine here", "", on = function() return Q.char.gmode == nil end, fn = function() end } } },
  { "keys55", "Level 60", "Attunements and keys", "You reach level 55", "C", 55, "Start your keys and attunements now?", "Most of them run through dungeons you do for experience anyway. Begun now, they are done when you reach 60.", {
    { "Plan them in", "Their quests join your route", on = function() return Q.End.Has("keys") ~= nil and not Q.char.goalOnly end, fn = function() Q.End.Set("keys", true); if Q.char.goalOnly then Q.char.goalOnly = nil; Q.End.Changed(true) end end },
    { "Only Onyxia", "The longest one, Onyxia's Lair needs it", on = function() return Q.End.Has("keys") ~= nil and Q.char.goalOnly == "ony" end, fn = function() Q.End.Set("keys", true); Q.char.goalOnly = "ony"; Q.End.Changed(true) end },
    { "Not now", "The Endgame page has them", on = hasNot("keys"), fn = function() Q.End.Set("keys", false) end } } },
  { "end60", "Level 60", "Your endgame plan", "You reach level 60", "C", 60, "You made it. What do you want to work on?", "Pick one now, as many as you like on the page that opens. I plan your evenings around them.", {
    { "Attunements and keys", "Raid doors and dungeon doors", on = firstGoal("keys"), fn = goal("keys", true) }, { "Dungeon Set 2", "Your class set, upgraded piece by piece", on = firstGoal("set2"), fn = goal("set2", true) },
    { "Gear for raids", "The best for your spec, slot by slot", on = firstGoal("gear"), fn = goal("gear", true) }, { "Show me everything", "Opens your endgame plan", page = function() Q.Hub.Show("end") end, on = function() return #Q.End.List() == 0 end, fn = function(live) if live then Q.Hub.Show("end") end end } } },
  { "set2", "Level 60", "Dungeon Set 2", "You get your class set's bracers", "C", 58, "Start Dungeon Set 2 with these?", "The bracers of your class' first set are all you need to begin. The set grows from there, piece by piece.", {
    { "Yes, start it", "Leads you to the first quest", on = has("set2"), fn = function(live) Q.End.Set("set2", true); local id = live and Q.End.Set2Next(); if id then Q.GearGuide.Focus(id) end end },
    { "No", "The Endgame page still has it", on = hasNot("set2"), fn = function() Q.End.Set("set2", false) end } } },
  { "raid", "Level 60", "Onyxia's amulet", "You stand before Onyxia's Lair without it", "C", 58, "Get the amulet?", "Onyxia's Lair needs the Drakefire Amulet: a long chain through Blackrock Depths and Blackrock Spire. I lead you quest by quest.", {
    { "Yes, start it", "Its next quest comes first", on = has("keys"), fn = function(live) Q.End.Set("keys", true); if live then Q.Hub.Show("attune", "ony"); local a = Q.Attune.Get(Q.Attune.ByKey("ony")); if a.next and a.next.kind == "quest" then Q.Hub.GoQuest(a.goal, a.next) end end end },
    { "Show me the chain", "Opens Attunements", page = function() Q.Hub.Show("attune", "ony") end, on = never, fn = function(live) if live then Q.Hub.Show("attune", "ony") end end },
    { "Not now", "The Attunements page has it", on = hasNot("keys"), fn = function() end } } },
  { "reals", "Level 60", "Tarnished Undermine Reals", "You get your first one", "C", 55, "Collect these?", "Dungeon bosses give one a day. In Booty Bay they buy rings, cloaks, belts and trinkets. I keep count and know who still has one today.", {
    { "Yes", "A daily list of bosses", on = has("reals"), fn = function(live) Q.End.Set("reals", true); if live then Q.Farm.Show("reals") end end }, { "Only count them", "No plan for them", on = hasNot("reals"), fn = function() Q.End.Set("reals", false) end } } },
  { "quarter", "Level 60", "Farm reputation", "You talk to a quartermaster", "L", 55, "Work on this reputation?", "There is gear for your spec at a higher standing.", {
    { "Yes", "Just for now", page = function() Q.Hub.Show("rep") end, on = repOn, fn = function(live) if live and SU.fac then Q.Farm.Rep(SU.fac, SU.stand) end end }, { "Later", "The Reputation page has it", on = function() return not repOn() end, fn = function() end } } },
  { "enchant", "Level 60", "Enchant reminders", "You put on a piece without an enchant", "L", 60, "Remind you of enchants?", "I know the best ones for your spec, and who makes them.", {
    { "Yes", "Named in the chat, once for each piece", { "P", "enchHint", true } }, { "No", "I look after that", { "P", "enchHint", false } } } },
  { "daily", "Level 60", "At level 60, ask what I want to do", "Your second day at 60", "L", 60, "Ask you every day what you want to do?", "The guide shows a list instead of a route until you pick something.", {
    { "Yes", "Once a day", { "P", "todayMenu", true } }, { "No", "Always the whole route", { "P", "todayMenu", false } } } },
}
SU.BY = {}
for _, e in ipairs(SU.ITEMS) do
  e.key, e.group, e.name, e.moment, e.size, e.level, e.question, e.text, e.answers = e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9]
  SU.BY[e.key] = e
end

-- ------------------------------------------------------------------ what is kept
-- Q.char.setup = { ans = { key = true: you answered }, later = { key = times "Not now" }, never = { key = true }, often = "big" / "none" (nil: all), n = counters }
function SU.Cfg()
  local c = Q.char
  if type(c.setup) ~= "table" then c.setup = {} end
  local s = c.setup
  for _, k in ipairs({ "ans", "later", "never", "n" }) do if type(s[k]) ~= "table" then s[k] = {} end end
  return s
end
function SU.Answers(e) return type(e.answers) == "function" and e.answers() or e.answers end
-- the answer that holds now: its number, or nil (a mix nobody asked for)
function SU.Now(e)
  for i, a in ipairs(SU.Answers(e)) do
    local ok = true
    if a.on then ok = a.on() and true or false
    else for k = 3, #a do local s = a[k]; if read(s[1], s[2]) ~= s[3] then ok = false end end end
    if ok then return i, a end
  end
end
function SU.Said(key) return SU.Cfg().ans[key] == true end
function SU.Count() local n = 0; for _, e in ipairs(SU.ITEMS) do if SU.Said(e.key) then n = n + 1 end end return n, #SU.ITEMS end
-- (a player from before who hasn't said yet: nobody asks)
function SU.Often() if not Q.char.setupSeen then return "none" end local s = Q.char.setup; return type(s) == "table" and s.often or "all" end
-- (a character from before that wasn't asked yet: a click is its answer, for the others from before as well)
function SU.SetOften(v) if Q.char.surveyDone and not Q.char.setupSeen then Q.db.oldAsk = Q.db.oldAsk or v end; Q.char.setupSeen = true; SU.Cfg().often = v ~= "all" and v or nil; if v == "none" and Q.Ask then Q.Ask.Clear() end; Q:Send("QC_SETUP") end

local function show()
  QS.cache = {}
  Q.Events.Reset()
  Q:Send("QC_PREFS_CHANGED"); Q:Send("QC_SETTINGS"); Q:Send("QC_MODE_CHANGED")
  Q.Pins:RefreshWorld()
  Q.Guide:Refresh()
  Q.Hub.Rail()
  TK.Soon()
  Q:Send("QC_SETUP")
end
-- answer i of a question. live: asked while playing (some answers also do something). Kept for a while: how it was
SU.UNDO = 10
local function running1() local n = MO.Now(); return n and n.key .. ((n.key == "dungeon" or n.key == "secrets" or n.key == "event") and tostring(n.text) or "") or false end
local KEEP = {
  spec = { { "P", "role" }, { "P", "statPrio" }, { "P", "statPrioBy" } }, bar = { { "H", "bar" }, { "H", "barWas" } }, run = { { "R", "size" } }, hearth = { { "P", "hearth" }, { "C", "noHearth" } },
  h_skip = { { "P", "style" }, { "P", "explore" }, { "P", "books" }, { "P", "secrets" }, { "P", "companions" } }, h_extra = { { "P", "allInZone" } }, h_gear = { { "P", "gear" } }, h_group = { { "P", "elite" }, { "C", "groupNow" } },
  -- (what starts to run ends what ran before, a pause too: all of it comes back)
  h_camp = { { "C", "dmode" }, { "C", "dwing" }, { "C", "xmode" }, { "C", "emode" }, { "C", "gmode" }, { "C", "paused" }, { "C", "farm" } },
  keys55 = { { "C", "goals" }, { "C", "goalOnly" } }, end60 = { { "C", "goals" }, { "C", "goalOnly" } }, set2 = { { "C", "goals" }, { "C", "focus" }, { "C", "farm" }, { "C", "skipped" } }, raid = { { "C", "skipped" }, { "C", "goals" }, { "C", "goalOnly" }, { "C", "focus" }, { "C", "farm" } },
  reals = { { "C", "goals" } }, quarter = { { "C", "farm" }, { "C", "focus" }, { "C", "dmode" }, { "C", "dwing" }, { "C", "xmode" }, { "C", "emode" }, { "C", "gmode" }, { "C", "paused" } },
  holiday = { { "C", "emode" }, { "C", "xmode" }, { "C", "dmode" }, { "C", "dwing" }, { "C", "gmode" }, { "C", "farm" } },
}
function SU.Answer(key, i, live)
  local e = SU.BY[key]
  local a = e and SU.Answers(e)[i]
  if not a then return false end
  local was, had = SU.Now(e), SU.Said(key)
  local mode0 = MO.Cur()
  -- (what a function of its own changes: kept as it stands)
  local old = {}
  for _, s in ipairs(KEEP[key] or {}) do old[#old + 1] = { s[1], s[2], copy(box(s[1])[s[2]]) } end
  for k = 3, #a do local s = a[k]; old[#old + 1] = { s[1], s[2], box(s[1])[s[2]] }; write(s[1], s[2], s[3]) end
  if a.fn then a.fn(live) end
  local c = SU.Cfg()
  c.ans[key], c.later[key], c.never[key] = true, nil, nil
  SU.undo = { key = key, mode = MO.Cur(), was = was, had = had, old = old, text = L[e.name] .. ": " .. L[a[1]], t = GetTime() }
  SU.undo.now = running1()
  -- (another mode now: the mode's own Undo brings the old one back, and takes the answer back with it)
  if MO.Cur() ~= mode0 then SU.undo = nil; SU.swap = { key = key, had = had, undo = MO.undo } end
  Q.After(SU.UNDO + 0.3, function() Q.Guide:Refresh() end)
  show()
  return true
end
-- (over when the mode, or what runs just for now, is another one by then)
function SU.UndoShown() local u = SU.undo; if u and (running1() ~= u.now or GetTime() - u.t > SU.UNDO or u.mode ~= MO.Cur()) then SU.undo, u = nil, nil end return u end
function SU.Undo()
  local u = SU.UndoShown()
  if not u then return end
  SU.undo = nil
  local a = u.was and SU.Answers(SU.BY[u.key])[u.was]
  if a and a.fn and u.key ~= "spec" and u.key ~= "holiday" and SU.BY[u.key].group ~= "Level 60" and SU.BY[u.key].group ~= "How you play" then a.fn(false) end
  -- (last: exactly as it stood)
  for _, s in ipairs(u.old) do write(s[1], s[2], s[3]) end
  -- (EverArrow keeps the hearthstone's setting too: told the same)
  if u.key == "hearth" then local now30 = tonumber(Q.char.noHearth); Q.char.noHearth = nil; Q.Flight.SetHearth(Q.prefs.hearth ~= false); if now30 and time and now30 > time() then Q.Flight.HearthNotNow(); Q.char.noHearth = now30 end end
  if SU.BY[u.key].group == "Level 60" then Q.End.Changed(false); P:ModeChanged() end
  if SU.BY[u.key].group == "How you play" then Q:Send("QC_MODE_CHANGED"); Q:Send("QC_PREFS_CHANGED"); if u.key == "h_camp" then P:ModeChanged() end end
  if u.key == "spec" then G:Reset()
  elseif u.key == "holiday" or u.key == "h_camp" or u.key == "quarter" then for _, e in ipairs({ "QC_EMODE_CHANGED", "QC_XMODE_CHANGED", "QC_DMODE_CHANGED", "QC_GMODE_CHANGED" }) do Q:Send(e) end end
  if not u.had then SU.Cfg().ans[u.key] = nil end
  show()
end
-- every question can come again; no setting changes
function SU.Again() Q.char.setup = nil; if Q.Ask then Q.Ask.Clear() end; Q:Send("QC_SETUP") end

-- ------------------------------------------------------------------ one character like another
-- what belongs to the character: its spec, stats, weapons, professions
local OWN = { role = true, spec = true, statPrio = true, statPrioBy = true, weapons = true, gather = true, profMethod = true }
local OWNQ = { spec = true, gather = true, prof = true, keys55 = true, end60 = true, set2 = true, raid = true, reals = true, quarter = true, h_group = true, h_camp = true }
local function who() return tostring(Q.player and Q.player.name) .. "-" .. tostring(GetRealmName and GetRealmName() or "") end
function SU.Pack()
  local p, s = {}, copy(SU.Cfg())
  for k, v in pairs(Q.prefs) do if not OWN[k] then p[k] = copy(v) end end
  local modes = copy(MO.Cfg())
  -- ("in this party" is this character's party only)
  local g = Q.char.groupNow
  if type(g) == "table" and g.mode then
    if g.mode == MO.Cur() then p.elite = g.was elseif type(modes.set) == "table" and type(modes.set[g.mode]) == "table" then modes.set[g.mode].elite = g.was end
  end
  for k in pairs(OWNQ) do s.ans[k], s.never[k], s.later[k] = nil, nil, nil end
  s.n = nil
  return { prefs = p, modes = modes, setup = s, who = who() }
end
-- the one to copy: the character you said, else the one you played last
function SU.Like() local l = Q.db.like; return type(l) == "table" and type(l.prefs) == "table" and l or nil end
function SU.SetLike(fixed) Q.db.like = SU.Pack(); Q.db.like.fixed = fixed or nil end
function SU.TakeLike()
  local l = SU.Like()
  if not l then return false end
  for k, v in pairs(l.prefs) do if not OWN[k] then Q.prefs[k] = copy(v) end end
  Q.char.modes, Q.char.setup = copy(l.modes), copy(l.setup)
  -- (written down by a version that didn't know yet these are the character's own)
  for k in pairs(OWNQ) do for _, t in ipairs({ "ans", "never", "later" }) do if type(Q.char.setup) == "table" and type(Q.char.setup[t]) == "table" then Q.char.setup[t][k] = nil end end end
  MO.undo = nil
  return true
end
Q:On("PLAYER_LOGOUT", function()
  if not (Q.char and Q.char.surveyDone and Q.prefs) or Q.char.bankAlt or Q.CollectOnly and Q.CollectOnly() then return end
  local l = Q.db.like
  -- (the one you said keeps up with that character)
  if type(l) ~= "table" or not l.fixed then pcall(SU.SetLike) elseif l.who == who() then pcall(SU.SetLike, true) end
end)
