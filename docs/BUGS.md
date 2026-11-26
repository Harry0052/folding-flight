# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never run on a physical phone or tablet. | Hold-to-climb is all about feel: whether the glider is pleasantly floaty or just slow to answer, and whether the FOLD button sits well under a thumb, can only be judged with real hands. Everything was tested with scripted touches on a software renderer. | Run `docs/MANUAL_TEST.md` on real devices. |
| 2 | Audio has not been listened to by a person. | All sounds and the music loop are synthesised by code and checked only numerically (levels, length, loop seam). The paper "snap" of the fold is the signature sound and may need tuning. | Listen on a phone speaker and headphones; tune `tools/make_audio.py` or replace files in `assets/audio`. |
| 3 | Bundle identifier is a placeholder (`com.harry0052.foldingflight`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 4 | Only a debug-signed APK was built. | Store builds need a release keystore (Android App Bundle) and a Mac with Xcode (iOS). | Follow `docs/EXPORT.md`. |
| 5 | Difficulty and prices have only been played by scripts. | The reference pilot flies every course without touching anything, which proves the courses are fair, not that the pace suits people. It also collects far more stamps per flight than a person will, so the workshop prices are first guesses. | Watch new players; tune speeds, gaps and costs in `data/`. |

## P2

| # | Issue | Notes |
|---|---|---|
| 6 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 7 | Shape edges are not anti-aliased (the Compatibility renderer has no 2D MSAA). | Invisible on high-density phone screens; slightly visible on low-density tablets. |
| 8 | One music loop for the whole game. | A second loop for the city would add variety. |
| 9 | English only. | All text is in code; no localisation tables yet. |
| 10 | The plane is drawn tilted by up to 9 degrees when climbing or diving, while its hitbox stays level. | The tips of the drawn plane can stick out of the box by about 4 px, so the drawing can brush something without it counting. It never counts a hit the drawing does not show. |
| 11 | The living room and the city use the same course pieces with different art. | The launch content the blueprint asks for is two motifs; pieces unique to each would add variety. |
| 12 | Background decorations near the join between room and city disappear a little before the window frame reaches them. | Cosmetic: they are skipped rather than cut in half. |
| 13 | A resumed flight starts at the beginning of the piece last reached, thrown again as the glider. | By design (a checkpoint is saved at each new piece). Stamps, distance and tricks are kept; the stamps of that piece can be collected again once. |
| 14 | A glider in a headwind crawls. | Intended as the lesson "fold to the dart" (the HUD says STALL and the FOLD button asks for the dart), and it is always survivable, but an unlucky first meeting may feel slow. |
| 15 | Pausing gives a short level glide on resume. | So a thumb can get back on the screen; pausing over and over would therefore fly level for free. Harmless in a single-player game with no leaderboard. |
| 16 | Postcard pictures are simple generated scenes. | Each card is distinct but they are not illustrations of their titles. |
| 17 | The debug APK manifest lists `android.permission.DUMP` (from Godot's debug template). | Confirm it is absent from the release build's manifest before upload. |
| 18 | Safe-area insets were only exercised with simulated values. | Real cut-out shapes should be checked on a notched device. |
| 19 | On wide screens (tablets, desktop) more of the course ahead is visible. | Intentional: the whole height of the corridor is always shown, so wider screens see further. It makes the game a little easier there. |
| 20 | The menu background (a live flight) is frozen when Reduce motion is on. | Intentional. |
