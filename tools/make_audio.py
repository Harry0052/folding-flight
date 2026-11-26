"""Renders every sound in assets/audio for Folding Flight.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the music loop is stereo Ogg Vorbis.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import audiokit as ak

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
KEY = 77  # F5 - the theme is in F major, so every chime agrees with the music
fx = ak.SFX(key=KEY, voice="pluck", scale="major")
low = ak.SFX(key=KEY - 12, voice="epiano", scale="major")
bell = ak.SFX(key=KEY, voice="bell", scale="major")


def mono(parts):
    return ak._mono(parts)


def fold(step):
    """The crisp snap of paper refolding, with a small note that tells the three folds apart."""
    return mono([(fx.paper(), 0.0, 0.0), (fx.tick(), 0.0, -6.0), (fx.pickup(step), 0.03, -9.0)])


SOUNDS = {
    # --- interface (tap layer)
    "tap": (low.tap(), dict(loud_db=-19)),
    "back": (low.back(), dict(loud_db=-19)),
    "toggle_on": (low.toggle(True), dict(loud_db=-19, max_len=0.25)),
    "toggle_off": (low.toggle(False), dict(loud_db=-19, max_len=0.25)),
    "equip": (fx.pickup(1), dict(loud_db=-17, max_len=0.3)),
    "buy": (bell.unlock(), dict(loud_db=-15, verb=0.2)),
    "deny": (low.error(), dict(loud_db=-22, max_len=0.3)),
    "new_best": (bell.win(), dict(loud_db=-15, verb=0.3)),
    # --- the flight (success layer)
    "fold_glider": (fold(0), dict(loud_db=-15, max_len=0.35)),
    "fold_dart": (fold(2), dict(loud_db=-15, max_len=0.35)),
    "fold_stunt": (fold(4), dict(loud_db=-15, max_len=0.35)),
    "stamp": (mono([(fx.stamp(), 0.0, -3.0), (fx.pickup(2), 0.02, -3.0)]), dict(loud_db=-17, max_len=0.3)),
    "trick": (bell.star(1), dict(loud_db=-15, verb=0.15, max_len=0.6)),
    "tutorial_done": (bell.success(), dict(loud_db=-15, verb=0.2)),
    "new_scene": (mono([(fx.page(), 0.0, 0.0), (bell.chime(2), 0.08, -5.0)]), dict(loud_db=-17, max_len=0.8, verb=0.15)),
    # --- the air (ambience layer, besides the music)
    "wind_headwind": (fx.wind(0.9), dict(loud_db=-20, max_len=0.9)),
    "wind_updraft": (fx.whoosh(True), dict(loud_db=-18, max_len=0.6)),
    # --- trouble (failure layer)
    "stall": (low.warning(), dict(loud_db=-17, max_len=0.6)),
    "bump": (mono([(fx.thud(), 0.0, 0.0), (fx.boing(), 0.0, -7.0)]), dict(loud_db=-15, max_len=0.45)),
    "crash": (mono([(fx.crumble(), 0.0, 0.0), (fx.paper(), 0.02, -2.0), (low.lose(), 0.16, -3.0)]), dict(loud_db=-15, max_len=1.3, verb=0.2)),
}

# Ambience layer: light and unhurried - an afternoon of paper planes.
THEME = dict(
    bpm=100, root=53, mode="major", bars=16, seed=58, prog=[0, 5, 3, 4, 0, 5, 1, 4],
    reverb=dict(decay=1.5, bright=0.55, wet_db=-9), peak_db=-4.0,
    tracks=[
        dict(type="pad", gain=-25, send=0.5, kw=dict(cutoff=1500.0)),
        dict(type="bass", pattern="rootfifth", gain=-13),
        dict(type="arp", inst="epiano", pattern="broken8", gain=-18, oct=1, send=0.3),
        dict(type="melody", inst="pizz", style="calm", gain=-15, oct=1, send=0.35),
        dict(type="drums", pattern="shaker", gain=-19),
    ],
)


def main():
    os.makedirs(OUT, exist_ok=True)
    print(f"{'sound':16s} {'sec':>5s} {'peak':>7s} {'rms':>7s} {'centroid':>9s}")
    for name, (raw, opts) in SOUNDS.items():
        x = ak.finish_sfx(raw, **opts)
        assert np.isfinite(x).all() and len(x) > 200, name
        ak.save_wav(os.path.join(OUT, name + ".wav"), x)
        st = ak.stats(x)
        print(f"{name:16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")
    song = ak.Song(THEME).render()
    assert np.isfinite(song).all()
    ak.save_ogg(os.path.join(OUT, "theme.ogg"), song)
    st = ak.stats(song)
    print(f"{'theme (music)':16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")


if __name__ == "__main__":
    main()
