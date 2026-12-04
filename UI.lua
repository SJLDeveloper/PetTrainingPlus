-- Pet Training+ · the window: every pet skill with all its ranks on one line, what your pet has and can use,
-- and the log of where each rank was learned.
local _, ns = ...
local UI = {}
ns.UI = UI
local T = ns.T

local BASE_W, H = 790, 560 -- skills + detail
local W = BASE_W
local LIST_W = 372
local ROW_H = 30
local RANK_ROW_H = 20
local LOG_ROW_H = 36
local TOGGLE_H = 38
local SCALE = 1.3 -- the whole window, text included (about +4 points on the usual fonts); /ptp scale changes it
local WHITE = "Interface\\Buttons\\WHITE8X8"

local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local NOTREADY = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local WAITING = "Interface\\RaidFrame\\ReadyCheck-Waiting"

-- pill colours: bg, border, text
local STYLE = {
  unknown   = { { .09, .09, .09 }, { .22, .22, .22 }, { .42, .42, .42 } },
  missing   = { { .13, .06, .06 }, { .38, .16, .16 }, { .62, .36, .36 } },
  known     = { { .28, .21, .06 }, { .62, .47, .14 }, { 1, .82, 0 } },
  trainable = { { .22, .30, .08 }, { .45, 1, .35 }, { .75, 1, .55 } },
  has       = { { .07, .34, .12 }, { .30, .92, .42 }, { 1, 1, 1 } },
  below     = { { .06, .17, .08 }, { .18, .40, .22 }, { .55, .75, .58 } },
  obtainable = { { .05, .12, .30 }, { .30, .55, 1 }, { .60, .80, 1 } }, -- you don't have it, but could at your level
}

local f -- main frame
local state = { tab = "skills", ability = nil, rank = nil, offset = 0, logOffset = 0, search = "" }
UI.state = state

-- ------------------------------------------------------------------ small builders
local function tex(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  if r then t:SetColorTexture(r, g, b, a or 1) end
  return t
end

local function fs(parent, font, justify)
  local s = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  s:SetJustifyH(justify or "LEFT")
  if s.SetWordWrap then s:SetWordWrap(false) end
  return s
end

local function backdrop(frame, bg, border, edge)
  if not frame.SetBackdrop then return end
  frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = edge or 1 })
  frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
  frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

local function textButton(parent, text, w, h)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, h or 20)
  backdrop(b, { .12, .10, .07, 1 }, { .40, .32, .15, 1 })
  b.label = fs(b, "GameFontNormalSmall", "CENTER")
  b.label:SetPoint("CENTER")
  b.label:SetText(text)
  local hl = tex(b, "HIGHLIGHT", 1, .82, 0, .12)
  hl:SetAllPoints()
  function b:SetActive(on)
    if on then
      backdrop(self, { .30, .22, .06, 1 }, { .85, .65, .2, 1 })
      self.label:SetTextColor(1, .9, .4)
    else
      backdrop(self, { .12, .10, .07, 1 }, { .40, .32, .15, 1 })
      self.label:SetTextColor(1, .82, 0)
    end
  end
  return b
end

local function tooltipFor(owner, fn)
  owner:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    fn(self)
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- right-click anywhere on a skill: show it in Forever Bestiary or Tamed (ns.Lookup, v1.9.16), at its rank if known
-- (v1.9.20) only where the chosen one has the skill: Tamed has no trainer-taught skills; there a right-click does nothing
local function canFind(a) return a and ns.Lookup and ns.Lookup.Covers(a) end
local function rightClick(a, button, r)
  if button == "RightButton" then
    if canFind(a) then ns.Lookup.Show(a, r) end
    return true
  end
end
local function lookupOn() return ns.Lookup and ns.Lookup.Available() end
local function bestiaryHint(a)
  if canFind(a) then GameTooltip:AddLine("Right-click: show in " .. ns.Lookup.Name(), .45, .75, 1) end
end
UI.BestiaryHint = bestiaryHint

local function fmtDate(t) return t and date("%b %d, %H:%M", t) or "" end

local function whereText(w)
  if not w then return nil end
  local s = w.zone
  if w.sub then s = (s and (s .. " (" .. w.sub .. ")")) or w.sub end
  return s
end

-- ------------------------------------------------------------------ rank state for display
-- The combined look of a rank: what your pet has wins over what you know.
-- Returns the look of a rank: key, pet state, detail, and a second key when two things are true at once (your pet has
-- this rank but you haven't learned it: the box is striped with your own state).
local function hunterKey(r, hs)
  if ns.CanObtain(r) then return "obtainable" end
  return hs == "missing" and "missing" or "unknown"
end

local function rankStyle(r)
  local ps, detail = ns.RankPetState(r)
  if ps == "has" then
    local hs = ns.HunterRankState(r)
    if hs ~= "known" then return "has", ps, detail, hunterKey(r, hs) end
    return "has", ps, detail
  end
  if ps == "below" then return "below", ps, detail end
  local hs = ns.HunterRankState(r)
  if hs == "known" then
    if ps == "trainable" then return "trainable", ps, detail end
    return "known", ps, detail
  end
  -- not known yet, but within your reach at your level: blue
  return hunterKey(r, hs), ps, detail
end
UI.RankStyle = rankStyle

local PET_TEXT = {
  has = "|cff4dff6aHas it|r", below = "|cff7fbf86Has higher|r", family = "|cffff5050Family can't|r",
  famunknown = "|cffaaaaaa?|r", unlearned = "|cff777777—|r", nopet = "|cff777777—|r",
}
local function petCell(r)
  local ps, d = ns.RankPetState(r)
  if ps == "trainable" then return "|cff9cff7aTrainable" .. (d and (" · " .. d .. " TP") or "") .. "|r" end
  if ps == "level" then return "|cffffa040Pet Lv " .. tostring(d) .. "|r" end
  if ps == "tp" then return "|cffffa040" .. (d and (d .. " TP") or "TP") .. "|r" end
  return PET_TEXT[ps] or ""
end

function UI.RankTooltip(r)
  GameTooltip:SetSpellByID(r.pet)
  GameTooltip:AddLine(" ")
  local hs = ns.HunterRankState(r)
  local e = ns.LearnEntry(r)
  if hs == "known" then
    local k = ns.char.known[r.a.key][r.r]
    if e then
      GameTooltip:AddLine("You learned it " .. fmtDate(e.t), 1, .82, 0)
      GameTooltip:AddLine("From: " .. (ns.SourceText(e) or "?"), 1, 1, 1, true)
      if e.pet and e.pet.name and e.src == "pet" then
        GameTooltip:AddLine("Your pet then: " .. e.pet.name .. (e.pet.level and (", Lv " .. e.pet.level) or ""), .8, .8, .8)
      end
      local w = whereText(e.where)
      if w and e.src == "pet" then GameTooltip:AddLine("Learned in: " .. w, .8, .8, .8) end
    else
      GameTooltip:AddLine("You know this rank", 1, .82, 0)
      if k and k.src == "training" then
        GameTooltip:AddLine("Read from Beast Training (learned before Pet Training+ was logging).", .7, .7, .7, true)
      end
    end
  elseif hs == "missing" then
    GameTooltip:AddLine("You have not learned this rank.", 1, .4, .4)
  else
    GameTooltip:AddLine("Not confirmed yet: open Beast Training with a pet that can learn it.", .7, .7, .7, true)
  end
  if hs ~= "known" and ns.pet and ns.pet.ranks[r.a.key] == r.r then
    GameTooltip:AddLine("Your pet has this rank but you haven't learned it: fight alongside it and you'll learn it.", .6, 1, .7, true)
  elseif hs ~= "known" and ns.CanObtain(r) then
    local lvl = ns.RankLevel(r)
    if r.a.kind == "general" then
      GameTooltip:AddLine(("You could get it now: a pet trainer teaches it (pet level %d)."):format(lvl), .6, .8, 1, true)
    else
      GameTooltip:AddLine(("You could get it now: tame a beast of level %d or higher that knows it, and fight alongside it."):format(lvl), .6, .8, 1, true)
    end
  end
  local lvl, tp = ns.RankLevel(r), ns.RankTP(r)
  if lvl or tp then
    GameTooltip:AddLine(("Pet level %s · %s TP"):format(lvl or "?", tp or "?"), .8, .8, .8)
  end
  local ps = petCell(r)
  if ns.pet and ps ~= "" then GameTooltip:AddLine((ns.pet.name or "Pet") .. ": " .. ps, 1, 1, 1) end
  local P = ns.Plan
  if P and (P.IsPlanned(r) or P.NextBuyCached() == r) then
    if P.NextBuyCached() == r then
      GameTooltip:AddLine("In " .. (ns.pet and ns.pet.name or "your pet") .. "'s build plan: the next rank to buy.", .55, 1, 1, true)
    else
      GameTooltip:AddLine("In " .. (ns.pet and ns.pet.name or "your pet") .. "'s build plan.", .4, .8, 1, true)
    end
  end
  bestiaryHint(r and r.a)
end

-- ------------------------------------------------------------------ rank pills
local STRIPES = 4
local function makePill(parent)
  local p = CreateFrame("Button", nil, parent, "BackdropTemplate")
  p:SetSize(17, 17)
  -- diagonal stripes for a second state, clipped to the box; the number sits above them
  if p.SetClipsChildren then p:SetClipsChildren(true) end
  p.stripes = CreateFrame("Frame", nil, p)
  p.stripes:SetPoint("TOPLEFT", 1, -1)
  p.stripes:SetPoint("BOTTOMRIGHT", -1, 1)
  p.stripes.bands = {}
  for k = 1, STRIPES do
    local t = p.stripes:CreateTexture(nil, "ARTWORK")
    t:SetSize(3, 30)
    t:SetPoint("CENTER", p.stripes, "CENTER", (k - (STRIPES + 1) / 2) * 7, 0)
    if t.SetRotation then t:SetRotation(math.pi / 4) end
    p.stripes.bands[k] = t
  end
  p.stripes:Hide()
  -- build plan: a bright white ring on the rank planned for this pet, cyan on the next one to buy. It sits on the box's
  -- own edge: the box clips its children, so a ring outside it was invisible (v1.9.0-1.9.2).
  p.ring = CreateFrame("Frame", nil, p, "BackdropTemplate")
  p.ring:SetAllPoints()
  p.ring:SetFrameLevel(p:GetFrameLevel() + 2)
  p.ring:Hide()
  p.top = CreateFrame("Frame", nil, p)
  p.top:SetAllPoints()
  p.top:SetFrameLevel(p:GetFrameLevel() + 3)
  p.text = fs(p.top, "GameFontHighlightSmall", "CENTER")
  p.text:SetPoint("CENTER", 0, 0)
  p:SetScript("OnEnter", function(self)
    if not self.r then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    UI.RankTooltip(self.r)
    GameTooltip:Show()
  end)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  p:SetScript("OnClick", function(self, button)
    if not self.r or rightClick(self.r.a, button, self.r) then return end
    UI.Select(self.r.a, self.r)
  end)
  return p
end

local function stylePill(p, r)
  p.r = r
  local key, _, _, second = rankStyle(r)
  local s = STYLE[key]
  backdrop(p, s[1], s[2], key == "trainable" and 2 or 1)
  p.key, p.second = key, second
  if second then
    local c = STYLE[second][2] -- the second state's bright colour
    for _, t in ipairs(p.stripes.bands) do t:SetColorTexture(c[1], c[2], c[3], .9) end
    p.stripes:Show()
    p.text:SetTextColor(1, 1, 1)
  else
    p.stripes:Hide()
    p.text:SetTextColor(s[3][1], s[3][2], s[3][3])
  end
  p.text:SetText(r.r)
  local P = ns.Plan
  local nextBuy = P and P.NextBuyCached() == r
  if P and (nextBuy or P.IsPlanned(r)) then
    backdrop(p.ring, { 0, 0, 0, 0 }, nextBuy and { .30, .95, 1, 1 } or { 1, 1, 1, 1 }, 2)
    p.ring:Show()
    p.planned = nextBuy and "next" or "planned"
  else
    p.ring:Hide()
    p.planned = nil
  end
end
-- shared with the build planner tray (PlanUI.lua)
UI.H = { tex = tex, fs = fs, backdrop = backdrop, textButton = textButton, makePill = makePill, stylePill = stylePill,
  tooltipFor = tooltipFor, rightClick = rightClick, STYLE = STYLE }

-- ------------------------------------------------------------------ list of abilities
local listRows = {}
local listItems = {}

local function abilityMatches(a)
  if state.search ~= "" then
    local n = ns.AbilityName(a):lower()
    if not n:find(state.search, 1, true) and not a.key:lower():find(state.search, 1, true) then return false end
  end
  if UI.PetOnlyActive() and ns.FamilyCanLearn(ns.pet.fam, a) == false then return false end
  return true
end

-- The "only what my pet can learn" toggle hides skills only while a pet is out.
function UI.PetOnlyActive()
  return ns.db.opts.petOnly and ns.pet ~= nil and ns.pet.fam ~= nil
end

-- How many skills the current pet's family can't learn (what the toggle hides).
local function hiddenByPet()
  if not (ns.pet and ns.pet.fam) then return 0 end
  local n = 0
  for _, a in ipairs(ns.Abilities) do
    if ns.FamilyCanLearn(ns.pet.fam, a) == false then n = n + 1 end
  end
  return n
end

local function sortKey(a)
  local can = ns.pet and ns.FamilyCanLearn(ns.pet.fam, a)
  return (can == false and 1 or 0), ns.AbilityName(a)
end

local function buildList()
  wipe(listItems)
  local sections = {
    { kind = "tame", title = "Learned from beasts" },
    { kind = "general", title = "Taught by pet trainers" },
  }
  for _, sec in ipairs(sections) do
    local items = {}
    for _, a in ipairs(ns.Abilities) do
      if a.kind == sec.kind and abilityMatches(a) then items[#items + 1] = a end
    end
    table.sort(items, function(x, y)
      local x1, x2 = sortKey(x)
      local y1, y2 = sortKey(y)
      if x1 ~= y1 then return x1 < y1 end
      return x2 < y2
    end)
    if #items > 0 then
      listItems[#listItems + 1] = { header = sec.title, n = #items }
      for _, a in ipairs(items) do listItems[#listItems + 1] = { a = a } end
    end
  end
end

local function makeListRow(parent, i)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(LIST_W - 14, ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  row.sel = tex(row, "BACKGROUND", 1, .82, 0, .14)
  row.sel:SetAllPoints()
  row.sel:Hide()
  local hl = tex(row, "HIGHLIGHT", 1, 1, 1, .06)
  hl:SetAllPoints()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetPoint("LEFT", 4, 0)
  row.icon:SetTexCoord(.07, .93, .07, .93)
  row.name = fs(row, "GameFontNormal")
  row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 7, 0)
  row.name:SetWidth(150)
  row.sub = fs(row, "GameFontDisableSmall")
  row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 7, 0)
  row.sub:SetWidth(150)
  row.header = fs(row, "GameFontNormalSmall")
  row.header:SetPoint("BOTTOMLEFT", 4, 5)
  row.line = tex(row, "ARTWORK", .6, .48, .2, .5)
  row.line:SetHeight(1)
  row.line:SetPoint("BOTTOMLEFT", 2, 2)
  row.line:SetPoint("BOTTOMRIGHT", -2, 2)
  row.pills = {}
  for k = 1, 10 do
    local p = makePill(row)
    p:SetPoint("RIGHT", row, "RIGHT", -2 - (10 - k) * 18, 0)
    row.pills[k] = p
  end
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if not self.a or rightClick(self.a, button) then return end
    UI.Select(self.a)
  end)
  row:SetScript("OnEnter", function(self)
    if not canFind(self.a) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.AbilityName(self.a))
    GameTooltip:AddLine("Click: details · Right-click: show in " .. ns.Lookup.Name(), .45, .75, 1)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:EnableMouseWheel(true)
  row:SetScript("OnMouseWheel", function(_, d) UI.Scroll(-d) end)
  return row
end

local function petSubText(a)
  local p = ns.pet
  local n, total = ns.KnownCount(a), a.maxRank
  local known = ("%d/%d known"):format(n, total)
  if not p then return known end
  local cur = p.ranks[a.key]
  if cur then return known .. " · |cff4dff6apet: Rank " .. cur .. "|r" end
  local can = ns.FamilyCanLearn(p.fam, a)
  if can == false then return known .. " · |cffff6060not for " .. ns.FamName(p.fam) .. "|r" end
  if can == nil then return known .. " · |cffaaaaaa? for " .. ns.FamName(p.fam) .. "|r" end
  return known
end

function UI.RefreshList()
  if not f then return end
  buildList()
  local maxOff = math.max(#listItems - #listRows, 0)
  if state.offset > maxOff then state.offset = maxOff end
  for i, row in ipairs(listRows) do
    local item = listItems[i + state.offset]
    row.a = nil
    if not item then
      row:Hide()
    else
      row:Show()
      local isHeader = item.header ~= nil
      row.header:SetShown(isHeader)
      row.line:SetShown(isHeader)
      row.icon:SetShown(not isHeader)
      row.name:SetShown(not isHeader)
      row.sub:SetShown(not isHeader)
      row:EnableMouse(not isHeader)
      if isHeader then
        row.header:SetText(item.header .. "  |cff8a7a5a(" .. item.n .. ")|r")
        row.sel:Hide()
        for _, p in ipairs(row.pills) do p:Hide() end
      else
        local a = item.a
        row.a = a
        row.icon:SetTexture(ns.AbilityIcon(a))
        row.name:SetText(ns.AbilityName(a))
        local anyKnown = ns.KnownCount(a) > 0
        local can = ns.pet and ns.FamilyCanLearn(ns.pet.fam, a)
        if can == false then
          row.name:SetTextColor(.6, .5, .4)
          row.icon:SetDesaturated(true)
        elseif anyKnown then
          row.name:SetTextColor(1, .82, 0)
          row.icon:SetDesaturated(false)
        else
          row.name:SetTextColor(.75, .75, .75)
          row.icon:SetDesaturated(false)
        end
        row.sub:SetText(petSubText(a))
        row.sel:SetShown(state.ability == a)
        -- right-aligned pills: the last rank sits at the right edge
        local n = #a.ranks
        for k = 1, 10 do
          local p = row.pills[k]
          local r = a.ranks[k - (10 - n)]
          if r and k > 10 - n then
            stylePill(p, r)
            p:Show()
          else
            p:Hide()
          end
        end
      end
    end
  end
  -- scroll thumb
  local bar = f.skills.scroll
  if #listItems > #listRows then
    bar:Show()
    local h = bar:GetHeight()
    local th = math.max(h * #listRows / #listItems, 20)
    bar.thumb:SetHeight(th)
    bar.thumb:SetPoint("TOP", bar, "TOP", 0, -(h - th) * (state.offset / math.max(maxOff, 1)))
  else
    bar:Hide()
  end
end

-- The skills the list shows now (for tests and debugging).
function UI.ListedAbilities()
  buildList()
  local out = {}
  for _, it in ipairs(listItems) do if it.a then out[it.a.key] = true end end
  return out
end

function UI.RefreshToggle()
  local tg = f and f.skills and f.skills.toggle
  if not tg then return end
  local p = ns.pet
  if not (p and p.fam) then
    backdrop(tg, { .10, .10, .10, 1 }, { .30, .30, .30, 1 }, 2)
    tg.icon:SetTexture("Interface\\Icons\\Ability_Hunter_BeastCall")
    tg.icon:SetDesaturated(true)
    tg.title:SetText("|cffaaaaaaNo pet summoned: showing every skill|r")
    tg.sub:SetText("|cff888888Summon a pet to hide what it can't learn|r")
    return
  end
  tg.icon:SetDesaturated(false)
  if SetPortraitTexture then pcall(SetPortraitTexture, tg.icon, "pet") end
  local who = (p.name or "your pet") .. " (" .. ns.FamName(p.fam) .. ")"
  local n = hiddenByPet()
  if ns.db.opts.petOnly then
    backdrop(tg, { .10, .28, .10, 1 }, { .35, .95, .40, 1 }, 2)
    tg.title:SetText("|cff9cff7aShowing only what " .. who .. " can learn|r")
    tg.sub:SetText(n .. " skill" .. (n == 1 and "" or "s") .. " hidden · click to show all skills")
  else
    backdrop(tg, { .30, .21, .05, 1 }, { 1, .75, .25, 1 }, 2)
    tg.title:SetText("|cffffd100Showing all skills|r")
    tg.sub:SetText("Click to hide the " .. n .. " that " .. who .. " can't learn")
  end
end

function UI.Scroll(delta)
  if state.tab == "log" then
    state.logOffset = math.max(state.logOffset + delta * 2, 0)
    UI.RefreshLog()
  else
    state.offset = math.max(state.offset + delta * 2, 0)
    UI.RefreshList()
  end
end

-- ------------------------------------------------------------------ detail of one ability
local rankRows = {}

local function bestTrainable(a)
  local best
  for _, r in ipairs(a.ranks) do
    if ns.RankPetState(r) == "trainable" and ns.IsKnown(r) then best = r end
  end
  return best
end

-- After training rank r: the next rank of that skill your pet can train now, else simply the next rank (its row then
-- shows what it still needs), else stay on r.
function UI.AdvanceAfterTrain(r)
  -- with a build plan: on to the next rank the plan buys (this skill first)
  local P = ns.Plan
  local nb = P and P.HasPlan() and P.NextBuy(r.a)
  if nb then
    state.ability, state.rank = nb.a, nb
    if T.beast then T.SetTarget(nb) end
    UI.Refresh()
    return
  end
  local a = r.a
  local nextR
  for k = r.r + 1, a.maxRank do
    local rk = a.rankBy[k]
    if rk and ns.RankPetState(rk) == "trainable" then nextR = rk; break end
  end
  nextR = nextR or a.rankBy[r.r + 1] or r
  state.ability = a
  state.rank = nextR
  if T.beast then T.SetTarget(nextR) end
  UI.Refresh()
end

function UI.Select(a, r)
  state.ability = a
  state.rank = r or bestTrainable(a)
  if T.beast then T.SetTarget(state.rank) end
  UI.Refresh()
end

local function makeRankRow(parent, i)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(LIST_W + 4, RANK_ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * RANK_ROW_H)
  row.sel = tex(row, "BACKGROUND", 1, .82, 0, .16)
  row.sel:SetAllPoints()
  row.sel:Hide()
  row.zebra = tex(row, "BACKGROUND", 1, 1, 1, (i % 2 == 0) and .03 or 0)
  row.zebra:SetAllPoints()
  local hl = tex(row, "HIGHLIGHT", 1, 1, 1, .07)
  hl:SetAllPoints()
  row.rank = fs(row, "GameFontHighlightSmall")
  row.rank:SetPoint("LEFT", 6, 0)
  row.rank:SetWidth(44)
  row.lvl = fs(row, "GameFontHighlightSmall", "CENTER")
  row.lvl:SetPoint("LEFT", 50, 0)
  row.lvl:SetWidth(36)
  row.tp = fs(row, "GameFontHighlightSmall", "CENTER")
  row.tp:SetPoint("LEFT", 86, 0)
  row.tp:SetWidth(30)
  row.you = row:CreateTexture(nil, "ARTWORK")
  row.you:SetSize(14, 14)
  row.you:SetPoint("LEFT", 128, 0)
  row.pet = fs(row, "GameFontHighlightSmall")
  row.pet:SetPoint("LEFT", 152, 0)
  row.pet:SetWidth(92)
  row.from = fs(row, "GameFontHighlightSmall")
  row.from:SetPoint("LEFT", 246, 0)
  row.from:SetPoint("RIGHT", -4, 0)
  row:SetScript("OnEnter", function(self)
    if not self.r then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    UI.RankTooltip(self.r)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if not self.r or rightClick(self.r.a, button, self.r) then return end
    UI.Select(self.r.a, self.r)
  end)
  return row
end

local function familiesText(a)
  if a.kind == "general" then return "All pet families" end
  local names, seen = {}, {}
  for _, id in ipairs(a.fam) do seen[id] = true; names[#names + 1] = ns.FamName(id) end
  for fam, list in pairs(ns.db.famCan) do
    if list[a.key] and not seen[fam] then seen[fam] = true; names[#names + 1] = ns.FamName(fam) end
  end
  if #names == 0 then return "|cffaaaaaaNot known yet: it fills in as you see pets with it|r" end
  table.sort(names)
  return table.concat(names, ", ")
end

function UI.RefreshDetail()
  if not f then return end
  local d = f.skills.detail
  local a = state.ability
  if not a then
    d.empty:Show()
    d.body:Hide()
    return
  end
  d.empty:Hide()
  d.body:Show()
  d.icon:SetTexture(ns.AbilityIcon(a))
  d.name:SetText(ns.AbilityName(a))
  -- nothing to find in, or the chosen one hasn't this skill: no Find (v1.9.19, v1.9.20)
  d.bestiary:SetShown(canFind(a) or false)
  d.gear:Show() -- always: with nothing loaded it lists what Pet Training+ can work with
  if d.srcMenu:IsShown() then d.srcMenu:Update() end
  d.kind:SetText(a.kind == "general" and "Taught by pet trainers in the cities"
    or "Learned from beasts: tame one that knows it and fight alongside it")
  d.fams:SetText("|cffffd100Families:|r " .. familiesText(a))
  local p = ns.pet
  if p then
    local can = ns.FamilyCanLearn(p.fam, a)
    local cur = p.ranks[a.key]
    local who = (p.name or "Your pet") .. " (" .. ns.FamName(p.fam) .. ")"
    if cur then
      d.usable:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t " .. who .. " has Rank " .. cur)
    elseif can == true then
      d.usable:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t " .. who .. " can learn this")
    elseif can == false then
      d.usable:SetText("|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t " .. who .. " can't learn this")
    else
      d.usable:SetText("|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t Not known yet whether a " .. ns.FamName(p.fam) .. " can learn this")
    end
  else
    d.usable:SetText("|cffaaaaaaNo pet summoned|r")
  end
  local descR = state.rank or a.ranks[#a.ranks]
  local desc = C_Spell and ns.try(C_Spell.GetSpellDescription, descR.pet)
  if (not desc or desc == "") and C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, descR.pet) end
  d.desc:SetText(desc or "")
  for i, row in ipairs(rankRows) do
    local r = a.ranks[i]
    row.r = r
    if not r then
      row:Hide()
    else
      row:Show()
      row.sel:SetShown(state.rank == r)
      row.rank:SetText("Rank " .. r.r)
      local hs = ns.HunterRankState(r)
      if hs == "known" then
        row.rank:SetTextColor(1, .82, 0)
      elseif ns.CanObtain(r) then
        row.rank:SetTextColor(.6, .8, 1)
      else
        row.rank:SetTextColor(.6, .6, .6)
      end
      local lvl, tp = ns.RankLevel(r), ns.RankTP(r)
      row.lvl:SetText(lvl or "|cff666666?|r")
      row.tp:SetText(tp or "|cff666666?|r")
      row.you:SetTexture(hs == "known" and READY or hs == "missing" and NOTREADY or WAITING)
      row.you:SetAlpha(hs == "unverified" and .5 or 1)
      row.pet:SetText(petCell(r))
      local e = ns.LearnEntry(r)
      local k = ns.char.known[a.key] and ns.char.known[a.key][r.r]
      if e then
        local o = e.origin
        local s
        if e.src == "trainer" then s = "Pet trainer"
        elseif o and o.name then s = o.name .. (o.level and (" (" .. o.level .. ")") or "")
        else s = "pet " .. ((e.pet and e.pet.name) or "?") end
        row.from:SetText("|cffe6d2a0" .. s .. "|r")
      elseif k then
        row.from:SetText("|cff888888before logging|r")
      else
        row.from:SetText("")
      end
    end
  end
end

-- ------------------------------------------------------------------ log
local logRows = {}
local logItems = {}

local function makeLogRow(parent, i)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(BASE_W - 40, LOG_ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * LOG_ROW_H)
  row.zebra = tex(row, "BACKGROUND", 1, 1, 1, (i % 2 == 0) and .035 or 0)
  row.zebra:SetAllPoints()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 6, 0)
  row.icon:SetTexCoord(.07, .93, .07, .93)
  row.title = fs(row, "GameFontNormal")
  row.title:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1)
  row.title:SetWidth(520)
  row.sub = fs(row, "GameFontHighlightSmall")
  row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, -1)
  row.sub:SetWidth(600)
  row.sub:SetTextColor(.78, .74, .66)
  row.when = fs(row, "GameFontDisableSmall", "RIGHT")
  row.when:SetPoint("TOPRIGHT", -8, -5)
  row:EnableMouse(true)
  row:SetScript("OnMouseWheel", function(_, d) UI.Scroll(-d) end)
  row:SetScript("OnMouseUp", function(self, button)
    local e = self.e
    if e and e.kind == "learn" and e.key and ns.byKey[e.key] then
      local a = ns.byKey[e.key]
      rightClick(a, button, e.r and a.rankBy[e.r])
    end
  end)
  tooltipFor(row, function(self)
    local e = self.e
    if not e then return end
    if e.kind == "learn" and e.key and ns.byKey[e.key] then
      local a = ns.byKey[e.key]
      local r = e.r and a.rankBy[e.r]
      if r then GameTooltip:SetSpellByID(r.pet) else GameTooltip:SetText(ns.AbilityName(a)) end
    else
      GameTooltip:SetText("Tame")
    end
    local o = e.origin
    if o then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("Creature: " .. (o.name or "?") .. (o.level and (" (Lv " .. o.level .. ")") or ""), 1, 1, 1)
      if o.fam then GameTooltip:AddLine("Family: " .. ns.FamName(o.fam), .8, .8, .8) end
      local w = whereText(o.where)
      if w then
        local xy = (o.where.x and o.where.y) and (("  %.1f, %.1f"):format(o.where.x, o.where.y)) or ""
        GameTooltip:AddLine("Tamed in: " .. w .. xy, .8, .8, .8)
      end
      if o.t then GameTooltip:AddLine("Tamed on: " .. fmtDate(o.t), .8, .8, .8) end
      if o.npc then GameTooltip:AddLine("NPC ID: " .. o.npc, .6, .6, .6) end
      if o.manual then GameTooltip:AddLine("Origin set by hand (/ptp origin)", .6, .6, .6) end
    end
    if e.kind == "learn" then
      local w = whereText(e.where)
      if w then GameTooltip:AddLine("Learned in: " .. w, .8, .8, .8) end
      if e.raw and e.raw ~= "event" then GameTooltip:AddLine(e.raw, .5, .5, .5, true) end
      bestiaryHint(ns.byKey[e.key])
    end
  end)
  return row
end

function UI.RefreshLog()
  if not f then return end
  wipe(logItems)
  local show = ns.db.opts.showTames
  local log = ns.char.log
  for i = #log, 1, -1 do
    local e = log[i]
    if e.kind == "learn" or (e.kind == "tame" and show) then logItems[#logItems + 1] = e end
  end
  local lp = f.log
  local maxOff = math.max(#logItems - #logRows, 0)
  if state.logOffset > maxOff then state.logOffset = maxOff end
  lp.empty:SetShown(#logItems == 0)
  local learned = 0
  for _, e in ipairs(log) do if e.kind == "learn" then learned = learned + 1 end end
  lp.count:SetText(learned .. " ranks learned since Pet Training+ was installed")
  for i, row in ipairs(logRows) do
    local e = logItems[i + state.logOffset]
    row.e = e
    if not e then
      row:Hide()
    else
      row:Show()
      row.when:SetText(fmtDate(e.t))
      if e.kind == "learn" then
        local a = e.key and ns.byKey[e.key]
        row.icon:SetTexture(a and ns.AbilityIcon(a) or 134400)
        row.icon:SetDesaturated(false)
        local nm = (a and ns.AbilityName(a) or tostring(e.key)) .. (e.r and (" (Rank " .. e.r .. ")") or " (rank unknown)")
        if e.src == "trainer" then
          row.title:SetText("Learned " .. nm .. " |cffaaaaaaat the pet trainer|r")
          row.sub:SetText((e.trainer or "Pet trainer") .. (whereText(e.where) and (" · " .. whereText(e.where)) or ""))
        else
          local o = e.origin
          local from = (o and o.name) and (o.name .. (o.level and (" (Lv " .. o.level .. ")") or "")) or nil
          row.title:SetText("Learned " .. nm .. (from and (" |cffaaaaaafrom|r |cffffffff" .. from .. "|r") or ""))
          local bits = {}
          if o and o.where and whereText(o.where) then bits[#bits + 1] = "tamed in " .. whereText(o.where) end
          if e.pet and e.pet.name then
            bits[#bits + 1] = "via your pet " .. e.pet.name .. (e.pet.level and (" (Lv " .. e.pet.level .. ")") or "")
          end
          if not from then bits[#bits + 1] = "|cff999999origin unknown: tamed before Pet Training+ (/ptp origin)|r" end
          row.sub:SetText(table.concat(bits, " · "))
        end
      else
        local o = e.origin or {}
        row.icon:SetTexture("Interface\\Icons\\Ability_Hunter_BeastTaming")
        row.icon:SetDesaturated(true)
        row.title:SetText("|cffbbbbbbTamed|r " .. (o.name or "?") .. (o.level and (" (Lv " .. o.level .. ")") or ""))
        local teach = {}
        for key, rk in pairs(o.teaches or {}) do
          local a = ns.byKey[key]
          if a and key ~= "Growl" then teach[#teach + 1] = ns.AbilityName(a) .. " " .. rk end
        end
        table.sort(teach)
        local bits = {}
        if whereText(o.where) then bits[#bits + 1] = whereText(o.where) end
        bits[#bits + 1] = #teach > 0 and ("knows " .. table.concat(teach, ", ")) or "no abilities to learn"
        row.sub:SetText(table.concat(bits, " · "))
      end
    end
  end
end

-- ------------------------------------------------------------------ pet bar and footer
-- Loyalty bar (v1.8.0). UI.SetLoyalty keeps a snapshot of L.Status() and the time it was taken; UI.DrawLoyaltyBar
-- (every 0.25 s while shown) moves the fill and the countdown on from it, so they run smoothly between the 5-second
-- samples and through fights.
UI.IMMINENT_SEC = 5
UI.LOYALTY_COLORS = {
  gaining = { .20, .52, .22 },
  imminent = { 1, .78, .10 },
  paused = { .38, .38, .38 },
  losing = { .62, .14, .12 },
  unknown = { .20, .30, .22 },
}
local loySnap

function UI.SetLoyalty(st)
  if st and st.level then
    loySnap = { st = st, t = GetTime() }
  else
    loySnap = nil
  end
  UI.DrawLoyaltyBar()
end

-- What the bar shows now: state key, fill (0-1), text. nil means no bar.
function UI.LoyaltyBarState()
  local s = loySnap
  local LY = ns.Loyalty
  if not s or not LY then return nil end
  local st = s.st
  if not st.level or st.level >= LY.MAX then return nil end -- Best Friend: nothing left to show
  local nextName = LY.NAMES[st.level + 1] or "the next level"
  local prog, eta = st.progress, st.etaSec
  local rate = st.rate or 0
  if rate < 0 then
    return "losing", prog or 0, "Losing loyalty: your pet is unhappy"
  end
  if st.resting and rate > 0 then
    return "paused", prog or 0, "Paused while resting (city or inn)"
  end
  if rate <= 0 then return "paused", prog or 0, "Not gaining loyalty" end
  if not prog or not eta then
    return "unknown", 0, "Gaining loyalty · estimate from the next level on"
  end
  local el = GetTime() - s.t
  eta = math.max(0, eta - el)
  if prog < 1 and st.etaSec > 0 then prog = prog + (1 - prog) * math.min(1, el / st.etaSec) end
  if eta <= UI.IMMINENT_SEC then return "imminent", 1, "Loyalty Increase Imminent!" end
  return "gaining", math.min(prog, 1), ("~%s to %s"):format(LY.FormatDuration(math.floor(eta + 0.5)), nextName)
end

function UI.DrawLoyaltyBar()
  local b = f and f.petbar
  local lb = b and b.loy
  if not lb then return end
  local key, prog, text = UI.LoyaltyBarState()
  if not key then lb:Hide(); return end
  lb:Show()
  lb.state = key
  lb.progress = prog
  local c = UI.LOYALTY_COLORS[key]
  lb.fill:SetColorTexture(c[1], c[2], c[3], 1)
  local w = (lb:GetWidth() or 0) - 2
  lb.fill:SetWidth(math.max(1, w * prog))
  lb.fill:SetShown(prog > 0)
  lb.text:SetText(text)
  if key == "imminent" then lb.text:SetTextColor(.12, .08, 0) else lb.text:SetTextColor(1, 1, 1) end
end

function UI.RefreshPet()
  if not f then return end
  local b = f.petbar
  local p = ns.pet
  if p then
    if SetPortraitTexture then pcall(SetPortraitTexture, b.portrait, "pet") end
    b.portrait:Show()
    b.name:SetText(p.name or "?")
    local info = ("Level %s %s"):format(p.level or "?", ns.FamName(p.fam))
    local ly = ns.Loyalty and ns.Loyalty.Status()
    if ly and ly.level then
      local LN = ns.Loyalty.NAMES
      info = info .. ("  ·  |cffffd100%s|r %d/%d"):format(LN[ly.level] or tostring(ly.name), ly.level, ns.Loyalty.MAX)
    end
    b.info:SetText(info)
    -- in combat the game hides loyalty: keep the bar running from what was last read
    if ly or not ns.InCombat() then UI.SetLoyalty(ly) end
    if p.tpFree then
      local c = p.tpFree < 0 and "|cffff5050" or "|cff9cff7a"
      b.tp:SetText(c .. p.tpFree .. "|r |cffaaaaaaTP free|r")
      b.tpsub:SetText(("%d total · %d spent"):format(p.tpTotal or 0, p.tpSpent or 0))
    else
      b.tp:SetText("")
      b.tpsub:SetText("")
    end
    local o = p.rec and p.rec.origin
    b.origin:SetText(o and ("Tamed from " .. (o.name or "?") .. (o.level and (" (Lv " .. o.level .. ")") or "") ..
      (whereText(o.where) and (" in " .. whereText(o.where)) or "")) or "|cff888888Origin unknown (tamed before Pet Training+) — target the same kind of beast and type /ptp origin|r")
  else
    b.portrait:Hide()
    UI.SetLoyalty(nil)
    b.name:SetText("|cffaaaaaaNo pet summoned|r")
    b.info:SetText("Showing what you know. Summon a pet to see what it has and can learn.")
    b.tp:SetText("")
    b.tpsub:SetText("")
    b.origin:SetText("")
  end
  -- mode line
  if T.beast then
    f.mode:SetText("|cff9cff7aBeast Training|r")
  else
    f.mode:SetText("")
  end
  f.blizz:SetShown(T.beast)
  f.blizz.label:SetText(({ framed = "Layout: Framed", side = "Layout: Side by side", free = "Layout: Free" })[T.Layout()])
end

function UI.OnTrainState()
  if not f then return end
  local s = T.state
  local txt = ""
  if T.beast then
    if s == "none" then
      txt = "Pick a rank marked |cff9cff7aTrainable|r to train it."
      local r = state.rank
      if r then
        local nm = ns.AbilityName(r.a) .. " " .. r.r
        local ps, d = ns.RankPetState(r)
        local why = ({
          has = "your pet already has it", below = "your pet has a higher rank",
          family = "this family can't learn it", unlearned = "you haven't learned this rank yet",
          famunknown = "not known yet whether this family can learn it",
          level = "needs pet level " .. tostring(d), tp = "needs " .. tostring(d) .. " training points",
        })[ps]
        if why then txt = nm .. ": " .. why .. "." end
      end
    elseif s == "select" then
      txt = "Press once to select, then again to train."
    elseif s == "train" then
      local r = T.target and T.target.r
      local c = r and ns.UpgradeCost(r)
      txt = "|cff9cff7aSelected.|r Press again to train" .. (c and (" for " .. c .. " TP") or "") .. "."
    elseif s == "finding" then
      txt = "Looking for the rank in Beast Training…"
    elseif s == "scroll" then
      local nm = T.target and (ns.AbilityName(T.target.r.a) .. " " .. T.target.r.r) or "the rank"
      txt = ("|cff9cff7a%s is %s in Beast Training's list (left).|r Scroll it with the mouse wheel until it lights up, or click it there."):format(
        nm, T.scrollDir == "up" and "further up" or "further down")
    elseif s == "blocked" then
      txt = "Beast Training won't train this rank now."
    end
    if T.warning then txt = "|cffffa040" .. T.warning .. "|r" end
  else
    local unread = true
    for _ in pairs(ns.char.scanned) do unread = false; break end
    txt = unread and "Open Beast Training once with each pet family so Pet Training+ can read every rank you know."
      or "Open Beast Training to train. Pet Training+ takes its place."
  end
  f.footerText:SetText(txt)
end

-- ------------------------------------------------------------------ build the window
-- Framed Beast Training: one border drawn behind Blizzard's window and ours (LOW layer, below both).
local back
local function getBack()
  if back then return back end
  back = CreateFrame("Frame", "PetTrainingPlusFrameBack", UIParent, "BackdropTemplate")
  back:SetFrameStrata("LOW")
  if back.SetBackdrop then
    back:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
      insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    back:SetBackdropColor(.04, .035, .03, .96)
    back:SetBackdropBorderColor(.85, .68, .32, 1)
  end
  back:EnableMouse(true) -- clicks between the two windows don't fall through to the world
  back:Hide()
  return back
end

function UI.SetFramed(on)
  local tf = _G.ClassTrainerFrame
  if on and f and tf then
    local b = getBack()
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", tf, "TOPLEFT", -10, 10)
    local right = (UI.tray and UI.tray:IsShown()) and UI.tray or f -- the build plan tray, when open, is inside it
    b:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 8, -8)
    -- (Blizzard's window can be taller than ours: reach its bottom too)
    local tb, fb = ns.clean(tf:GetBottom()), ns.clean(f:GetBottom())
    local te, fe = ns.clean(tf:GetEffectiveScale()) or 1, ns.clean(f:GetEffectiveScale()) or 1
    if tb and fb and tb * te < fb * fe then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", tf, "TOPLEFT", -10, 10)
      b:SetPoint("BOTTOM", tf, "BOTTOM", 0, -10)
      b:SetPoint("RIGHT", right, "RIGHT", 8, 0)
    end
    b:Show()
  elseif back then
    back:Hide()
  end
end

local function buildSkills(parent)
  local s = CreateFrame("Frame", nil, parent)
  s:SetPoint("TOPLEFT", 10, -118)
  s:SetPoint("BOTTOMRIGHT", -10, 44)
  f.skills = s

  -- left: search + list (v1.9.4: the "All ranks / Known only" filter is gone; the rank colours and the build planner
  -- show what you know)
  local search = CreateFrame("EditBox", nil, s, "InputBoxTemplate")
  search:SetSize(LIST_W - 16, 20)
  search:SetPoint("TOPLEFT", 6, 0)
  search:SetAutoFocus(false)
  search.hint = fs(search, "GameFontDisableSmall")
  search.hint:SetPoint("LEFT", 2, 0)
  search.hint:SetText("Search")
  search:SetScript("OnTextChanged", function(self)
    state.search = (self:GetText() or ""):lower()
    self.hint:SetShown(state.search == "")
    state.offset = 0
    UI.RefreshList()
  end)
  search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)


  -- the big pet toggle: fixed above the list, it never scrolls
  local tg = CreateFrame("Button", nil, s, "BackdropTemplate")
  tg:SetPoint("TOPLEFT", 0, -26)
  tg:SetSize(LIST_W, TOGGLE_H)
  tg.icon = tg:CreateTexture(nil, "ARTWORK")
  tg.icon:SetSize(22, 22)
  tg.icon:SetPoint("LEFT", 8, 0)
  tg.title = fs(tg, "GameFontNormal")
  tg.title:SetPoint("TOPLEFT", tg.icon, "TOPRIGHT", 8, 1)
  tg.title:SetPoint("RIGHT", -8, 0)
  tg.sub = fs(tg, "GameFontHighlightSmall")
  tg.sub:SetPoint("BOTTOMLEFT", tg.icon, "BOTTOMRIGHT", 8, -2)
  tg.sub:SetPoint("RIGHT", -8, 0)
  local thl = tex(tg, "HIGHLIGHT", 1, 1, 1, .08)
  thl:SetAllPoints()
  tg:SetScript("OnClick", function()
    if not (ns.pet and ns.pet.fam) then return end
    ns.db.opts.petOnly = not ns.db.opts.petOnly
    state.offset = 0
    UI.Refresh()
  end)
  s.toggle = tg

  local list = CreateFrame("Frame", nil, s, "BackdropTemplate")
  list:SetPoint("TOPLEFT", 0, -(26 + TOGGLE_H + 6))
  list:SetSize(LIST_W, 1)
  list:SetPoint("BOTTOM", s, "BOTTOM", 0, 0)
  backdrop(list, { 0, 0, 0, .25 }, { .3, .25, .15, .6 })
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, d) UI.Scroll(-d) end)
  local inner = CreateFrame("Frame", nil, list)
  inner:SetPoint("TOPLEFT", 4, -3)
  inner:SetPoint("BOTTOMRIGHT", -10, 3)
  s.list = list
  local n = math.floor((H - 118 - 44 - 26 - TOGGLE_H - 6 - 6) / ROW_H)
  for i = 1, n do listRows[i] = makeListRow(inner, i) end

  local bar = CreateFrame("Frame", nil, list)
  bar:SetWidth(4)
  bar:SetPoint("TOPRIGHT", -3, -4)
  bar:SetPoint("BOTTOMRIGHT", -3, 4)
  local track = tex(bar, "BACKGROUND", 1, 1, 1, .06)
  track:SetAllPoints()
  bar.thumb = tex(bar, "ARTWORK", .8, .65, .25, .8)
  bar.thumb:SetWidth(4)
  s.scroll = bar

  -- right: detail
  local d = CreateFrame("Frame", nil, s, "BackdropTemplate")
  d:SetPoint("TOPLEFT", s, "TOPLEFT", LIST_W + 10, 0)
  d:SetPoint("BOTTOMRIGHT", 0, 0)
  backdrop(d, { 0, 0, 0, .25 }, { .3, .25, .15, .6 })
  s.detail = d
  d.empty = fs(d, "GameFontDisable", "CENTER")
  d.empty:SetPoint("CENTER")
  d.empty:SetWidth(300)
  if d.empty.SetWordWrap then d.empty:SetWordWrap(true) end
  d.empty:SetText("Pick a skill on the left.\n\nEach line shows every rank: |cffffd100gold|r = you know it, " ..
    "|cff4dff6agreen|r = your pet has it, |cff9cff7abright edge|r = trainable now, |cff99ccffblue|r = you could get it at your level, green with stripes = your pet has it but you haven't learned it.")

  local body = CreateFrame("Frame", nil, d)
  body:SetAllPoints()
  d.body = body
  d.icon = body:CreateTexture(nil, "ARTWORK")
  d.icon:SetSize(40, 40)
  d.icon:SetPoint("TOPLEFT", 10, -10)
  d.icon:SetTexCoord(.07, .93, .07, .93)
  d.name = fs(body, "GameFontNormalLarge")
  d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -2)
  -- Find (v1.9.18): opens this skill in Forever Bestiary or Tamed (ns.Lookup); the gear beside it picks which
  d.gear = CreateFrame("Button", nil, body)
  d.gear:SetSize(20, 20)
  d.gear:SetPoint("TOPRIGHT", -10, -10)
  d.gear.icon = d.gear:CreateTexture(nil, "ARTWORK")
  d.gear.icon:SetAllPoints()
  d.gear.icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
  local ghl = d.gear:CreateTexture(nil, "HIGHLIGHT")
  ghl:SetAllPoints()
  ghl:SetTexture("Interface\\Buttons\\UI-OptionsButton")
  ghl:SetBlendMode("ADD")
  d.bestiary = textButton(body, "Find", 56, 20)
  d.bestiary:SetPoint("RIGHT", d.gear, "LEFT", -4, 0)
  d.bestiary:SetScript("OnClick", function()
    if state.ability then ns.Lookup.Show(state.ability, state.rank) end
  end)
  tooltipFor(d.bestiary, function()
    GameTooltip:SetText("Find in " .. (ns.Lookup.Name() or "Forever Bestiary"))
    if ns.Lookup.Current() == "tamed" then
      GameTooltip:AddLine("Opens this rank in Tamed: the beasts that teach it, and where they are.", 1, 1, 1, true)
    else
      GameTooltip:AddLine("Opens this ability in Forever Bestiary's Abilities tab: every rank and the beasts that teach it.", 1, 1, 1, true)
    end
    GameTooltip:AddLine("The gear picks where (right-clicks on skills go there too).", .45, .75, 1, true)
  end)

  -- the gear's menu: one radio per source; the ones not loaded are greyed out
  local menu = CreateFrame("Frame", nil, body, "BackdropTemplate")
  backdrop(menu, { .06, .05, .04, .97 }, { .85, .68, .32, 1 })
  menu:SetPoint("TOPRIGHT", d.gear, "BOTTOMRIGHT", 0, -4)
  menu:SetFrameLevel(body:GetFrameLevel() + 50)
  menu:EnableMouse(true)
  menu:Hide()
  d.srcMenu = menu
  menu.title = fs(menu, "GameFontNormalSmall")
  menu.title:SetPoint("TOPLEFT", 10, -8)
  menu.title:SetText("Find in")
  menu.opts = {}
  for i, k in ipairs(ns.Lookup.ORDER) do
    local o = CreateFrame("Button", nil, menu)
    o:SetSize(188, 20)
    o:SetPoint("TOPLEFT", 6, -22 - (i - 1) * 22)
    o.radio = o:CreateTexture(nil, "ARTWORK")
    o.radio:SetSize(16, 16)
    o.radio:SetPoint("LEFT", 2, 0)
    o.radio:SetTexture("Interface\\Buttons\\UI-RadioButton")
    o.label = fs(o, "GameFontHighlightSmall")
    o.label:SetPoint("LEFT", o.radio, "RIGHT", 6, 0)
    local hl = tex(o, "HIGHLIGHT", 1, .82, 0, .10)
    hl:SetAllPoints()
    o.key = k
    o:SetScript("OnClick", function(self)
      if not ns.Lookup.SOURCES[self.key].mod.Available() then return end
      ns.Lookup.Set(self.key)
      menu:Hide()
      UI.RefreshDetail()
    end)
    menu.opts[i] = o
  end
  menu:SetSize(200, 30 + #menu.opts * 22)
  function menu:Update()
    local cur = ns.Lookup.Current()
    self.title:SetText(cur and "Find in" or "Pet Training+ can integrate with:")
    for _, o in ipairs(self.opts) do
      local src = ns.Lookup.SOURCES[o.key]
      local on = src.mod.Available()
      o.radio:SetTexCoord(o.key == cur and .25 or 0, o.key == cur and .5 or .25, 0, 1)
      o.radio:SetDesaturated(not on)
      o.label:SetText(on and src.name or (src.name .. " (not loaded)"))
      if on then o.label:SetTextColor(1, 1, 1) else o.label:SetTextColor(.5, .5, .5) end
    end
  end
  d.gear:SetScript("OnClick", function()
    if menu:IsShown() then menu:Hide() else menu:Update(); menu:Show() end
  end)
  tooltipFor(d.gear, function()
    if ns.Lookup.Current() then
      GameTooltip:SetText("Where Find opens skills")
      GameTooltip:AddLine("Now: " .. ns.Lookup.Name(), 1, 1, 1)
    else
      GameTooltip:SetText("Integrations")
      GameTooltip:AddLine("Install Forever Bestiary (Pet Hunter) or Tamed to look skills up from here.", 1, 1, 1, true)
    end
  end)
  body:HookScript("OnHide", function() menu:Hide() end)
  d.kind = fs(body, "GameFontDisableSmall")
  d.kind:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
  d.fams = fs(body, "GameFontHighlightSmall")
  d.fams:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -10)
  d.fams:SetPoint("RIGHT", -10, 0)
  if d.fams.SetWordWrap then d.fams:SetWordWrap(true) end
  d.usable = fs(body, "GameFontHighlight")
  d.usable:SetPoint("TOPLEFT", d.fams, "BOTTOMLEFT", 0, -6)
  d.desc = fs(body, "GameFontHighlightSmall")
  d.desc:SetPoint("TOPLEFT", d.usable, "BOTTOMLEFT", 0, -6)
  d.desc:SetPoint("RIGHT", -10, 0)
  d.desc:SetHeight(40)
  d.desc:SetJustifyV("TOP")
  if d.desc.SetWordWrap then d.desc:SetWordWrap(true) end
  d.desc:SetTextColor(.82, .78, .7)

  local head = CreateFrame("Frame", nil, body)
  head:SetPoint("TOPLEFT", d.desc, "BOTTOMLEFT", -4, -6)
  head:SetSize(LIST_W + 4, 18)
  local hb = tex(head, "BACKGROUND", .6, .48, .2, .18)
  hb:SetAllPoints()
  local cols = { { "Rank", 6 }, { "Pet Lv", 50 }, { "TP", 92 }, { "You", 124 }, { "Your pet", 152 }, { "Learned from", 246 } }
  for _, c in ipairs(cols) do
    local t = fs(head, "GameFontNormalSmall")
    t:SetPoint("LEFT", c[2], 0)
    t:SetText(c[1])
  end
  local rows = CreateFrame("Frame", nil, body)
  rows:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  rows:SetSize(LIST_W + 4, 10 * RANK_ROW_H)
  for i = 1, 10 do rankRows[i] = makeRankRow(rows, i) end
end

local function buildLog(parent)
  local l = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  l:SetPoint("TOPLEFT", 10, -118)
  l:SetPoint("BOTTOMRIGHT", -10, 44)
  backdrop(l, { 0, 0, 0, .25 }, { .3, .25, .15, .6 })
  l:EnableMouseWheel(true)
  l:SetScript("OnMouseWheel", function(_, d) UI.Scroll(-d) end)
  f.log = l
  l.count = fs(l, "GameFontNormalSmall")
  l.count:SetPoint("TOPLEFT", 10, -8)
  local tames = textButton(l, "", 110, 18)
  tames:SetPoint("TOPRIGHT", -8, -5)
  tames:SetScript("OnClick", function()
    ns.db.opts.showTames = not ns.db.opts.showTames
    UI.Refresh()
  end)
  l.tames = tames
  l.empty = fs(l, "GameFontDisable", "CENTER")
  l.empty:SetPoint("CENTER")
  l.empty:SetWidth(520)
  if l.empty.SetWordWrap then l.empty:SetWordWrap(true) end
  l.empty:SetText("Nothing logged yet.\n\nWhen you tame a beast and then learn a skill from it, Pet Training+ writes down " ..
    "which skill and rank, the creature it came from, its level and where you tamed it, the moment the game tells you.")
  local inner = CreateFrame("Frame", nil, l)
  inner:SetPoint("TOPLEFT", 6, -28)
  inner:SetPoint("BOTTOMRIGHT", -6, 4)
  local n = math.floor((H - 118 - 44 - 32) / LOG_ROW_H)
  for i = 1, n do logRows[i] = makeLogRow(inner, i) end
end

-- Two remembered places: the normal one, and the one you dragged it to while Beast Training was open.
local function savePosition()
  local point, _, rel, x, y = f:GetPoint(1)
  local pos = { point = point, rel = rel, x = x, y = y }
  if UI.attached then ns.db.trainerPos = pos else ns.db.pos = pos end
end

-- Free layout (v1.9.11): Pet Training+ hangs on Blizzard's window at an offset you choose by dragging it, so it
-- follows that window when it moves (yours, or an addon's like BlizzMove). The offset is in our own scale's units.
local FREE_DEFAULT = { x = 12, y = 0 }
local function freeAnchor(tf)
  local o = ns.db.opts.freeOffset or FREE_DEFAULT
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", tf, "TOPRIGHT", o.x or 12, o.y or 0)
end
local function saveFreeOffset(tf)
  local fl, ft = ns.clean(f:GetLeft()), ns.clean(f:GetTop())
  local tr, tt = ns.clean(tf:GetRight()), ns.clean(tf:GetTop())
  local fe, te = ns.clean(f:GetEffectiveScale()), ns.clean(tf:GetEffectiveScale())
  if not (fl and ft and tr and tt and fe and te and fe > 0) then return end
  ns.db.opts.freeOffset = { x = fl - tr * te / fe, y = ft - tt * te / fe }
  freeAnchor(tf)
end

local movingTrainer
local function startMove()
  if ns.InCombat() then return end -- the secure buttons hang on the window: it can't move in combat
  local tf = _G.ClassTrainerFrame
  if UI.attached and T.Layout() ~= "free" and tf and tf:IsShown() and tf.IsMovable and tf:IsMovable() then
    -- we hang on Blizzard's window: move it (Blizzard marks it movable), ours follows
    movingTrainer = tf
    tf:StartMoving()
  else
    f:StartMoving()
  end
end
local function stopMove()
  if movingTrainer then
    movingTrainer:StopMovingOrSizing()
    UI.SaveBlizzPos(movingTrainer)
    movingTrainer = nil
    if T.wrapped then UI.SetFramed(true) end
  else
    f:StopMovingOrSizing()
    local tf = _G.ClassTrainerFrame
    if UI.attached and T.Layout() == "free" and tf then
      saveFreeOffset(tf) -- remember where it sits relative to Blizzard's window, and hang on it there
    else
      savePosition()
    end
  end
end

-- Blizzard's window (v1.9.13): Framed and Side by side drag it, and Blizzard opens it at its usual spot every time, so
-- where you left it is saved (db.blizzPos) and put back when it opens. Its usual spot (UI.blizzHome) is noted as it
-- opens, for Reset layout. Only its position; never its alpha, strata, size, scroll or selection (DESIGN §3).
local function pointOf(fr)
  local p, _, rp, x, y = fr:GetPoint(1)
  p, rp, x, y = ns.clean(p), ns.clean(rp), ns.clean(x), ns.clean(y)
  if type(p) == "string" and type(x) == "number" and type(y) == "number" then
    return { point = p, rel = rp or p, x = x, y = y }
  end
end
local function putAt(tf, p)
  if not (tf and p) or ns.InCombat() then return end
  tf:ClearAllPoints()
  tf:SetPoint(p.point, UIParent, p.rel, p.x, p.y)
end
function UI.SaveBlizzPos(tf)
  local p = tf and pointOf(tf)
  if p then ns.db.blizzPos = p end
end

function UI.ResetPosition()
  if not ns.db then return end
  ns.db.pos, ns.db.trainerPos, ns.db.blizzPos, ns.db.opts.freeOffset = nil, nil, nil, nil
  if UI.attached and UI.blizzHome then putAt(_G.ClassTrainerFrame, UI.blizzHome) end
  if not f then return end
  if T.beast then T.ApplyMode() else
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
end

local function restorePosition()
  f:ClearAllPoints()
  local p = ns.db.pos
  if p and p.point then
    f:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
end

-- Scale of the window (1.3 by default), never taller than the screen, nor wider than the room it has: while Beast
-- Training is open, the room to the right of Blizzard's window.
local function windowScale()
  local want = (ns.db and ns.db.opts.scale) or SCALE
  local uh = UIParent and ns.clean(UIParent:GetHeight())
  local uw = UIParent and ns.clean(UIParent:GetWidth())
  local s = want
  if type(uh) == "number" and uh > 0 then s = math.min(s, uh * 0.95 / H) end
  if type(uw) == "number" and uw > 0 then
    local room = uw * 0.98
    local tf = _G.ClassTrainerFrame
    -- (Free layout: its own scale, like the window on its own)
    if UI.attached and tf and T.Layout() ~= "free" then
      local r, te = ns.clean(tf:GetRight()), ns.clean(tf:GetEffectiveScale())
      local ue = ns.clean(UIParent:GetEffectiveScale()) or 1
      if r and te then room = uw - (r * te / ue) - 30 end
    end
    s = math.min(s, room / (BASE_W + (UI.TrayWidth and UI.TrayWidth() or 0)))
  end
  return math.max(s, 0.6)
end

function UI.ApplyLayout()
  if not f or ns.InCombat() then return end
  f:SetScale(windowScale())
  W = BASE_W
  f:SetWidth(W)
end

-- ------------------------------------------------------------------ resize grip (v1.9.11)
-- Drag the bottom-right corner to scale the whole window proportionally (the build plan tray with it). The top-left
-- corner stays where it is; the result is the same setting as /ptp scale (0.6-2). Framed and Side by side still cap
-- it to the room beside Blizzard's window.
UI.SCALE_MIN, UI.SCALE_MAX = 0.6, 2
local function cursorPx()
  local x, y = GetCursorPosition()
  return x, y
end

-- keep the window's top-left at this screen point (pixels) after a scale change
local function holdTopLeft(leftPx, topPx)
  local fe = ns.clean(f:GetEffectiveScale()) or 1
  local tf = _G.ClassTrainerFrame
  if UI.attached and tf and T.Layout() == "free" then
    local tr, tt = ns.clean(tf:GetRight()), ns.clean(tf:GetTop())
    local te = ns.clean(tf:GetEffectiveScale()) or 1
    if tr and tt then
      ns.db.opts.freeOffset = { x = leftPx / fe - tr * te / fe, y = topPx / fe - tt * te / fe }
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", tf, "TOPRIGHT", ns.db.opts.freeOffset.x, ns.db.opts.freeOffset.y)
    end
  elseif not UI.attached then
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", leftPx / fe, topPx / fe)
  end
  -- (Framed, Side by side: it hangs on Blizzard's window's top-right; nothing to do)
end

function UI.BuildGrip()
  local g = CreateFrame("Button", "PetTrainingPlusResizeGrip", f)
  g:SetSize(12, 12)
  g:SetPoint("BOTTOMRIGHT", -2, 2)
  g:SetFrameLevel(f:GetFrameLevel() + 20)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local drag
  g:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" or ns.InCombat() then return end
    local fe = ns.clean(f:GetEffectiveScale()) or 1
    local l, t = ns.clean(f:GetLeft()), ns.clean(f:GetTop())
    if not (l and t) then return end
    local pe = fe / (f:GetScale() or 1) -- the parent's effective scale
    drag = { left = l * fe, top = t * fe, pe = pe }
    self:SetScript("OnUpdate", function()
      if ns.InCombat() then return end
      local cx, cy = cursorPx()
      if not (cx and cy) then return end
      -- proportional: the size that puts the corner under the cursor, the larger of width and height
      local sw = (cx - drag.left) / (BASE_W * drag.pe)
      local sh = (drag.top - cy) / (H * drag.pe)
      local s = math.max(UI.SCALE_MIN, math.min(UI.SCALE_MAX, math.max(sw, sh)))
      s = math.floor(s * 100 + 0.5) / 100
      if s ~= ns.db.opts.scale then
        ns.db.opts.scale = s
        UI.ApplyLayout()
        holdTopLeft(drag.left, drag.top)
      end
    end)
  end)
  g:SetScript("OnMouseUp", function(self)
    self:SetScript("OnUpdate", nil)
    if not drag then return end
    drag = nil
    if not UI.attached then savePosition() end
    if T.wrapped then UI.SetFramed(true) end
    if f:IsShown() then UI.PlaceSecure() end
  end)
  tooltipFor(g, function()
    GameTooltip:SetText("Resize")
    GameTooltip:AddLine("Drag to make the window bigger or smaller (/ptp scale does the same).", 1, 1, 1, true)
    if UI.attached and T.Layout() ~= "free" then
      GameTooltip:AddLine("With Beast Training it can't grow past the room beside Blizzard's window; the Free layout can.", .7, .7, .7, true)
    end
  end)
  f.grip = g
  return g
end

function UI.ApplyScale()
  if not f or ns.InCombat() then return end
  UI.ApplyLayout()
  if f:IsShown() then UI.PlaceSecure() end
end

-- The secure buttons are anchored to the screen, never to the window (v1.8.2). WoW "protects" any frame a secure
-- frame is anchored to, directly or through a chain: anchored to our window, they locked it in combat, and through it
-- Blizzard's window, so neither could be closed mid-fight (and our secure X was left aimed at Blizzard's closed
-- window). Instead they are placed at the window's screen position (same scale, both on UIParent) and re-placed
-- whenever the window moves (secureTracker, below).
local function anchorSecure(act, close)
  local r, b = f:GetRight(), f:GetBottom()
  if r and b then
    act:ClearAllPoints()
    act:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", r - 16, b + 10) -- (clear of the resize grip in the corner)
  end
  local cx, cy = f.close:GetCenter()
  if cx and cy then
    close:ClearAllPoints()
    close:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
  end
  UI.secureAt = { f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom(), f:GetScale() }
end

local function placeSecure()
  if ns.InCombat() then UI.securePending = true; return end
  local act, close = T.CreateSecureButtons(f)
  -- the secure buttons sit on UIParent: same scale as the window
  act:SetScale(f:GetScale())
  close:SetScale(f:GetScale())
  act:SetAlpha(1)
  close:SetAlpha(1)
  -- always a layer above the window, which can be raised inside its own layer
  local strata = f:GetFrameStrata() == "DIALOG" and "FULLSCREEN" or "DIALOG"
  act:SetFrameStrata(strata)
  close:SetFrameStrata(strata)
  anchorSecure(act, close)
  act:SetFrameLevel(f:GetFrameLevel() + 30)
  close:SetFrameLevel(f:GetFrameLevel() + 30)
  local showing = f:IsShown()
  act:SetShown(showing)
  -- in Beast Training our X closes Blizzard's window (a secure click), so both close together
  local secureClose = showing and T.beast and T.CloseButton() ~= nil
  close:SetShown(secureClose)
  f.close:SetShown(not secureClose)
  T.SetSecure(T.beast)
  T.UpdateTrainButton()
end
UI.PlaceSecure = placeSecure

function UI.Init()
  if f then return end
  f = CreateFrame("Frame", "PetTrainingPlusFrame", UIParent, "BackdropTemplate")
  UI.frame = f
  f:SetSize(W, H)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:Hide()
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(.055, .048, .04, .97)
    f:SetBackdropBorderColor(.75, .6, .3, 1)
  end
  table.insert(UISpecialFrames, "PetTrainingPlusFrame")

  local title = CreateFrame("Frame", nil, f)
  title:SetPoint("TOPLEFT", 4, -4)
  title:SetPoint("TOPRIGHT", -4, -4)
  title:SetHeight(26)
  f.titleBar = title -- buttons on the title bar are its children, or its drag handle takes their clicks
  local tb = tex(title, "BACKGROUND", .16, .12, .06, 1)
  tb:SetAllPoints()
  title:EnableMouse(true)
  title:RegisterForDrag("LeftButton")
  title:SetScript("OnDragStart", startMove)
  title:SetScript("OnDragStop", stopMove)
  -- the whole window drags too (wherever no button is)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", startMove)
  f:SetScript("OnDragStop", stopMove)
  -- a click on our window brings it back in front of Forever Bestiary
  f:SetScript("OnMouseDown", function()
    if ns.Lookup then ns.Lookup.SendBack() end
  end)
  local ticon = title:CreateTexture(nil, "ARTWORK")
  ticon:SetSize(20, 20)
  ticon:SetPoint("LEFT", 6, 0)
  ticon:SetTexture("Interface\\Icons\\Ability_Hunter_BeastTraining")
  ticon:SetTexCoord(.07, .93, .07, .93)
  local ttext = fs(title, "GameFontNormalLarge")
  ttext:SetPoint("LEFT", ticon, "RIGHT", 8, 0)
  ttext:SetText("Pet Training|cff9cff7a+|r")
  f.mode = fs(title, "GameFontHighlightSmall")
  f.mode:SetPoint("LEFT", ttext, "RIGHT", 12, -1)

  f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  f.close:SetPoint("TOPRIGHT", 0, 0)
  f.close:SetScript("OnClick", function() UI.Hide(true) end)

  -- (the button that switches between the wrapped list and Blizzard's whole window sits by the tabs, built below)

  -- pet bar
  local b = CreateFrame("Frame", nil, f, "BackdropTemplate")
  b:SetPoint("TOPLEFT", 10, -36)
  b:SetPoint("TOPRIGHT", -10, -36)
  b:SetHeight(50)
  backdrop(b, { .1, .085, .06, 1 }, { .35, .28, .14, .8 })
  f.petbar = b
  b.portrait = b:CreateTexture(nil, "ARTWORK")
  b.portrait:SetSize(40, 40)
  b.portrait:SetPoint("LEFT", 6, 0)
  b.name = fs(b, "GameFontHighlightLarge")
  b.name:SetPoint("TOPLEFT", 54, -6)
  b.info = fs(b, "GameFontNormalSmall")
  b.info:SetPoint("LEFT", b.name, "RIGHT", 10, -1)
  b.origin = fs(b, "GameFontHighlightSmall")
  b.origin:SetPoint("BOTTOMLEFT", 54, 7)
  b.origin:SetWidth(560)
  b.origin:SetTextColor(.8, .75, .65)
  b.tp = fs(b, "GameFontNormalLarge", "RIGHT")
  b.tp:SetPoint("TOPRIGHT", -10, -7)
  b.tpsub = fs(b, "GameFontDisableSmall", "RIGHT")
  b.tpsub:SetPoint("BOTTOMRIGHT", -10, 7)

  -- loyalty bar (v1.8.0): fills the gap on the top line between the pet's details and the TP count, so it sits centred
  -- in that line. The fill grows behind centred text; it turns gold when the next level is 5 s away, and is hidden at
  -- Best Friend.
  local lb = CreateFrame("Frame", "PetTrainingPlusLoyaltyBar", b, "BackdropTemplate")
  lb:SetHeight(16)
  lb:SetPoint("LEFT", b.info, "RIGHT", 16, 0)
  lb:SetPoint("RIGHT", b.tp, "LEFT", -16, 0)
  backdrop(lb, { .03, .03, .03, .9 }, { .35, .28, .14, .9 })
  lb.fill = tex(lb, "ARTWORK", 1, 1, 1, 1)
  lb.fill:SetPoint("TOPLEFT", 1, -1)
  lb.fill:SetPoint("BOTTOMLEFT", 1, 1)
  lb.fill:SetWidth(1)
  lb.text = fs(lb, "GameFontHighlightSmall", "CENTER")
  lb.text:SetPoint("CENTER", 0, 0)
  lb:Hide()
  lb:SetScript("OnUpdate", function(self, el)
    self.acc = (rawget(self, "acc") or 0) + el
    if self.acc < 0.25 then return end
    self.acc = 0
    UI.DrawLoyaltyBar()
  end)
  b.loy = lb

  -- tabs
  f.tabSkills = textButton(f, "Skills", 90, 22)
  f.tabSkills:SetPoint("TOPLEFT", 12, -92)
  f.tabSkills:SetScript("OnClick", function() state.tab = "skills"; UI.Refresh() end)
  f.tabLog = textButton(f, "Learn Log", 90, 22)
  f.tabLog:SetPoint("LEFT", f.tabSkills, "RIGHT", 4, 0)
  f.tabLog:SetScript("OnClick", function() state.tab = "log"; UI.Refresh() end)

  -- layout with Beast Training: Framed → Side by side → Free → … (v1.9.11)
  f.blizz = textButton(f, "Layout: Framed", 140, 22)
  f.blizz:SetPoint("LEFT", f.tabLog, "RIGHT", 12, 0)
  f.blizz:SetScript("OnClick", function()
    if ns.InCombat() then return end
    local cur, nextL = T.Layout(), "framed"
    for i, l in ipairs(T.LAYOUTS) do if l == cur then nextL = T.LAYOUTS[i % #T.LAYOUTS + 1] end end
    UI.SwitchLayout(nextL)
  end)
  tooltipFor(f.blizz, function()
    GameTooltip:SetText("Layout with Beast Training")
    GameTooltip:AddLine("Click to switch:", 1, 1, 1)
    GameTooltip:AddLine("Framed: one border round Blizzard's window and Pet Training+.", 1, 1, 1, true)
    GameTooltip:AddLine("Side by side: two windows next to each other.", 1, 1, 1, true)
    GameTooltip:AddLine("Free: drag Pet Training+ anywhere; it keeps its own size (/ptp scale) and stays at that spot next to Blizzard's window, following it when it moves.", 1, 1, 1, true)
    GameTooltip:AddLine("/ptp replace, /ptp dock or /ptp free sets this too.", .7, .7, .7)
  end)

  -- legend
  local legend = CreateFrame("Frame", nil, f)
  legend:SetPoint("TOPRIGHT", -14, -92)
  legend:SetSize(420, 22)
  local items = { { "known", "Known" }, { "has", "Pet has" }, { "trainable", "Trainable" }, { "obtainable", "Can get" },
    { "missing", "Not learned" }, { "unknown", "Not seen" } }
  local x = 0
  for i = #items, 1, -1 do
    local it = items[i]
    local lbl = fs(legend, "GameFontDisableSmall", "RIGHT")
    lbl:SetPoint("RIGHT", -x, 0)
    lbl:SetText(it[2])
    x = x + (lbl:GetStringWidth() or 50) + 4
    local sw = CreateFrame("Frame", nil, legend, "BackdropTemplate")
    sw:SetSize(12, 12)
    sw:SetPoint("RIGHT", -x, 0)
    local st = STYLE[it[1]]
    backdrop(sw, st[1], st[2], it[1] == "trainable" and 2 or 1)
    x = x + 12 + 12
  end

  buildSkills(f)
  buildLog(f)
  if UI.BuildTray then UI.BuildTray(f) end -- the build plan tray (PlanUI.lua)
  UI.BuildGrip()
  -- Reset layout, in the title bar left of the Build plan button (a child of the title bar, like that one, for clicks)
  f.resetBtn = textButton(f.titleBar or f, "Reset layout", 100, 20)
  if f.planBtn then f.resetBtn:SetPoint("RIGHT", f.planBtn, "LEFT", -6, 0)
  else f.resetBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -148, -9) end
  f.resetBtn:SetScript("OnClick", function() UI.ResetLayout() end)
  tooltipFor(f.resetBtn, function()
    GameTooltip:SetText("Reset layout")
    GameTooltip:AddLine("Back to Framed, at the default size, with both windows at their usual spots.", 1, 1, 1, true)
  end)
  UI.ApplyLayout()

  f.footerText = fs(f, "GameFontHighlightSmall")
  f.footerText:SetPoint("BOTTOMLEFT", 16, 17)
  f.footerText:SetPoint("RIGHT", f, "RIGHT", -224, 0)
  f.footerText:SetTextColor(.85, .8, .7)

  f:SetScript("OnShow", function()
    if f.Raise then f:Raise() end -- to the front of its layer
    UI.ApplyLayout()
    if T.beast then T.ApplyMode() elseif not UI.attached then restorePosition() end
    ns.RefreshPetSoon(0.05)
    placeSecure()
    UI.Refresh()
  end)
  f:SetScript("OnHide", function()
    GameTooltip:Hide()
    -- in combat the secure buttons can't be hidden: make them invisible until the fight ends (alpha is allowed)
    if ns.InCombat() then
      local act, close = T.ActionButton(), T.CloseTrainerButton()
      if act then act:SetAlpha(0) end
      if close then close:SetAlpha(0) end
    end
    -- our window closed while Beast Training stays open: give the Blizzard window back
    if T.wrapped then T.Wrap(false) end
    placeSecure()
  end)
  -- after every fight, put the secure buttons right whatever happened in it (v1.8.2: not only when something asked)
  ns.On("PLAYER_REGEN_ENABLED", function()
    UI.securePending = nil
    placeSecure()
  end)
  -- keep the secure buttons on the window as it moves or resizes (only while shown; never in combat)
  local tracker = CreateFrame("Frame", nil, f)
  tracker:SetScript("OnUpdate", function()
    if ns.InCombat() then return end
    local at = UI.secureAt
    local l, t, r, b, sc = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom(), f:GetScale()
    if not at or at[1] ~= l or at[2] ~= t or at[3] ~= r or at[4] ~= b or at[5] ~= sc then
      local act, close = T.ActionButton(), T.CloseTrainerButton()
      if act and close then anchorSecure(act, close) end
    end
  end)
  restorePosition()
end

function UI.Refresh()
  if not (f and f:IsShown()) then return end
  local skills = state.tab == "skills"
  f.skills:SetShown(skills)
  f.log:SetShown(not skills)
  f.tabSkills:SetActive(skills)
  f.tabLog:SetActive(not skills)
  UI.RefreshToggle()
  f.log.tames:SetActive(ns.db.opts.showTames)
  f.log.tames.label:SetText(ns.db.opts.showTames and "Hide tames" or "Show tames")
  UI.RefreshPet()
  if skills then
    UI.RefreshList()
    UI.RefreshDetail()
  else
    UI.RefreshLog()
  end
  UI.OnTrainState()
  if UI.RefreshPlan then UI.RefreshPlan() end
end

function UI.Show(tab)
  if not f then UI.Init() end
  if tab then state.tab = tab end
  f:Show()
  UI.Refresh()
end

-- ESC: on our own we're one of the UISpecialFrames; while Beast Training is open we leave that list, so ESC closes
-- Blizzard's window (a UI panel) and we close with it (TRAINER_CLOSED), instead of the two closing out of step.
local function setEscClose(on)
  for i = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[i] == "PetTrainingPlusFrame" then table.remove(UISpecialFrames, i) end
  end
  if on then table.insert(UISpecialFrames, "PetTrainingPlusFrame") end
end
UI.SetEscClose = setEscClose

-- While attached to Beast Training, our window lives and dies with Blizzard's: close that to close both.
function UI.Hide(force)
  if not f then return end
  if UI.attached and T.beast and not force then
    ns.Print("Pet Training+ stays open with Beast Training: close Beast Training (Esc or the X) to close both.")
    return
  end
  f:Hide()
end

function UI.Toggle()
  if not f then UI.Init() end
  if f:IsShown() then UI.Hide() else UI.Show() end
end

-- ------------------------------------------------------------------ Beast Training
function UI.AttachToTrainer(trainer, framed)
  if not f or not trainer then return end
  if not UI.attached then
    UI.wasShown = f:IsShown()
    -- Blizzard just opened its window at its usual spot: note it, then put it where you left it
    UI.blizzHome = pointOf(trainer)
    if ns.db.blizzPos then putAt(trainer, ns.db.blizzPos) end
  end
  UI.attached = true
  setEscClose(false)
  UI.ApplyLayout()
  if T.Layout() == "free" then
    freeAnchor(trainer) -- where you put it, relative to Blizzard's window
  else
    f:ClearAllPoints()
    -- beside Blizzard's window, tops level (framed: a little gap for the shared border)
    f:SetPoint("TOPLEFT", trainer, "TOPRIGHT", framed and 12 or 6, 0)
  end
  -- HIGH, as on its own (v1.9.14; MEDIUM like Blizzard's before): over bags and other addons' windows. It is toplevel,
  -- so it comes to the front of that layer when shown or clicked.
  f:SetFrameStrata("HIGH")
  if f.Raise then f:Raise() end
end

-- Switch layout (v1.9.12). With Beast Training open the window is closed and reopened, as if you had reopened it:
-- switching in place (Framed to Free) left it half drawn, with only the rank pills showing, until the next open.
function UI.SwitchLayout(l)
  if ns.InCombat() then
    ns.Print("The layout can't change in combat.")
    return false
  end
  T.SetLayout(l)
  if f and f:IsShown() and T.beast then
    f:Hide()
    f:Show() -- OnShow: layout, position, framing, secure buttons, refresh
  else
    T.ApplyMode()
    if f then UI.Refresh() end
  end
  return true
end

-- Reset layout (v1.9.13): Framed, default size, and every window back at its usual spot.
function UI.ResetLayout()
  if ns.InCombat() then
    ns.Print("The layout can't change in combat.")
    return false
  end
  ns.db.opts.scale = nil
  UI.ResetPosition()
  UI.SwitchLayout("framed")
  if f and not UI.attached then UI.ApplyLayout() end
  return true
end

-- You clicked a rank in Blizzard's list: show it here and get Train ready.
function UI.SelectFromTrainer(r)
  state.ability = r.a
  state.rank = r
  if T.beast then T.SetTarget(r) end
  UI.Refresh()
end

function UI.ShowForTrainer()
  if not f then UI.Init() end
  if not (ns.db.opts.autoOpen or f:IsShown()) then return end
  state.tab = "skills"
  f:Show()
  -- start on the next rank the build plan buys, else on what this pet can train now
  local P = ns.Plan
  local nb = P and P.HasPlan() and P.NextBuy()
  if nb then
    state.ability, state.rank = nb.a, nb
  elseif not state.ability or ns.RankPetState(state.rank or state.ability.ranks[1]) == "family" then
    for _, a in ipairs(ns.Abilities) do
      if bestTrainable(a) then state.ability = a; break end
    end
  end
  if state.ability then UI.Select(state.ability, state.rank) end
  placeSecure()
  UI.Refresh()
end

function UI.OnTrainerClosed()
  if not f then return end
  UI.attached = false
  UI.wasShown = nil
  -- linked: Beast Training closed, Pet Training+ closes too (open it again any time with /ptp). Hidden first (v1.9.15):
  -- in game, after the window had been dragged, a step before this failed and left it open, half drawn, with the
  -- Train button and X still up. The rest is guarded, so one failure can't leave it open again.
  ns.Safe("close: hide", function() f:Hide() end)
  if not ns.Safe("close: secure buttons", placeSecure) and not ns.InCombat() then
    -- the plain way: hide them
    local act, close = T.ActionButton(), T.CloseTrainerButton()
    if act then act:Hide() end
    if close then close:Hide() end
  end
  ns.Safe("close: Esc", setEscClose, true)
  ns.Safe("close: layer", function() f:SetFrameStrata("HIGH") end)
  ns.Safe("close: size", UI.ApplyLayout) -- the full screen width is available again
  ns.Safe("close: position", restorePosition)
  ns.Safe("close: refresh", UI.Refresh)
end
