package.path = "./tests/?.lua;" .. package.path
local M = require("mock")
local DIR = "./"
local ns = {}
-- load the addon's files in the toc's order (so a new file can't be left out of the tests)
local files = {}
for line in io.lines(DIR .. "PetTrainingPlus.toc") do
  if line:match("^[%w_]+%.lua$") then files[#files + 1] = line end
end
assert(#files >= 7, "toc lists the addon files")
for _, file in ipairs(files) do
  local chunk = assert(loadfile(DIR .. file))
  chunk("PetTrainingPlus", ns)
end
local function backShown() return PetTrainingPlusFrameBack ~= nil and PetTrainingPlusFrameBack:IsShown() end
local function untouched()
  -- Blizzard's window drawn exactly as Blizzard draws it
  return ClassTrainerFrame:GetAlpha() == 1 and ClassTrainerTrainButton:GetAlpha() == 1 and ClassTrainerFrame.ScrollBox:GetAlpha() == 1
end
local function wrappedLook() return ns.T.wrapped and backShown() and untouched() end
local function plainLook() return not backShown() and untouched() end
local function check(cond, msg) if cond then print("PASS " .. msg) else print("FAIL " .. msg); M.failed = true end end

-- English spell names for the ranks we use
for _, a in ipairs(ns.Abilities) do for _, r in ipairs(a.ranks) do M.spellNames[r.pet] = a.key end end
M.spellNames[1515] = "Tame Beast"

ns.debug = true
M.fire("ADDON_LOADED", "PetTrainingPlus")
M.fire("PLAYER_LOGIN")
M.advance(3)
check(ns.UI.frame ~= nil, "window built at login")

-- a pet tamed before the addon: a boar with Bite 3, Charge 2, Growl 2
M.units.pet = { name = "Fang", level = 17, guid = "Pet-0-1-2-3-165189-0400AB", fam = 5, famName = "Boar" }
M.petSpells = { 17256, 26177, 14916 }
M.fire("UNIT_PET", "player")
M.advance(2)
check(ns.pet and ns.pet.name == "Fang" and ns.pet.ranks.Bite == 3, "pet read: Bite 3")
check(ns.pet.tpFree == 69, "pet TP free 69")

-- open the window, browse
ns.UI.Show()
check(PetTrainingPlusActionButton and PetTrainingPlusActionButton:GetAttribute("type") == "spell", "browse mode: action button casts Beast Training")
check(PetTrainingPlusActionButton:GetAttribute("spell") == 5149, "spell 5149")
ns.UI.Select(ns.byKey.Bite)
check(ns.UI.state.ability == ns.byKey.Bite, "select Bite")

-- Beast Training opens (trainer window, no NPC)
local tf = M.makeTrainer()
M.services = {
  { name = "Bite", rankText = "Rank 1", status = "used", lvl = 1, tp = 1, id = 17253 },
  { name = "Bite", rankText = "Rank 2", status = "used", lvl = 8, tp = 4, id = 17255 },
  { name = "Bite", rankText = "Rank 3", status = "used", lvl = 16, tp = 7, id = 17256 },
  { name = "Bite", rankText = "Rank 4", status = "unavailable", lvl = 24, tp = 10, id = 17257 },
  { name = "Charge", rankText = "Rank 2", status = "used", lvl = 12, tp = 5, id = 26177 },
  { name = "Cower", rankText = "Rank 1", status = "available", lvl = 5, tp = 8, id = 1742 },
  { name = "Growl", rankText = "Rank 2", status = "used", lvl = 10, tp = 0, id = 14916 },
  { name = "Growl", rankText = "Rank 3", status = "available", lvl = 16, tp = 0, id = 14917 },
}
tf:Show()
M.rebuildRows()
M.fire("TRAINER_SHOW")
M.advance(2.5)
check(ns.T.beast, "Beast Training detected")
check(wrappedLook(), "framed: Blizzard's window untouched, one border around both")
local fp = { ns.UI.frame:GetPoint() }
check(fp[1] == "TOPLEFT" and fp[2] == ClassTrainerFrame and fp[3] == "TOPRIGHT", "our window attached to the right of Blizzard's")
check(ns.UI.attached and ns.UI.frame:GetFrameStrata() == "HIGH", "our window attached, HIGH layer (over bags and other windows)")
check(ns.char.scanned[5], "full read with all filters on (boar)")
check(M.filters.available and not M.filters.used and not M.filters.unavailable, "then the list shows what can be trained now")
check(ns.IsKnown(ns.byKey.Bite.rankBy[4]), "Bite 4 known (unavailable row)")
check(ns.IsKnown(ns.byKey.Cower.rankBy[1]), "Cower 1 known")
check(not ns.IsKnown(ns.byKey.Bite.rankBy[5]), "Bite 5 not known")
check(ns.HunterRankState(ns.byKey.Bite.rankBy[5]) == "missing", "Bite 5 = missing (boar list read in full)")
check(ns.HunterRankState(ns.byKey.Claw.rankBy[1]) == "missing" == false, "Claw (boars can't) not claimed missing from a boar read")
check(ns.RankPetState(ns.byKey.Bite.rankBy[3]) == "has", "pet has Bite 3")
check(ns.RankPetState(ns.byKey.Cower.rankBy[1]) == "trainable", "Cower 1 trainable")
check(ns.RankPetState(ns.byKey.Claw.rankBy[1]) == "family", "Claw: boar family can't")
check(ns.RankPetState(ns.byKey.Bite.rankBy[4]) == "level" or ns.RankPetState(ns.byKey.Bite.rankBy[4]) == "tp", "Bite 4 blocked (" .. tostring(ns.RankPetState(ns.byKey.Bite.rankBy[4])) .. ")")
check(PetTrainingPlusCloseTrainer:IsShown() and PetTrainingPlusCloseTrainer:GetAttribute("clickbutton") == ClassTrainerFrameCloseButton, "secure close points at Blizzard close")

-- train Cower 1 with the two-press button
ns.UI.Select(ns.byKey.Cower)
M.advance(0.5)
check(ns.T.target and ns.T.target.r == ns.byKey.Cower.rankBy[1], "target Cower 1")
check(M.filters.available and not M.filters.used and not M.filters.unavailable, "available-only filter for training")
local btn = PetTrainingPlusActionButton
local function press()
  btn._scripts.PreClick(btn)
  local cb = btn:GetAttribute("clickbutton")
  if cb then cb:Click() end
  btn._scripts.PostClick(btn)
  M.advance(0.4)
end
check(btn:GetAttribute("type") == "click" and btn:GetAttribute("clickbutton") ~= nil, "action button points at a row: " .. tostring(btn:GetText()))
press()
check(M.visible(M.selection) and M.visible(M.selection).name == "Cower", "press 1 selected the Cower row")
check(ns.T.mode == "train" and btn:GetAttribute("clickbutton") == ClassTrainerTrainButton, "now points at Train: " .. tostring(btn:GetText()))
press()
check(M.trained == "Cower Rank 1", "press 2 trained Cower Rank 1")
-- the game: pet learns it
M.petSpells = { 17256, 26177, 14916, 1742 }
M.services[6].status = "used"
M.rebuildRows()
M.fire("CHAT_MSG_SYSTEM", "Your pet has learned a new spell: Cower (Rank 1).")
M.fire("SPELLS_CHANGED")
M.advance(1.5)
check(ns.pet.ranks.Cower == 1, "pet now has Cower 1")
check(ns.RankPetState(ns.byKey.Cower.rankBy[1]) == "has", "Cower 1 shows as pet has")
check(ns.T.target == nil, "target cleared after training: " .. tostring(btn:GetText()))

-- close Beast Training with our X (secure click on Blizzard's close)
PetTrainingPlusCloseTrainer:GetAttribute("clickbutton"):Click()
M.advance(0.5)
check(not ns.T.beast, "Beast Training session ended")
check(plainLook(), "Blizzard window alpha restored")
check(M.filters.used == false and M.filters.available and M.filters.unavailable, "player's filters restored")
check(not ns.UI.attached, "window detached")

-- learning without a known origin (pet tamed before the addon)
M.fire("CHAT_MSG_SYSTEM", "You have learned a new spell: |cff71d5ff|Hspell:26185:0|h[Charge]|h|r.")
M.advance(0.5)
check(ns.IsKnown(ns.byKey.Charge.rankBy[3]), "Charge 3 learned from hunter spell link 26185")
local last = ns.char.log[#ns.char.log]
check(last.kind == "learn" and last.key == "Charge" and last.r == 3 and last.pet.name == "Fang", "log: Charge 3 via Fang")

-- a tame: Great Fleshripper (154), level 17, carrion bird
M.units.target = { name = "Greater Fleshripper", level = 17, guid = "Creature-0-1-2-3-154-000ABC", fam = 7, famName = "Carrion Bird" }
M.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 1515)
M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 1515)
M.advance(20)
M.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "x", 1515)
M.units.pet = { name = "Greater Fleshripper", level = 17, guid = "Pet-0-1-2-3-165189-0400AC", fam = 7, famName = "Carrion Bird" }
M.petSpells = {}
M.fire("UNIT_PET", "player")
M.advance(0.1)
M.petSpells = { 24423, 14916 } -- Demoralizing Screech 1 (+Growl)
M.fire("UNIT_PET", "player")
M.advance(3)
check(ns.pet.rec and ns.pet.rec.origin and ns.pet.rec.origin.npc == 154, "tame recorded: origin NPC 154")
check(ns.pet.rec.origin.teaches["Demoralizing Screech"] == 1, "origin teaches Screech 1")
-- fight; the hunter learns the rank (message without rank)
M.fire("CHAT_MSG_SYSTEM", "You have learned a new spell: |cff71d5ff|Hspell:999999:0|h[Demoralizing Screech]|h|r.")
M.advance(0.5)
last = ns.char.log[#ns.char.log]
check(last.key == "Demoralizing Screech" and last.r == 1, "Screech learned, rank from the pet (1)")
check(last.origin and last.origin.name == "Greater Fleshripper" and last.origin.level == 17, "log captures creature Greater Fleshripper (17)")
check(ns.SourceText(last):find("Westfall"), "source text: " .. ns.SourceText(last))
check(ns.IsKnown(ns.byKey["Demoralizing Screech"].rankBy[1]), "Screech 1 known")

-- message with rank in the name
M.fire("CHAT_MSG_SYSTEM", "You have learned a new spell: |cff71d5ff|Hspell:1264745:0|h[Pinch (Rank 1)]|h|r.")
M.advance(0.3)
check(ns.IsKnown(ns.byKey.Pinch.rankBy[1]), "Pinch 1 (hunter id 1264745)")

-- the window: log tab and skills tab render without errors
ns.UI.Show("log")
ns.UI.Refresh()
ns.UI.Show("skills")
ns.UI.Select(ns.byKey["Demoralizing Screech"])
ns.UI.Refresh()
ns.UI.Refresh()
ns.UI.Scroll(3); ns.UI.Scroll(-10)
check(#M.errors == 0, "no errors in timers")

-- in combat: the pet read waits
M.combat = true
M.fire("UNIT_PET", "player")
M.advance(1)
check(ns.pendingPetRead, "pet read deferred in combat")
M.combat = false
M.fire("PLAYER_REGEN_ENABLED")
M.advance(1)
check(not ns.pendingPetRead, "pet read after combat")

-- ESC closes our window while Beast Training is open: Blizzard's comes back
tf:Show(); M.filters.used = true; M.rebuildRows()
M.fire("TRAINER_SHOW"); M.advance(1)
check(wrappedLook(), "ghosted again")
ns.UI.Hide()
check(ns.UI.frame:IsShown() and wrappedLook(), "while Beast Training is open our window can't be closed on its own")
ns.UI.Hide(true)
check(plainLook(), "forced close (our own X without Blizzard's): border gone")
ns.UI.Show()
check(wrappedLook(), "shown again: framed again")

-- NPC pet trainer (has an NPC, no TP label): "used" rows are known ranks
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
M.units.npc = { name = "Hesuwa Thunderhorn" }
ClassTrainerFrameTrainingPointsLabel._shown = false
M.services = { { name = "Great Stamina", rankText = "Rank 4", status = "used", lvl = 0, tp = 100, id = 4190 },
               { name = "Great Stamina", rankText = "Rank 5", status = "available", lvl = 30, tp = 100, id = 4191 } }
M.filters = { used = true, available = true, unavailable = true }
tf:Show(); M.rebuildRows()
M.fire("TRAINER_SHOW"); M.advance(1.5)
check(not ns.T.beast and ns.T.npcTrainerOpen, "NPC trainer is not Beast Training")
check(plainLook(), "NPC trainer not ghosted")
check(ns.IsKnown(ns.byKey["Great Stamina"].rankBy[4]) and not ns.IsKnown(ns.byKey["Great Stamina"].rankBy[5]), "NPC trainer: used = known only")
M.fire("CHAT_MSG_SYSTEM", "You have learned a new spell: |cff71d5ff|Hspell:4199:0|h[Great Stamina (Rank 5)]|h|r.")
M.advance(0.3)
last = ns.char.log[#ns.char.log]
check(last.src == "trainer" and last.trainer == "Hesuwa Thunderhorn", "trainer learn logged with trainer name")
check(#M.errors == 0, "no errors")

-- Forever Bestiary link
C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverBestiaryPetHunter" end }
local fb = CreateFrame("Frame", "FBPetHunterFrame", UIParent); fb._shown = false
local nav = CreateFrame("Button", nil, fb); local nl = nav:CreateFontString(); nl._text = "Abilities"; nav:SetScript("OnClick", function() end)
local view = CreateFrame("Frame", nil, fb); view._shown = false
local navigated
for _, en in ipairs({ "Bite", "Demoralizing Screech", "Cower", "Charge" }) do
  local c = CreateFrame("Button", nil, view)
  local n = c:CreateFontString(); n._text = en
  c:SetScript("OnClick", function() navigated = en end)
end
SlashCmdList.FBPETHUNTER = function(msg) if msg == "abilities" then fb._shown = true; view._shown = true end end
check(ns.Bestiary.Available(), "Bestiary detected")
ns.Bestiary.ShowAbility(ns.byKey["Demoralizing Screech"])
check(navigated == "Demoralizing Screech", "right-click navigates the Bestiary to Demoralizing Screech")
-- right-click on a list row goes through rightClick
navigated = nil
local row
for _, f in ipairs(M.allFrames) do if f.a == ns.byKey.Cower and f._scripts.OnClick and f.sub then row = f end end
if not row then for _, f in ipairs(M.allFrames) do if f.a and f._scripts.OnClick then row = f; break end end end
local before = ns.UI.state.ability
row._scripts.OnClick(row, "RightButton")
M.advance(0.5)
check(navigated == row.a.key, "list row right-click -> Bestiary " .. tostring(navigated))
check(ns.UI.state.ability == before, "right-click does not change the selection")
ns.Bestiary.ShowAbility(ns.byKey["Fire Resistance"]); M.advance(1)
check(M.prints[#M.prints]:find("isn't listed"), "ability missing in Bestiary: message")
check(#M.errors == 0, "no errors")
-- v1.9.16: Tamed as the other source, and switching between them
do
  local L = ns.Lookup
  check(L.Current() == "bestiary" and #L.AvailableList() == 1, "only Forever Bestiary loaded: it's the source")
  local loadedNow = { ForeverBestiaryPetHunter = true, Tamed = true }
  C_AddOns = { IsAddOnLoaded = function(n) return loadedNow[n] or false end }
  local tw = CreateFrame("Frame", "Tamed_MainWindow", UIParent); tw._shown = false
  local toggles, tamedNav = 0, nil
  SlashCmdList.TAMED = function() toggles = toggles + 1; tw._shown = not tw._shown end
  local sb = CreateFrame("ScrollFrame", nil, tw)
  local sc = CreateFrame("Frame", nil, sb)
  local headers = {}
  for _, spec in ipairs({ { "Bite", 8 }, { "Cower", 6 }, { "Dash", 3 } }) do
    local name, nr = spec[1], spec[2]
    local group = CreateFrame("Frame", nil, sc)
    local h = CreateFrame("Button", nil, group)
    local hn = h:CreateFontString(); hn._text = name
    local sign = h:CreateFontString(); sign._text = "+"
    h:SetScript("OnClick", function()
      sign._text = sign._text == "+" and "-" or "+"
      if not rawget(h, "_built") then -- Tamed builds the rank rows when they're first shown
        h._built = true
        local col = CreateFrame("Frame", nil, group)
        for k = 1, nr do
          local rowB = CreateFrame("Button", nil, CreateFrame("Frame", nil, col))
          local lab = rowB:CreateFontString(); lab._text = "Rank " .. k
          rowB:SetScript("OnClick", function() tamedNav = name .. " " .. k end)
        end
      end
    end)
    headers[name] = { h = h, sign = sign }
  end
  check(#L.AvailableList() == 2 and L.Current() == "bestiary", "both loaded: Forever Bestiary first until you choose")
  SlashCmdList.PETTRAININGPLUS("source tamed")
  check(L.Current() == "tamed" and ns.db.opts.lookup == "tamed", "/ptp source tamed")
  L.Show(ns.byKey.Bite, ns.byKey.Bite.rankBy[4]); M.advance(1)
  check(tw:IsShown() and toggles == 1 and headers.Bite.sign._text == "-" and tamedNav == "Bite 4",
    "Tamed: opened, Bite expanded, Rank 4 selected (" .. tostring(tamedNav) .. ")")
  L.Show(ns.byKey.Bite, ns.byKey.Bite.rankBy[2]); M.advance(1)
  check(toggles == 1 and headers.Bite.sign._text == "-" and tamedNav == "Bite 2", "already open and expanded: not toggled or collapsed; Rank 2")
  L.Show(ns.byKey.Cower, nil); M.advance(1)
  check(tamedNav == "Cower 1", "no rank given: Rank 1 (" .. tostring(tamedNav) .. ")")
  L.Show(ns.byKey.Dash, ns.byKey.Dash.rankBy[3] or { r = 3 }); M.advance(1)
  check(tamedNav == "Dash 3", "Dash 3")
  L.Show(ns.byKey.Cower, { r = 9, a = ns.byKey.Cower }); M.advance(1)
  check(M.prints[#M.prints]:find("no rank 9"), "rank Tamed doesn't have: message")
  L.Show(ns.byKey["Great Stamina"], ns.byKey["Great Stamina"].rankBy[1]); M.advance(1)
  check(M.prints[#M.prints]:find("taught by pet trainers"), "trainer-taught ability: Tamed doesn't list it")
  L.Show(ns.byKey.Prowl, ns.byKey.Prowl.rankBy[1]); M.advance(1)
  check(M.prints[#M.prints]:find("isn't listed"), "ability missing in Tamed: message")
  -- right-click a rank box: Tamed at that rank
  tamedNav = nil
  local pill
  for _, f in ipairs(M.allFrames) do
    if rawget(f, "r") and f.r.a == ns.byKey.Bite and f.r.r == 5 and f._scripts.OnClick and rawget(f, "ring") then pill = f; break end
  end
  if pill then pill._scripts.OnClick(pill, "RightButton"); M.advance(1) end
  check(pill and tamedNav == "Bite 5", "right-click on the Bite 5 box: Tamed at Rank 5 (" .. tostring(tamedNav) .. ")")
  -- Tamed raised above us, back on a click on our window
  L.SendBack()
  tw._strata, tw._level = "HIGH", 5
  L.Show(ns.byKey.Bite, ns.byKey.Bite.rankBy[1]); M.advance(1)
  check(tw:GetFrameLevel() > 5, "Tamed raised above our window")
  ns.UI.frame._scripts.OnMouseDown(ns.UI.frame)
  check(tw:GetFrameStrata() == "HIGH" and tw:GetFrameLevel() == 5, "click on our window: Tamed back to its own layer")
  -- Find and the gear's menu (v1.9.18)
  local d = ns.UI.frame.skills.detail
  ns.UI.state.ability = ns.byKey.Bite; ns.UI.RefreshDetail()
  check(d.bestiary:IsShown() and d.bestiary.label._text == "Find" and d.gear:IsShown(), "Find button and gear shown")
  tamedNav = nil
  ns.UI.state.rank = ns.byKey.Bite.rankBy[3]
  d.bestiary._scripts.OnClick(d.bestiary)
  M.advance(1)
  check(tamedNav == "Bite 3", "Find: Tamed at the selected rank (" .. tostring(tamedNav) .. ")")
  check(not d.srcMenu:IsShown(), "gear menu starts closed")
  d.gear._scripts.OnClick(d.gear)
  check(d.srcMenu:IsShown() and #d.srcMenu.opts == 2, "gear opens the menu: two choices")
  local ob, ot = d.srcMenu.opts[1], d.srcMenu.opts[2]
  check(ob.key == "bestiary" and ot.key == "tamed" and ot.label._text == "Tamed", "menu lists Forever Bestiary and Tamed")
  ob._scripts.OnClick(ob)
  check(L.Current() == "bestiary" and not d.srcMenu:IsShown(), "pick Forever Bestiary: switched, menu closed")
  d.gear._scripts.OnClick(d.gear); ot._scripts.OnClick(ot)
  check(L.Current() == "tamed", "pick Tamed: switched")
  d.gear._scripts.OnClick(d.gear); d.gear._scripts.OnClick(d.gear)
  check(not d.srcMenu:IsShown(), "gear again closes it")
  -- trainer-taught skills: Tamed has none, so no Find and no right-click there (v1.9.20); Forever Bestiary has them
  local gs = ns.byKey["Great Stamina"]
  ns.UI.state.ability, ns.UI.state.rank = gs, gs.rankBy[1]; ns.UI.RefreshDetail()
  check(L.Current() == "tamed" and not d.bestiary:IsShown() and d.gear:IsShown(), "Tamed + trainer-taught skill: no Find")
  local nPrints, gsRow = #M.prints, nil
  for _, f in ipairs(M.allFrames) do if rawget(f, "pills") and f._scripts.OnClick then gsRow = f; break end end
  local selBefore, aBefore = ns.UI.state.ability, gsRow and rawget(gsRow, "a")
  if gsRow then gsRow.a = gs; gsRow._scripts.OnClick(gsRow, "RightButton"); M.advance(0.5); gsRow.a = aBefore end
  check(gsRow and #M.prints == nPrints and ns.UI.state.ability == selBefore, ("right-click on it: nothing at all (row %s, prints %d→%d)"):format(tostring(gsRow ~= nil), nPrints, #M.prints))
  L.Set("bestiary"); ns.UI.RefreshDetail()
  check(d.bestiary:IsShown(), "Forever Bestiary + trainer-taught skill: Find shown")
  L.Set("bestiary")
  -- chosen one not loaded: the other one
  ns.db.opts.lookup = "tamed"; loadedNow.Tamed = false
  check(L.Current() == "bestiary", "Tamed chosen but not loaded: Forever Bestiary")
  d.gear._scripts.OnClick(d.gear)
  ot._scripts.OnClick(ot)
  check(L.Current() == "bestiary" and d.srcMenu:IsShown() and ot.label._text:find("not loaded"), "Tamed not loaded: greyed in the menu, can't pick it")
  d.srcMenu:Hide()
  -- nothing loaded (v1.9.19): no Find; the gear lists what it can work with, all greyed
  loadedNow.ForeverBestiaryPetHunter = false
  ns.UI.RefreshDetail()
  check(not d.bestiary:IsShown() and d.gear:IsShown(), "nothing loaded: Find gone, gear still there")
  d.gear._scripts.OnClick(d.gear)
  check(d.srcMenu.title._text == "Pet Training+ can integrate with:" and ob.label._text:find("not loaded") and ot.label._text:find("not loaded"),
    "gear menu: 'can integrate with', both greyed")
  ob._scripts.OnClick(ob)
  check(L.Current() == nil and d.srcMenu:IsShown(), "can't pick one that isn't loaded")
  d.srcMenu:Hide()
  loadedNow.ForeverBestiaryPetHunter = true
  ns.UI.RefreshDetail()
  d.gear._scripts.OnClick(d.gear)
  check(d.bestiary:IsShown() and d.srcMenu.title._text == "Find in", "loaded again: Find back, menu says 'Find in'")
  d.srcMenu:Hide()
  SlashCmdList.PETTRAININGPLUS("source tamed")
  check(M.prints[#M.prints]:find("only loaded ones"), "/ptp source tamed when it isn't loaded: hint")
  ns.db.opts.lookup = nil
  C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverBestiaryPetHunter" end }
  tw:Hide()
end
check(#M.errors == 0, "no errors")
-- v1.1.1 family corrections
local can = ns.FamilyCanLearn
check(can(2, ns.byKey.Dash) and can(1, ns.byKey.Dash) and can(25, ns.byKey.Dash) and can(12, ns.byKey.Dash) and can(5, ns.byKey.Dash), "Dash: Cat, Wolf, Hyena, Tallstrider, Boar")
check(can(4, ns.byKey.Dash) == false, "Dash: not Bear")
check(can(24, ns.byKey.Dive) and can(7, ns.byKey.Dive) and can(26, ns.byKey.Dive) and can(27, ns.byKey.Dive) and can(2, ns.byKey.Dive) == false, "Dive: Bat, Carrion Bird, Owl, Wind Serpent only")
check(can(2, ns.byKey.Prowl) and can(1, ns.byKey.Prowl) == false, "Prowl: Cat only")
check(can(9, ns.byKey.Thunderstomp) and can(5, ns.byKey.Thunderstomp) == false, "Thunderstomp: Gorilla only")
check(can(21, ns.byKey["Shell Shield"]) and can(8, ns.byKey["Shell Shield"]) == false, "Shell Shield: Turtle only")
check(ns.byKey["Cobra Reflexes"] == nil and ns.byHunter[25077] == nil and ns.byPet[25076] == nil, "Cobra Reflexes removed (not in Forever)")
check(ns.byKey.Harass == nil and ns.byHunter[23163] == nil, "Harass removed")
M.fire("CHAT_MSG_SYSTEM", "You have learned a new spell: |cff71d5ff|Hspell:23163:0|h[Harass]|h|r.")
M.advance(0.3)
check(ns.char.log[#ns.char.log].key ~= "Harass", "a Harass learn message is ignored")
M.fire("CHAT_MSG_SYSTEM", "You have learned a new spell: |cff71d5ff|Hspell:25077:0|h[Cobra Reflexes]|h|r.")
M.advance(0.3)
check(ns.char.log[#ns.char.log].key ~= "Cobra Reflexes", "a Cobra Reflexes learn message is ignored")
check(#M.errors == 0, "no errors")
-- 1.2 pet toggle: hide what the current pet can't learn
ns.UI.Show()
ns.db.opts.filter = "all"
M.units.npc = nil
M.units.pet = { name = "Fang", level = 17, guid = "Pet-0-1-2-3-165189-0400AB", fam = 5, famName = "Boar" }
M.petSpells = { 17256, 26177, 14916 }
M.fire("UNIT_PET", "player"); M.advance(2)
ns.db.opts.petOnly = true
local shown = ns.UI.ListedAbilities()
check(shown.Bite and shown.Charge and shown.Dash and shown.Growl and not shown["Cobra Reflexes"], "toggle on (boar): Bite, Charge, Dash, Growl shown")
check(not shown.Claw and not shown.Prowl and not shown.Dive and not shown.Web, "toggle on (boar): Claw, Prowl, Dive, Web hidden")
ns.UI.Refresh()
check(ns.UI.frame.skills.toggle.title:GetText():find("Showing only what Fang"), "toggle label: " .. ns.UI.frame.skills.toggle.title:GetText())
ns.UI.frame.skills.toggle._scripts.OnClick(ns.UI.frame.skills.toggle)
check(ns.db.opts.petOnly == false, "click turns the toggle off")
shown = ns.UI.ListedAbilities()
check(shown.Claw and shown.Prowl and shown.Dive, "toggle off: everything shown")
check(ns.UI.frame.skills.toggle.title:GetText():find("Showing all skills"), "toggle label: all")
ns.UI.frame.skills.toggle._scripts.OnClick(ns.UI.frame.skills.toggle)
check(ns.db.opts.petOnly == true, "click turns it back on")
M.units.pet = nil; M.petSpells = {}
M.fire("UNIT_PET", "player"); M.advance(2)
shown = ns.UI.ListedAbilities()
check(ns.pet == nil and shown.Claw and shown.Prowl and shown.Bite, "no pet: everything shown even with the toggle on")
check(ns.UI.frame.skills.toggle.title:GetText():find("No pet summoned"), "toggle label without pet")
ns.UI.frame.skills.toggle._scripts.OnClick(ns.UI.frame.skills.toggle)
check(ns.db.opts.petOnly == true, "toggle does nothing without a pet")
check(ns.UI.frame._scale > 1.15 and ns.UI.frame._scale <= 1.3, "window scale up to 1.3, capped by a 16:9 screen's width (got " .. tostring(ns.UI.frame._scale) .. ")")
check(math.abs(PetTrainingPlusActionButton._scale - ns.UI.frame._scale) < 0.001, "secure button scaled with the window")
UIParent.GetHeight = function() return 600 end
ns.UI.ApplyScale()
check(ns.UI.frame._scale < 1.03, "scale capped to fit a short screen: " .. ns.UI.frame._scale)
check(#M.errors == 0, "no errors")
-- 1.2.1: after training a rank, the highlight and the Train button move to the next rank
M.units.npc = nil
ClassTrainerFrameTrainingPointsLabel._shown = true
M.units.pet = { name = "Fang", level = 40, guid = "Pet-0-1-2-3-165189-0400AB", fam = 5, famName = "Boar" }
M.petSpells = { 17256, 26177, 14916 }
M.tp = { 200, 41 }
M.fire("UNIT_PET", "player"); M.advance(2)
M.services = {
  { name = "Bite", rankText = "Rank 3", status = "used", lvl = 16, tp = 7, id = 17256 },
  { name = "Bite", rankText = "Rank 4", status = "available", lvl = 24, tp = 10, id = 17257 },
  { name = "Bite", rankText = "Rank 5", status = "available", lvl = 32, tp = 13, id = 17258 },
  { name = "Charge", rankText = "Rank 2", status = "used", lvl = 12, tp = 5, id = 26177 },
}
M.filters = { used = false, available = true, unavailable = true }
tf:Show(); M.rebuildRows()
M.fire("TRAINER_SHOW"); M.advance(2.5)
local bite = ns.byKey.Bite
ns.UI.Select(bite, bite.rankBy[4]); M.advance(0.5)
check(ns.T.target and ns.T.target.r == bite.rankBy[4], "target Bite 4")
press()
press()
check(M.trained == "Bite Rank 4", "trained Bite 4")
-- the game: the pet learns Bite 4, the list updates
M.petSpells = { 17257, 26177, 14916 }
M.services[2].status = "used"
M.rebuildRows()
M.fire("TRAINER_UPDATE")
M.fire("SPELLS_CHANGED")
M.advance(3)
check(ns.pet.ranks.Bite == 4, "pet has Bite 4")
check(ns.UI.state.rank == bite.rankBy[5], "highlight moved to Bite 5")
check(ns.T.target and ns.T.target.r == bite.rankBy[5], "Train button targets Bite 5")
check(btn:GetText() == "Select Bite 5" or btn:GetText() == "Train Bite 5", "button ready: " .. tostring(btn:GetText()))
if btn:GetText():find("^Train") then press() else press(); press() end
check(M.trained == "Bite Rank 5", "trained Bite 5 straight away")
M.petSpells = { 17258, 26177, 14916 }
M.services[3].status = "used"; M.rebuildRows()
M.fire("TRAINER_UPDATE"); M.fire("SPELLS_CHANGED"); M.advance(3)
check(ns.UI.state.rank == bite.rankBy[6], "no trainable rank left: highlight on the next rank (Bite 6)")
check(ns.T.target == nil, "Train button idle for a rank that can't be trained: " .. tostring(btn:GetText()))
check(#M.errors == 0, "no errors")
-- 1.3.0: drag anywhere, also over Beast Training (its own remembered spot); Bestiary comes to the front
local win = ns.UI.frame
check(ns.T.beast and ns.UI.attached, "Beast Training open, window attached")
check(win._scripts.OnDragStart ~= nil, "the whole window has a drag handler")
-- while attached, dragging moves Blizzard's window (ours hangs on it)
local tfMoved, tfStopped, winMoved = false, false, false
tf.StartMoving = function() tfMoved = true end
tf.StopMovingOrSizing = function() tfStopped = true end
win.StartMoving = function() winMoved = true end
win._scripts.OnDragStart(win)
win._scripts.OnDragStop(win)
check(tfMoved and tfStopped and not winMoved, "dragging moves Blizzard's window, ours follows")
tf.StartMoving, tf.StopMovingOrSizing, win.StartMoving = nil, nil, nil
local normalPos = ns.db.pos
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
check(ns.db.pos == normalPos, "normal position untouched")
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(1)
local pt = { win:GetPoint() }
check(pt[2] == ClassTrainerFrame and pt[3] == "TOPRIGHT", "next Beast Training: beside Blizzard's window again")
-- v1.9.13: Blizzard's window opens where you last dragged it; Reset layout puts everything back
do
  local function tfAt(x, y) local q = { tf:GetPoint() }; return q[1] == "TOPLEFT" and q[2] == UIParent and q[4] == x and q[5] == y end
  tf.StopMovingOrSizing = function(self) self:ClearAllPoints(); self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 400, -120) end
  win._scripts.OnDragStart(win); win._scripts.OnDragStop(win)
  tf.StopMovingOrSizing = nil
  local bp = ns.db.blizzPos
  check(bp and bp.point == "TOPLEFT" and bp.x == 400 and bp.y == -120, "dragged: Blizzard's window position saved")
  ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
  tf:ClearAllPoints(); tf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) -- Blizzard opens it at its usual spot
  tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(1)
  check(tfAt(400, -120) and ns.UI.blizzHome and ns.UI.blizzHome.x == 16, "reopened: Blizzard's window back where you left it")
  local p2 = { win:GetPoint() }
  check(p2[2] == ClassTrainerFrame and p2[3] == "TOPRIGHT", "and ours beside it")
  -- Reset layout
  ns.T.SetLayout("free"); ns.T.ApplyMode()
  ns.db.opts.scale, ns.db.opts.freeOffset, ns.db.pos = 0.9, { x = 50, y = -10 }, { point = "CENTER", rel = "CENTER", x = 99, y = 9 }
  check(win.resetBtn and rawget(win.resetBtn, "_parent") == win.titleBar, "Reset layout button in the title bar")
  win.resetBtn._scripts.OnClick(win.resetBtn)
  check(tfAt(16, -116) and ns.db.blizzPos == nil and ns.db.pos == nil and ns.db.opts.freeOffset == nil
    and ns.db.opts.scale == nil and ns.T.Layout() == "framed" and ns.T.wrapped and win:IsShown() and ns.UI.attached,
    "Reset layout: Framed, default size, Blizzard's window at its usual spot, saved spots cleared")
  M.combat = true
  ns.db.opts.scale = 0.9
  win.resetBtn._scripts.OnClick(win.resetBtn)
  check(ns.db.opts.scale == 0.9, "no reset in combat")
  M.combat = false
  ns.db.opts.scale = nil
  tf:ClearAllPoints()
end
M.combat = true
local movedInCombat = false
win.StartMoving = function() movedInCombat = true end
win._scripts.OnDragStart(win)
check(not movedInCombat, "no dragging in combat")
M.combat = false
SlashCmdList.PETTRAININGPLUS("resetpos"); M.advance(0.2)
pt = { win:GetPoint() }
check(ns.db.trainerPos == nil and pt[2] == ClassTrainerFrame, "/ptp resetpos: beside Blizzard's window")
-- Bestiary on top
ns.Bestiary.SendBack()
fb._strata, fb._level = "HIGH", 5
ns.Bestiary.ShowAbility(ns.byKey.Bite)
local act = PetTrainingPlusActionButton
check(fb:GetFrameStrata() == act:GetFrameStrata() and fb:GetFrameLevel() > act:GetFrameLevel(), "Bestiary raised above our window and buttons (" .. fb:GetFrameStrata() .. ")")
win._scripts.OnMouseDown(win)
check(fb:GetFrameStrata() == "HIGH" and fb:GetFrameLevel() == 5, "click on our window: Bestiary back to its own layer")
ns.Bestiary.ShowAbility(ns.byKey.Bite)
fb:Hide()
check(fb:GetFrameStrata() == "HIGH", "closing the Bestiary restores its layer")
check(#M.errors == 0, "no errors")
-- 1.3.1: the chosen rank is below the 7 rows Forever's list shows: peek, scroll, select, train
ns.Bestiary.SendBack()
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
ns.db.trainerPos = nil
ns.db.opts.replace = true
M.units.pet = { name = "Fang", level = 60, guid = "Pet-0-1-2-3-165189-0400AB", fam = 5, famName = "Boar" }
M.petSpells = { 17256, 26177, 14916 }
M.tp = { 300, 41 }
M.fire("UNIT_PET", "player"); M.advance(2)
M.services = {}
local function add(name, r, id, lvl, tp) table.insert(M.services, { name = name, rankText = "Rank " .. r, status = "available", lvl = lvl, tp = tp, id = id }) end
add("Arcane Resistance", 1, 24493, 20, 5); add("Fire Resistance", 1, 23992, 20, 5); add("Frost Resistance", 1, 24446, 20, 5)
add("Nature Resistance", 1, 24492, 20, 5); add("Shadow Resistance", 1, 24488, 20, 5); add("Great Stamina", 1, 4187, 1, 5)
add("Great Stamina", 2, 4188, 12, 10); add("Natural Armor", 1, 24545, 1, 1); add("Natural Armor", 2, 24549, 8, 5)
add("Growl", 3, 14917, 20, 0); add("Bite", 4, 17257, 24, 10); add("Bite", 5, 17258, 32, 13)
M.filters = { used = false, available = true, unavailable = true }
tf:Show(); M.rebuildRows()
M.fire("TRAINER_SHOW"); M.advance(2.5)
check(wrappedLook() and ns.T.wrapped, "wrapped")
ns.UI.Select(bite, bite.rankBy[5]); M.advance(0.3)
check(ns.T.state == "finding", "first moment: finding (" .. tostring(ns.T.state) .. ")")
M.advance(2)
check(ns.T.state == "scroll" and ns.T.scrollDir == "down", "Bite 5 is row 12 of 7 on screen: scroll down (" .. tostring(ns.T.state) .. ")")
check(wrappedLook(), "nothing moves aside: the list is in Blizzard's window, left")
check(btn:GetText() == "Scroll down to Bite 5" and not btn:IsEnabled(), "button: " .. tostring(btn:GetText()))
check(ns.UI.frame.footerText:GetText():find("mouse wheel"), "footer explains the scroll")
-- the player scrolls the Blizzard list with the mouse wheel
M.scroll = 5; M.rebuildRows(); M.advance(0.5)
M.trained = nil
check(ns.T.state == "select" and btn:GetAttribute("clickbutton") and btn:GetAttribute("clickbutton"):GetID() == 12, "row found after scrolling: " .. tostring(btn:GetText()))
press(); press()
check(M.trained == "Bite Rank 5", "trained Bite 5")
-- scrolled too far: target above the rows on screen
M.scroll = 0; M.rebuildRows()
ns.UI.Select(bite, bite.rankBy[4]); M.advance(2)
check(ns.T.state == "scroll" and ns.T.scrollDir == "down", "Bite 4 below: scroll down")
M.scroll = 5; M.rebuildRows(); M.advance(0.5)
check(ns.T.state == "select", "Bite 4 found")
ns.UI.Select(ns.byKey["Arcane Resistance"], ns.byKey["Arcane Resistance"].rankBy[1]); M.advance(2)
check(ns.T.state == "scroll" and ns.T.scrollDir == "up", "Arcane Resistance 1 above: scroll up")
-- the layout button cycles Framed → Side by side → Free → Framed (v1.9.11)
local LB = ns.UI.frame.blizz
check(LB.label:GetText() == "Layout: Framed", "layout button: " .. LB.label:GetText())
LB._scripts.OnClick(LB)
check(not ns.T.wrapped and plainLook() and ns.UI.attached and LB.label:GetText() == "Layout: Side by side", "Side by side: two windows, no border")
LB._scripts.OnClick(LB)
check(not ns.T.wrapped and plainLook() and ns.UI.attached and ns.T.Layout() == "free" and LB.label:GetText() == "Layout: Free", "Free: no border, still linked to Beast Training")
-- switching layout while open reopens the window, as Beast Training's opening does (v1.9.12: Framed → Free in place
-- left it half drawn until the next open)
do
  local win0, shows, hides = ns.UI.frame, 0, 0
  local os0, oh0 = win0._scripts.OnShow, win0._scripts.OnHide
  win0._scripts.OnShow = function(...) shows = shows + 1; return os0(...) end
  win0._scripts.OnHide = function(...) hides = hides + 1; return oh0(...) end
  LB._scripts.OnClick(LB) -- Free → Framed
  check(ns.T.Layout() == "framed" and ns.T.wrapped and win0:IsShown() and ns.UI.attached, "Free → Framed: framed, still open")
  LB._scripts.OnClick(LB); LB._scripts.OnClick(LB) -- → Side by side → Free
  check(hides == 3 and shows == 3 and win0:IsShown() and ns.UI.attached and not ns.T.wrapped and ns.T.Layout() == "free",
    ("each switch closes and reopens the window (%d/%d), ending open in Free"):format(hides, shows))
  M.combat = true
  LB._scripts.OnClick(LB)
  check(ns.T.Layout() == "free" and hides == 3, "no layout switch in combat")
  M.combat = false
  win0._scripts.OnShow, win0._scripts.OnHide = os0, oh0
end
-- Free: drag it somewhere; it stays there relative to Blizzard's window, at its own scale
local win = ns.UI.frame
local savedUW, savedScale = rawget(UIParent, "_w"), ns.db.opts.scale
tf._left, tf._top, tf._w, tf._h = 1200, 800, 384, 512
UIParent._w = 1920
ns.db.opts.scale = 0.9
ns.T.SetLayout("side"); ns.T.ApplyMode()
local sideScale = win:GetScale()
ns.T.SetLayout("free"); ns.T.ApplyMode()
check(sideScale < 0.7 and math.abs(win:GetScale() - 0.9) < 0.01,
  ("Free: its own scale (%.2f); Side by side is squeezed into the room beside Blizzard's window (%.2f)"):format(win:GetScale(), sideScale))
win._left, win._top = 300, 900
win._scripts.OnDragStart(win); win._scripts.OnDragStop(win)
local fo = ns.db.opts.freeOffset
local ep = { win:GetPoint() }
local k = tf:GetEffectiveScale() / win:GetEffectiveScale()
check(fo and math.abs(fo.x - (300 - 1584 * k)) < 0.01 and math.abs(fo.y - (900 - 800 * k)) < 0.01, ("dragged: offset from Blizzard's window saved (%.0f, %.0f)"):format(fo and fo.x or 0, fo and fo.y or 0))
check(ep[1] == "TOPLEFT" and ep[2] == tf and ep[3] == "TOPRIGHT", "and it hangs on Blizzard's window there, so it follows it when it moves")
-- open again later: same spot
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
check(not win:IsShown(), "Free: closes with Beast Training")
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
ep = { win:GetPoint() }
check(win:IsShown() and ep[2] == tf and math.abs(ep[4] - fo.x) < 0.01 and math.abs(ep[5] - fo.y) < 0.01, "opened again: back at the same spot next to Blizzard's window")
-- a different scale from Blizzard's window: the offset is in Pet Training+'s own units
win._eff, tf._eff = 1.3, 0.8
win._left, win._top = 500, 700
win._scripts.OnDragStart(win); win._scripts.OnDragStop(win)
fo = ns.db.opts.freeOffset
check(math.abs(fo.x - (500 - 1584 * 0.8 / 1.3)) < 0.01, "different scales: offset converted to its own units")
win._eff, tf._eff = nil, nil
LB._scripts.OnClick(LB)
check(wrappedLook() and ns.T.Layout() == "framed", "Framed: one border again")
UIParent._w = savedUW; ns.db.opts.scale = savedScale
tf._left, tf._top, tf._w, tf._h = nil, nil, nil, nil
ns.T.ApplyMode()
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
check(not ns.T.wrapped and plainLook(), "closing Beast Training ends everything")
check(#M.errors == 0, "no errors")
-- 1.3.2: direct select. If the game answers SelectTrainerService with TRAINER_DESCRIPTION_UPDATE, the off-screen rank
-- is selected by Blizzard's own handler: no scrolling, straight to Train.
ns.db.opts.replace = true
tf:Show(); M.scroll = 0; M.filters = { used = false, available = true, unavailable = true }; M.rebuildRows()
M.services[12].status = "available"; M.trained = nil
M.fire("TRAINER_SHOW"); M.advance(2.5)
M.descEvent = true
ns.db.directNoEvent = 0
ns.UI.Select(bite, bite.rankBy[5]); M.advance(2)
check(wrappedLook(), "direct select: stays framed")
check(ns.T.state == "train" and btn:GetText() == "Train Bite 5", "direct select: straight to Train (" .. tostring(btn:GetText()) .. ")")
check(ns.T.directResult == "worked", "direct select recorded as working")
press()
check(M.trained == "Bite Rank 5", "trained Bite 5 without scrolling")
-- tainted selection: never press Train, fall back to the scroll view
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
M.services[12].status = "available"; M.trained = nil; tf.selectedService = nil
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
M.tainted = true
ns.UI.Select(bite, bite.rankBy[5]); M.advance(2.5)
check(ns.T.state == "scroll", "tainted window selection: scroll instead (" .. tostring(ns.T.state) .. ")")
check(ns.T.directResult and ns.T.directResult:find("tainted"), "result: " .. tostring(ns.T.directResult))
M.tainted = false; M.descEvent = false
-- no event at all: scroll view
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
tf.selectedService = nil
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
ns.UI.Select(bite, bite.rankBy[5]); M.advance(2.5)
check(ns.T.state == "scroll" and ns.T.directResult == "no event", "no event: scroll view (" .. tostring(ns.T.directResult) .. ")")
-- after two "no event" results on a client where it never worked, the attempt (and its wait) is skipped
ns.db.directWorked = nil
ns.db.directNoEvent = 2
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
tf.selectedService = nil; ns.T.directResult = nil
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
ns.UI.Select(bite, bite.rankBy[5]); M.advance(1)
check(ns.T.state == "scroll" and ns.T.directResult:find("skipped"), "known no-event client: scroll view right away (" .. tostring(ns.T.directResult) .. ")")
check(#M.errors == 0, "no errors")
-- 1.3.3: "available" but not affordable (seen in game: Cower 2 at 10 TP with 7 free) is not trainable
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
M.units.pet = { name = "Ursa", level = 22, guid = "Pet-0-1-2-3-165189-0400AD", fam = 4, famName = "Bear" }
M.petSpells = { 16829, 14916 }
M.tp = { 21, 14 }
M.fire("UNIT_PET", "player"); M.advance(2)
M.services = {
  { name = "Great Stamina", rankText = "Rank 1", status = "available", lvl = 1, tp = 5, id = 4187 },
  { name = "Natural Armor", rankText = "Rank 1", status = "available", lvl = 1, tp = 1, id = 24545 },
  { name = "Cower", rankText = "Rank 2", status = "available", lvl = 15, tp = 10, id = 1753 },
}
M.filters = { used = false, available = true, unavailable = true }
tf:Show(); M.scroll = 0; M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
check(ns.pet.tpFree == 7, "7 TP free")
check(ns.RankPetState(ns.byKey.Cower.rankBy[2]) == "tp", "Cower 2 (10 TP) is not trainable with 7 free: " .. tostring(ns.RankPetState(ns.byKey.Cower.rankBy[2])))
check(ns.RankPetState(ns.byKey["Natural Armor"].rankBy[1]) == "trainable", "Natural Armor 1 (1 TP) trainable")
ns.UI.Select(ns.byKey.Cower, ns.byKey.Cower.rankBy[2]); M.advance(0.5)
check(ns.T.target == nil and ns.T.state == "none", "unaffordable rank is never targeted")
check(ns.UI.frame.footerText:GetText():find("needs 10 training points"), "footer: " .. tostring(ns.UI.frame.footerText:GetText()))
check(#M.errors == 0, "no errors")
-- 1.5.0: framed. Blizzard's window untouched; ours beside it; one border; our window hidden drops the border
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
ns.db.opts.replace = true
M.units.pet = { name = "Fang", level = 60, guid = "Pet-0-1-2-3-165189-0400AB", fam = 5, famName = "Boar" }
M.petSpells = { 17256, 26177, 14916 }
M.tp = { 300, 41 }
M.fire("UNIT_PET", "player"); M.advance(2)
M.services = {}
add("Great Stamina", 1, 4187, 1, 5); add("Natural Armor", 1, 24545, 1, 1); add("Bite", 4, 17257, 24, 10)
M.filters = { used = false, available = true, unavailable = true }
tf:Show(); M.scroll = 0; M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
check(wrappedLook(), "framed on open, Blizzard's window untouched")
check(tf:GetFrameStrata() == "MEDIUM" and tf.ScrollBox:GetFrameStrata() ~= "LOW", "Blizzard's layers untouched")
check(PetTrainingPlusFrameBack:GetFrameStrata() == "LOW", "the shared border is below both windows")
-- you click a rank in Blizzard's list: our window follows, Train ready in one press
M.trained = nil
M.rows[3]:Click() -- Bite 4
M.advance(0.6)
check(ns.UI.state.ability == bite and ns.UI.state.rank == bite.rankBy[4], "clicking Bite 4 in Blizzard's list selects it here")
check(btn:GetText() == "Train Bite 4", "Train ready: " .. tostring(btn:GetText()))
press()
check(M.trained == "Bite Rank 4", "trained Bite 4")
ns.UI.Hide(true)
check(plainLook() and not ns.T.wrapped, "our window closed: border gone, Blizzard's window as it was")
ns.UI.Show()
check(wrappedLook(), "opened again: framed again")
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
check(plainLook() and not ns.UI.attached, "Beast Training closed: our window on its own again")
check(#M.errors == 0, "no errors")
-- 1.5.1: ESC. Outside Beast Training we're a UISpecialFrame; with it open we're not, ESC closes Blizzard's window and
-- ours goes with it.
local function inEsc() for _, n in ipairs(UISpecialFrames) do if n == "PetTrainingPlusFrame" then return true end end return false end
check(not ns.UI.attached and inEsc(), "on our own: ESC closes Pet Training+")
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(1)
check(ns.UI.attached and ns.UI.frame:IsShown() and not inEsc(), "Beast Training open: ESC is left to Blizzard's window")
-- ESC: the game closes the special frames (not us), then the UI panels (Blizzard's window)
for _, n in ipairs(UISpecialFrames) do if _G[n] and _G[n].Hide then _G[n]:Hide() end end
check(ns.UI.frame:IsShown(), "ESC didn't close us out of step")
tf:Hide(); M.fire("TRAINER_CLOSED"); M.advance(0.5)
check(not ns.UI.frame:IsShown() and not backShown(), "Blizzard's window closed: Pet Training+ closed with it")
check(inEsc(), "back on the ESC list")
ns.UI.Show(); ns.UI.Hide()
check(not ns.UI.frame:IsShown(), "on our own, Hide works as before")
check(#M.errors == 0, "no errors")
-- 1.6.0: blue = you don't have this rank yet, but could at your level
M.units.player = { name = "Shannon", level = 30 }
M.fire("PLAYER_LEVEL_UP", 30); M.advance(0.3)
local claw = ns.byKey.Claw
ns.char.known.Claw = { [1] = { t = 1, src = "training" } }
check(ns.CanObtain(claw.rankBy[1]) == false, "known rank: not blue")
check(ns.CanObtain(claw.rankBy[4]) == true, "Claw 4 (pet level 24) at level 30: could get it")
check(ns.CanObtain(bite.rankBy[5]) == nil or ns.RankLevel(bite.rankBy[5]) ~= nil, "unknown level: can't tell")
ns.db.meta[claw.rankBy[5].pet] = { lvl = 32 }
check(ns.CanObtain(claw.rankBy[5]) == false, "Claw 5 (pet level 32) at level 30: not yet")
ns.UI.Show()
ns.UI.Select(claw)
ns.UI.Refresh()
check(ns.UI.RankStyle(claw.rankBy[4]) == "obtainable", "Claw 4 shows blue (" .. tostring(ns.UI.RankStyle(claw.rankBy[4])) .. ")")
check(ns.UI.RankStyle(claw.rankBy[1]) ~= "obtainable", "Claw 1 (known) not blue: " .. tostring(ns.UI.RankStyle(claw.rankBy[1])))
check(ns.UI.RankStyle(claw.rankBy[5]) ~= "obtainable", "Claw 5 (level 32) not blue at 30")
check(ns.UI.RankStyle(bite.rankBy[3]) == "has", "a rank the pet has stays green")
M.units.player.level = 40
M.fire("PLAYER_LEVEL_UP", 40); M.advance(0.3)
check(ns.CanObtain(claw.rankBy[5]) == true, "after levelling to 40, Claw 5 can be got")
check(#M.errors == 0, "no errors")
-- 1.6.1: striped boxes: your pet has a rank you haven't learned (green with your colour in stripes)
M.units.pet = { name = "Fang", level = 30, guid = "Pet-0-1-2-3-165189-0400AB", fam = 5, famName = "Boar" }
M.petSpells = { 17256, 26177, 14916 } -- Bite 3
M.fire("UNIT_PET", "player"); M.advance(2)
local savedBite = ns.char.known.Bite
ns.char.known.Bite = { [1] = { t = 1 }, [2] = { t = 1 } } -- you know Bite 1-2, not 3
local k1, _, _, k2 = ns.UI.RankStyle(bite.rankBy[3])
check(k1 == "has" and k2 == "obtainable", "pet has Bite 3, you could learn it: green + blue stripes (" .. tostring(k1) .. "/" .. tostring(k2) .. ")")
ns.char.known.Bite = { [1] = { t = 1 }, [2] = { t = 1 }, [3] = { t = 1 } }
k1, _, _, k2 = ns.UI.RankStyle(bite.rankBy[3])
check(k1 == "has" and k2 == nil, "pet has it and you know it: plain green")
ns.char.known.Bite = { [1] = { t = 1 } }
ns.db.meta[bite.rankBy[3].pet] = { lvl = 99 } -- a level you can't reach
k1, _, _, k2 = ns.UI.RankStyle(bite.rankBy[3])
check(k1 == "has" and (k2 == "missing" or k2 == "unknown"), "pet has it, you can't get it yet: green + red/grey stripes (" .. tostring(k2) .. ")")
ns.db.meta[bite.rankBy[3].pet] = nil
ns.char.known.Bite = { [1] = { t = 1 }, [2] = { t = 1 } }
k1, _, _, k2 = ns.UI.RankStyle(bite.rankBy[2])
check(k1 == "below" and k2 == nil, "a rank below the pet's: not striped")
-- the box itself shows the stripes
ns.UI.Show(); ns.db.opts.filter = "all"; ns.db.opts.petOnly = false; ns.UI.Refresh()
local box
for _, fr in ipairs(M.allFrames) do if rawget(fr, "r") == bite.rankBy[3] and rawget(fr, "stripes") then box = fr end end
check(box and box.stripes:IsShown() and box.second == "obtainable", "the Bite 3 box is striped")
ns.char.known.Bite = savedBite
check(#M.errors == 0, "no errors")
-- 1.7.0: loyalty. The game's readings, and the recorder measuring rate × time per level
local LY = ns.Loyalty
check(LY.LevelFromName("Unruly") == 2 and LY.LevelFromName("Best Friend") == 6, "loyalty names map to levels")
check(LY.LevelFromTP({ tpTotal = 22, level = 22 }) == 2 and LY.LevelFromTP({ tpTotal = 0, level = 27 }) == 1,
  "TP = pet level × (loyalty − 1): 22 at level 22 is Unruly, 0 at level 27 is Rebellious")
-- a fresh tame: Rebellious, rate 20
M.units.target = { name = "Gray Bear", level = 21, guid = "Creature-0-1-2-3-1186-000ABC", fam = 4, famName = "Bear" }
M.loyalty = { name = "Rebellious", happiness = 3, damage = 125, rate = 20 }
M.tp = { 21, 0 }
M.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 1515)
M.advance(20)
M.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "x", 1515)
M.units.pet = { name = "Gray Bear", level = 21, guid = "Pet-0-1-2-3-165189-0400B0", fam = 4, famName = "Bear" }
M.petSpells = { 16829 }
M.fire("UNIT_PET", "player"); M.advance(0.1); M.fire("UNIT_PET", "player")
M.advance(3)
check(ns.pet.rec and ns.pet.rec.origin and ns.pet.rec.origin.npc == 1186, "tamed Gray Bear")
M.advance(6)
local st = LY.Status()
check(st and st.level == 1 and st.rate == 20 and st.fromStart, "Rebellious 1/6, rate 20, measured from the start")
M.advance(600) -- ten minutes out
st = LY.Status()
check(st.summonedSec >= 590 and math.abs(st.rateSec - 20 * st.summonedSec) < 1, "rate-seconds = 20 × time summoned (" .. math.floor(st.rateSec) .. ")")
-- the level goes up
M.loyalty.name = "Unruly"
M.advance(6)
local segs = ns.db.loyalty.segments
local last = segs[#segs]
check(last and last.method == 2, "segment counted the v1.7.6 way (method 2)")
check(last and last.from == 1 and last.to == 2 and last.complete and last.rateSec > 11500 and last.rateSec < 12500,
  "segment Rebellious > Unruly, complete, ~12000 rate-seconds (" .. tostring(last and last.rateSec) .. ")")
check(M.prints[#M.prints]:find("Unruly"), "chat: now Unruly")
-- next level: estimate from the measured one (pretend Unruly takes the same)
ns.db.loyalty.segments[#segs + 1] = { from = 2, to = 3, complete = true, rateSec = 99000 } -- counted the old way: ignored
ns.db.loyalty.segments[#segs + 1] = { from = 2, to = 3, complete = true, rateSec = 24000, method = 2 }
M.advance(300)
st = LY.Status()
check(st.level == 2 and st.progress and st.progress > 0.2 and st.progress < 0.3 and st.etaSec and st.etaSec > 800 and st.etaSec < 950,
  ("Unruly: your measurement (24,000) comes first: ~25%% after 5 min, ETA ~15 min (%.2f, %s s)"):format(st.progress or -1, tostring(st.etaSec and math.floor(st.etaSec))))
local n4, src4 = LY.Needed(4)
check(n4 == 72000 and src4 == "shipped" and LY.Needed(5) == 90000 and LY.Needed(6) == nil, "shipped: 18,000 × level for levels 1-5")
-- dismissing the pet makes a gap: that time doesn't count
local before = LY.Status().summonedSec
M.units.pet = nil; M.fire("UNIT_PET", "player"); M.advance(120)
M.units.pet = { name = "Gray Bear", level = 21, guid = "Pet-0-1-2-3-165189-0400B0", fam = 4, famName = "Bear" }
M.fire("UNIT_PET", "player"); M.advance(8)
check(LY.Status().summonedSec - before < 30, "time with the pet dismissed is not counted")
-- export text
local txt = LY.ExportText()
check(txt:find("seg 1>2 complete=true rateSec=1") and txt:find("now ") , "export lists segments and the current run")
LY.ShowExport()
check(PetTrainingPlusLoyaltyExport and PetTrainingPlusLoyaltyExport:IsShown(), "export window opens")
SlashCmdList.PETTRAININGPLUS("loyalty")
check(M.prints[#M.prints]:find("level%-ups recorded"), "/ptp loyalty prints a report")
ns.UI.Show(); ns.UI.Refresh()
-- 1.8.0 loyalty bar: the countdown lives on a bar on the pet line; the line itself keeps only the loyalty level
local PB = ns.UI.frame.petbar
local LB = PB.loy
check(PB.info:GetText():find("Unruly|r 2/6", 1, true) and not PB.info:GetText():find("to Submissive") and not PB.info:GetText():find("gaining"),
  "pet line: level only: " .. PB.info:GetText())
check(LB:IsShown() and LB.state == "gaining" and LB.text:GetText():find("to Submissive"), "loyalty bar: " .. tostring(LB.text:GetText()))
check(LB.text:GetJustifyH() == "CENTER", "loyalty bar text is centred")
local p0, t0 = LB.progress, LB.text:GetText()
M.advance(180)
check(LB.text:GetText() ~= t0 and LB.progress > p0, ("loyalty bar fills and counts down on its own (%.3f > %.3f, %s)"):format(LB.progress, p0, LB.text:GetText()))
check(LB.fill:GetWidth() > 1 and math.abs(LB.fill:GetWidth() - (LB:GetWidth() - 2) * LB.progress) < 1, "fill width follows progress")
-- through a fight the game hides loyalty: the bar keeps going from the last reading
M.combat = true
ns.UI.Refresh(); M.advance(10)
local pc = LB.progress
M.advance(10)
check(LB:IsShown() and LB.progress > pc, "loyalty bar keeps running in combat")
M.combat = false; M.advance(6)
-- the last 5 seconds: gold, "Imminent!"
local eta = LY.Status().etaSec
M.advance(eta - 3)
check(LB.state == "imminent" and LB.text:GetText() == "Loyalty Increase Imminent!" and LB.progress == 1, "imminent: " .. tostring(LB.text:GetText()))
local fr, fg, fb = LB.fill:GetColorTexture()
check(fr == 1 and fg > .7 and fb < .2, "imminent: the bar turns gold")
-- unhappy: losing
M.loyalty.rate = -10; M.fire("UNIT_HAPPINESS", "pet"); M.advance(1)
check(LB.state == "losing" and LB.text:GetText():find("Losing"), "losing: " .. tostring(LB.text:GetText()))
M.loyalty.rate = 20; M.fire("UNIT_HAPPINESS", "pet"); M.advance(1)
-- 1.7.2: time in combat counts, at the rate seen before the fight
M.units.pet = { name = "Gray Bear", level = 21, guid = "Pet-0-1-2-3-165189-0400B0", fam = 4, famName = "Bear" }
M.fire("UNIT_PET", "player"); M.advance(8)
local c0 = LY.Status()
M.combat = true
M.advance(90) -- a 90-second fight
M.combat = false
M.advance(6)
local c1 = LY.Status()
check(c1.summonedSec - c0.summonedSec >= 90 and c1.summonedSec - c0.summonedSec <= 100,
  "a 90 s fight is counted (" .. (c1.summonedSec - c0.summonedSec) .. " s)")
check(math.abs((c1.rateSec - c0.rateSec) - 20 * (c1.summonedSec - c0.summonedSec)) < 1, "fight time counted at the last rate")
local runNow = ns.db.loyalty.current[next(ns.db.loyalty.current) and (function()
  for k, r in pairs(ns.db.loyalty.current) do if r.petName == "Gray Bear" then return k end end end)()]
check(runNow and runNow.combatSec >= 90, "combat time kept separately (" .. tostring(runNow and runNow.combatSec) .. ")")
-- two samples in the same second are not a gap
local g0 = runNow.gaps or 0
M.fire("UNIT_HAPPINESS", "pet"); M.advance(0.6); M.fire("UNIT_HAPPINESS", "pet"); M.advance(0.6)
check((runNow.gaps or 0) == g0, "same-second samples are not gaps")
-- the pet dies in combat: time stops counting
M.combat = true
M.advance(10)
local dead = LY.Status().summonedSec
M.units.pet = nil
M.advance(60)
M.combat = false
M.units.pet = { name = "Gray Bear", level = 21, guid = "Pet-0-1-2-3-165189-0400B0", fam = 4, famName = "Bear" }
M.fire("UNIT_PET", "player"); M.advance(8)
check(LY.Status().summonedSec - dead < 20, "time after the pet is gone in combat is not counted")
-- a new pet matched to an old record (its level is lower): the run starts over
local key = (function() for k, r in pairs(ns.db.loyalty.current) do if r.petName == "Gray Bear" then return k end end end)()
local oldSum = ns.db.loyalty.current[key].summonedSec
M.units.pet = { name = "Gray Bear", level = 12, guid = "Pet-0-1-2-3-165189-0400B0", fam = 4, famName = "Bear" }
M.fire("UNIT_PET", "player"); M.advance(8)
local fresh = ns.db.loyalty.current[key]
check(fresh.summonedSec < oldSum and fresh.petLevelStart == 12 and not fresh.fromStart, "lower pet level: a new run, not complete")
ns.UI.Refresh(); M.advance(0.5)
check(ns.UI.frame.petbar.loy.state == "unknown" and ns.UI.frame.petbar.loy.text:GetText():find("estimate from the next level"),
  "joined partway through a level: bar says when an estimate comes")
check(LY.ExportText():find("combat="), "export shows combat time")
-- 1.7.4: what you were doing — resting, AFK, mounted, flying — and the experience you and your pet gained
local akey = (function() for k, r in pairs(ns.db.loyalty.current) do if r.petName == "Gray Bear" then return k end end end)()
local arun = ns.db.loyalty.current[akey]
M.xp, M.xpMax, M.petXp, M.petXpMax = 1000, 5000, 200, 3000
UnitXP = function() return M.xp end
UnitXPMax = function() return M.xpMax end
GetPetExperience = function() return M.petXp, M.petXpMax end
IsResting = function() return M.resting or false end
UnitIsAFK = function() return M.afk or false end
IsMounted = function() return M.mounted or false end
UnitOnTaxi = function() return false end
M.advance(6)
local x0 = arun.xp or 0
local r0, s0 = arun.rateSec, arun.summonedSec
ns.UI.Show(); ns.UI.Refresh(); M.advance(0.3)
check(ns.UI.frame.petbar.loy.state ~= "paused", "loyalty bar: not resting yet")
M.resting = true; M.fire("PLAYER_UPDATE_RESTING"); M.advance(0.5)
check(ns.UI.frame.petbar.loy.state == "paused" and ns.UI.frame.petbar.loy.text:GetText():find("Paused while resting"), "loyalty bar pauses on entering an inn, no other refresh: " .. tostring(ns.UI.frame.petbar.loy.text:GetText()))
M.advance(30)
check(LY.Status().resting and LY.Status().etaSec == nil, "resting: no ETA (paused)")
M.advance(30); M.resting = false
check(math.abs(arun.rateSec - r0) < 1 and arun.summonedSec - s0 >= 55, "resting: summoned time counts, loyalty doesn't (v1.7.6)")
M.combat = true; M.resting = true; M.advance(20); M.combat = false; M.resting = false; M.advance(1)
-- (samples are 5 s apart: up to one interval after the fight can fall either side of it)
check(math.abs(arun.rateSec - r0) <= 1 + 20 * 5, "resting in combat doesn't build loyalty either (" .. (arun.rateSec - r0) .. " of 400)")
M.fire("PLAYER_UPDATE_RESTING"); M.advance(0.5)
check(ns.UI.frame.petbar.loy.state ~= "paused", "loyalty bar resumes on leaving the inn")
M.advance(10)
check(arun.rateSec - r0 > 150, "out of the inn: loyalty counts again")
check(arun.restSec >= 75 and arun.restSec <= 85, "resting time counted (" .. arun.restSec .. " s)")
M.afk = true; M.advance(30); M.afk = false
check(arun.afkSec >= 25 and arun.afkSec <= 35, "AFK time counted (" .. arun.afkSec .. " s)")
M.mounted = true; M.advance(20); M.mounted = false
check(arun.mountSec >= 15 and arun.mountSec <= 25, "mounted time counted")
M.xp = 1800; M.petXp = 500; M.advance(6)
check(arun.xp - x0 == 800 and arun.petXp >= 300, "experience gained: you 800, pet 300")
M.xp, M.xpMax = 4900, 5000; M.advance(6)
M.xp, M.xpMax = 300, 6000; M.advance(6) -- you levelled up in between
check(arun.xp - x0 == 800 + 3100 + 400, "experience across a level-up (" .. (arun.xp - x0) .. ")")
-- dismissed: neither time nor experience counts
M.units.pet = nil; M.fire("UNIT_PET", "player"); M.advance(6)
M.xp = 2300; M.advance(60)
M.units.pet = { name = "Gray Bear", level = 12, guid = "Pet-0-1-2-3-165189-0400B0", fam = 4, famName = "Bear" }
M.fire("UNIT_PET", "player"); M.advance(8)
check(arun.xp - x0 == 4300, "experience while dismissed is not counted")
-- the level goes up: the segment and export carry it all
M.loyalty.name = "Submissive"; M.advance(6)
local lastSeg = ns.db.loyalty.segments[#ns.db.loyalty.segments]
check(lastSeg.restSec >= 55 and lastSeg.afkSec >= 25 and lastSeg.xp >= 4300 and lastSeg.petXp >= 300, "segment keeps activity")
check(LY.ExportText():find("rest=%d+ afk=%d+ mount=%d+ taxi=%d+ xp=%d+ petXp=%d+ method=%d"), "export shows activity and method")
-- Best Friend: no bar, no timer
M.loyalty.name = "Best Friend"; M.fire("UNIT_HAPPINESS", "pet"); M.advance(6)
ns.UI.Refresh(); M.advance(0.5)
check(not ns.UI.frame.petbar.loy:IsShown(), "Best Friend: the loyalty bar is gone")
check(ns.UI.frame.petbar.info:GetText():find("Best Friend|r 6/6", 1, true) and not ns.UI.frame.petbar.info:GetText():find("to "), "Best Friend: just the level: " .. ns.UI.frame.petbar.info:GetText())
-- no pet: no bar
M.units.pet = nil; M.fire("UNIT_PET", "player"); M.advance(2); ns.UI.Refresh(); M.advance(0.5)
check(not ns.UI.frame.petbar.loy:IsShown(), "no pet: no loyalty bar")
-- 1.8.1: a fresh tame with the same default name as an old pet ("Cat"), which may also get the old pet's GUID
M.units.pet = { name = "Cat", level = 15, guid = "Pet-0-1-2-3-165189-0400C5", fam = 2, famName = "Cat" }
M.petSpells = {}
M.loyalty = { name = "Unruly", happiness = 3, damage = 125, rate = 20 }
M.fire("UNIT_PET", "player"); M.advance(2)
local oldCat = ns.pet.rec
check(oldCat and oldCat.name == "Cat" and not oldCat.origin, "an old pet named Cat, no origin")
M.units.pet = nil; M.fire("UNIT_PET", "player"); M.advance(8) -- abandoned
M.units.target = { name = "Feral Mountain Lion", level = 27, guid = "Creature-0-1-2-3-2385-000DEF", fam = 2, famName = "Cat" }
M.loyalty = { name = "Rebellious", happiness = 3, damage = 125, rate = 20 }
M.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 1515)
M.advance(20)
M.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "x", 1515)
M.units.pet = { name = "Cat", level = 27, guid = "Pet-0-1-2-3-165189-0400C5", fam = 2, famName = "Cat" } -- same GUID
M.fire("PET_BAR_UPDATE"); M.fire("SPELLS_CHANGED") -- the game reads the new pet before the tame is finished
M.fire("UNIT_PET", "player"); M.advance(0.1); M.fire("UNIT_PET", "player")
M.advance(0.8); LY.Sample() -- a loyalty sample before the tame is recorded (as can happen in game)
M.advance(6)
local newCat = ns.pet.rec
check(newCat and newCat ~= oldCat and newCat.origin and newCat.origin.npc == 2385, "new Cat gets its own record with its origin")
check(not oldCat.retired and oldCat.guidSession == nil, "the old Cat keeps its record but loses this session's GUID match (v1.9.10)")
M.advance(6)
st = LY.Status()
check(st and st.level == 1 and st.fromStart, "new Cat: loyalty measured from the tame")
ns.UI.Refresh(); M.advance(0.5)
check(ns.UI.frame.petbar.loy.state == "gaining", "new Cat: the loyalty meter shows for level 1 (" .. tostring(ns.UI.frame.petbar.loy.state) .. ")")
check(not ns.UI.frame.petbar.origin:GetText():find("Origin unknown"), "new Cat: origin shown")
-- dismiss and summon again: still the new Cat
M.units.pet = nil; M.fire("UNIT_PET", "player"); M.advance(2)
M.units.pet = { name = "Cat", level = 27, guid = "Pet-0-1-2-3-165189-0400C5", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == newCat, "summoned again: the new Cat's record")
-- a stabled pet with the same name finds its own record by its petNumber (Forever's lasting pet ID; v1.9.10)
M.stableSlot1 = nil
C_StableInfo = C_StableInfo or {}
rawset(C_StableInfo, "GetStablePetInfo", function(i)
  if i == 1 and M.units.pet and M.petNumber then return { name = M.units.pet.name, petNumber = M.petNumber, creatureID = 2385 } end
end)
local other = ns.NewPetRecord("Cat", 2, "0400D9"); other.lastSeen = 1; other.petNumber = 7001
M.petNumber = 7001
M.units.pet = { name = "Cat", level = 20, guid = "Pet-0-1-2-3-165189-0400D9", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == other, "another Cat with its own petNumber keeps its own record")
M.petNumber = nil
-- a tame channel that never reports its end: the flag expires, and pets get records again
M.units.target = { name = "Feral Mountain Lion", level = 27, guid = "Creature-0-1-2-3-2385-000DE0", fam = 2, famName = "Cat" }
M.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 1515)
M.advance(70)
M.units.pet = { name = "Whiskers", level = 22, guid = "Pet-0-1-2-3-165189-0400E1", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec and ns.pet.rec.name == "Whiskers", "a stuck tame flag expires after a minute")
-- 1.8.2: combat. WoW locks ("protects") any frame a secure button is anchored to; a locked window can't be closed in
-- combat. Shannon: Beast Training closed mid-fight left Pet Training+ on screen with a dead X until /reload.
local function secureClick(btn)
  if btn._scripts.PreClick then btn._scripts.PreClick(btn) end
  local cb = btn:GetAttribute("clickbutton")
  if cb then cb:Click() end
  if btn._scripts.PostClick then btn._scripts.PostClick(btn) end
end
local win = ns.UI.frame
local act, sclose = ns.T.ActionButton(), ns.T.CloseTrainerButton()
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
check(win:IsShown() and ns.UI.attached and sclose:IsShown(), "combat: Beast Training open, Pet Training+ attached")
M.combat = true; M.fire("PLAYER_REGEN_DISABLED"); M.advance(1)
check(not win:IsProtected(), "in combat: Pet Training+ is not locked")
check(not tf:IsProtected(), "in combat: Blizzard's window is not locked")
M.blocked = 0
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
check(not win:IsShown(), "Beast Training closed mid-fight: Pet Training+ closes with it")
check((M.blocked or 0) == 0, "nothing blocked (" .. tostring(M.blockedLast) .. ")")
check(act:GetAlpha() == 0 and sclose:GetAlpha() == 0, "secure buttons go invisible until the fight ends")
M.combat = false; M.fire("PLAYER_REGEN_ENABLED"); M.advance(0.5)
check(not act:IsShown() and not sclose:IsShown() and act:GetAlpha() == 1 and sclose:GetAlpha() == 1, "after the fight: secure buttons put away")
check(not sclose:GetAttribute("clickbutton"), "after the fight: the secure X no longer points at Blizzard's closed window")
-- a fight while both are open, then close after it with our X
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
M.combat = true; M.fire("PLAYER_REGEN_DISABLED"); M.advance(3)
M.combat = false; M.fire("PLAYER_REGEN_ENABLED"); M.advance(0.5)
secureClick(sclose); M.advance(0.5)
check(not tf:IsShown() and not win:IsShown(), "after a fight our X closes both")
-- on its own: the X and Esc work in combat
ns.UI.Show(); M.advance(0.3)
M.combat = true; M.fire("PLAYER_REGEN_DISABLED"); M.advance(1)
win.close._scripts.OnClick(win.close); M.advance(0.3)
check(not win:IsShown(), "on its own: the X closes it in combat")
M.combat = false; M.fire("PLAYER_REGEN_ENABLED"); M.advance(0.5)
ns.UI.Show(); M.advance(0.3)
win.close._scripts.OnClick(win.close); M.advance(0.3)
check(not win:IsShown(), "on its own: the X closes it after a fight")
-- the secure buttons follow the window when it moves
ns.UI.Show(); M.advance(0.3)
win._left, win._top = 300, 700; M.advance(0.3)
local p = { act:GetPoint() }
check(p[2] == UIParent and math.abs(p[4] - (win:GetRight() - 16)) < 0.01, "Train button follows the window (anchored to the screen)")
win._left = 420; M.advance(0.3)
p = { act:GetPoint() }
check(math.abs(p[4] - (win:GetRight() - 16)) < 0.01, "and moves with it")
ns.UI.Hide(true); M.advance(0.3)
-- 1.9.0: build planner. One plan per pet, against the TP of a target pet level and loyalty.
local P = ns.Plan
M.units.pet = { name = "Whiskers", level = 22, guid = "Pet-0-1-2-3-165189-0400E1", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
local whiskers = ns.pet.rec
check(whiskers and whiskers.name == "Whiskers", "planner: Whiskers (cat) summoned")
local plan = P.Get()
check(plan and next(plan.ranks) == nil and P.Budget(plan) == 300, "new plan: empty, budget 300 TP (level 60, Best Friend: 60 × 5)")
local learn = {}
for _, a in ipairs(P.Learnable(2)) do learn[a.key] = true end
check(learn.Bite and learn.Claw and learn.Prowl and learn.Dash and learn.Growl and not learn["Lightning Breath"] and not learn.Thunderstomp,
  "a cat can plan Bite, Claw, Prowl, Dash, Growl; not Lightning Breath or Thunderstomp")
local bite = ns.byKey.Bite
local b3 = bite.rankBy[3]
check(P.Toggle(b3) and P.IsPlanned(b3) and P.PlannedRank(bite) == b3, "plan Bite 3")
check(select(1, P.Cost()) == (ns.RankTP(b3) or 0), "cost = Bite 3's TP (" .. tostring(ns.RankTP(b3)) .. ")")
P.Toggle(bite.rankBy[5])
check(P.PlannedRank(bite).r == 5 and not P.IsPlanned(b3), "planning Bite 5 replaces Bite 3")
P.Toggle(bite.rankBy[5])
check(P.PlannedRank(bite) == nil, "clicking the planned rank again drops it")
-- target: never below the pet's level, never above the cap; defaults stored as nil
P.SetTarget(40, 3)
check(P.Budget(P.Get()) == 80, "target level 40, Submissive: 80 TP")
P.SetTarget(5, 0)
local tl, tloy = P.Target(P.Get())
check(tl == 22 and tloy == 1, "target can't go below the pet's level or loyalty 1")
P.SetTarget(99, 9)
check(P.Get().level == nil and P.Get().loyalty == nil and P.Budget(P.Get()) == 300, "target capped at 60, Best Friend (stored as the default)")
-- next to buy: the highest rank up to the plan that the pet can train now
local trainA, trainR
for _, a in ipairs(P.Learnable(2)) do
  for _, r in ipairs(a.ranks) do
    if ns.IsKnown(r) and ns.RankPetState(r) == "trainable" then trainA, trainR = a, r end
  end
  if trainA then break end
end
check(trainR ~= nil, "a rank Whiskers can train now: " .. tostring(trainR and (trainR.a.key .. " " .. trainR.r)))
P.Toggle(trainA.rankBy[trainA.maxRank])
check(P.NextFor(trainA) == trainR and P.NextBuy() == trainR, "planned the top rank: next to buy is the highest trainable now")
-- a rank above the target level is flagged
P.SetTarget(25, nil)
local top = trainA.rankBy[trainA.maxRank]
check(ns.RankLevel(top) == 50 and P.OverLevel(top), "Arcane Resistance 4 (pet level 50) is over a level-25 target")
P.SetTarget(60, nil)
-- per pet: another pet has its own (empty) plan; back to Whiskers, the plan is still there
M.units.pet = { name = "Gray Bear", level = 30, guid = "Pet-0-1-2-3-165189-0400F2", fam = 4, famName = "Bear" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec ~= whiskers and not P.HasPlan(), "another pet: its own empty plan")
M.units.pet = { name = "Whiskers", level = 22, guid = "Pet-0-1-2-3-165189-0400E1", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == whiskers and P.HasPlan() and P.PlannedRank(trainA) ~= nil, "back to Whiskers: its plan is kept (saved on the pet's record)")
-- the main window: planned ranks get a ring, brighter on the next to buy; the tooltip says so
local pill = ns.UI.H.makePill(UIParent)
ns.UI.H.stylePill(pill, trainR)
check(pill.ring:IsShown() and pill.planned == "next", "main list: the next rank to buy is ringed")
ns.UI.H.stylePill(pill, top)
check((top == trainR) or (pill.ring:IsShown() and pill.planned == "planned"), "main list: the planned rank is ringed")
ns.UI.H.stylePill(pill, ns.byKey.Growl.rankBy[1])
check(not pill.ring:IsShown(), "unplanned ranks: no ring")
-- the tray
ns.UI.Show(); M.advance(0.3)
local tray = PetTrainingPlusPlanner
check(tray and not tray:IsShown() and ns.UI.TrayWidth() == 0, "tray closed by default")
check(rawget(ns.UI.frame.planBtn, "_parent") == ns.UI.frame.titleBar, "Build plan button sits on the title bar (above its drag handle), so it gets clicks")
ns.UI.frame.planBtn._scripts.OnClick(ns.UI.frame.planBtn); M.advance(0.3)
check(tray:IsShown() and ns.db.opts.planOpen and ns.UI.TrayWidth() > 300, "Build plan button opens the tray to the right")
check(ns.UI.frame.planBtn.label:GetText():find("<"), "button shows it's open")
local found
for _, c in ipairs(tray._children) do
  if c.a == bite then found = c end
end
check(found and found:IsShown(), "tray lists Bite for the cat")
check(tray.bar.text:GetText():find("/ 300 TP %(%d+ spent %+ %d+ planned%)"), "budget: " .. tray.bar.text:GetText())
check(tray.nextBtn.label:GetText():find("Next: "), "next to buy shown: " .. tray.nextBtn.label:GetText())
-- click a rank in the tray: planned, and selected on the left (what to buy now towards it)
local bp
for _, pl in ipairs(found.pills) do if pl.r == bite.rankBy[bite.maxRank] then bp = pl end end
bp._scripts.OnClick(bp, "LeftButton"); M.advance(0.3)
check(P.PlannedRank(bite) == bite.rankBy[bite.maxRank], "tray click plans Bite " .. bite.maxRank)
check(ns.UI.state.ability == bite and ns.UI.state.rank == (P.NextFor(bite) or bite.rankBy[bite.maxRank]),
  "and selects on the left what to buy now towards it: Bite " .. tostring(ns.UI.state.rank and ns.UI.state.rank.r))
-- over budget: red, and says so
for _, a in ipairs(P.Learnable(2)) do
  for k = a.maxRank, 1, -1 do
    local r = a.rankBy[k]
    if r and ns.RankTP(r) and ns.RankTP(r) > 0 and not P.PlannedRank(a) then P.Toggle(r); break end
  end
end
M.advance(0.3)
local planned, unk = P.Cost()
check(planned > 22, "planned ranks with known costs: " .. planned .. " TP")
P.SetTarget(22, 1)
M.advance(0.3)
check(tray.over and tray.bar.text:GetText():find("over"), "over budget flagged: " .. tray.bar.text:GetText())
P.SetTarget(60, 6)
-- after training: on to the next rank the plan buys
ns.UI.AdvanceAfterTrain(ns.byKey.Growl.rankBy[1])
check(ns.UI.state.rank == P.NextBuy(ns.byKey.Growl), "after training: the next planned rank to buy is selected")
-- framed with Beast Training: the border reaches round the tray. Blizzard picks its first row by itself on open.
tf:Show(); M.rebuildRows(); tf.selectedService = M.rows[1].displayIndex; M.selection = M.rows[1]:GetID()
M.fire("TRAINER_SHOW"); M.advance(2.5)
local bk = PetTrainingPlusFrameBack
local reachesTray = false
for _, a in ipairs(rawget(bk, "_anchors") or {}) do if a == tray then reachesTray = true end end
check(ns.T.wrapped and reachesTray, "framed: the border goes round the tray too")
check(ns.UI.state.rank == P.NextBuy(), "Beast Training opens on the next rank the plan buys")
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
-- closing the tray
ns.UI.Show(); M.advance(0.3)
ns.UI.frame.planBtn._scripts.OnClick(ns.UI.frame.planBtn); M.advance(0.3)
check(not tray:IsShown() and not ns.db.opts.planOpen and ns.UI.TrayWidth() == 0, "Build plan button closes the tray")
-- 1.9.2: the plan starts from what the pet has. Spent TP counts; an upgrade costs the difference; lower ranks
-- can't be planned.
local claw = ns.byKey.Claw
local c2, c4 = claw.rankBy[2], claw.rankBy[4]
M.units.pet = { name = "Tabby", level = 30, guid = "Pet-0-1-2-3-165189-0400F9", fam = 2, famName = "Cat" }
M.petSpells = { c2.pet }
M.tp = { 60, 17 }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.name == "Tabby" and P.Current(claw) == 2 and ns.pet.tpSpent == 17, "Tabby has Claw 2 and 17 TP spent")
local t0, u0, s0 = P.Cost()
check(t0 == 17 and s0 == 17, "empty plan: the build already costs the 17 TP spent")
check(P.Toggle(claw.rankBy[1]) == false and P.Toggle(c2) == false and not P.HasPlan(), "Claw 1 and 2 (it has them): nothing to plan")
P.Toggle(c4)
local t1, u1 = P.Cost()
local diff = (ns.RankTP(c4) or 0) - (ns.RankTP(c2) or 0)
check(u1 == 0 and diff > 0 and t1 == 17 + diff, ("Claw 4 planned: 17 spent + %d (Claw 4 minus Claw 2) = %d"):format(diff, t1))
check(P.Remaining() == 1 and P.HasPlan(), "one rank to buy")
-- the pet trains Claw 4: the plan is done, nothing left to buy
M.petSpells = { c4.pet }; M.tp = { 60, 17 + diff }
M.fire("UNIT_PET", "player"); M.advance(2)
check(P.Remaining() == 0 and not P.HasPlan() and P.PlannedRank(claw) == nil, "Claw 4 trained: nothing left to buy")
M.tp = { 21, 0 }
-- 1.9.3: every Forever rank has its pet level and TP (ConquestCapped, Tentonhammer; checked against the game)
local noData = {}
for _, a in ipairs(ns.Abilities) do
  for _, r in ipairs(a.ranks) do if not (r.lvl and r.tp) then noData[#noData + 1] = a.key .. " " .. r.r end end
end
check(#noData == 0, "every rank has a pet level and TP cost" .. (#noData > 0 and (": missing " .. table.concat(noData, ", ")) or ""))
check(ns.byKey.Bite.rankBy[5].tp == 13 and ns.byKey.Bite.rankBy[5].lvl == 32, "Bite 5: pet level 32, 13 TP")
check(ns.byKey["Great Stamina"].rankBy[10].tp == 185 and ns.byKey["Natural Armor"].rankBy[10].tp == 150, "Great Stamina 10: 185 TP; Natural Armor 10: 150")
check(ns.byKey["Arcane Resistance"].rankBy[4].tp == 90 and ns.byKey.Growl.rankBy[7].tp == 0, "resistance 4: 90 TP; Growl free")
check(ns.byKey.Swipe.rankBy[5].tp == 0 and ns.byKey.Web.rankBy[1].tp == 0, "Forever's new family abilities are free")
-- the shipped cost wins over a bad reading (Claw 4 was recorded as 0)
ns.db.meta[ns.byKey.Claw.rankBy[4].pet] = { lvl = 24, tp = 0 }
check(ns.RankTP(ns.byKey.Claw.rankBy[4]) == 10, "Claw 4 costs 10 even with a 0 recorded")
-- Beast Training: a "used" row (a rank the pet knows) shows 0, which is no cost reading
local web4 = ns.byKey.Web.rankBy[4]
local sr = ns.byKey["Scorpid Poison"].rankBy[3]
ns.db.meta[sr.pet] = nil
M.services = {}
table.insert(M.services, { name = "Scorpid Poison", rankText = "Rank 3", status = "used", lvl = 40, tp = 0, id = sr.pet })
M.filters = { used = true, available = true, unavailable = true }
ns.T.Scan("beast")
check(not (ns.db.meta[sr.pet] and ns.db.meta[sr.pet].tp), "a used row's 0 isn't saved as the cost")
-- the planner: upgrade cost, the four-active limit
M.units.pet = { name = "Tabby", level = 30, guid = "Pet-0-1-2-3-165189-0400F9", fam = 2, famName = "Cat" }
M.petSpells = { c2.pet }; M.tp = { 60, 4 }
M.fire("UNIT_PET", "player"); M.advance(2)
P.Clear()
P.Toggle(c4)
check(P.UpgradeCost(claw) == 6, "Claw 2 → 4: +6 TP (10 − 4)")
local t2, u2, s2 = P.Cost()
check(t2 == 4 + 6 and u2 == 0 and s2 == 4, "build: 4 spent + 6 planned = 10, nothing unknown")
check(P.IsPassive(ns.byKey["Great Stamina"]) and not P.IsPassive(ns.byKey.Growl) and not P.IsPassive(bite), "trainer skills passive except Growl")
check(P.ActiveCount() == 1, "active: Claw")
P.Toggle(bite.rankBy[3]); P.Toggle(ns.byKey.Growl.rankBy[2]); P.Toggle(ns.byKey.Cower.rankBy[1])
P.Toggle(ns.byKey["Great Stamina"].rankBy[3])
check(P.ActiveCount() == 4, "Claw, Bite, Growl, Cower: 4 active (Great Stamina passive)")
ns.UI.Show(); ns.UI.ToggleTray(true); M.advance(0.3)
check(tray.active:GetText():find("ranks? to buy") and not tray.active:GetText():find("Active"), "tray: no active count, just ranks to buy: " .. tray.active:GetText())
-- 1.9.5: a pet can have more than four active abilities (its pet bar shows four): a fifth can be planned
local dash = ns.byKey.Dash
check(P.Toggle(dash.rankBy[1]) and P.ActiveCount() == 5, "Dash: a fifth active ability can be planned")
M.advance(0.3)
local dashRow, divAt
local shown = {}
for _, c in ipairs(tray._children) do if rawget(c, "pills") and c:IsShown() then shown[#shown + 1] = c end end
-- (rows are created top to bottom)
local seenPassive, activeAfterPassive = false, false
check(shown[1] and rawget(shown[1], "divider") and shown[1].divLabel:GetText() == "Active", "the list starts with an Active heading")
for i, c in ipairs(shown) do
  if rawget(c, "divider") and i > 1 then divAt = i
  elseif rawget(c, "a") then
    if P.IsPassive(c.a) then seenPassive = true elseif seenPassive then activeAfterPassive = true end
    if c.a == dash then dashRow = c end
  end
end
check(divAt and divAt > 1 and shown[divAt].divLabel:GetText() == "Passive" and shown[divAt].line:IsShown() and not rawget(shown[divAt - 1], "divider") and P.IsPassive(rawget(shown[divAt + 1], "a"))
  and not P.IsPassive(rawget(shown[divAt - 1], "a")) and not activeAfterPassive, "tray: active abilities, a line, then passive ones")
check(dashRow and dashRow.pills[1]:GetAlpha() == 1 and dashRow.pills[2]:GetAlpha() == 1, "no greying for a fifth active ability")
check(rawget(ns.UI.frame.skills, "filterButtons") == nil, "the Known only filter is gone")
-- 1.9.6: Clear plan clears on a second click (no Shift needed); one click alone doesn't
local clr = tray.clear
clr._scripts.OnClick(clr); M.advance(0.3)
check(P.HasPlan() and clr.label:GetText() == "Click again to clear", "Clear plan, first click: asks to click again")
M.advance(5)
check(P.HasPlan() and clr.label:GetText() == "Clear plan", "no second click: nothing cleared, label back")
clr._scripts.OnClick(clr); M.advance(0.5); clr._scripts.OnClick(clr); M.advance(0.3)
check(not P.HasPlan() and next(P.Get().ranks) == nil and P.Current(claw) == 2, "two clicks: plan cleared (what the pet knows stays)")
P.Toggle(c4); P.Toggle(dash.rankBy[1]); M.advance(0.3)
P.Toggle(dash.rankBy[1]); M.advance(0.3)
local clawRow
for _, c in ipairs(tray._children) do if c.a == claw then clawRow = c end end
check(clawRow and clawRow.cost:GetText():find("+6", 1, true), "Claw's row shows what the upgrade adds: " .. tostring(clawRow and clawRow.cost:GetText()))
-- the planned rank's ring: bright white; the next to buy: cyan
local rp = ns.UI.H.makePill(UIParent)
ns.UI.H.stylePill(rp, c4)
local rr, rg, rb = rp.ring:GetBackdropBorderColor()
check(rp.ring:IsShown() and rp.planned == "planned" and rr == 1 and rg == 1 and rb == 1, "planned rank: bright white ring")
check(rawget(rp.ring, "_allPoints") and not rawget(rp.ring, "_point"), "the ring sits on the box itself (the box clips anything outside it)")
local nbR = P.NextBuy()
if nbR then
  ns.UI.H.stylePill(rp, nbR)
  local cr, cg, cb = rp.ring:GetBackdropBorderColor()
  check(rp.planned == "next" and cr < .5 and cb == 1, "next to buy: cyan ring")
end
ns.UI.ToggleTray(false)
M.tp = { 21, 0 }
-- no pet: the tray says so
ns.UI.ToggleTray(true)
M.units.pet = nil; M.fire("UNIT_PET", "player"); M.advance(2)
check(tray.empty:IsShown() and tray.empty:GetText():find("Summon a pet"), "no pet: " .. tostring(tray.empty:GetText()))
ns.UI.ToggleTray(false)
ns.UI.Hide(true)
-- 1.9.7: renaming a pet keeps its record and build plan; renaming it to another pet's name doesn't take that pet's
M.units.pet = { name = "Tabby", level = 30, guid = "Pet-0-1-2-3-165189-0400F9", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
local tabRec = ns.pet.rec
P.Clear(); P.Toggle(ns.byKey.Bite.rankBy[6]); M.advance(0.3)
M.units.pet = { name = "Mittens", level = 30, guid = "Pet-0-1-2-3-165189-0400F9", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == tabRec and tabRec.name == "Mittens" and P.PlannedRank(ns.byKey.Bite) == ns.byKey.Bite.rankBy[6],
  "renamed Tabby → Mittens: same record (renamed too), plan kept")
local whisk = ns.NewPetRecord("Whiskers", 2, "0400AA"); whisk.lastSeen = time() + 100
whisk.plan = { ranks = { Bite = 8 } }
M.units.pet = { name = "Whiskers", level = 30, guid = "Pet-0-1-2-3-165189-0400F9", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == tabRec and P.PlannedRank(ns.byKey.Bite) == ns.byKey.Bite.rankBy[6],
  "renamed to another pet's name (Whiskers): keeps its own record and plan, not the other Whiskers'")
M.units.pet = { name = "Whiskers", level = 30, guid = "Pet-0-1-2-3-165189-0400AA", fam = 2, famName = "Cat" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == whisk and P.PlannedRank(ns.byKey.Bite) == ns.byKey.Bite.rankBy[8], "and the other Whiskers still gets its own")
-- a pet whose GUID can't be read falls back to its name
local guidless = ns.FindPetRecord("Whiskers", 2, nil)
check(guidless ~= nil, "no GUID: found by name")
-- 1.9.8: training a rank that isn't in the build plan asks first
M.units.pet = { name = "Tabby", level = 30, guid = "Pet-0-1-2-3-165189-0400F9", fam = 2, famName = "Cat" }
M.petSpells = {}; M.tp = { 60, 0 }
M.fire("UNIT_PET", "player"); M.advance(2)
M.services = {}
add("Bite", 3, 17256, 16, 7); add("Bite", 4, 17257, 24, 10); add("Great Stamina", 2, 4188, 12, 10)
M.filters = { used = false, available = true, unavailable = true }
tf:Show(); M.scroll = 0; M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
P.Clear(); P.Toggle(bite.rankBy[3]); M.advance(0.3)
local function trainReady(a, r)
  ns.UI.Select(a, r); M.advance(0.5)
  press(); M.advance(0.5) -- select
end
trainReady(bite, bite.rankBy[4])
check(ns.T.state == "offplan" and btn:GetText():find("(not in plan)", 1, true) and btn:GetAttribute("clickbutton") == nil,
  "Bite 4 above the planned Bite 3: Train reads 'not in plan' and trains nothing: " .. tostring(btn:GetText()))
local warn, warnBtn = ns.T.PlanWarning()
M.trained = nil
press(); M.advance(0.3)
warn, warnBtn = ns.T.PlanWarning()
check(warn and warn:IsShown() and warnBtn:IsShown() and M.trained == nil, "pressing it opens the warning; nothing trained")
check(warn.text:GetText():find("stops at Bite 3") and warnBtn:GetAttribute("clickbutton") == ClassTrainerTrainButton,
  "the warning names the planned rank; Train anyway presses Blizzard's Train: " .. warn.text:GetText())
check(select(2, warnBtn:IsProtected()) == true, "Train anyway is a secure button")
check(not warn:IsProtected(), "the warning frame itself isn't locked (the secure button isn't anchored to it)")
warn.cancel._scripts.OnClick(warn.cancel); M.advance(0.3)
check(not warn:IsShown() and not warnBtn:IsShown() and M.trained == nil, "Cancel: closed, nothing trained")
press(); M.advance(0.3)
secureClick(warnBtn); M.advance(0.5)
check(M.trained == "Bite Rank 4" and not warn:IsShown(), "Train anyway: Bite 4 trained (" .. tostring(M.trained) .. ")")
-- a skill that isn't in the plan at all
trainReady(ns.byKey["Great Stamina"], ns.byKey["Great Stamina"].rankBy[2])
press(); M.advance(0.3)
check(warn:IsShown() and warn.text:GetText():find("isn't in Tabby's build plan"), "a skill not in the plan: " .. warn.text:GetText())
warn.cancel._scripts.OnClick(warn.cancel); M.advance(0.3)
-- in the plan: no warning
P.Toggle(ns.byKey["Great Stamina"].rankBy[2]); M.advance(0.3)
ns.T.UpdateTrainButton(); M.advance(0.3)
check(ns.T.state == "train" and not btn:GetText():find("not in plan", 1, true), "planned: plain Train: " .. tostring(btn:GetText()))
-- no plan: no warning
P.Clear(); M.advance(0.3); ns.T.UpdateTrainButton(); M.advance(0.3)
check(ns.T.state == "train", "no plan: no warning")
-- closing Beast Training closes the warning
P.Toggle(bite.rankBy[3]); trainReady(ns.byKey["Great Stamina"], ns.byKey["Great Stamina"].rankBy[2]); press(); M.advance(0.3)
check(warn:IsShown(), "warning open")
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
check(not warn:IsShown() and not warnBtn:IsShown(), "closing Beast Training closes the warning")
-- 1.9.9: Growl costs nothing, so it trains even with negative free TP (a new pet); costed ranks still need the TP
M.units.pet = { name = "Newbie", level = 27, guid = "Pet-0-1-2-3-165189-0400FA", fam = 2, famName = "Cat" }
M.petSpells = { ns.byKey.Bite.rankBy[4].pet }; M.tp = { 0, 10 }
M.fire("UNIT_PET", "player"); M.advance(2)
local g = ns.byKey.Growl
check(ns.pet.tpFree == -10 and ns.RankPetState(g.rankBy[3]) == "trainable", "Growl 3 with -10 TP free: trainable (saved data)")
check(ns.RankPetState(ns.byKey.Cower.rankBy[2]) ~= "trainable", "Cower 2 (10 TP) with -10 free: not trainable")
M.services = {}
add("Growl", 3, 14917, 20, 0); add("Cower", 2, 1753, 15, 10)
M.filters = { used = false, available = true, unavailable = true }
tf:Show(); M.scroll = 0; M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
check(ns.RankPetState(g.rankBy[3]) == "trainable" and ns.RankPetState(ns.byKey.Cower.rankBy[2]) == "tp",
  "in Beast Training: Growl 3 trainable, Cower 2 still needs the TP")
P.Clear(); M.advance(0.3)
ns.UI.Select(g, g.rankBy[3]); M.advance(0.5)
check(ns.T.target and ns.T.target.r == g.rankBy[3], "Growl 3 can be chosen for Train")
press(); M.advance(0.5); M.trained = nil; press(); M.advance(0.5)
check(M.trained == "Growl Rank 3", "Growl 3 trained with negative TP (" .. tostring(M.trained) .. ")")
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
-- 1.9.10: a pet's GUID changes between sessions (Shannon's Spider: 4FB0863A6E, then 31DC673EB4 after a break)
M.petNumber = nil
local spider = ns.NewPetRecord("Spider", 3, "4FB0863A6E")
spider.origin = { npc = 2563, name = "Plains Creeper" }; spider.lastSeen = time()
spider.plan = { ranks = { Bite = 6 } }; spider.guidSession = ns.SESSION
local stray = ns.NewPetRecord("Spider", 3, "AAAAAAAAAA"); stray.lastSeen = time() + 50 -- an empty record, seen later
ns.SESSION = "next-session" -- a relog
M.units.pet = { name = "Spider", level = 33, guid = "Pet-0-1-2-3-165189-31DC673EB4", fam = 3, famName = "Spider" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == spider, "new session, new GUID: the Spider finds its own record (the one with its tame origin)")
check(ns.pet.rec.origin and ns.pet.rec.origin.name == "Plains Creeper" and P.PlannedRank(ns.byKey.Bite) == ns.byKey.Bite.rankBy[6],
  "its origin and plan are there")
-- an old GUID turning up on another pet next session isn't trusted
local oldOne = ns.NewPetRecord("Ghost", 3, "E6F3C72F59"); oldOne.guidSession = "old-session"
M.units.pet = { name = "Webby", level = 20, guid = "Pet-0-1-2-3-165189-E6F3C72F59", fam = 3, famName = "Spider" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec ~= oldOne and ns.pet.rec.name == "Webby", "an old pet's GUID on a different pet next session: not its record")
-- with Forever's petNumber: a rename across sessions keeps the record; a different petNumber is never taken by name
M.petNumber = 9100
M.units.pet = { name = "Spider", level = 33, guid = "Pet-0-1-2-3-165189-31DC673EB4", fam = 3, famName = "Spider" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == spider and spider.petNumber == 9100, "the Spider's record learns its petNumber")
ns.SESSION = "third-session"
M.units.pet = { name = "Arachne", level = 34, guid = "Pet-0-1-2-3-165189-0011223344", fam = 3, famName = "Spider" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec == spider and spider.name == "Arachne" and spider.origin.name == "Plains Creeper", "renamed in a later session, new GUID: found by petNumber, renamed")
M.petNumber = 9200
M.units.pet = { name = "Arachne", level = 20, guid = "Pet-0-1-2-3-165189-5566778899", fam = 3, famName = "Spider" }
M.fire("UNIT_PET", "player"); M.advance(2)
check(ns.pet.rec ~= spider, "another spider named Arachne (different petNumber) doesn't get the first one's record")
M.petNumber = nil
-- 1.9.11: the resize grip in the bottom-right corner scales the window proportionally, top-left held
ns.UI.Show(); M.advance(0.3)
local gw = ns.UI.frame
local grip = PetTrainingPlusResizeGrip
check(grip and grip:IsShown() and select(1, grip:GetPoint()) == "BOTTOMRIGHT", "resize grip in the bottom-right corner")
local savedScale0, savedUW0 = ns.db.opts.scale, rawget(UIParent, "_w")
UIParent._w = 3000
ns.db.opts.scale = 1.0; ns.UI.ApplyLayout()
gw._left, gw._top = 100, 590
M.cursor = { 100 + 790 * 1.5, 590 - 100 }
GetCursorPosition = function() return M.cursor[1], M.cursor[2] end
grip._scripts.OnMouseDown(grip, "LeftButton")
grip._scripts.OnUpdate(grip, 0.016)
check(math.abs(ns.db.opts.scale - 1.5) < 0.011 and math.abs(gw:GetScale() - math.min(1.5, ns.UI.frame:GetScale())) < 0.011,
  "dragged to 1.5× the width: scale 1.5 (" .. ns.db.opts.scale .. ")")
local tl = { gw:GetPoint() }
check(tl[1] == "TOPLEFT" and tl[2] == UIParent and math.abs(tl[4] * gw:GetScale() - 100) < 0.5 and math.abs(tl[5] * gw:GetScale() - 590) < 0.5,
  "the top-left corner stays put")
M.cursor = { 100 + 10, 590 - 10 }
grip._scripts.OnUpdate(grip, 0.016)
check(ns.db.opts.scale == 0.6, "can't go below 0.6")
M.cursor = { 100 + 790 * 5, 590 - 560 * 5 }
grip._scripts.OnUpdate(grip, 0.016)
check(ns.db.opts.scale == 2, "can't go above 2")
M.cursor = { 100, 590 - 560 * 1.2 }
grip._scripts.OnUpdate(grip, 0.016)
check(math.abs(ns.db.opts.scale - 1.2) < 0.011, "dragging down alone also scales (proportional, by the larger of width and height)")
grip._scripts.OnMouseUp(grip)
check(ns.db.pos and ns.db.pos.point == "TOPLEFT", "the spot is saved")
M.combat = true
grip._scripts.OnMouseDown(grip, "LeftButton")
check(rawget(grip._scripts, "OnUpdate") == nil, "no resizing in combat")
M.combat = false
-- in the Free layout the grip keeps the top-left at the same spot next to Blizzard's window
ns.T.SetLayout("free")
tf._left, tf._top, tf._w, tf._h = 200, 800, 384, 512
tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(2.5)
ns.db.opts.scale = 1.0; ns.UI.ApplyLayout()
gw._left, gw._top = 700, 760
local function screenTL() local fe = gw:GetEffectiveScale(); local o = ns.db.opts.freeOffset
  return o.x * fe + tf:GetRight() * tf:GetEffectiveScale(), o.y * fe + tf:GetTop() * tf:GetEffectiveScale() end
ns.db.opts.freeOffset = { x = 700 - 584, y = 760 - 800 }
local bx, by = screenTL()
M.cursor = { 700 + 790 * 1.4, 760 - 100 }
grip._scripts.OnMouseDown(grip, "LeftButton"); grip._scripts.OnUpdate(grip, 0.016); grip._scripts.OnMouseUp(grip)
local ax, ay = screenTL()
local fp = { gw:GetPoint() }
check(math.abs(ns.db.opts.scale - 1.4) < 0.011 and math.abs(ax - bx) < 0.5 and math.abs(ay - by) < 0.5 and fp[2] == tf,
  ("Free: resized to %.2f, top-left still at (%.0f, %.0f), still hung on Blizzard's window"):format(ns.db.opts.scale, ax, ay))
ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
ns.T.SetLayout("framed")
tf._left, tf._top, tf._w, tf._h = nil, nil, nil, nil
ns.db.opts.scale = savedScale0; UIParent._w = savedUW0; ns.UI.ApplyLayout(); ns.UI.Hide(true)
-- v1.9.15: drag, then close Beast Training (each layout): everything goes, the secure buttons too
do
  local win = ns.UI.frame
  local act, sclose = ns.T.ActionButton(), ns.T.CloseTrainerButton()
  for _, l in ipairs({ "framed", "side", "free" }) do
    ns.T.SetLayout(l)
    tf._left, tf._top, tf._w, tf._h = 200, 800, 384, 512
    tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(1)
    win._left, win._top = 700, 760
    win._scripts.OnDragStart(win); M.advance(0.3); win._scripts.OnDragStop(win); M.advance(0.3)
    ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
    check(not win:IsShown() and not act:IsShown() and not sclose:IsShown() and not ns.T.beast,
      ("%s: dragged then closed: window %s, Train %s, X %s"):format(l, tostring(win:IsShown()), tostring(act:IsShown()), tostring(sclose:IsShown())))
  end
  -- a step of the close fails: the window and its buttons still go, and the error is printed once
  tf:Show(); M.rebuildRows(); M.fire("TRAINER_SHOW"); M.advance(1)
  local apply, printed = ns.UI.ApplyLayout, {}
  local print0 = ns.Print
  ns.Print = function(m) table.insert(printed, m) end
  ns.UI.ApplyLayout = function() error("boom") end
  ClassTrainerFrameCloseButton:Click(); M.advance(0.5)
  ns.UI.ApplyLayout, ns.Print = apply, print0
  local said = 0
  for _, m in ipairs(printed) do if tostring(m):find("boom") then said = said + 1 end end
  check(not win:IsShown() and not act:IsShown() and not sclose:IsShown() and not ns.T.beast and said == 1,
    ("a failing close step: still closed, error printed once (%d)"):format(said))
  ns.safeSeen = {}
  ns.T.SetLayout("framed"); tf._left, tf._top, tf._w, tf._h = nil, nil, nil, nil
end
check(#M.errors == 0, "no errors")
print(M.failed and "SOME TESTS FAILED" or "ALL PASSED")
