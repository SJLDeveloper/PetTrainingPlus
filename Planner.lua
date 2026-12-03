-- Pet Training+ · build planner: one saved build per pet, planned against a training-point budget for a target pet
-- level and loyalty (by default the full-grown pet), and the next rank to buy to get there.
local _, ns = ...
local P = {}
ns.Plan = P

local try, clean = ns.try, ns.clean

P.LOYALTY_MAX = 6
P.DEFAULT_MAX_LEVEL = 60

-- The highest pet level: pets can't outlevel you, so the game's level cap.
function P.MaxPetLevel()
  local cap = GetMaxPlayerLevel and clean(try(GetMaxPlayerLevel))
  if type(cap) == "number" and cap > 0 then return cap end
  return P.DEFAULT_MAX_LEVEL
end

-- Total training points a pet has at a pet level and loyalty level: pet level × (loyalty − 1) (v1.9.3). A level-60
-- Best Friend has 300 (Warcraft Tavern's Forever guide) and a Rebellious pet has 0 (Shannon's level-27 Cat). v1.7.0
-- to v1.9.2 used level × loyalty, from a remembered "level 22 Unruly, 44 TP"; to confirm in game. Also used by
-- ns.Loyalty.LevelFromTP.
function P.TotalTP(level, loyalty)
  if not (level and loyalty) then return nil end
  return level * (loyalty - 1)
end

-- Pet trainer skills are passive except Growl; a pet can know only four active abilities at once (ConquestCapped's
-- Forever pet ability guide, Nov 29).
P.MAX_ACTIVE = 4
function P.IsPassive(a)
  return a.kind == "general" and a.key ~= "Growl"
end

-- Active abilities in the build: what the pet has, plus what the plan adds.
function P.ActiveCount(plan)
  plan = plan or P.Get()
  local n = 0
  for _, a in ipairs(ns.Abilities) do
    if not P.IsPassive(a) and (P.Current(a) > 0 or (plan and P.PlannedRank(a, plan))) then n = n + 1 end
  end
  return n
end

-- An active ability that isn't in the build while four already are: it can't be added (v1.9.4).
function P.Blocked(a, plan)
  plan = plan or P.Get()
  if P.IsPassive(a) or P.Current(a) > 0 or P.PlannedRank(a, plan) then return false end
  return P.ActiveCount(plan) >= P.MAX_ACTIVE
end

-- What a planned upgrade of one skill costs: the planned rank's TP minus the rank the pet has (nil: unknown).
function P.UpgradeCost(a, plan)
  local pr = P.PlannedRank(a, plan or P.Get())
  if not pr then return nil end
  local cur = P.Current(a)
  local tpNew = ns.RankTP(pr)
  local tpOld = cur > 0 and ns.RankTP(a.rankBy[cur]) or 0
  if not (tpNew and tpOld) then return nil end
  return math.max(0, tpNew - tpOld)
end

-- The current pet's record and plan (created on first use). nil with no pet, or a pet without a record yet.
function P.Record()
  return ns.pet and ns.pet.rec
end

function P.Get(rec)
  rec = rec or P.Record()
  if not rec then return nil end
  rec.plan = rec.plan or { ranks = {} }
  rec.plan.ranks = rec.plan.ranks or {}
  return rec.plan
end

-- Target pet level and loyalty: what the plan was set to, else the full-grown pet.
function P.Target(plan)
  local lvl = plan and plan.level or P.MaxPetLevel()
  local loy = plan and plan.loyalty or P.LOYALTY_MAX
  return lvl, loy
end

function P.SetTarget(level, loyalty)
  local plan = P.Get()
  if not plan then return end
  local maxL = P.MaxPetLevel()
  local curLvl = ns.pet and ns.pet.level or 1
  if level then plan.level = math.max(curLvl, math.min(maxL, level)) end
  if loyalty then plan.loyalty = math.max(1, math.min(P.LOYALTY_MAX, loyalty)) end
  if plan.level == maxL then plan.level = nil end
  if plan.loyalty == P.LOYALTY_MAX then plan.loyalty = nil end
  ns.Changed()
end

function P.Budget(plan)
  local lvl, loy = P.Target(plan)
  return P.TotalTP(lvl, loy)
end

-- Skills this pet's family can learn, in list order (general skills included).
function P.Learnable(fam)
  local out = {}
  for _, a in ipairs(ns.Abilities) do
    if ns.FamilyCanLearn(fam, a) == true then out[#out + 1] = a end
  end
  return out
end

-- The pet's current rank of a skill (0: it hasn't got it). The plan starts from here (v1.9.2).
function P.Current(a)
  return ns.pet and ns.pet.ranks and ns.pet.ranks[a.key] or 0
end

-- The planned rank of a skill: only a rank above what the pet already has counts as planned.
function P.PlannedRank(a, plan)
  plan = plan or P.Get()
  local n = plan and plan.ranks[a.key]
  if not n or n <= P.Current(a) then return nil end
  return a.rankBy[n]
end

function P.IsPlanned(r)
  local pr = P.PlannedRank(r.a)
  return pr ~= nil and pr == r
end

-- Plan rank r of its skill (nil: drop the skill from the plan). Clicking the planned rank again drops it.
function P.Toggle(r)
  local plan = P.Get()
  if not plan then return nil end
  local key = r.a.key
  -- the pet already has this rank or a higher one: nothing to plan (it's already in the build)
  if r.r <= P.Current(r.a) then return false end
  -- a fifth active ability: drop one first
  if P.Blocked(r.a, plan) then return false end
  if plan.ranks[key] == r.r then plan.ranks[key] = nil else plan.ranks[key] = r.r end
  ns.Changed()
  return plan.ranks[key] ~= nil
end

function P.Clear()
  local plan = P.Get()
  if not plan then return end
  plan.ranks = {}
  ns.Changed()
end

-- What the build costs (v1.9.2): the TP the pet has already spent on what it knows (the game's figure, so it matches
-- the pet bar; summed from its ranks if the game hasn't said), plus each planned upgrade. Training a higher rank
-- refunds the lower one, so an upgrade costs the difference.
-- Returns total, number of ranks whose cost isn't known yet, and the part already spent.
function P.Cost(plan)
  plan = plan or P.Get()
  if not plan then return 0, 0, 0 end
  local unknown = 0
  local spent = ns.pet and ns.pet.tpSpent
  if type(spent) ~= "number" then
    spent = 0
    for key, n in pairs(ns.pet and ns.pet.ranks or {}) do
      local a = ns.byKey[key]
      local r = a and a.rankBy[n]
      local tp = r and ns.RankTP(r)
      if tp then spent = spent + tp elseif r then unknown = unknown + 1 end
    end
  end
  local total = spent
  for key, n in pairs(plan.ranks) do
    local a = ns.byKey[key]
    local cur = a and P.Current(a) or 0
    local r = a and a.rankBy[n]
    if r and n > cur then
      local tpNew = ns.RankTP(r)
      local tpOld = cur > 0 and ns.RankTP(a.rankBy[cur]) or 0
      if tpNew and tpOld then total = total + math.max(0, tpNew - tpOld) else unknown = unknown + 1 end
    end
  end
  return total, unknown, spent
end

-- A planned rank the pet can't reach: it needs a higher pet level than the target.
function P.OverLevel(r, plan)
  local lvl = P.Target(plan or P.Get())
  local need = ns.RankLevel(r)
  return need ~= nil and need > lvl
end

-- For one skill: the rank to buy now towards its planned rank (the highest one between the pet's rank and the plan
-- that it can train right now), or nil.
function P.NextFor(a, plan)
  local pr = P.PlannedRank(a, plan)
  if not pr then return nil end
  local cur = ns.pet and ns.pet.ranks[a.key] or 0
  for k = pr.r, cur + 1, -1 do
    local r = a.rankBy[k]
    if r and ns.IsKnown(r) and ns.RankPetState(r) == "trainable" then return r end
  end
  return nil
end

-- The next rank to buy for the whole plan: the preferred skill first (the one just trained), then list order.
function P.NextBuy(prefer)
  local plan = P.Get()
  if not plan or not next(plan.ranks) then return nil end
  if prefer then
    local r = P.NextFor(prefer, plan)
    if r then return r end
  end
  for _, a in ipairs(ns.Abilities) do
    local r = P.NextFor(a, plan)
    if r then return r end
  end
  return nil
end

-- The next rank to buy, worked out once per frame and again whenever anything changes (each rank box asks).
P.version = 0
local origChanged = ns.Changed
ns.Changed = function(...)
  P.version = P.version + 1
  return origChanged(...)
end
local cacheT, cacheV, cacheR, cacheRec
function P.NextBuyCached()
  local now = GetTime and GetTime() or 0
  local rec = ns.pet and ns.pet.rec
  if now ~= cacheT or P.version ~= cacheV or rec ~= cacheRec then
    cacheT, cacheV, cacheRec = now, P.version, rec
    cacheR = P.NextBuy()
  end
  return cacheR
end

-- A plan with something still to buy (ranks the pet has reached no longer count).
function P.HasPlan()
  local plan = ns.pet and ns.pet.rec and ns.pet.rec.plan
  if not (plan and plan.ranks) then return false end
  for key in pairs(plan.ranks) do
    local a = ns.byKey[key]
    if a and P.PlannedRank(a, plan) then return true end
  end
  return false
end

-- Planned ranks still to buy (the pet hasn't got them yet): count.
function P.Remaining(plan)
  plan = plan or P.Get()
  local n = 0
  if not plan then return 0 end
  for key, rk in pairs(plan.ranks) do
    local a = ns.byKey[key]
    if a and P.Current(a) < rk then n = n + 1 end
  end
  return n
end
