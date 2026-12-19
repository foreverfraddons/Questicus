-- Secrets added by hand after the research list (SecretsList.lua is generated - entries here survive regenerating it).
-- Same fields as SecretsList.lua, plus `hide`: quests kept off the normal route until they're in your log, because
-- their giver only shows up under conditions nobody has found yet (bug jobs T-0025 / T-0028, user 2026-12-19: "Put
-- them in Secrets"). Texts: tools/locale_extra.txt + every pack.
Questicus.SecretsList = Questicus.SecretsList or {}
local list = Questicus.SecretsList
list[#list + 1] = { key = "veterans", name = "Veterans of the Third War", reward = "Soldier's Solace (elite, level 60) and the chain before it", group = "unsolved", route = "notes", minLevel = 54, level = 58, solved = false,
  quests = { 92100, 96550, 92101, 93510, 92102, 93551, 93567, 96558 }, hide = { 92100 },
  steps = {
    { t = "quest", q = 92100, npc = 255009, m = 2482, x = 20.4, y = 59.3, text = "Anywhere But Here: the spirit of a Veteran of the Third War was seen at 20.4, 59.3 in Mount Hyjal - it isn't always there, and what makes it appear isn't known yet. Hand it in at the Embroidered Scabbard (8.8, 46.5)" },
    { t = "quest", q = 96550, obj = 654121, m = 2482, x = 8.8, y = 46.5, text = "Battle Recall: from the Embroidered Scabbard to the Veteran of the Third War next to it" },
    { t = "quest", q = 92101, npc = 255038, m = 2482, x = 8.8, y = 46.5, f = "Horde", text = "Horde: Lifted by Legacy - to the Carving in Thousand Needles (31.9, 24.1)" },
    { t = "quest", q = 93510, npc = 255038, m = 2482, x = 8.8, y = 46.5, f = "Alliance", text = "Alliance: Wake Memories - to the Weathered Anchor in Redridge Mountains (30.4, 57.0)" },
    { t = "quest", q = 92102, npc = 255191, m = 1441, x = 31.9, y = 24.5, f = "Horde", text = "Horde: Praise - from the Veteran of the Third War by the Carving, back to Mount Hyjal (27.5, 50.9)" },
    { t = "quest", q = 93551, npc = 255305, m = 1433, x = 30.5, y = 57.0, f = "Alliance", text = "Alliance: Praise - from the Veteran of the Third War by the Weathered Anchor, back to Mount Hyjal (27.5, 50.9)" },
    { t = "quest", q = 96558, npc = 265375, m = 2482, x = 27.5, y = 50.9, text = "Ends Meet, then Soldier's Solace (elite): kill the Spectral Frostwyrm and open the Battle Cache (29.0, 52.8)" },
  } }
list[#list + 1] = { key = "hyjalchicken", name = "CLUCK! CLUCK! (Mount Hyjal)", reward = "unknown", group = "unsolved", route = "notes", minLevel = 54, level = 54, solved = false, quests = { 96601 }, hide = { 96601 },
  steps = {
    { t = "quest", q = 96601, npc = 265796, m = 2482, x = 14.4, y = 47.1, text = "A Wild Chicken in Mount Hyjal (seen around 12-15, 45-53) offers CLUCK! CLUCK! - but only sometimes: what makes it offer the quest isn't known yet. It plucks out a feather as a clue" },
    { t = "note", text = "The quest asks for Especially Delicious Berries (from an Especially Delicious Berry Bush) and is handed in to the same chicken" },
  } }
