# Folding Flight

**[Play it in your browser](https://harry0052.github.io/folding-flight/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original endless-arcade mobile game built with **Godot 4.7** and GDScript.

Throw a paper plane through an oversized living room and out over the city.
Hold to climb, let go to sink, and tap FOLD to refold the plane in mid-air:
the **glider** floats and rides rising air, the **dart** is fast and slim, the
**stunt** plane turns in a blink. Collect stamps, chain tricks, see how far it
goes.

Portrait, fully offline. No accounts, ads, analytics or purchases.

| Home | First flight | Dart through a slot | Glider on rising air | Headwind over the city | Results | Workshop | Postcards |
|---|---|---|---|---|---|---|---|
| ![Home](store/screenshots/01_home.png) | ![First flight](store/screenshots/02_first_flight.png) | ![Slot](store/screenshots/03_dart_through_the_slot.png) | ![Rising air](store/screenshots/04_glider_on_rising_air.png) | ![Headwind](store/screenshots/05_headwind_over_the_city.png) | ![Results](store/screenshots/06_results.png) | ![Workshop](store/screenshots/07_workshop.png) | ![Postcards](store/screenshots/08_postcards.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:** automated tests of the flight rules, the course generator
  and the save data; an automated play-through that drives every screen with
  real multi-touch input at four screen sizes; a 20-minute random-input soak; a
  sweep that flies every pooled course; and a debug Android build. Numbers and
  raw evidence are in [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:** play on a physical phone or tablet (how the hold and
  the fold button feel under real thumbs), frame rate on real hardware, and how
  the sound actually sounds (it is synthesised by code and has not been
  listened to by a person). See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md) for
  the device checklist to run before publishing.
- **Needs you:** developer accounts, signing keys, a final bundle identifier and
  the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

| Input | Action |
|---|---|
| Hold anywhere | Climb |
| Let go | Sink |
| Tap FOLD (bottom right; Settings can move it to the left) | Next fold: glider, dart, stunt, glider... |
| Keyboard (desktop, web) | Space / W / up to climb, F / right / enter to fold |

The three folds really fly differently (numbers in `data/tuning.json`):

| Fold | Speed | Lift | Turn | Wind | Size |
|---|---|---|---|---|---|
| Glider | slowest | sinks gently, climbs well | sluggish | carried most: soars on rising air, **stalls in a headwind** | biggest |
| Dart | fastest | weak climb | medium | hardly notices it | slimmest: made for narrow slots |
| Stunt | medium | climbs and dives fastest | answers at once | in between | in between |

- A fold takes a moment and then has a short **cooldown** (the ring on the FOLD
  button). The plane's hitbox morphs with the paper, so what you see is what can
  hit.
- When the piece ahead suits another fold, the FOLD button says so
  ("FOLD FOR DART"). It is advice, never a lock: every piece can be flown in any
  fold by a good enough pilot.
- **Wind**: streaks blowing against you are a headwind (slows the plane; the
  glider stalls and should fold to the dart), rising chevrons are an updraft.
- Touching the floor or an obstacle ends the flight. The ceiling only stops the
  climb. With **Flight assist** on (default) the first *soft* bump of a flight -
  the floor, a floating piece, or clipping an edge - is a warning bounce
  instead. Flying straight into the face of an obstacle always ends the flight.
- **Tricks**: a close shave past an obstacle, threading a narrow slot, skimming
  the floor, soaring as the glider on rising air. Tricks in quick succession
  build a combo of up to x5.
- Score = distance + tricks + stamps. Stamps are also the currency for paper,
  trails and a second starting point. Postcards are earned by flying, never
  bought.
- The very first flight is practice: three coached pieces, one for each fold,
  where no bump can end the flight.

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

On a desktop use the keyboard; the mouse acts as a single finger.

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. Run a subset with
`-- --only=<text>`, for example `-- --only=test_flight`.

The automated play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/flight-shots 390x844
```

It writes screenshots and a `report.json` to the output folder and exits
non-zero on any failure or engine error. `tools/collect_evidence.sh` runs
everything and refreshes `docs/evidence/`; `tools/make_test_report.py` then
rebuilds `docs/TEST_REPORT.md` from it.

## Project layout

```text
main.tscn               boot scene
scenes/                 home, game, results, workshop, shelf (thin wrappers around scripts/ui)
scripts/core/           boot, palette, content loading, progression rules
scripts/game/           flight simulation, course generator, reference pilot (no rendering code)
scripts/ui/             screens, HUD, fold button and all drawing code
kit/                    shared foundation: save file, audio, screen flow, widgets, test tools
data/                   tuning.json, segments.json (authored course pieces), catalog.json
assets/                 font (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (audio, icons, course sweep, evidence, report)
docs/                   test report, device test plan, export steps, store listing, bugs
```

How the blueprint's subsystems map to code:

| Subsystem | Where |
|---|---|
| FlightMotor | `FlightSim._fly` (hold to climb, release to sink, launch glide, stall) |
| PaperFormStats | `forms` in `data/tuning.json`, read through `FlightSim.form()` and `half_size()` |
| FormSwitcher | `FlightSim.fold()` (fixed order, cooldown, morphing hitbox) |
| WindField | wind zones built by `CourseGen.build_segment`, applied by `FlightSim.wind_at` |
| ObstacleSpawner | `CourseGen` (seeded chain of authored pieces, each slid up or down within reach of the last) |
| TrickDetector | `FlightSim._detect_tricks` (close shave, thread, skim, soar, combos) |
| StampAlbum | `Progress` (stamps banked exactly once, purchases, postcards) with the workshop and shelf screens |

Game rules never touch nodes: `scripts/game/flight_sim.gd` is a fixed-step
simulation that the screens only read from. That is what makes the rules
testable without a display and identical at 30, 60 or 144 fps.

## Tuning and content

- All balance numbers live in `data/tuning.json`.
- Course pieces are authored in `data/segments.json`: gates, stacks, hanging
  pieces, floating pieces, wind zones and stamps, measured from the piece's
  centre line. The generator slides each piece up or down, never asking for a
  bigger line change than `max_line_shift` from the piece before.
- After changing either file, re-check that every course can still be flown:

```bash
godot --headless --path . --script res://tests/run_tests.gd -- --only=test_course
```

```bash
godot --headless --path . --script res://tools/course_report.gd
```

  The second command flies every pooled course with the reference pilot, then
  with three pilots that never fold (one per fold), and rewrites
  `docs/course_report.txt`.
- Sound is rendered by `tools/make_audio.py` (needs `numpy`, `scipy`,
  `soundfile`). Icons are rasterised from `icon.svg` by `tools/make_icons.gd`.

## Browser preview

The playable page linked at the top is the game's real web export (Godot,
single-threaded, so it runs on plain static hosting) inside a phone-frame page.
It lives on the `gh-pages` branch and is served by GitHub Pages. To rebuild it:

```bash
tools/make_web_preview.sh /tmp/preview
```

Then commit the contents of that folder to `gh-pages`. Progress in the browser
is saved in the browser's own storage.

## Credits and licences

Game design, code, art and audio in this repository are original to this
project. See [LICENSE.md](LICENSE.md) for terms and third-party notices
(Godot Engine, and the Quicksand font under the SIL Open Font License). The
design brief this was built from is kept as [GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).
