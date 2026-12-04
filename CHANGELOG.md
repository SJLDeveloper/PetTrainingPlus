# Changelog

## 1.9.20 (2026-12-03)

- With Tamed chosen, skills taught by pet trainers (which Tamed doesn't list) no longer offer **Find** or a right-click.

## 1.9.19 (2026-12-03)

- With neither Forever Bestiary nor Tamed installed, **Find** is hidden; the gear stays and lists the addons Pet
  Training+ can integrate with.

## 1.9.18 (2026-12-03)

- The skill details now have a **Find** button, and a **gear** beside it to choose between Forever Bestiary and Tamed.
  They replace the "View in …" and "Use …" buttons.

## 1.9.17 (2026-12-03)

- A **Use Tamed / Use Bestiary** button beside **View in** switches between them, when both are installed.

## 1.9.16 (2026-12-03)

- **Tamed support.** Skills can now open in Tamed instead of Forever Bestiary, at the exact rank you right-clicked.
  With both installed, right-click the **View in** button or use `/ptp source` to switch. Tamed lists only abilities
  learned from beasts.

## 1.9.15 (2026-12-03)

- Fixed: after moving the window, closing Beast Training could leave Pet Training+ half open, with its rank boxes,
  Train button and close button still on screen. If something goes wrong while closing, a message in chat now says
  what; please report it.

## 1.9.14 (2026-12-03)

- With Beast Training open, Pet Training+ now sits in a higher UI layer, above bags and most other addons' windows,
  and comes to the front when it opens.

## 1.9.13 (2026-12-03)

- **Remembers where you put it.** In Framed and Side by side, where you drag the windows is kept the next time you
  open Beast Training (Free and the window on its own already remembered theirs).
- **Reset layout** button in the title bar (or `/ptp resetlayout`): back to Framed, the default size and the usual
  spots.

## 1.9.12 (2026-12-03)

- Switching layout with Beast Training open no longer leaves the window half drawn: it now redraws the window
  straight away.

## 1.9.11 (2026-12-03)

- **Free layout.** A third layout with Beast Training (the **Layout** button next to the tabs, or `/ptp free`): drag
  Pet Training+ anywhere, at its own size, and it stays at that spot next to Blizzard's window, following it when it
  moves (by you or an addon like BlizzMove).
- **Resize grip.** Drag the bottom-right corner to make the window bigger or smaller, keeping its shape.

## 1.9.10 (2026-12-03)

- **Fixed:** after a relog, a pet could be treated as a new one ("tamed before Pet Training+"), losing sight of its
  origin, history and build plan. Pets are now recognised by the game's own lasting pet ID, so this and renames are
  handled properly.

## 1.9.9 (2026-12-03)

- **Fixed:** Growl and other free ranks couldn't be trained on a new pet with negative training points. They cost
  nothing, so they now always can, as in Blizzard's own window.

## 1.9.8 (2026-12-03)

- **Plan warning.** With a build plan, Pet Training+'s Train button asks before training a skill that isn't in the
  plan or a rank above the planned one: click **Train anyway** to go ahead, or Cancel. (Blizzard's own Train button
  in the Beast Training list can't ask.)

## 1.9.7 (2026-12-03)

- **Fixed:** renaming a pet to the name of another of your pets made it take over that pet's build plan and history.
  Renamed pets now always keep their own.

## 1.9.6 (2026-12-03)

- The build planner lists skills under "Active" and "Passive" headings, with no limit on active abilities.
- **Fixed:** "Clear plan" did nothing (it needed Shift held). Now click it twice.

## 1.9.4 (2026-12-03)
- The "All ranks / Known only" filter is gone; the search box takes its place.

## 1.9.3 (2026-12-03)

- **Every pet skill rank now has its training point cost and pet level,** so the build planner can cost a whole build
  before you've seen the ranks in Beast Training.
- The planner shows what each planned upgrade adds.
- Planned ranks get a bright white ring (it wasn't showing before).
- Training points are now pet level × (loyalty − 1): 300 for a level-60 Best Friend.
- **Fixed:** two costs (Claw 4, Scorpid Poison 2) were read as free from Beast Training.

## 1.9.2 (2026-12-03)

- The build plan starts from what your pet already has: the TP it has spent counts against the budget, and a
  planned upgrade costs only the difference from the rank it has.

## 1.9.1 (2026-12-03)

- **Fixed:** the "Build plan" button couldn't be clicked.

## 1.9.0 (2026-12-03)

- **Build planner.** A side panel ("Build plan >" on the title bar) for planning your pet's skills: every skill its
  family can learn, with a training-point budget for a target pet level and loyalty (the full-grown pet by default).
  Click a rank to plan it; it's selected in the main window with Train aimed at it. Planned ranks are ringed everywhere,
  the next one to buy brighter, and after each Train the next planned rank is ready. One plan per pet, saved.
- Beast Training now opens on your plan's next rank instead of Blizzard's first row.

## 1.8.2 (2026-12-03)

- **Fixed:** closing Beast Training during combat left Pet Training+ on screen with an X that did nothing until a
  `/reload`. The window can now always be closed, in combat or out.

## 1.8.1 (2026-11-23): first public release

WoW Pet Training+ replaces the hunter Beast Training window in WoW: Forever.

- **Every pet skill on one line, all ranks grouped.** Each rank shows whether you know it, whether your current pet has
  it, whether it can be trained right now, whether you could get it at your level, or whether you haven't learned it.
  A rank your pet has but you don't (right after a tame) is striped.
- **Only what your pet can learn**, with one large toggle to show everything again.
- **Beast Training, framed together.** Pet Training+ opens beside Blizzard's own window inside one border. Pick a rank
  in either list and press Train; after training, the next rank is ready. Esc or either X closes both.
- **Learn Log.** Every rank you learn is logged with the creature your pet was tamed from, where, and when; every tame
  is logged with what the beast knew.
- **Forever Bestiary link.** Right-click any skill to open it in Forever Bestiary (Pet Hunter).
- **Loyalty bar.** Your pet's loyalty level and a bar that fills towards the next level with a countdown, turning gold
  ("Loyalty Increase Imminent!") in the last seconds, pausing while you rest in a city or inn, and disappearing at Best
  Friend.

### Known limitations
- **Loyalty estimates are approximate.** The game hides loyalty points, so the timings come from measured play: from
  level 2 on, each level takes about 15 minutes more than the last at a normal rate (30, 45, 60, 75 minutes), which
  has matched closely on two pets. The first level after a tame varies (about 12 to 15 minutes so far), so its estimate
  can be a few minutes off. Pet Training+ records your own levels and uses them for your estimates once it has them.
- Blizzard's Beast Training list shows about 7 rows and addons can't scroll it: if the rank you picked is further down,
  scroll Blizzard's list until it lights up.
- Forever's Beast Training lists only what your current pet's family can learn: open it once with each family you use.
