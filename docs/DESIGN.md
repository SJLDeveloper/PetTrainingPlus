# WoW Pet Training+ design doc

**Current version: 1.9.20** (public releases: 1.8.1, 1.9.20) · last updated 2026-12-03.

This document records how the addon works and why it was built that way. It is updated with every push (see
[Maintenance](#maintenance)). When code and this doc disagree, trust the code, then fix the doc.

---

## 1. Purpose

Pet Training+ replaces the hunter **Beast Training** window in **WoW: Forever** (Interface 16001,
`WOW_PROJECT_CAMELOT`). Blizzard's window is buggy and doesn't show what you know. Pet Training+:

- shows every pet skill on one line with all its ranks grouped together;
- marks, for each rank, whether you (the hunter) know it, whether the summoned pet has it or can use it, and whether
  you could get it now;
- logs which creature taught you each skill and rank, at the moment you learn it, along with every tame;
- opens any skill in Forever Bestiary (Pet Hunter) with a right-click;
- shows pet loyalty, and records data so it can estimate the time to the next loyalty level.

Owner: Shannon (GitHub `SJLDeveloper`). Repo: public, https://github.com/SJLDeveloper/PetTrainingPlus. MIT licence.

---

## 2. Repo layout and workflow

| Path | What |
|---|---|
| `PetTrainingPlus.toc` | Interface 16001, version, SavedVariables, load order |
| `Data.lua` | Generated skill/rank table, with hand corrections |
| `Core.lua` | Helpers, saved data, hunter knowledge, pet reading, rank states, learn log, tames, slash commands |
| `Trainer.lua` | Beast Training: reading it, the framed layout, the secure Select/Train buttons |
| `Bestiary.lua` | Forever Bestiary and Tamed links, and which one is used (`ns.Lookup`) |
| `Loyalty.lua` | Loyalty display and the loyalty recorder |
| `Planner.lua` | Build planner logic (`ns.Plan`): per-pet plans, TP budget, cost, next rank to buy |
| `UI.lua` | The window: skill list, detail panel, log tab, pet bar, framing, ESC handling |
| `PlanUI.lua` | The build plan tray (a side panel to the right of the window) |
| `tests/mock.lua`, `tests/run.lua` | Mock WoW API and the test run (`lua5.1 tests/run.lua`) |
| `docs/DESIGN.md` | This document (not shipped in the release zip) |
| `CLAUDE.md` | Standing instructions for Claude sessions working on this repo (not shipped) |
| `README.md`, `LICENSE` | User-facing description and credits; MIT plus data credits |
| `CHANGELOG.md` | Release notes per public version (not shipped; pasted into CurseForge) |

Load order (toc): Data, Core, Trainer, Bestiary, Loyalty, Planner, UI, PlanUI. Every file shares the addon namespace
`ns`. The modules are `ns.T` (Trainer), `ns.B` (Bestiary), `ns.Loyalty`, `ns.Plan`, and `ns.UI`. The tests load the
files in the toc's order (v1.9.0), so a new file can't be left out of them.

**Places the code lives:**
- Cloud session working copy: `/home/claude/pettrainingplus`. Commits and pushes are made from here.
- Device clone: `Projects/WoW Extension Projects/PetTrainingPlus`, its own repo, used only for this project. It pulls after
  every push.
- Installed addon: `…/World of Warcraft/_forever_/Interface/AddOns/PetTrainingPlus`. Copied from the device clone after
  every push.
- Saved data: `…/_forever_/WTF/Account/XANTHIPPE39/SavedVariables/PetTrainingPlus.lua` (account-wide), plus
  `…/WTF/Account/XANTHIPPE39/91/<Char-Realm>/SavedVariables/PetTrainingPlus.lua` (per character; the hunter is
  Censuh-Brightmane). WoW writes these on logout or `/reload` only.

**Release steps, in order:**
1. Run the tests. They must all pass.
2. Bump `## Version` in the toc.
3. Update this doc.
4. Commit and push.
5. Pull on the device.
6. Copy the addon files to AddOns.
7. Build `PetTrainingPlus-<version>.zip` in the device clone. The zip is git-ignored. It holds the toc, the `.lua`
   files, README and LICENSE inside a `PetTrainingPlus/` folder; no tests, no docs. Delete the previous zip.

**Public releases** (from v1.8.1):
- Tag the release commit `vX.Y.Z` and create a GitHub release with the zip attached (REST API: GraphQL is not
  available from Claude sessions, so `gh release` doesn't work; use `gh api repos/SJLDeveloper/PetTrainingPlus/releases`
  and upload the asset to `uploads.github.com`).
- Build the release zip from the tagged commit (`git archive`), so it matches the tag exactly.
- Add the version's notes to `CHANGELOG.md`; that text goes in CurseForge's changelog field.
- Shannon uploads the zip to CurseForge.
- A commit that changes only docs or release notes doesn't change the addon, so it keeps the version.
- Creating the release through the REST API with `tag_name` + `target_commitish` makes the tag on GitHub too, which
  works where `git push` of a tag is refused (403) from a Claude session (v1.9.20). v1.8.1 was tagged only in the
  device clone, never on GitHub; v1.9.20 is the first GitHub release.
- Keep `CHANGELOG.md` newest first; check the order before a release (it was found out of order at v1.9.20).

Device-side git needs delete permission on the Projects folder, asked for once per session. Without it, pulls leave lock
files and half-replaced files behind; after granting it, `git reset --hard origin/main` fixes that.

**Commit conventions:**
- Message title is user-facing and ends with the version, e.g. "Blue ranks: … (v1.6.0)".
- Author is Shannon.
- Trailers: `Co-Authored-By` and `Claude-Session`.

---

## 3. What an addon can and can't do with Beast Training

These are the hard constraints the whole design rests on. Reread them before proposing a change to the training flow.

### Forever's own UI source
Blizzard's Forever UI code is mirrored at https://github.com/Gethe/wow-ui-source, branch **`forever`**. Read it before
guessing at frame names or behaviour:
- Beast Training: `Interface/AddOns/Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua`, plus
  `Blizzard_TrainerUI_Camelot.lua` and `Blizzard_TrainerUI.xml`.
- Pet API: `Blizzard_APIDocumentationGenerated/PetInfoDocumentation.lua`.

### Facts about Blizzard's window
- `ClassTrainerFrame` is a ButtonFrameTemplate. It is toplevel, **movable**, MEDIUM strata, and a UI panel (area
  "left").
- Pet trainers have no categories, so the list is flat and sorted by service index.
- The `ScrollBox` (302×330, HIGH strata) has 47-pixel rows, so only about **7 rows exist at a time**. The sizes come from
  globals that `ClassTrainerFrame_Update` re-applies on every update.
- Each row button has `GetID()` = service index and `.displayIndex`. `OnClick` runs
  `ClassTrainer_SetSelection(self.displayIndex)`. The row's texts are `name` and `nameSubText` "(Rank n)".
- The scroll bar arrows react to **OnMouseDown only**, so a secure "click" can't scroll the list.
- Train runs `BuyTrainerService(displayIndexToSkillIndex[selectedService])`. The selected row doesn't have to be on
  screen.
- `selectedService` is set only by:
  - a row click;
  - `ClassTrainer_SelectNearestLearnableSkill` on show;
  - gamepad navigation;
  - the `TRAINER_DESCRIPTION_UPDATE` handler. **That event never fires after `SelectTrainerService` on Forever** (tested
    in game, Nov 21), so this route is closed.
- "available" only means the pet's level is met. Ranks the pet can't afford are listed as available too.

### Taint rules (found in game by the Forever Hunter Pets and Hunter Pet Trainer authors, MIT)
- These taint the trainer, after which Train is blocked for the session: `BuyTrainerService`,
  `ClassTrainer_SetSelection`, ScrollBox APIs, and writing anything Blizzard's trainer code reads (row height, list
  height, scroll position, selection).
- `SetTrainerServiceTypeFilter` is safe. Pass **booleans**, not 1/0.
- `SelectTrainerService` changes only the game's selection, not the window's.
- **What works:** a `SecureActionButtonTemplate` button with `type="click"`. Press 1 has `clickbutton` = the row and
  selects it untainted; press 2 has `clickbutton` = `ClassTrainerTrainButton` and trains it.
- `issecurevariable(ClassTrainerFrame, "selectedService")` tells whether the window's selection is still clean.
- **Anchoring protects (v1.8.2).** Any frame a secure frame is anchored to becomes protected, and so does everything
  that frame is anchored to, down the chain. In combat a protected frame can't be shown, hidden, moved or rescaled.
  Until v1.8.1 the secure buttons were anchored to our window (and our window to Blizzard's), so in combat both windows
  were locked: closing Beast Training mid-fight left Pet Training+ on screen, and its secure X still pointed at
  Blizzard's closed window, dead until `/reload` (Shannon, Dec 3; `PetTrainingPlusFrame:IsProtected()` printed `true`
  in combat). **Never anchor a secure frame to our window or to Blizzard's.** See §7.

### Proven impossible on Forever (don't retry)
Drawing Blizzard's list without its window. v1.4.0–1.4.3 tried four ways:
- alpha 0 on the window with `SetIgnoreParentAlpha` on the list;
- HIGH strata on the list and its rows;
- re-applying row alpha;
- alpha 0 on every other part of the window.

Each time, `/ptp debug` showed the list and its rows in place, shown, opaque, HIGH, and nothing was drawn. **The design
therefore keeps Blizzard's window, untouched, as part of the layout** (see §7).

### Other engine facts
- Forever runs on the modern engine: `C_SpellBook`, `C_Spell`, `C_TooltipInfo`, `C_PetInfo`, `C_StableInfo`. The old
  Craft API is gone.
- In combat many values are secret (`issecretvalue`). `ns.clean` turns them into nil, and pet reads are deferred until
  `PLAYER_REGEN_ENABLED`.
- Beast Training (spell 5149) opens `ClassTrainerFrame` with no NPC and with `ClassTrainerFrameTrainingPointsLabel`
  visible. That is how `T.IsBeastTraining` tells it from an NPC trainer.
- Rows are read with `GetTrainerServiceInfo` and `GetTrainerServiceCost`. `C_TooltipInfo.GetTrainerService(i).id` is the
  pet rank's spell ID.
- The list holds only ranks the hunter knows **and** the current pet's family can learn.

---

## 4. Data model

### Data.lua (shipped)
Data.lua is generated, then hand-corrected. Sources:
- rank spell IDs from HunterTools-Forever (MIT);
- icons, kinds, families, levels and TP costs from Forever Hunter Pets (MIT).

Each entry looks like this:

```lua
{ key = "Bite", icon = 132278, kind = "tame" | "general", fam = { familyIDs }, ranks = {
    { r = 1, pet = <pet spell ID>, hunter = <hunter spell ID>, lvl = <pet level>?, tp = <TP>? }, ... } }
```

- `key` is the English name. It is the identity everywhere: saved data, the Bestiary link, `famCan`.
- `kind = "general"` means a pet trainer teaches it and every family can learn it (Growl, the resistances).
- `fam` is complete for the families it lists. An empty `fam` on a `tame` skill means unknown.
- `pet` is the spell in the pet's spellbook; `hunter` is the spell the hunter learns, which carries the learn message's
  link.
- **Every rank has `lvl` and `tp`** (v1.9.3; before, only 28 of 152 had a cost). Sources: ConquestCapped's WoW
  Forever pet ability guide (every Forever ability and rank, pet level and TP; checked by them against Petopia Forever
  and Wowhead Forever, Nov 29) and Tentonhammer's classic tables for the pet trainer skills (Great Stamina and Natural
  Armor ranks 6-10: 75/100/125/150/185 and 50/75/100/125/150; resistances 3-4: 45/90). Checked against the 48 costs
  Beast Training had shown in Shannon's game: 46 matched; the other 2 (Claw 4, Scorpid Poison 2 recorded as 0) were
  a reading bug, fixed (§7).
- Forever's new family abilities (Swipe, Web, Tendon Rip, Savage Rend, Pinch, Dismember, Dust Cloud, Mine!,
  Trickster's Dance, Thunderstomp 4) cost 0 TP. Growl is free at every rank.
- `ns.RankTP` prefers the shipped `tp`, then what Beast Training showed (`db.meta`); `ns.RankLevel` prefers `db.meta`.
- Not in the data: Sonic Blast and Lava Breath (no spell IDs yet).

**Hand corrections (v1.1.1, from Shannon's live play):**
- Dash: Wolf, Cat, Boar, Tallstrider, Hyena.
- Dive: Carrion Bird, Bat, Owl, Wind Serpent.
- Prowl: Cat only.
- Thunderstomp: Gorilla only.
- Shell Shield: Turtle only.
- Harass: removed and left as a commented stub. It is a relic in the game files, has no family, and can't be learned or
  taught.
- Cobra Reflexes (v1.7.5): removed and left as a commented stub, because it isn't available in Forever (Shannon, in
  game). v1.1.1 had added it as a pet-trainer skill for every family at pet level 30.
- Removing a skill is safe for saved data: every lookup by skill name (`ns.byKey`) checks for a missing skill, so old
  log entries or known ranks for it are ignored, and its learn messages no longer match.

Core builds index tables at load: `ns.byKey`, `ns.byPet`, `ns.byHunter`. Each ability gets `a.rankBy[r]`, `a.famSet`
and `a.maxRank`, and each rank gets `r.a` pointing back to its ability.

### SavedVariables

**`PetTrainingPlusDB`** (account-wide):

| Key | Shape | Meaning |
|---|---|---|
| `meta` | `[petSpellID] = { lvl, tp }` | level and full TP cost as Beast Training showed them; wins over Data.lua |
| `famCan` | `[familyID] = { [key] = true }` | seen as learnable by that family (Beast Training list or pet spellbook) |
| `famNames` | `[familyID] = name` | family names in the client's language |
| `locNames` | `[lowercase local name] = key` | localized skill names → English key |
| `creatures` | `[npcID] = { name, teaches = {key=rank}, t }` | what each tamed creature knew |
| `opts` | `replace=true, layout?, freeOffset?, lookup?, autoOpen=true, showTames=true, filter="all", petOnly=true, scale=1.3, planOpen?` | settings (`lookup`: bestiary/tamed, v1.9.16; `layout`: framed/side/free, v1.9.11; `freeOffset`: Free layout's offset from Blizzard's window; `planOpen`: the build plan tray is open) |
| `pos` | `{ point, rel, x, y }` | window position on its own. (`trainerPos` is a leftover from before v1.5: while attached, dragging moves Blizzard's window, so it is no longer written; reset clears it) |
| `blizzPos` | `{ point, rel, x, y }` | where you last dragged Blizzard's Beast Training window (Framed, Side by side), on UIParent; put back when it opens (v1.9.13) |
| `loyalty` | see §10 | loyalty recorder |
| `directWorked`, `directNoEvent` | counters | direct-select attempts (v1.3.2; it skips itself after two "no event" results) |

**`PetTrainingPlusCharDB`** (per character):

| Key | Shape | Meaning |
|---|---|---|
| `known` | `[key] = { [rank] = { t, src } }` | ranks the hunter knows. `src` is `learned`, `trainer` or `training` (read from Beast Training, learned before logging) |
| `scanned` | `[familyID] = time` | last *complete* Beast Training read with a pet of that family |
| `pets` | `[id] = { id, name, fam, guid, guidSession?, petNumber?, origin, level, firstSeen, lastSeen, retired?, plan? }` | pet records. `plan = { ranks = { [key] = rank }, level?, loyalty? }` (v1.9.0; nil level/loyalty = the full-grown pet) |
| `petSeq` | number | next pet record ID |
| `log` | list, newest last, capped at 1000 | `learn` and `tame` entries |

Migration: v1.2 turned the old `filter = "pet"` into `petOnly = true`.

---

## 5. Core logic (Core.lua)

### Helpers
- `ns.clean(v)`: turns secret values into nil.
- `ns.try(fn, …)`: pcall that returns the cleaned results.
- `ns.api(tbl, name)`: safe lookup of a namespaced function.
- `ns.After`, `ns.Debounce(key, sec, fn)`: timers.
- `ns.On(event, fn)`: one event frame dispatching to many handlers.
- `ns.Changed()`: the one debounced (0.15 s) refresh. It rebuilds the learn index, then `UI.Refresh` and `T.Refresh`.
  **Anything that changes state calls `ns.Changed()`**; nothing refreshes the UI directly.

### Can this family learn this skill? `ns.FamilyCanLearn(fam, a)` → true / false / nil
1. A `general` skill: yes.
2. No family given: nil.
3. The family is in the shipped `fam`: yes.
4. The family is in `famCan`, seen in game: yes.
5. The shipped `fam` is not empty: no (the shipped lists are complete).
6. Otherwise nil, meaning nobody knows yet.

### What the hunter knows: `ns.HunterRankState(r)`
- `known`: the rank is in `char.known`.
- `missing`: not known, and a complete Beast Training read was done with a family that can learn it. Beast Training
  lists every rank you know for that family, so a rank absent from the list is one you don't have.
- `unverified`: not known, and not yet checked.

`ns.CanObtain(r)` (v1.6.0, "blue"): true when you don't know the rank and your level ≥ the rank's pet level
(`ns.RankLevel`). The logic: hunters can tame beasts up to their own level, so a beast of that level that knows the rank
is tameable; for trainer skills, a pet trainer teaches it. It returns nil while the rank's level is unknown, and is
refreshed on `PLAYER_LEVEL_UP`.

### The summoned pet: `ns.ReadPet()`
Reads name, family (`UnitCreatureFamily`), level, spellbook ranks (`ns.ReadPetSpells`, falling back to `IsSpellKnown`
rank by rank), and TP (`C_PetInfo.GetPetTrainingPoints`). Then:
- every rank in the spellbook goes into `famCan`;
- the pet is matched to its record (`ns.FindPetRecord`, v1.9.10) in this order:
  1. **its `petNumber`**, Forever's lasting pet ID, from `C_StableInfo.GetStablePetInfo(1)` (slot 1 is the current
     pet, as in Forever's own stable window), used only when slot 1's name is the summoned pet's (`ns.CurrentPetNumber`).
     Confirmed in game (Dec 3): Shannon's Spider gave 2379119 before and after a relog, with `creatureID` 2563, the
     Plains Creeper it was tamed from.
  2. **its GUID tail, only if seen this session** (`rec.guidSession == ns.SESSION`; a reload starts a new session).
     Covers a rename within the session when `petNumber` isn't available.
  3. **its name and family**: records with a tame origin first, then the most recently seen. Never a record with a
     different `petNumber`.

  The record's name follows renames, and the record learns its `petNumber` and this session's GUID.
  **The GUID tail is not a lasting ID in Forever:** it changes between sessions (Shannon's Spider: `4FB0863A6E` at
  15:40, `31DC673EB4` at 18:26) and old tails turn up on other pets (two different spiders share `E6F3C72F59`).
  v1.9.7 trusted it across sessions (after Shannon had understood Forever to lock it), so the Spider got a new, empty
  record (#45): "tamed before Pet Training+" on its Bite 5. Before v1.9.7 the name came first, which worked here but
  let a pet renamed to another pet's name take that pet's record; `petNumber` now handles both.

Pet GUIDs on Forever use the generic creature ID 165189, so **the GUID can't tell you what creature the pet was**.
Re-read triggers: `UNIT_PET`, `PET_BAR_UPDATE`, `SPELLS_CHANGED`, `UNIT_PET_TRAINING_POINTS`, pet `UNIT_LEVEL` and
`UNIT_NAME_UPDATE`. The read waits for combat to end.

**Training points:** total TP = pet level × (loyalty level − 1) (v1.9.3, `ns.Plan.TotalTP`). A level-60 Best Friend
has 300 (Warcraft Tavern's Forever guide) and a Rebellious pet has 0 (Shannon's level-27 Cat). v1.7.0-1.9.2 used
pet level × loyalty, from a remembered "level-22 Unruly pet with 44 TP"; that reading is now thought to have been a
Submissive pet. To confirm with a few pet-bar totals.

### Rank state for the summoned pet: `ns.RankPetState(r)`
Checked in this order:

| State | When |
|---|---|
| `nopet` | no pet summoned |
| `has` | the pet's rank of this skill = r |
| `below` | the pet has a higher rank |
| `family` | `FamilyCanLearn` is false |
| Beast Training open with this rank listed (`T.LiveRow`): | |
| `tp` | listed as "available", but its TP cost > free TP. v1.3.3: Blizzard's "available" ignores TP. **Only a cost above 0 is checked** (v1.9.9), as Blizzard does (`if isPetSkill and moneyCost > 0` in Blizzard_TrainerUI.lua): free ranks (Growl, Forever's family abilities) train even with a new pet's negative free TP; before, 0 > a negative free TP blocked them |
| `trainable` | listed as "available" and affordable |
| `level` / `tp` | listed as not available: pet level too low, else TP |
| Otherwise, from saved data: | |
| `unlearned` | the hunter doesn't know the rank |
| `famunknown` | `FamilyCanLearn` is nil |
| `level` | the pet's level is below the rank's level |
| `tp` | `UpgradeCost` > 0 and > free TP (v1.9.9) |
| `trainable` | anything else |

`ns.UpgradeCost(r)`: the live Beast Training cost if there is one, else the rank's TP minus the TP of the rank the pet
already has. Training a higher rank refunds the lower one.

---

## 6. Colours: one rank box, one or two states (UI.lua `rankStyle`)

What the pet has wins over what you know. `rankStyle(r)` returns a key, the pet state, a detail, and an optional
**second key** for stripes.

| Box | Colour | Rule |
|---|---|---|
| `has` | bright green, white number | the pet has this rank |
| `has` + stripes | green box, stripes in your own colour | the pet has it and you **haven't learned it**, e.g. right after a tame. Stripes are blue (could get it), red (missing) or grey (unverified) (v1.6.1) |
| `below` | dim green | the pet has a higher rank |
| `trainable` | yellow-green, thick border | you know it and the pet can train it now |
| `known` | gold | you know it |
| `obtainable` | blue | you don't know it, and `CanObtain` is true (v1.6.0) |
| `missing` | dark red | you don't know it; confirmed by a complete Beast Training read |
| `unknown` | grey | you don't know it; not yet verified |

Stripes are 4 rotated bands (`SetRotation(π/4)`), clipped to the 17×17 box with `SetClipsChildren`. The number sits on
a separate frame above them. Legend labels: Known, Pet has, Trainable, Can get, Not learned, Not seen.

Rank tooltip (`UI.RankTooltip`):
- the spell tooltip;
- how and when you learned the rank (source creature, the pet you had then, where);
- the striped message: "fight alongside it and you'll learn it";
- the blue message: "tame a beast of level N or higher that knows it", or "a pet trainer teaches it";
- level and TP;
- the pet's state.

---

## 7. Beast Training integration (Trainer.lua + UI.lua)

### The framed layout (v1.5.0, Shannon's design)
Blizzard's window is left **exactly as Blizzard draws it**: no alpha, strata, size or scroll changes. Pet Training+
attaches to its right edge, and one border is drawn behind both windows:
- `UI.AttachToTrainer(tf, framed)` puts our window's TOPLEFT on Blizzard's TOPRIGHT, +12 px when framed and +6 px
  otherwise, in HIGH strata (MEDIUM, like Blizzard's window, until v1.9.14; HIGH puts it over bags and other addons'
  windows, as on its own). It is toplevel and raised to the front of its layer on show. Blizzard's window stays MEDIUM
  (never touched); the backing border is LOW, behind both, and the secure buttons DIALOG, above.
- `UI.SetFramed(on)` draws the backing frame `PetTrainingPlusFrameBack`, in LOW strata. It runs from Blizzard's top-left
  to our bottom-right, or down to Blizzard's bottom if that window is taller. It takes mouse clicks, so clicks between the
  two windows don't fall through to the world.
- Window scale is 1.3 by default (about +4 points of text, from v1.2.0). It is capped by the screen height and, while
  attached, by the room to the right of Blizzard's window.
- Dragging our window while attached calls `ClassTrainerFrame:StartMoving()`, which works because Blizzard marks it
  movable; ours follows. On its own, our window drags itself and remembers `db.pos`. No dragging in combat, because the
  secure buttons hang on the window.
- **Remembered spots (v1.9.13):** Blizzard opens its window at its usual UI-panel spot every time, so before v1.9.13 a
  Framed or Side by side drag was forgotten on the next open. Now the drag saves Blizzard's window's point
  (`db.blizzPos`), and `UI.AttachToTrainer`, on the first attach of each open (0.05 s after TRAINER_SHOW, after
  Blizzard placed it), notes its usual spot (`UI.blizzHome`) and moves it to `blizzPos` (ClearAllPoints + SetPoint on
  UIParent; not in combat). This is the one write to Blizzard's window besides StartMoving: position only, never
  alpha, strata, size, scroll or selection. Blizzard's panel manager can still move it (opening another left-side
  panel), and then it stays there until the next open. **Needs an in-game check that Train still works after a
  restored position** (nothing Blizzard's trainer code reads is written, so it shouldn't taint).
- **Reset layout** (title bar, left of Build plan; `/ptp resetlayout`; v1.9.13): Framed, default scale
  (`opts.scale = nil`), every saved spot cleared (`pos`, `trainerPos`, `blizzPos`, `freeOffset`) and, while Beast
  Training is open, Blizzard's window put back at `blizzHome`; then the window reopens (`UI.SwitchLayout`). Not in
  combat. `/ptp resetpos` clears the spots only, keeping layout and size.
- **Layouts** (`T.Layout()`, `opts.layout`; v1.9.11): the "Layout: …" button next to the tabs cycles, and `/ptp
  replace`, `/ptp dock`, `/ptp free` set:
  - **Framed** (default): one border round both (`T.WrapMode()`);
  - **Side by side**: two windows, ours at Blizzard's top-right +6;
  - **Free** (a user's request on CurseForge, Dec 3): Pet Training+ wherever you drag it, at its own scale (not capped
    by the room beside Blizzard's window; only by the screen height), hanging on Blizzard's window at the saved offset
    `opts.freeOffset` (TOPLEFT on its TOPRIGHT, in our own scale's units: `x = left − tf.right × te/fe`), so it
    follows that window when you or another addon (BlizzMove, MoveAnything) move it. Dragging moves only our window
    and saves the offset (`saveFreeOffset`). It still opens and closes with Beast Training, and the secure buttons
    follow it (v1.8.2 tracker). Pet Training+ never scales Blizzard's window.
  Before v1.9.11 the setting was `opts.replace` (true/false), still read when `opts.layout` is unset.
  Switching (`UI.SwitchLayout`, the button and `/ptp` both) with Beast Training open closes and reopens our window
  (`f:Hide(); f:Show()`, so OnShow lays it out again), not in combat (v1.9.12). Switching in place, Framed to Free left
  it half drawn in-game (only the rank pills and the secure buttons showed) until the next open; the exact cause wasn't
  found, and reopening fixed it.

### Closing (v1.9.15)
- `T.EndBeast` closes our window first (`UI.OnTrainerClosed`, which hides it before anything else), then the glow,
  border, filters, Train and warning. Every step runs through `ns.Safe(what, fn, ...)` (Core.lua): a pcall, so one
  failure can't stop the rest; each step's first error is printed in chat once a session ("error (close: …), please
  report it"). If placing the secure buttons fails, they're hidden plainly (out of combat).
- Why: in game (Shannon, Dec 3), dragging the window in any layout and then closing Beast Training left our window
  open (`IsShown` true, alpha 1) but half drawn, only the rank pills, with the Train button and X still up. Closing a
  second time worked. The mock can't reproduce it (drag then close passes in all three layouts), so the failing step
  is not known yet: **open item, wait for the printed error.**

### Session lifecycle
1. `TRAINER_SHOW` → `decide()` after 0.05 s. If it's Beast Training, `T.BeginBeast()`; otherwise it's an NPC trainer
   (`T.npcTrainerOpen`), whose list is scanned for `used` ranks (the hunter knows those).
2. `BeginBeast`:
   - `ReadPet`;
   - turn every filter on (`T.ShowAllRows`);
   - attach and frame;
   - show our window (`UI.ShowForTrainer` picks the first skill with a trainable rank);
   - start the driver;
   - scan at 0.3, 1 and 2 s and on `TRAINER_UPDATE`;
   - at 2.3 s switch Blizzard's list to **available-only** (`T.ShowAvailableOnly`), so it shows what can be trained now
     and the chosen rank is more likely to be among the 7 visible rows.

   If Beast Training is shown again for a pet of a different family, everything is read again.
3. `T.Scan("beast")`, on each row:
   - marks the rank known;
   - saves `meta` level and TP (TP only when the pet has no rank of that skill, because otherwise the listed cost is net of
     the refund);
   - adds it to `famCan`;
   - builds `T.live[petSpellID] = { status, lvl, tp, name, rankText, i }`.

   TP is saved only from rows that aren't "used" (a rank the pet already knows shows 0; v1.9.3).
   A read with all filters on and every row's rank resolved sets `char.scanned[fam]`, which enables the "missing" state.
   An available-only read marks ranks that dropped out of the list as unavailable.
4. The driver runs `OnUpdate` every 0.25 s: `T.FollowWindowSelection()` and `T.UpdateTrainButton()`. It ends the session
   if Blizzard's window is gone.
5. `TRAINER_CLOSED` (checked again after 0.1 s, because an NPC window closing can follow our `TRAINER_SHOW`) →
   `T.EndBeast()`:
   - restore the filters the user had;
   - clear the glow and the target;
   - remove the frame;
   - `UI.OnTrainerClosed()`.

### Select and Train
- `T.SetTarget(r)` accepts only a rank that is listed as available **and** whose `RankPetState` is `trainable`.
- One secure button, `PetTrainingPlusActionButton` ("SecureActionButtonTemplate,UIPanelButtonTemplate", DIALOG strata),
  is pressed twice:
  - **Select**: `clickbutton` = Blizzard's row for the rank, found by `T.FindRow` through `GetID()` = service index, with
    a fallback on the name and "(Rank n)" text. The row is outlined with a pulsing green glow (`T.ShowGlow`).
  - **Train**: `clickbutton` = `ClassTrainerTrainButton`. It is offered only when the game's selection
    (`GetTrainerSelectionIndex`) and the window's `selectedService` are both this rank, the window's selection is
    untainted (`T.WindowSelects`, using `issecurevariable`), and the pet can afford it.
  - PostClick checks after 0.3 s. A Select that didn't take shows "Press again". After a Train: re-read the pet, re-scan,
    then `T.AfterTrain`.
- **Not in the build plan** (v1.9.8, Shannon): with a plan, a Train for a rank the plan doesn't include (a skill not
  in it, or a rank above the planned one; `T.OffPlan`) doesn't train. The button reads "Train <rank> (not in plan)"
  with no click target (`T.state = "offplan"`), and pressing it opens `PetTrainingPlusPlanWarning`, which names the
  skill and the planned rank. Its **"Train anyway"** is a secure button (`PetTrainingPlusPlanWarningTrain`,
  `clickbutton` = Blizzard's Train) on UIParent, anchored to the screen at the warning's left button position, never
  to the warning (§3, anchoring protects). "Cancel" or Esc closes it. Train anyway then runs the usual verify and
  advance (`T.AfterPress`). It closes when Beast Training closes or a fight starts (the secure button goes to alpha 0
  until the fight ends). **Blizzard's own Train button can't warn:** stopping or delaying its click would taint
  training. No plan, no warnings.
- **The rank is off screen:** Blizzard's list is outlined with "Scroll down/up to <rank>", and the player scrolls it with
  the mouse wheel. The row is picked up as soon as it is drawn. This is the accepted cost of not being allowed to scroll.
- **Blizzard's own pick on open** (v1.9.0): when Beast Training opens, Blizzard selects its first learnable row by
  itself. `T.FollowWindowSelection` takes the first change within `T.AUTO_PICK_SEC` (1 s) of `BeginBeast` as that pick
  and doesn't follow it; before v1.9.0 it overrode our starting rank (unnoticed while both picked the same row, but not
  with a build plan).
- **Clicking a row in Blizzard's list** → `T.FollowWindowSelection` selects the same rank in our window, and Train is
  ready in one press. Blizzard's own Train button keeps working.
- **After training** (v1.2.1): `T.AfterTrain` waits a few seconds (four retries, 0.6 s apart) for the pet's spellbook to show the rank. Then
  `UI.AdvanceAfterTrain` moves the highlight to the next rank of that skill that is trainable now, else simply the next
  rank, and aims Train at it.
- Direct select (v1.3.2, `T.TryDirect`, `SelectTrainerService` then waiting for `TRAINER_DESCRIPTION_UPDATE`) is still in
  the code, but skips itself after two "no event" results. It never works on Forever.
- **Placement (v1.8.2):** both secure buttons are parented and anchored to UIParent at the window's screen position
  (`anchorSecure`: the Train button at the window's bottom-right −12/+10, the X on the centre of `f.close`; same scale
  as the window). A tracker frame (child of the window, so it runs only while shown) re-places them whenever the
  window's edges or scale change, out of combat. If the window hides in combat, the buttons go to alpha 0 (allowed in
  combat) and are hidden properly at `PLAYER_REGEN_ENABLED`, which now always re-runs `placeSecure` (re-aiming the X
  with `T.SetSecure`).
- `closeBtn` (`PetTrainingPlusCloseTrainer`) is a plain SecureActionButtonTemplate with the minimize-button textures over
  our X, clicking Blizzard's close button. `UIPanelCloseButton` can't be used: its own OnClick replaces the secure click.

### Closing and ESC (v1.5.1)
Pet Training+ **lives and dies with Beast Training** while attached:
- Blizzard's window is a UI panel, and ESC closes panels before UISpecialFrames. Ours was a UISpecialFrame, so the two
  closed out of step.
- `setEscClose(false)` takes our frame out of `UISpecialFrames` while attached, so ESC closes Blizzard's window and
  `TRAINER_CLOSED` closes ours.
- `UI.Hide()` refuses while attached; `UI.Hide(true)` forces it. `UI.OnTrainerClosed` always hides our window, puts it
  back in `UISpecialFrames`, restores its own position and full-width scale, and keeps strata HIGH.
- On its own (`/ptp`, or the addon compartment), our window is an ordinary ESC-closable frame.

---

## 8. Learn log and tames (Core.lua)

### Learning
- Source: the `CHAT_MSG_SYSTEM` message matching the `ERR_LEARN_SPELL_S` pattern (and related globals). Its link holds
  the **hunter-side** spell ID, mapped to a rank through `ns.byHunter`.
  - Some messages carry the rank only in the name, e.g. "Pinch (Rank 1)".
  - If there is no rank at all, it is the rank the pet has.
  - `LEARNED_SPELL_IN_SKILL_LINE` and `LEARNED_SPELL_IN_TAB` are also handled.
- Duplicates within 30 s are ignored.
- `src` is "trainer" when an NPC trainer is open, otherwise "pet".
- The entry stores key, rank, spell, source, trainer name, place (`ns.Where`: zone, subzone, map, x/y), the raw message,
  the pet at that moment, and, for pet learning, the **origin creature from the pet record**.

### Taming: where a pet came from
The pet GUID never carries the creature ID, so the origin is captured from the **target** when the Tame Beast channel
(spell 1515) starts:
- `UNIT_SPELLCAST_CHANNEL_START` / `SUCCEEDED` → `pendingTame`: NPC ID (from the target's GUID), name, level, family,
  classification, place.
- `CHANNEL_STOP` → a pet must arrive within 10 s, otherwise the tame is dropped. Moving cancels the channel without other
  events.
- `UNIT_PET` → after 1.5 s (the spellbook fills at the second `UNIT_PET`), `finishTame`:
  - checks the family matches;
  - creates the pet record with `origin` (including what it knew);
  - writes `db.creatures[npc]` and a "tame" log entry;
  - calls `ns.Loyalty.OnTamed()`;
  - prints what the pet knows.
- `/ptp origin` sets the origin of a pet tamed before the addon was installed, from a targeted beast of the same kind.
- **Same-name pets** (v1.8.1). A new tame often has the same default name and family as an older pet ("Cat"):
  - While a tame is in progress (`ns.tameInProgress`, a `GetTime()` stamp that expires after 60 s), `ns.ReadPet`
    attaches **no** record. Before v1.8.1 it found the old "Cat" by name, and the loyalty recorder started measuring
    under the old pet before `finishTame` ran: no origin, and no meter for level 1 (Shannon's level-27 Cat, Nov 23;
    probably also the Nov 22 Carrion Bird whose level went 10 → 7).
  - `finishTame` gives the new record its `petNumber` and this session's GUID, and clears the session GUID match
    (`guidSession`) from any other record that had the same GUID this session (an abandoned pet). Since v1.9.10 it no
    longer retires such records: GUIDs change between sessions and are reused, so v1.8.1's retiring could have hit a
    stabled pet. Records retired by v1.8.1-1.9.9 stay retired.
  - A different pet with the same name but its own GUID (one in the stable) still matches its own record.

---

## 9. Forever Bestiary and Tamed links (Bestiary.lua; v1.1.0, front-raise v1.3.0, Tamed v1.9.16)

- Forever Bestiary (Pet Hunter) keeps its `ns` private. Its public entry points are its toggle/compartment globals and
  `SlashCmdList.FBPETHUNTER`; "abilities" opens its Abilities tab.
- Its Abilities tab has one Button per ability, whose OnClick runs `ns.Navigate("ability", en)` with the English key (the
  same keys as our Data.lua).
- `B.ShowAbility(a)`:
  - runs the slash command;
  - finds the visible button under `FBPetHunterFrame` whose text is the ability name (English or the client's language),
    up to 4 tries 0.1 s apart;
  - calls `:Click()`. That is exactly a user's click, and needs no change to Forever Bestiary.
- Triggers: right-click on a list row, a rank box, a rank-table row or a log entry, and the Find button (v1.9.18; "View in Bestiary" before).
- `B.BringToFront()` raises `FBPetHunterFrame` to the strata of our topmost frame (the action button if shown) at level
  +20. `B.SendBack()` restores it, on a click on our window or on the Bestiary's OnHide, which is hooked once.
- Risk: if Forever Bestiary changes its card layout, nothing is found. The Abilities tab then stays open and a note is
  printed.
- The toc lists `## OptionalDeps: ForeverBestiaryPetHunter, Tamed`.

### Tamed (v1.9.16, `ns.Tamed`)
- Tamed (moody, 2.2.1; Interface 20506, 16001, 11509) also keeps its addon table private. Its window is the global
  `Tamed_MainWindow` (HIGH strata, toplevel, created on first show); `/tamed` (`SlashCmdList.TAMED`) toggles it.
- Its sidebar (a scroll panel) has one header Button per ability, built with the Waffle layout library: an icon, the
  name (`GetSpellInfo` of the first rank's spell, so the client's language) and a "+"/"-" text; clicking it toggles a
  column of rank rows ("Rank 3": `L.RANK` + number), which Tamed lays out on its next 1/30 s refresh. Every node's frame
  is parented to its parent node's, so a header's parent holds its rank rows.
- `TM.ShowAbility(a, r)`: opens the window only if it's closed (the command toggles), finds the header whose texts
  include the ability's name (English key or `ns.AbilityName`) and a "+"/"-", clicks it if "+", scrolls the sidebar to it
  (best effort), then clicks the row under the header's parent whose text ends in the rank number (`r.r`; rank 1 with
  no rank). Up to 6 tries 0.1 s apart.
- Tamed lists only abilities learned from beasts. `TM.Covers(a)` is false for `kind == "general"` (taught by pet
  trainers), and with Tamed chosen those skills have no Find button, no right-click hint, and a right-click does
  nothing at all (v1.9.20; before, it printed a note, which read as a quiet error). Forever Bestiary has pages for them
  ("General abilities (trainer)"), so with it chosen they work. A missing ability or rank still prints a note.
- `TM.BringToFront()` / `TM.SendBack()` as for Forever Bestiary (OnHide hooked once).
- Its data also covers the rank's beasts and their map pins, so it opens at the exact rank: right-clicks pass the rank
  when there is one (rank boxes, rank-table rows, plan tray boxes, log entries; the View button uses the selected rank).

### Which one (`ns.Lookup`, v1.9.16)
- `L.Covers(a)` (v1.9.20): the chosen source has a page for this skill (its `Covers`, or always). Gates Find,
  right-clicks and the "Right-click: show in …" tooltip lines.
- `opts.lookup`: "bestiary" or "tamed". `L.Current()` is the chosen one if it's loaded, else the first loaded
  (Forever Bestiary first). Every call site goes through `L.Show(a, r)`, `L.Available()`, `L.Name()`/`L.Short()` (tooltip
  hints, the Find button's tooltip) and `L.SendBack()` (a click on our window).
- In the detail pane (v1.9.18, Shannon's design): a **Find** button (`d.bestiary`) opens the selected skill at the
  selected rank; the **gear** right of it (`d.gear`, `Interface\Buttons\UI-OptionsButton`) opens a small menu
  (`d.srcMenu`) with one radio per source (`UI-RadioButton`, checked texcoords .25–.5); sources not loaded are greyed
  "(not loaded)" and can't be picked. Picking closes the menu. Find shows only when a source is loaded; the gear always
  shows (v1.9.19): with none loaded its menu is headed "Pet Training+ can integrate with:" (otherwise "Find in"), all
  greyed, and its tooltip says to install one.
  `/ptp source` (next loaded), `/ptp source tamed`, `/ptp source bestiary` do the same.
- History: v1.9.16 switched by right-clicking "View in Bestiary/Tamed" (invisible: Shannon couldn't find it); v1.9.17
  added a "Use Tamed / Use Bestiary" button; v1.9.18 replaced both with Find + gear.

---

## 10. Loyalty (Loyalty.lua, v1.7.0)

### What the game exposes (found in game, Nov 22)
- `C_PetInfo.GetPetLoyalty()` returns only a **name** ("Unruly").
- `C_PetInfo.GetPetHappiness()` returns happiness (1–3), damage % (125 when happy) and **loyaltyRate** (20 seen).
- **Loyalty points within a level are not exposed.** The ladder is Rebellious, Unruly, Submissive, Dependable, Faithful,
  Best Friend (`L.NAMES`, `L.MAX = 6`).
- The level comes from the name (`L.LevelFromName`), with total TP ÷ pet level as a fallback (`L.LevelFromTP`).

### The recorder (the "trap")
Shannon's plan: tame a fresh pet, level its loyalty to the top, and use the recorded loyalty rate × time to approximate
each level's threshold, then ship those numbers.
- A sample is taken every 5 s from `PLAYER_LOGIN`, and on `UNIT_HAPPINESS`.
- **In combat** nothing can be read (secret values), but the time still counts (v1.7.2, `L.SampleCombat`): while the pet
  exists, each step adds `dt` at the last rate seen before the fight, and also adds it to `combatSec`. If the pet
  disappears in combat, counting stops. Before v1.7.2 any fight over 20 s was dropped as a gap: Shannon's first Hyena
  segment lost about 5 minutes that way.
- **Resting doesn't count** (v1.7.6): a step taken while `IsResting()` (city or inn), in or out of combat, adds `dt`
  to `summonedSec` and `restSec` but nothing to `rateSec`. While resting, `L.Status` gives no ETA, the pet bar reads
  "(paused: resting)" and `/ptp loyalty` says the estimate is paused.
- **Display updates:** `L.Sample` ends by redrawing the pet bar (`UI.RefreshPet`), so the countdown moves every 5 s.
  `PLAYER_UPDATE_RESTING` triggers a sample at once (v1.7.7), so the pause shows the moment you enter or leave a city
  or inn rather than up to 5 s later. Runs and segments carry `method` (`L.METHOD = 2`); segments without it were counted the old way
  (all summoned time) and are not used for estimates.
- **Activity** (v1.7.4, `trackActivity`): every counted step also adds `dt` to `afkSec`
  (`UnitIsAFK`), `mountSec` (`IsMounted`) and `taxiSec` (`UnitOnTaxi`). It also adds your experience gained (`UnitXP`,
  with level-ups handled through `UnitXPMax`) to `xp`, and the pet's (`GetPetExperience`) to `petXp`. Experience
  gained in fights is picked up at the first sample after the fight. Nothing is added across a gap (pet dismissed).
  Segments and the export carry all six.
- Runs are kept per pet in `db.loyalty.current["<player>-<realm>#<recId>"]`.
- Time counts only while sampling is continuous (same pet, gap ≤ 20 s). Two samples in the same second (the loop and
  `UNIT_HAPPINESS`) are not a gap (v1.7.2; this used to inflate `gaps`).
- If the summoned pet's level is lower than the run's last pet level, it's a different pet matched to an old record (a
  new tame with the same default name and family). The run starts over, marked not complete (v1.7.2). This was seen in
  game: a Carrion Bird run went from pet level 10 to 7. Each step adds `dt` to `summonedSec` and
  `lastRate × dt` to `rateSec`, and tracks `happySec[1..3]`, rate min/max, and gaps.
- When the level goes up by one, the run is closed as a **segment**: `{from, to, complete, rateSec, summonedSec, wallSec,
  combatSec, samples, gaps, rateMin, rateMax, happySec, petLevelStart, petLevelEnd, family, petName, ended}`, and a chat line is
  printed. Any other change (a drop, a jump) goes to `events`.
- **`complete` is true only if the level was watched from its start**: a fresh tame (`L.OnTamed`, within 120 s), or a
  run opened by the previous level-up. Pets already partway through a level give partial segments, which aren't used for
  estimates.
- `L.Needed(level)` (v1.7.4 order): the average `rateSec` of your complete segments for that level counted the current way (`method == L.METHOD`, v1.7.6), else `L.SHIPPED[level]`. (v1.7.3 had the shipped value first.) The complete segments are
  for that level. `L.Status()` gives the progress and `etaSec = (need − rateSec) / currentRate`.
- Display:
  - pet bar: the loyalty level on the pet line ("Unruly 2/6") and the **loyalty bar** (v1.8.0, below);
  - `/ptp loyalty`: a report;
  - `/ptp loyalty export`: a copyable text frame (`PetTrainingPlusLoyaltyExport`).

### Status: thresholds (v1.7.6, provisional; first test)
Shannon's Hyena (fresh tame Nov 22, Best Friend Nov 23; pet level 29 for levels 2–6; happy and rate 20 from level 2 on):

| Step | Rate-seconds (all time) | 18,000 × level | Summoned | Fighting | Resting | Notes |
|---|---|---|---|---|---|---|
| 1 → 2 | 18,850 | 18,000 (+4.7%) | 1,184 s | not counted | not tracked | v1.7.0; rate −10 to 20; fights over 20 s dropped |
| 2 → 3 | 35,800 | 36,000 (−0.6%) | 1,790 s | 336 s | not tracked | started on v1.7.0, reload partway |
| 3 → 4 | 54,100 | 54,000 (+0.2%) | 2,705 s | 1,038 s | not tracked | v1.7.2 |
| 4 → 5 | 122,360 | 72,000 (+70%) | 6,118 s | 241 s | not tracked | v1.7.3; Shannon: "a *lot* of time resting"; fits if ~42 min |
| 5 → 6 | 107,640 | 90,000 (+20%) | 5,382 s | 847 s | **1,072 s** | v1.7.4; **86,200 without resting (−4%)**; 11 h wall clock (overnight logout); 0 XP for you and the pet |

Second pet, Shannon's Wind Serpent (fresh tame Nov 23, pet level 25–26, v1.8.0):

| Step | Rate-seconds | 18,000 × level | Summoned | Fighting | Pet XP | Notes |
|---|---|---|---|---|---|---|
| 1 → 2 | **14,060** | 18,000 (−22%) | 760 s | 203 s | 2,347 | clean; 37 s unhappy at rate −10 at the start |
| 2 → 3 | **35,860** | 36,000 (−0.4%) | 1,793 s | 778 s | 9,551 | the bar's countdown hit within a second (Shannon) |

- 2 → 3 matched both the model and the Hyena (35,800). That rules out pet level (25 vs 29) and pet experience (9,551
  vs 0) as factors, which the 1 → 2 result had briefly suggested.
- **Level 1 is the open question:** 14,060 (Wind Serpent, clean) vs 18,850 (Hyena, weak: old code dropped fights, and
  it went unfed early). Shannon's read: the first level is faster. A third fresh tame will test 1 → 3. Until then,
  your own complete level-1 measurement (method 2) drives the estimate (`L.Needed`), so 14,060 is used.

- **Model (v1.7.6): level n → n+1 takes 18,000 × n rate-seconds, counting only time not spent resting.** Shipped as
  `L.SHIPPED[1..5]`. At rate 20: 15, 30, 45, 60 and 75 minutes, 3 h 45 min from tame to Best Friend, plus any resting.
- How it was reached: 18,000 × level fitted levels 1–3 (v1.7.3), then 4 → 5 missed by 70%. The v1.7.4 activity data
  for 5 → 6 showed 18 minutes resting; without them that level fits within 4%, and Shannon confirmed the outlier level
  had a lot of resting.
- **Ruled out by this data:**
  - Fighting speeding loyalty up: levels 2 and 3 have very different combat shares and both fit only if a combat
    second and a quiet second count the same (solving them gives weights 0.98 and 1.01).
  - Experience driving it: 5 → 6 had no experience gained for you or the pet and still fit.
  - Logged-out time counting: 5 → 6 spanned 11 hours on the clock.
  - A curve that simply steepens: 5 → 6 took fewer rate-seconds than 4 → 5.
- Not yet confirmed: the 4 → 5 resting time (not tracked; from memory), and whether it holds for other families and pet
  levels. **Next: a second fresh tame, compared level by level against this table.**
- The v1.7.4 experience tracking recorded 0 for 5 → 6 with 14 minutes of fighting. Unconfirmed whether that was real
  (grey mobs) or a bug; check `xp` on the next pet.
- Open: whether loyalty is gained while the pet is dismissed. Compare `wallSec` with `summonedSec` (since v1.7.2, fights are inside `summonedSec`, so the remaining difference is dismissed time, loading screens and deaths).
- Open: whether rate × time alone fills a level. If complete segments for the same level differ widely between pets,
  look at pet level, happiness time and gaps.

---

## 10a. Build planner (Planner.lua, PlanUI.lua; v1.9.0)

Shannon's design (Dec 3): an optional side tray to the right of the window for planning a pet's build. Choices made
with Shannon: a target budget (default the full-grown pet), every rank the family can learn, a click selects the rank
and aims Train, one build per pet.

**Logic (`ns.Plan`):**
- One plan per pet, on its record (`rec.plan`), so it follows the pet through renames and the v1.8.1 record fixes.
- **Budget** = `P.TotalTP(target level, target loyalty)` = level × (loyalty − 1): 300 for the full-grown pet. Target
  defaults to `P.MaxPetLevel()` (`GetMaxPlayerLevel()`, else 60) and Best Friend (6); `P.SetTarget` clamps to [pet's
  level, cap] and [1, 6], and stores the defaults as nil.
- **Active abilities:** pet trainer skills are passive except Growl (`P.IsPassive`). **A pet can know any number of
  active abilities; its pet bar shows only four** (Shannon's pet has more than four). The tray simply lists them under
  an "Active" heading and the rest under "Passive" (v1.9.6, Shannon: no count or note needed). Nothing is blocked.
  (`P.ActiveCount` remains as a helper, unused by the tray.) (ConquestCapped's guide says a pet "can know only four active abilities
  at once"; that is wrong for Forever. v1.9.3-1.9.4 followed it, v1.9.4 even greyed out and refused a fifth; removed
  in v1.9.5. Don't reintroduce a limit.) Passive skills' names are grey in the tray.
- `P.UpgradeCost(a)`: a planned upgrade's cost (planned rank's TP minus the current rank's); the tray's cost column
  shows it as "+n" (or "free"), and the current rank's TP in grey for skills not being upgraded.
- **The plan starts from what the pet has** (v1.9.2, Shannon: v1.9.0 ignored TP already spent and skills already
  known). `P.Current(a)` is the pet's rank; only a rank above it counts as planned (`P.PlannedRank`, `P.IsPlanned`),
  and `P.Toggle` refuses ranks at or below it (the click just selects).
- **Cost** (`P.Cost` → total, unknown, spent): the TP the pet has already spent (the game's `tpSpent`, so it matches
  the pet bar; summed from its ranks if the game hasn't said) plus, per planned upgrade, the planned rank's TP minus
  the current rank's (training a higher rank refunds the lower). Ranks with no known TP are counted separately. The
  bar reads "total / budget TP (spent + planned)".
- `P.HasPlan()` and `P.Remaining()` count only ranks still to buy: a plan the pet has reached is done.
- **Skills offered** (`P.Learnable(fam)`): every ability where `FamilyCanLearn` is true, including ones the hunter
  hasn't learned (the rank boxes show that, as on the left).
- `P.Toggle(r)`: plans rank r, or drops the skill if r was its planned rank.
- `P.OverLevel(r)`: the rank needs a pet level above the target (dimmed in the tray).
- **Next to buy** (`P.NextFor(a)`, `P.NextBuy(prefer)`): for each planned skill, the highest rank between the pet's
  rank and the planned one that the hunter knows and `RankPetState` calls trainable; the preferred skill (the one just
  trained) first, then list order. `P.NextBuyCached()` keeps it per frame and per change (it wraps `ns.Changed` to
  bump `P.version`), since every rank box asks.

**Tray (`PetTrainingPlusPlanner`, child of the window):**
- "Build plan >" button on the title bar (left of the X) opens and closes it; `opts.planOpen` remembers. It is a
  child of the title bar (`f.titleBar`): the title bar is a mouse-enabled drag handle at the same layer as the
  window's other children, so a button merely placed over it gets no clicks (v1.9.0 bug, fixed in v1.9.1). **Any
  future title-bar button must be parented to `f.titleBar`.**
- Anchored to the window's right edge (+4), full height, 360 wide. While open, `windowScale` counts its width and the
  framed border (`UI.SetFramed`) reaches round it. On its own, opening it moves the window left if the tray would run
  off screen.
- Contents: pet name; target pet level and loyalty steppers; budget bar (planned / budget TP, red when over); "Now: Lv,
  TP total, spent, free"; "n ranks to buy"; a row per learnable skill under two headings, **"Active" then "Passive"**,
  each a label over a line (v1.9.4-1.9.6; headings are items in the row list, so they scroll with it); each row has
  icon, name, rank boxes and cost; mouse wheel scrolls; "Next: <skill> <rank> (TP)" button; **"Clear plan": the
  first click turns it into "Click again to clear" for 4 s, the second clears every planned rank** (what the pet
  knows, and the target, stay). Until v1.9.5 it needed Shift held, which nothing on screen said (Shannon: "does
  nothing").
- **Click a rank** (`UI.PlanClick`): plan it (or drop it), then `UI.Select` the rank to buy now towards it (or the
  rank itself), which aims Train at it while Beast Training is open. Right-click: Forever Bestiary.

**Linked to the main window:**
- Rank boxes everywhere get a ring (`stylePill`): **bright white on the planned rank** (Shannon's pick, v1.9.3), cyan on
  the next rank to buy, and the rank tooltip says so. The ring covers the box's own edge (`SetAllPoints`): rank boxes
  clip their children, so the v1.9.0 ring, 2 px outside the box, was never visible.
- After a Train (`UI.AdvanceAfterTrain`) the selection moves to the plan's next rank to buy, that skill first.
- When Beast Training opens (`UI.ShowForTrainer`) it starts on the plan's next rank to buy.

## 11. The window (UI.lua)

- Size: 790×560 at scale 1.3 (`/ptp scale 0.6–2`).
- **Resize grip** (v1.9.11, Shannon): the size grabber in the bottom-right corner (`PetTrainingPlusResizeGrip`) scales
  the whole window proportionally, tray included: the scale that puts the corner under the cursor, taking the larger
  of the width and height ratios, rounded to 0.01 and clamped to 0.6–2; it sets `opts.scale`, like `/ptp scale`. The
  top-left corner is held (`holdTopLeft`: on its own, re-anchored TOPLEFT on the screen; Free, the offset from
  Blizzard's window recomputed; Framed and Side by side hang on Blizzard's window anyway, and their room cap still
  applies). Not in combat. The secure Train button moved 4 px left (−16) to clear it.
- Tabs: **Skills** and **Log**.
- **Loyalty bar** (v1.8.0, `PetTrainingPlusLoyaltyBar`, `petbar.loy`): sits on the pet bar's top line, filling the gap
  between the pet's details and the TP count (anchored LEFT to `info`'s right, RIGHT to `tp`'s left), so it is centred
  in that line; its text is centred on it. A fill texture grows behind the text.
  - `UI.SetLoyalty(st)` stores a snapshot of `L.Status()` with `GetTime()`; `UI.DrawLoyaltyBar()` runs every 0.25 s
    while the bar is shown and moves the fill and countdown on from the snapshot, so they run smoothly between the 5 s
    samples. In combat (`L.Status()` is nil) the snapshot is kept and keeps running.
  - States (`UI.LoyaltyBarState`, colours in `UI.LOYALTY_COLORS`):

    | State | When | Text | Bar |
    |---|---|---|---|
    | gaining | rate > 0, estimate known | "~42 min to Faithful" (seconds under 90 s) | green, fills with progress |
    | imminent | ETA ≤ `UI.IMMINENT_SEC` (5 s), including overdue | "Loyalty Increase Imminent!" (dark text) | gold, full |
    | paused | resting (city or inn), or rate 0 | "Paused while resting (city or inn)" / "Not gaining loyalty" | grey, held |
    | losing | rate < 0 | "Losing loyalty: your pet is unhappy" | red |
    | unknown | gaining, but joined partway through the level | "Gaining loyalty · estimate from the next level on" | empty |
    | (hidden) | Best Friend, no pet | — | — |
  - The pet line keeps only the loyalty level; "(gaining)" and the "~N to …" text moved onto the bar.
- **Pet bar:** portrait, name, level, family, loyalty, free/total/spent TP, and "Tamed from …" or a hint to use
  `/ptp origin`.
- **Pet toggle** (v1.2.0): a large button fixed above the skill list (it doesn't scroll). `opts.petOnly`, default on,
  hides skills where `FamilyCanLearn(petFamily) == false`. It only acts while a pet with a known family is out; with no pet
  everything is shown. Its text says how many skills it hides.
- **Skill list:** two sections, "Learned from beasts" (tame) and "Taught by pet trainers" (general). Skills the family
  can't learn sort last. Each row has the icon, the name and one rank box per rank. Search box (the "All ranks / Known only" filter was removed in v1.9.4: the rank colours and the build planner show what you know; `opts.filter` is reset to "all").
- **Detail panel:** families, whether the pet can use the skill, and a ranks table (rank, level, TP, whether you know it, the
  pet's state, and where you learned it). The rank text is blue when it's obtainable. Find button and source gear (v1.9.18).
- **Log tab:** learn and tame entries (tames hidden when `opts.showTames` is off), newest first, with the source creature and place. Right-click opens the Bestiary.
- Position: `db.pos` on its own. `/ptp resetpos` clears it. While attached it hangs on Blizzard's window, and dragging
  moves that window.

---

## 12. Slash commands

`/ptp` (also `/pettraining`), plus the addon compartment button:

| Command | What it does |
|---|---|
| (none) | open/close the window |
| `log` | open the Log tab |
| `origin` | set the summoned pet's origin from your target |
| `replace` / `dock` / `free` | layout with Beast Training: framed together / side by side / free (v1.9.11) |
| `scale N` | window scale, 0.6–2 |
| `resetpos` | reset the window positions (ours, and Blizzard's window's remembered spot) |
| `source [bestiary\|tamed]` | where right-clicks open skills; no argument switches (v1.9.16) |
| `resetlayout` | reset layout: Framed, default size, usual spots (the Reset layout button) |
| `loyalty` | loyalty report |
| `loyalty export` | copyable loyalty data |
| `debug` | toggle debug and print the trainer, frame and pet report (`T.DebugReport`) |
| `reset` | clear this character's known ranks, pets and log |
| `help` | list the commands |

---

## 13. Testing

- `lua5.1 tests/run.lua`. 396 checks at v1.9.20; all must pass before a push.
- `tests/mock.lua` is a small WoW API mock:
  - frames, with geometry, strata, alpha, scripts and `tickOnUpdate`;
  - simulated timers (`M.advance(sec)`) and events (`M.fire`);
  - trainer services with a 7-row visible window and a scroll offset;
  - `SelectTrainerService`, `issecurevariable`;
  - units, the pet spellbook, TP;
  - `C_PetInfo` loyalty and happiness;
  - texture colours (`Get/SetColorTexture`), backdrop border colours (`Get/SetBackdropBorderColor`), `SetAllPoints`
    and text alignment (`Get/SetJustifyH`);
  - **effective scale** (v1.9.11): own scale × parent's, unless `_eff` is set (it used to be 1 for every frame);
  - **protection** (v1.8.2): `IsProtected()` follows WoW's rule (secure templates, plus every frame a protected frame
    is anchored to, down the chain; all anchors are recorded), and in combat `Show`, `Hide`, `SetPoint`,
    `ClearAllPoints` and `SetScale` on a protected frame are blocked and counted in `M.blocked` / `M.blockedLast`.
- Mock quirks to remember:
  - Missing keys return no-op functions, so the code uses `rawget` and `type(x) == "table"` checks.
  - `x and unpack()` truncates multiple returns.
  - State carries over between test sections (pets, TP, strata, open sessions). Close sessions and reset what you change.
- The mock can't prove what Forever actually draws or taints. Everything about drawing and taint has to be checked in
  game (see §3: the v1.4 list passed in the mock and drew nothing in game).

---

## 14. Decision log

| Version | Decision | Why |
|---|---|---|
| 1.1.0 | One line per skill with rank boxes; learn log from the system message; tame origin from the target at channel start | the core brief. The pet GUID has no creature ID |
| 1.1.0 | Bestiary link by clicking Forever Bestiary's own button | its API is private; a real click needs no change on their side |
| 1.1.0 | Training goes through Blizzard's own buttons with a two-press secure click | anything else taints Train |
| 1.1.1 | Family corrections, Cobra Reflexes as general, Harass stubbed out | Shannon's live play |
| 1.2.0 | Large fixed pet toggle (replacing the "For my pet" filter); window ×1.3 | asked for an obvious toggle and +4 pt text |
| 1.2.1 | After Train, advance to the next rank | asked for: train rank 1, be ready for rank 2 |
| 1.3.0 | Movable window; Forever Bestiary raised above us after a right-click | asked for |
| 1.3.1 | Find rows by `GetID()`; ask the player to scroll when the rank is off screen | only about 7 rows exist; found in game |
| 1.3.2 | Try direct select via `SelectTrainerService` | `selectedService` can't be set any other clean way. It failed (no event) and now skips itself |
| 1.3.3 | "available" but unaffordable = `tp`, not trainable | Blizzard's "available" ignores TP |
| 1.4.0–1.4.3 | Embed Blizzard's list in our window | **failed in game four ways; don't retry** |
| 1.5.0 | Frame Pet Training+ around Blizzard's untouched window (Shannon's idea) | the one layout that keeps the real list drawn and clean |
| 1.5.1 | ESC closes Blizzard's window; ours closes with it; ours can't close alone while attached | ESC was closing them out of step |
| 1.6.0 | Blue = not known, but your level ≥ the rank's level | "I don't have this yet, but I could" |
| 1.6.1 | Stripes for two states (the pet has it, you don't) | asked for; e.g. green plus blue right after a tame |
| 1.7.0 | Show loyalty level and direction; record rate × time per level; ship thresholds later | points aren't exposed; Shannon's "trap" |
| 1.7.0 | TP = pet level × loyalty level | Shannon's numbers (22 × 2 = 44) |
| 1.7.1 | Added this design doc and `CLAUDE.md`; the doc is updated on every push. Fixed stale README/help text from before v1.5 | keep the logic written down for future changes |
| 1.7.2 | Loyalty recorder counts combat time at the last rate; same-second samples aren't gaps; a lower pet level restarts the run | first in-game segment lost ~5 min of fights; a Carrion Bird record mix-up |
| 1.7.3 | Ship loyalty thresholds as 18,000 × level rate-seconds (provisional) | three Hyena levels fit within 0.6% (levels 2–3) and 4.7% (noisy level 1); the pet bar can now predict, and the next levels test it |
| 1.7.4 | Record activity per level (resting, AFK, mounted, flight, your XP, pet XP); your own measurements beat the shipped table; ship level 4 as measured, level 5 unknown | the 18,000 × level model missed level 4 by 70%, in a stretch with little fighting |
| 1.7.5 | Remove Cobra Reflexes (commented stub, like Harass) | not available in Forever; the v1.1.1 entry was wrong |
| 1.7.6 | Resting time (city/inn) no longer counts toward loyalty; ship 18,000 × level for levels 1–5; only segments counted this way feed estimates | 5 → 6 fits within 4% without its resting time; Shannon confirmed lots of resting on the 70% outlier |
| 1.7.7 | Sample loyalty on `PLAYER_UPDATE_RESTING` | the pause already worked (v1.7.6) but showed up to 5 s late; Shannon asked for the estimate to pause while resting |
| 1.8.0 | Loyalty countdown as a bar centred on the pet line, filling behind its text; gold "Loyalty Increase Imminent!" in the last 5 s; hidden at Best Friend | Shannon's request, ahead of a possible release |
| 1.8.1 | No pet record during a tame; retire records whose GUID a new tame takes over | a new "Cat" was filed under an old "Cat": no origin, no level-1 meter |
| 1.8.1 | **First public release** (CurseForge), shipped as tested; level-1 loyalty estimate left at 18,000 shipped | Shannon: ship now, refine later. Level 1 varies (14,060–17,005 on clean tames), noted as a known limitation |
| 1.8.2 | Secure buttons anchored to the screen, following the window; hidden by alpha in combat; re-placed after every fight | anchored to the window they locked both windows in combat: Pet Training+ couldn't be closed after Beast Training closed mid-fight |
| 1.9.0 | Build planner tray: one plan per pet against a target TP budget; clicking a rank plans it and selects what to buy on the left; Train moves through the plan | Shannon's request; choices confirmed with Shannon |
| 1.9.0 | Ignore Blizzard's own row pick on opening Beast Training | it overrode the plan's next rank to buy |
| 1.9.1 | Build plan button parented to the title bar | the title bar's drag handle took its clicks |
| 1.9.2 | The build plan starts from the pet's current skills and spent TP; only higher ranks can be planned | Shannon: the plan didn't account for TP already spent or skills already known |
| 1.9.3 | Ship pet level and TP for every rank; shipped TP wins over readings; no TP from "used" rows | Shannon: the planner didn't address costs (only 28 of 152 ranks had one) |
| 1.9.3 | TP = pet level × (loyalty − 1) | 300 at 60 Best Friend (Forever guide) and 0 when Rebellious (Shannon's Cat) |
| 1.9.3 | Planner: upgrade costs per skill, the four-active-abilities limit, a bright white ring on planned ranks | Shannon: highlight the planned rank (white); a planner must show costs |
| 1.9.4 | Planner: active abilities first, a line, passive below; a fifth active ability is greyed out and refused | Shannon's request |
| 1.9.4 | Remove the "All ranks / Known only" filter | Shannon: no use any more alongside the rank colours and the planner |
| 1.9.5 | No limit on active abilities in the planner: the count only notes that the pet bar shows four | Shannon: a pet can have more than four active abilities, only the pet bar shows four. The four-active limit came from a guide and was never checked in game |
| 1.9.6 | "Active" and "Passive" headings, no active count; Clear plan by clicking twice | Shannon: label them and go from there; Clear plan did nothing (it needed Shift) |
| 1.9.7 | Match pet records by GUID first; the name is a fallback that never takes a record with another GUID | a pet renamed to another pet's name took that pet's record and plan; Forever keeps GUIDs (Shannon) |
| 1.9.8 | Warn before training a rank not in the build plan; the warning's "Train anyway" is itself a secure Train | Shannon's request; an ordinary popup button can't train, and Blizzard's own Train can't be intercepted |
| 1.9.9 | A rank's TP is only checked when it costs more than 0 | Shannon: Growl (free) was blocked on new pets with negative free TP; Blizzard only checks a cost above 0 |
| 1.9.10 | Identify pets by Forever's `petNumber`, then the GUID only within a session, then the name (origin first); stop retiring records by GUID at tame | the GUID changes between sessions: the Spider got an empty record and "tamed before Pet Training+" (Shannon, Dec 3); `petNumber` confirmed stable across a relog |
| 1.9.11 | Free layout: Pet Training+ anywhere at its own scale, kept at its spot relative to Blizzard's window; resize grip in the bottom-right corner | a user's request on CurseForge (scale it alone, keep its position relative to Blizzard's window); Shannon's request for a proportional resize handle. Matching BlizzMove's scaling and an on-screen scale control were left out (Shannon: just the Free layout) |
| 1.9.12 | Switching layout while Beast Training is open closes and reopens Pet Training+ | Framed → Free in place left the window half drawn (Shannon, in-game); reopening fixed it, so the switch now does the same. Cause not pinned down |
| 1.9.13 | Remember where Blizzard's window was dragged; Reset layout button | Shannon: it should remember its last position, with a reset. Free and standalone already remembered theirs; Framed and Side by side moved Blizzard's window, which Blizzard puts back at its usual spot on every open, so its spot is saved and restored (position only). Reset resets layout, size and spots together |
| 1.9.14 | The window is in the HIGH layer with Beast Training open too, raised on show | Shannon: it should surface near the top of the UI layers. Blizzard's own window can't be raised (DESIGN §3), so only ours moves up |
| 1.9.15 | Closing hides our window first and guards every step (`ns.Safe`), printing the first error of each | after a drag, closing Beast Training left our window open and half drawn (Shannon's in-game check: shown, visible, alpha 1, Blizzard's window closed). The cause isn't found; this closes it regardless and reports the failing step |
| 1.9.16 | Tamed as a second place to open skills, with a switch (`opts.lookup`, View button right-click, `/ptp source`) | Shannon's request. Like Forever Bestiary, Tamed's functions are private, so its own buttons are clicked; its sidebar goes down to the rank, so the rank is passed through |
| 1.9.17 | A visible "Use Tamed / Use Bestiary" button beside View | the right-click switch couldn't be found in game |
| 1.9.18 | Find button and a gear with a radio menu replace "View in …" and "Use …" | Shannon's redesign: one plain action, the choice tucked behind the gear |
| 1.9.19 | No Find with nothing to find in; the gear stays and lists what Pet Training+ can integrate with | Shannon: advertise the integrations, hide an action that can't work |
| 1.9.20 | With Tamed chosen, trainer-taught skills have no Find and no right-click | Shannon: the note it printed was a quiet error; just don't offer it. Forever Bestiary lists them, so they work with it |
| — | Kept in its own public repo, used only for this project | Shannon's explicit instruction |

---

## 15. Open items

### Queued for the next build (not yet built)
- **Offline loyalty.** Hyena #2 Unruly → Submissive (Nov 23–24, method 2): **26,920** rate-seconds counted against the
  36,000 model (−25%), with 3,999 s resting, 5,345 s summoned and 109,907 s on the clock (overnight logout). Hyena #1
  Faithful → Best Friend was also short (86,200 vs 90,000) across an overnight logout. Two explanations:
  - resting builds loyalty slowly: implied 11% and 18% of normal (inconsistent);
  - **logged-out time builds a little: implied 0.43% and 0.56% of normal (consistent; Shannon's pick).**
  Plan:
  1. Record offline time per level (the time between the last sample before logout and the first after login),
     separate from in-session gaps.
  2. Once a clean level confirms the rate, credit about 0.5% × rate × offline seconds at login, so the bar jumps
     forward. Fastest test: log out overnight mid-level with no resting beforehand.
- **Unhappy time may not cost loyalty.** Level 1 → 2 on three clean tames: Wind Serpent #2 (Nov 24, pet level 28,
  159 s unhappy) **7,690** rate-seconds in 719 s summoned; Wind Serpent #1 14,060 in 760 s (37 s unhappy); Hyena #2
  17,005 in 908 s (25 s unhappy). The rate-seconds vary 2.2×, the time only 1.26× (12–15 min), and the most unhappy pet
  scored lowest. Suggests negative rates don't subtract (or not at face value), and level 1 is about 12–15 min of
  summoned time. Plan: record positive and negative rate-seconds separately (`posSec`, `negSec`) and the time at each
  happiness level, then test time-only, positive-only and net models against all levels.
- Level 1 shipped value: decide after the above (time-based ~13 min, ≈ 16,000 at rate 20, vs today's 18,000). Note
  your own estimate currently averages the three rate-second values (~12,900), pulled down by the unhappy start.

- In-game check of the v1.9.0 build planner: layout of the tray (width, rows, rank boxes fitting), the framed border
  round all three, window scale with the tray open, and the plan driving Train.
- **TP formula:** confirm total TP = pet level × (loyalty − 1) with a few pets' "total" from the pet bar (the
  planner's budget depends on it).
- `creatureID` (from the same call) could fill in the origin of pets tamed before Pet Training+ (it's the NPC the pet
  was tamed from), instead of `/ptp origin`.
- Shannon's saved data has a stray empty Spider record (#45, created by the v1.9.7 bug) and a Bite 5 log entry without
  its origin; harmless (v1.9.10 matches the Spider to #44).
- Add Sonic Blast and Lava Breath to the data (spell IDs, families) when known.
- Shannon's saved `db.meta` still holds the two bad 0 costs (Claw 4, Scorpid Poison 2); harmless now (shipped wins).
- Confirmed in game (Dec 3): v1.8.2 combat fix (`false false`, closing mid-fight works).
- In-game check of v1.8.2 (done, above): in combat with Beast Training open, `/run print(PetTrainingPlusFrame:IsProtected(),
  ClassTrainerFrame:IsProtected())` should print `false false`; closing Beast Training mid-fight should close Pet
  Training+; and the Train button and X should sit in place and follow the window when dragged.
- In-game check of the v1.8.0 loyalty bar: that it fits between the pet details and the TP count with a long pet
  name, and how the gold state reads.
- In-game checks still to report back: the v1.5.0 framed border spacing, v1.5.1 ESC linking, v1.6.x colours and stripes,
  and the v1.7.0 recorder.
- Loyalty: settle level 1 with a third fresh tame (levels 1–3), fed right after taming; then a full run to Best
  Friend again. `xp` tracking confirmed working (Wind Serpent).
- Confirmed in game (Nov 23): a new tame with an old pet's name gets its own record and a level-1 meter. Pet records
  show the same GUID tail on several different pets, so Forever does reuse them.
- Loyalty level 1: Hyena #2 (fresh, clean, pet level 27) took **17,005** rate-seconds vs the Wind Serpent's 14,060. Level 1
  varies; consider shipping ~15,500 (their average) in place of 18,000 in the next version.
- The realm part of loyalty run keys is empty in game ("Censuh-#2"): `GetRealmName` returned nothing. Harmless, since
  the key only needs to be unique per character.
- Data gaps: several ranks have no `lvl`/`tp` in Data.lua. They fill in from Beast Training as the hunter meets them, and
  `CanObtain` stays nil (no blue) until then.

---

## Maintenance

**This doc is amended with every push.** Before each commit that changes behaviour or data:
1. Bump the version at the top of this doc to match the toc.
2. Update the sections the change touches: functions, saved-data keys, states, colours, events, commands.
3. Add a row to the decision log (§14) with the version, what was decided and why. Include ideas that were tried and
   failed, so they aren't retried.
4. Update §15 Open items.
5. Update the test count in §13.

Then mirror the doc to the claude.ai project doc `claude/pet-training-plus-design.md`, so chat sessions get the same
context.
