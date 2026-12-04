-- Pet Training+ · Forever Bestiary (Pet Hunter) link: show a skill there as if you had clicked it in its Abilities tab.
-- Forever Bestiary keeps its functions private, so this opens its Abilities tab (its own /bestiary abilities) and
-- clicks the card of the ability, which runs exactly what a click of yours would.
local _, ns = ...
local B = {}
ns.Bestiary = B
local clean = ns.clean

local ADDON = "ForeverBestiaryPetHunter"

local function loaded()
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, v = pcall(C_AddOns.IsAddOnLoaded, ADDON)
    if ok then return v and true or false end
  end
  return IsAddOnLoaded and IsAddOnLoaded(ADDON) and true or false
end

function B.Available()
  return loaded() and SlashCmdList and SlashCmdList.FBPETHUNTER ~= nil
end

local function strip(s)
  s = clean(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return s:lower()
end

local function texts(frame, out, depth)
  for _, r in ipairs({ frame:GetRegions() }) do
    if r.GetText then
      local t = strip(r:GetText())
      if t and t ~= "" then out[#out + 1] = t end
    end
  end
  if depth < 1 then
    for _, c in ipairs({ frame:GetChildren() }) do texts(c, out, depth + 1) end
  end
  return out
end

-- The visible button in the Bestiary window whose own text is this ability's name.
local function findCard(names)
  local root = _G.FBPetHunterFrame
  if not root then return nil end
  local found
  local function scan(fr, depth)
    if found or depth > 14 then return end
    if not fr:IsVisible() then return end
    if fr:IsObjectType("Button") and fr:GetScript("OnClick") then
      for _, t in ipairs(texts(fr, {}, 0)) do
        if names[t] then found = fr; return end
      end
    end
    for _, c in ipairs({ fr:GetChildren() }) do scan(c, depth + 1) end
  end
  scan(root, 0)
  return found
end

-- Forever Bestiary's window is in the HIGH layer like ours, but our window (while Beast Training is open) and our
-- secure Train/close buttons are in higher layers. After a right-click its window goes above all of ours; a click on
-- our window, or closing the Bestiary, puts it back where it was.
local raised
local hooked = false
function B.BringToFront()
  local fb = _G.FBPetHunterFrame
  local ours = ns.UI and ns.UI.frame
  if not (fb and ours) then return end
  local act = ns.T and ns.T.ActionButton and ns.T.ActionButton()
  local top = (act and act:IsShown()) and act or ours
  if not raised then
    raised = { strata = fb:GetFrameStrata(), level = fb:GetFrameLevel() }
    if not hooked then
      hooked = true
      fb:HookScript("OnHide", function() B.SendBack() end)
    end
  end
  fb:SetFrameStrata(top:GetFrameStrata())
  fb:SetFrameLevel(math.min(top:GetFrameLevel() + 20, 9000))
  if fb.Raise then fb:Raise() end
end

function B.SendBack()
  local fb = _G.FBPetHunterFrame
  if not (raised and fb) then return end
  fb:SetFrameStrata(raised.strata or "HIGH")
  if raised.level then fb:SetFrameLevel(raised.level) end
  raised = nil
end

function B.ShowAbility(a)
  if not a then return end
  if not B.Available() then
    ns.Print("Forever Bestiary (Pet Hunter) is not loaded.")
    return
  end
  local names = { [a.key:lower()] = true }
  local loc = ns.AbilityName(a)
  if loc then names[loc:lower()] = true end
  local ok = pcall(SlashCmdList.FBPETHUNTER, "abilities")
  if not ok then ns.Print("Forever Bestiary could not open its Abilities tab."); return end
  local tries = 0
  local function attempt()
    tries = tries + 1
    local card = findCard(names)
    if card then
      pcall(card.Click, card, "LeftButton")
      B.BringToFront()
    elseif tries < 4 then
      ns.After(0.1, attempt)
    else
      B.BringToFront()
      ns.Print(("Opened Forever Bestiary's Abilities tab: %s isn't listed there."):format(loc or a.key))
    end
  end
  attempt()
end

-- ------------------------------------------------------------------ Tamed (v1.9.16)
-- Tamed (moody) also keeps its functions private. Its window, Tamed_MainWindow, lists the abilities taught by beasts
-- in a sidebar: a header button per ability (icon, name, "+"/"-"), which shows a row per rank ("Rank 3") when clicked.
-- So: open the window (/tamed toggles it: only when it's closed), click the ability's header if it's collapsed,
-- then click its rank's row. Abilities taught by pet trainers (Growl, Great Stamina, resistances…) aren't in Tamed.
local TM = {}
ns.Tamed = TM
local TADDON = "Tamed"

local function tamedLoaded()
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, v = pcall(C_AddOns.IsAddOnLoaded, TADDON)
    if ok then return v and true or false end
  end
  return IsAddOnLoaded and IsAddOnLoaded(TADDON) and true or false
end

function TM.Covers(a) return a and a.kind ~= "general" or false end

function TM.Available()
  return tamedLoaded() and SlashCmdList and SlashCmdList.TAMED ~= nil
end

local function ownTexts(fr)
  local out = {}
  for _, r in ipairs({ fr:GetRegions() }) do
    if r.GetText then
      local t = strip(r:GetText())
      if t and t ~= "" then out[#out + 1] = { r = r, t = t } end
    end
  end
  return out
end

-- the ability's header button in Tamed's sidebar, and its "+"/"-" text
local function findHeader(names)
  local root = _G.Tamed_MainWindow
  if not root then return nil end
  local found, sign
  local function scan(fr, depth)
    if found or depth > 16 then return end
    if fr:IsObjectType("Button") and fr:GetScript("OnClick") then
      local hit, s = false, nil
      for _, x in ipairs(ownTexts(fr)) do
        if names[x.t] then hit = true end
        if x.t == "+" or x.t == "-" then s = x.t end
      end
      if hit and s then found, sign = fr, s; return end
    end
    for _, c in ipairs({ fr:GetChildren() }) do scan(c, depth + 1) end
  end
  scan(root, 0)
  return found, sign
end

-- the rank's row under the header's group ("Rank 3", in any language: the number at the end)
local function findRankRow(header, n)
  local group = header and header:GetParent()
  if not (group and n) then return nil end
  local found
  local function scan(fr, depth)
    if found or depth > 8 then return end
    if fr ~= header and fr:IsObjectType("Button") and fr:GetScript("OnClick") then
      for _, x in ipairs(ownTexts(fr)) do
        local num = tonumber(x.t:match("(%d+)$"))
        if num == n then found = fr; return end
      end
    end
    for _, c in ipairs({ fr:GetChildren() }) do scan(c, depth + 1) end
  end
  scan(group, 0)
  return found
end

-- scroll Tamed's sidebar so the header is near the top (best effort)
local function scrollTo(fr)
  local p = fr:GetParent()
  while p and not (p.IsObjectType and p:IsObjectType("ScrollFrame")) do p = p:GetParent() end
  if not (p and p.GetScrollChild and p.SetVerticalScroll) then return end
  local child = p:GetScrollChild()
  local ct, ft = child and clean(child:GetTop()), clean(fr:GetTop())
  local range = clean(p:GetVerticalScrollRange()) or 0
  if ct and ft then p:SetVerticalScroll(math.max(0, math.min(range, ct - ft - 4))) end
end

function TM.ShowAbility(a, r)
  if not a then return end
  if not TM.Available() then
    ns.Print("Tamed is not loaded.")
    return
  end
  local loc = ns.AbilityName(a) or a.key
  if a.kind == "general" then
    ns.Print(("%s is taught by pet trainers, so Tamed doesn't list it."):format(loc))
    return
  end
  local names = { [a.key:lower()] = true, [loc:lower()] = true }
  local win = _G.Tamed_MainWindow
  if not (win and win:IsShown()) then
    if not pcall(SlashCmdList.TAMED, "") then ns.Print("Tamed could not open its window."); return end
  end
  local n = r and r.r
  local tries, expanded = 0, false
  local function attempt()
    tries = tries + 1
    local header, sign = findHeader(names)
    if not header then
      if tries < 6 then ns.After(0.1, attempt); return end
      ns.Print(("Opened Tamed: %s isn't listed there."):format(loc))
      return
    end
    if sign == "+" and not expanded then
      expanded = true
      pcall(header.Click, header, "LeftButton")
      ns.After(0.1, attempt) -- Tamed lays the rank rows out on its next refresh
      return
    end
    pcall(scrollTo, header)
    if not n then
      local row = findRankRow(header, 1)
      if row then pcall(row.Click, row, "LeftButton") end
      TM.BringToFront()
      return
    end
    local row = findRankRow(header, n)
    if row then
      pcall(row.Click, row, "LeftButton")
      TM.BringToFront()
    elseif tries < 6 then
      ns.After(0.1, attempt)
    else
      TM.BringToFront()
      ns.Print(("Opened %s in Tamed: it has no rank %d there."):format(loc, n))
    end
  end
  attempt()
end

-- above our window and buttons, like Forever Bestiary (v1.3.0); back when our window is clicked or Tamed closes
local tRaised, tHooked
function TM.BringToFront()
  local tw = _G.Tamed_MainWindow
  local ours = ns.UI and ns.UI.frame
  if not (tw and ours) then return end
  local act = ns.T and ns.T.ActionButton and ns.T.ActionButton()
  local top = (act and act:IsShown()) and act or ours
  if not tRaised then
    tRaised = { strata = tw:GetFrameStrata(), level = tw:GetFrameLevel() }
    if not tHooked then
      tHooked = true
      tw:HookScript("OnHide", function() TM.SendBack() end)
    end
  end
  tw:SetFrameStrata(top:GetFrameStrata())
  tw:SetFrameLevel(math.min(top:GetFrameLevel() + 20, 9000))
  if tw.Raise then tw:Raise() end
end

function TM.SendBack()
  local tw = _G.Tamed_MainWindow
  if not (tRaised and tw) then return end
  tw:SetFrameStrata(tRaised.strata or "HIGH")
  if tRaised.level then tw:SetFrameLevel(tRaised.level) end
  tRaised = nil
end

-- ------------------------------------------------------------------ which one (v1.9.16)
-- opts.lookup: "bestiary" or "tamed". Unset, or the chosen one not loaded: whichever is (Forever Bestiary first).
local L = {}
ns.Lookup = L
L.SOURCES = {
  bestiary = { mod = B, name = "Forever Bestiary", short = "Bestiary" },
  tamed = { mod = TM, name = "Tamed", short = "Tamed" },
}
L.ORDER = { "bestiary", "tamed" }

function L.AvailableList()
  local out = {}
  for _, k in ipairs(L.ORDER) do if L.SOURCES[k].mod.Available() then out[#out + 1] = k end end
  return out
end
function L.Current()
  local want = ns.db and ns.db.opts and ns.db.opts.lookup
  if want and L.SOURCES[want] and L.SOURCES[want].mod.Available() then return want end
  return L.AvailableList()[1]
end
function L.Available() return L.Current() ~= nil end
-- whether the chosen one has a page for this skill (v1.9.20): Tamed lists only skills learned from beasts
function L.Covers(a)
  local k = L.Current()
  if not (k and a) then return false end
  local m = L.SOURCES[k].mod
  return not m.Covers or m.Covers(a)
end
function L.Name() local k = L.Current(); return k and L.SOURCES[k].name end
function L.Short() local k = L.Current(); return k and L.SOURCES[k].short end
function L.Show(a, r)
  local k = L.Current()
  if not k then
    ns.Print("Neither Forever Bestiary nor Tamed is loaded.")
    return
  end
  L.SOURCES[k].mod.ShowAbility(a, r)
end
function L.SendBack()
  B.SendBack()
  TM.SendBack()
end
-- set ("bestiary"/"tamed") or, with no argument, switch to the next loaded one; returns the one now in use
function L.Set(k)
  if not ns.db then return end
  if k == nil then
    local list, cur = L.AvailableList(), L.Current()
    for i, x in ipairs(list) do if x == cur then k = list[i % #list + 1] end end
    k = k or list[1]
  end
  if not (k and L.SOURCES[k]) then return L.Current() end
  ns.db.opts.lookup = k
  if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
  return L.Current()
end
