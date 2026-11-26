# Manual test plan (physical devices)

Automated tests cover the rules, the save file and a scripted play-through.
They cannot judge feel, frame rate, sound or real fingers. Run this list on
real hardware before publishing. Mark each line PASS / FAIL and note the
device.

Suggested devices: one small Android phone (about 5.5", mid-range), one recent
iPhone with a notch or Dynamic Island, and one tablet if you intend to support
tablets.

## Install and first launch

- [ ] Fresh install starts with no network connection and reaches the home screen.
- [ ] Nothing important sits under the notch, status bar or home indicator; the FOLD button clears the home indicator.
- [ ] PLAY starts the first flight; the card disappears after about 3 seconds or on tap.
- [ ] The three coached pieces can be flown without being told what to do (watch a new player, do not coach).
- [ ] Bumping into things during the first flight bounces the plane instead of ending the flight.

## Core feel

- [ ] Touching the screen starts the climb at once; letting go starts the sink.
- [ ] The plane can be held level through a gate with small taps, in every fold.
- [ ] The FOLD button is easy to reach while the other thumb holds; both work at the same time with no missed presses.
- [ ] The fold is satisfying: the paper visibly snaps into its new shape with a sound (and a tick of vibration).
- [ ] The three folds feel clearly different: the glider floats, the dart is fast and thin, the stunt plane is twitchy.
- [ ] Tapping FOLD twice quickly folds once; the ring on the button makes the short wait obvious.
- [ ] The tip on the FOLD button ("FOLD FOR DART") is noticed and understood.
- [ ] A headwind is recognised before reaching it; a stalled glider is clearly in trouble and folding to the dart fixes it.
- [ ] Rising air visibly carries the glider up and over the stack behind it.
- [ ] The ceiling stops the climb without ending the flight, and that is not surprising.
- [ ] With Flight assist on, the first soft bump bounces and warns; the second ends the flight.
- [ ] Play 10 flights: every ending has an obvious cause shown on the result screen.
- [ ] Nothing ends a flight that did not look like a touch (the hitbox is the plane you see).
- [ ] Frame rate looks smooth for a 5-minute flight.

## Interruptions

- [ ] Phone call / notification shade during a flight: the game is paused when you return, and the plane has not moved.
- [ ] Press the home button mid-flight, reopen: the pause menu is showing; Resume gives a moment of level flight to get a thumb down.
- [ ] Force-close mid-flight, reopen: home offers CONTINUE FLIGHT from the piece you had reached, with the same stamps.
- [ ] Android back button: pauses during play, closes dialogs, leaves the app from home.
- [ ] Rotate the device: the game stays in portrait.

## Settings

- [ ] Music and sound sliders change volume independently; both at zero is silent.
- [ ] Vibration off stops all vibration.
- [ ] Reduce motion removes the screen flash and shake, stills the wind streaks and freezes the menu background; the game is still fully playable.
- [ ] Larger text applies on the next screen and nothing is clipped.
- [ ] Flight assist off: the first bump ends the flight.
- [ ] FOLD button on the left: the button moves, hints move out of its way, play is unchanged.
- [ ] How to play restarts the first flight.
- [ ] Reset progress asks first, then empties the album, unlocks and shelf but keeps settings.
- [ ] Privacy and Credits & licences open and scroll.

## Progress

- [ ] End a flight: the stamps shown on the result screen match the increase in the album.
- [ ] Buying a paper, a trail and the Rooftops works once each, costs the price shown, and survives closing the app.
- [ ] A chosen paper and trail show in the next flight; the Rooftops start over the city.
- [ ] An item that costs too much explains how many stamps are missing.
- [ ] A postcard appears on the shelf when it is announced; the others show real progress.
- [ ] Close and reopen the app: stamps, unlocks, postcards, best distance and settings are all still there.

## Sound (not yet reviewed by ear)

- [ ] Music loops without a gap or click.
- [ ] The three fold sounds are crisp and tell the folds apart.
- [ ] No effect is harsh, too loud relative to the others, or annoying after 5 minutes.
- [ ] Sound stops when the app goes to the background.

## Soak

- [ ] Play for 20 minutes including many quick retries: no crash, no slowdown, no stuck screen.
