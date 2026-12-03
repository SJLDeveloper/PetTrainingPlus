-- Pet Training+ · the build plan tray: a side panel that opens to the right of the window. It loads the summoned pet
-- with its skills, shows the training-point budget for a target pet level and loyalty, and lets you plan a rank for
-- every skill its family can learn. Clicking a rank plans it and selects it (or the rank to buy now towards it) on the
-- left, with Train aimed at it.
local _, ns = ...
local UI = ns.UI
local T = ns.T
local P = ns.Plan

local TRAY_W = 360
local GAP = 4
local ROW_H = 24
local TOP_ROWS = 136 -- where the skill rows start
local PILL_X = 150
local MAX_PILLS = 9

local tray
local rows = {}
local offset = 0
local items = {}

-- Width the tray adds to the layout (for the window scale): only while open.
function UI.TrayWidth()
  return (tray and tray:IsShown()) and (TRAY_W + GAP) or 0
end

function UI.TrayShown() return tray ~= nil and tray:IsShown() end

local function H() return UI.H end

local function stepper(parent, label, onMinus, onPlus)
  local h = H()
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(160, 20)
  box.label = h.fs(box, "GameFontDisableSmall", "LEFT")
  box.label:SetPoint("LEFT", 0, 0)
  box.label:SetText(label)
  box.minus = h.textButton(box, "-", 18, 18)
  box.minus:SetPoint("LEFT", 48, 0)
  box.minus:SetScript("OnClick", onMinus)
  box.value = h.fs(box, "GameFontHighlightSmall", "CENTER")
  box.value:SetPoint("LEFT", box.minus, "RIGHT", 2, 0)
  box.value:SetWidth(70)
  box.plus = h.textButton(box, "+", 18, 18)
  box.plus:SetPoint("LEFT", box.value, "RIGHT", 2, 0)
  box.plus:SetScript("OnClick", onPlus)
  return box
end

-- Click a rank: plan it (or drop it if it was the planned one), then select on the left what to buy now towards it.
function UI.PlanClick(r, button)
  if H().rightClick(r.a, button) then return end
  local planned = P.Toggle(r)
  local sel = planned and (P.NextFor(r.a) or r) or r
  UI.Select(r.a, sel)
end

local function makeRow(parent, i)
  local h = H()
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 8, -TOP_ROWS - (i - 1) * ROW_H)
  row:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
  row.hl = h.tex(row, "HIGHLIGHT", 1, .82, 0, .06)
  row.hl:SetAllPoints()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 2, 0)
  row.name = h.fs(row, "GameFontHighlightSmall", "LEFT")
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
  row.name:SetWidth(PILL_X - 32)
  row.cost = h.fs(row, "GameFontDisableSmall", "RIGHT")
  row.cost:SetPoint("RIGHT", -2, 0)
  row.cost:SetWidth(40)
  row.pills = {}
  for k = 1, MAX_PILLS do
    local p = h.makePill(row)
    p:SetPoint("LEFT", row, "LEFT", PILL_X + (k - 1) * 19, 0)
    p:SetScript("OnClick", function(self, button) if self.r then UI.PlanClick(self.r, button) end end)
    row.pills[k] = p
  end
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if not self.a then return end
    if H().rightClick(self.a, button) then return end
    UI.Select(self.a, P.NextFor(self.a) or P.PlannedRank(self.a))
  end)
  row:EnableMouseWheel(true)
  row:SetScript("OnMouseWheel", function(_, d) UI.ScrollPlan(d) end)
  -- the line between active and passive abilities (v1.9.4)
  row.line = h.tex(row, "ARTWORK", .75, .6, .3, .8)
  row.line:SetHeight(1)
  row.line:SetPoint("LEFT", 2, -2)
  row.line:SetPoint("RIGHT", -2, -2)
  row.divLabel = h.fs(row, "GameFontDisableSmall", "LEFT")
  row.divLabel:SetPoint("BOTTOMLEFT", row.line, "TOPLEFT", 0, 2)
  row.divLabel:SetText("Passive (don't count towards the four active)")
  row.line:Hide()
  row.divLabel:Hide()
  return row
end

function UI.ScrollPlan(delta)
  local maxOff = math.max(0, #items - #rows)
  offset = math.max(0, math.min(maxOff, offset - delta))
  UI.RefreshPlan()
end

function UI.BuildTray(f)
  if tray then return tray end
  local h = H()
  tray = CreateFrame("Frame", "PetTrainingPlusPlanner", f, "BackdropTemplate")
  UI.tray = tray
  tray:SetWidth(TRAY_W)
  tray:SetPoint("TOPLEFT", f, "TOPRIGHT", GAP, 0)
  tray:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", GAP, 0)
  tray:EnableMouse(true)
  h.backdrop(tray, { .055, .048, .04, .97 }, { .75, .6, .3, 1 }, 1)
  tray:Hide()

  tray.title = h.fs(tray, "GameFontNormalLarge", "LEFT")
  tray.title:SetPoint("TOPLEFT", 12, -10)
  tray.title:SetText("Build plan")
  tray.pet = h.fs(tray, "GameFontHighlight", "LEFT")
  tray.pet:SetPoint("LEFT", tray.title, "RIGHT", 10, 0)
  tray.pet:SetPoint("RIGHT", tray, "RIGHT", -12, 0)

  tray.level = stepper(tray, "Pet level",
    function() local lvl, loy = P.Target(P.Get()); P.SetTarget(lvl - 1, nil) end,
    function() local lvl, loy = P.Target(P.Get()); P.SetTarget(lvl + 1, nil) end)
  tray.level:SetPoint("TOPLEFT", 12, -38)
  tray.loyalty = stepper(tray, "Loyalty",
    function() local _, loy = P.Target(P.Get()); P.SetTarget(nil, loy - 1) end,
    function() local _, loy = P.Target(P.Get()); P.SetTarget(nil, loy + 1) end)
  tray.loyalty:SetPoint("TOPLEFT", 12, -60)
  tray.loyalty.value:SetWidth(90)

  -- budget bar: planned TP against the target's total
  local bar = CreateFrame("Frame", nil, tray, "BackdropTemplate")
  bar:SetHeight(16)
  bar:SetPoint("TOPLEFT", 12, -84)
  bar:SetPoint("RIGHT", tray, "RIGHT", -12, 0)
  h.backdrop(bar, { .03, .03, .03, .9 }, { .35, .28, .14, .9 }, 1)
  bar.fill = h.tex(bar, "ARTWORK", .20, .45, .70, 1)
  bar.fill:SetPoint("TOPLEFT", 1, -1)
  bar.fill:SetPoint("BOTTOMLEFT", 1, 1)
  bar.fill:SetWidth(1)
  bar.text = h.fs(bar, "GameFontHighlightSmall", "CENTER")
  bar.text:SetPoint("CENTER", 0, 0)
  tray.bar = bar
  tray.now = h.fs(tray, "GameFontDisableSmall", "LEFT")
  tray.now:SetPoint("TOPLEFT", 12, -104)
  tray.now:SetPoint("RIGHT", tray, "RIGHT", -12, 0)
  tray.active = h.fs(tray, "GameFontDisableSmall", "LEFT")
  tray.active:SetPoint("TOPLEFT", 12, -117)
  tray.active:SetPoint("RIGHT", tray, "RIGHT", -12, 0)

  for i = 1, math.floor((560 - TOP_ROWS - 66) / ROW_H) do rows[i] = makeRow(tray, i) end
  tray:EnableMouseWheel(true)
  tray:SetScript("OnMouseWheel", function(_, d) UI.ScrollPlan(d) end)

  -- the next rank to buy
  tray.nextBtn = h.textButton(tray, "", TRAY_W - 24, 22)
  tray.nextBtn:SetPoint("BOTTOMLEFT", 12, 36)
  tray.nextBtn:SetScript("OnClick", function()
    local nb = P.NextBuy()
    if nb then UI.Select(nb.a, nb) end
  end)
  h.tooltipFor(tray.nextBtn, function()
    GameTooltip:SetText("Next to buy")
    GameTooltip:AddLine("The next rank in this build that your pet can train now. Click to select it; with Beast Training open, Train is aimed at it.", 1, 1, 1, true)
  end)
  tray.clear = h.textButton(tray, "Clear plan", 90, 20)
  tray.clear:SetPoint("BOTTOMLEFT", 12, 10)
  tray.clear:SetScript("OnClick", function() if IsShiftKeyDown and IsShiftKeyDown() then P.Clear() end end)
  h.tooltipFor(tray.clear, function()
    GameTooltip:SetText("Clear plan")
    GameTooltip:AddLine("Shift-click to remove every planned rank for this pet.", 1, 1, 1, true)
  end)
  tray.hint = h.fs(tray, "GameFontDisableSmall", "LEFT")
  tray.hint:SetPoint("LEFT", tray.clear, "RIGHT", 8, 0)
  tray.hint:SetPoint("RIGHT", tray, "RIGHT", -12, 0)
  tray.hint:SetText("Click a higher rank to plan it, again to drop it.")
  tray.empty = h.fs(tray, "GameFontDisable", "CENTER")
  tray.empty:SetPoint("TOPLEFT", 20, -TOP_ROWS - 20)
  tray.empty:SetPoint("RIGHT", tray, "RIGHT", -20, 0)

  tray:SetScript("OnShow", function() UI.RefreshPlan() end)

  -- the button on the window that opens and closes the tray: a child of the title bar, which is a mouse-enabled drag
  -- handle and would otherwise take its clicks (v1.9.1)
  local btn = h.textButton(f.titleBar or f, "Build plan >", 104, 20)
  btn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -38, -9)
  btn:SetScript("OnClick", function() UI.ToggleTray() end)
  h.tooltipFor(btn, function()
    GameTooltip:SetText("Build plan")
    GameTooltip:AddLine("Plan this pet's skills against its training points: a side panel to the right.", 1, 1, 1, true)
  end)
  f.planBtn = btn

  if ns.db and ns.db.opts.planOpen then tray:Show() end
  btn:SetActive(tray:IsShown())
  btn.label:SetText(tray:IsShown() and "Build plan <" or "Build plan >")
  return tray
end

function UI.ToggleTray(on)
  if not tray then return end
  if on == nil then on = not tray:IsShown() end
  tray:SetShown(on)
  ns.db.opts.planOpen = on and true or nil
  local f = UI.frame
  f.planBtn:SetActive(on)
  f.planBtn.label:SetText(on and "Build plan <" or "Build plan >")
  if not ns.InCombat() then
    UI.ApplyLayout()
    -- on its own, keep the tray on screen: move the window left if it would run off the right edge
    if on and not UI.attached then
      local r, uw = ns.clean(f:GetRight()), ns.clean(UIParent:GetWidth())
      local sc = f:GetScale() or 1
      if r and uw and (r + TRAY_W + GAP) * sc > uw then
        local l, t = ns.clean(f:GetLeft()), ns.clean(f:GetTop())
        if l and t then
          f:ClearAllPoints()
          f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(0, uw / sc - (r - l) - TRAY_W - GAP - 8), t)
        end
      end
    end
    if T.wrapped then UI.SetFramed(true) end
  end
  UI.RefreshPlan()
end

local function nameOf(a) return ns.AbilityName(a) end

function UI.RefreshPlan()
  if not (tray and tray:IsShown()) then return end
  local pet = ns.pet
  local rec = pet and pet.rec
  local plan = rec and P.Get(rec)
  tray.pet:SetText(pet and (pet.name or "?") or "")
  local show = plan ~= nil and pet.fam ~= nil
  tray.level:SetShown(show)
  tray.loyalty:SetShown(show)
  tray.bar:SetShown(show)
  tray.now:SetShown(show)
  tray.active:SetShown(show)
  tray.nextBtn:SetShown(show)
  tray.clear:SetShown(show)
  tray.hint:SetShown(show)
  if not show then
    for _, row in ipairs(rows) do row:Hide() end
    tray.empty:SetText(pet and "Pet Training+ hasn't identified this pet yet. Try again in a moment." or "Summon a pet to plan its build.")
    tray.empty:Show()
    return
  end
  tray.empty:Hide()

  -- target and budget
  local lvl, loy = P.Target(plan)
  local LN = ns.Loyalty and ns.Loyalty.NAMES or {}
  tray.level.value:SetText(tostring(lvl))
  tray.loyalty.value:SetText(LN[loy] or tostring(loy))
  local budget = P.Budget(plan) or 0
  local cost, unknown = P.Cost(plan)
  local bar = tray.bar
  local frac = budget > 0 and math.min(cost / budget, 1) or 0
  local over = cost > budget
  bar.fill:SetColorTexture(over and .62 or .20, over and .14 or .45, over and .12 or .70, 1)
  bar.fill:SetWidth(math.max(1, ((bar:GetWidth() or 300) - 2) * frac))
  bar.fill:SetShown(frac > 0)
  local _, _, spent = P.Cost(plan)
  bar.text:SetText(("%d / %d TP (%d spent + %d planned)%s%s"):format(cost, budget, spent, cost - spent,
    unknown > 0 and (" +" .. unknown .. " ?") or "", over and "  ·  over" or ""))
  tray.over = over
  local nowTotal, free = pet.tpTotal, pet.tpFree
  tray.now:SetText(("Now: Lv %s · %s TP total, %s spent, %s free"):format(pet.level or "?",
    nowTotal or "?", pet.tpSpent or "?", free or "?"))
  -- a pet can know four active abilities at once (pet trainer skills are passive, except Growl)
  local act = P.ActiveCount(plan)
  tray.activeOver = act > P.MAX_ACTIVE
  tray.active:SetText(("%sActive abilities %d/%d|r · %d rank%s to buy"):format(tray.activeOver and "|cffff5050" or "|cffcccccc",
    act, P.MAX_ACTIVE, P.Remaining(plan), P.Remaining(plan) == 1 and "" or "s"))

  -- next to buy
  local nb = P.NextBuy()
  if nb then
    tray.nextBtn.label:SetText(("Next: %s %d (%s TP)"):format(nameOf(nb.a), nb.r, ns.UpgradeCost(nb) or "?"))
    tray.nextBtn:Enable()
  elseif P.HasPlan() and P.Remaining(plan) > 0 then
    tray.nextBtn.label:SetText("Nothing in the plan can be trained right now")
  elseif P.HasPlan() then
    tray.nextBtn.label:SetText("Build complete")
  else
    tray.nextBtn.label:SetText("Click a rank below to start planning")
  end

  -- skills its family can learn: active abilities first, a line, then passive ones
  local active, passive = {}, {}
  for _, a in ipairs(P.Learnable(pet.fam)) do
    if P.IsPassive(a) then passive[#passive + 1] = a else active[#active + 1] = a end
  end
  items = {}
  for _, a in ipairs(active) do items[#items + 1] = a end
  if #active > 0 and #passive > 0 then items[#items + 1] = { divider = true } end
  for _, a in ipairs(passive) do items[#items + 1] = a end
  local maxOff = math.max(0, #items - #rows)
  if offset > maxOff then offset = maxOff end
  for i, row in ipairs(rows) do
    local a = items[i + offset]
    local divider = a and a.divider
    if divider then a = nil end
    row.a = a
    row.divider = divider
    row.line:SetShown(divider and true or false)
    row.divLabel:SetShown(divider and true or false)
    if divider then
      row:Show()
      row.icon:Hide(); row.name:SetText(""); row.cost:SetText("")
      for _, p in ipairs(row.pills) do p.r = nil; p:Hide() end
    elseif a then
      row:Show()
      row.icon:Show()
      row.icon:SetTexture(a.icon or 134400)
      row.name:SetText(nameOf(a))
      -- cost: a planned upgrade shows what it adds ("+10"); otherwise the TP of the rank the pet has, greyed
      local cur = P.Current(a)
      if P.PlannedRank(a, plan) then
        local up = P.UpgradeCost(a, plan)
        row.cost:SetText(up and (up == 0 and "|cffffffff free|r" or ("|cffffffff+" .. up .. "|r")) or "|cffffffff+?|r")
      elseif cur > 0 then
        local tp = ns.RankTP(a.rankBy[cur])
        row.cost:SetText(tp and ("|cff888888" .. tp .. "|r") or "")
      else
        row.cost:SetText("")
      end
      row.name:SetTextColor(P.IsPassive(a) and .75 or 1, P.IsPassive(a) and .75 or .82, P.IsPassive(a) and .75 or 0)
      -- four active abilities in the build: the other active ones are greyed out until one is dropped
      row.blocked = P.Blocked(a, plan)
      if row.blocked then row.name:SetTextColor(.45, .45, .45) end
      row.icon:SetDesaturated(row.blocked)
      row.icon:SetAlpha(row.blocked and .5 or 1)
      for k, p in ipairs(row.pills) do
        local r = a.rankBy[k]
        if r and k <= a.maxRank then
          H().stylePill(p, r)
          p:Show()
          -- ranks beyond the target pet level can't be reached, and a blocked fifth active ability: dimmed
          p:SetAlpha((row.blocked or P.OverLevel(r, plan)) and .35 or 1)
        else
          p.r = nil
          p:Hide()
        end
      end
    else
      row:Hide()
    end
  end
end
