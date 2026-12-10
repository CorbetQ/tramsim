"""Rebuild Angers' offline synthetic PA and rain layers with eSpeak NG + Audio Studio."""
import io
import json
import re
import subprocess
import unicodedata
import wave
from pathlib import Path

import numpy as np
from scipy import signal

from studio_lib import dsp
from studio_lib.core import write_json

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / "data/audio"
OUTPUT = AUDIO / "angers_2027"
RATE = 32000


def slug(name):
    latin = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    return re.sub("[^a-z0-9]+", "-", latin.lower()).strip("-")


def spoken_name(name):
    return name.replace("St-", "Saint ").replace("Jean XXIII", "Jean vingt-trois").replace("CHU", "C H U").replace("-", ", ")


def pa_audio(name):
    wav = subprocess.check_output(["espeak-ng", "-v", "fr", "-s", "150", "-p", "46",
                                   "--stdout", "Prochain arrêt, " + spoken_name(name) + "."])
    with wave.open(io.BytesIO(wav)) as reader:
        assert reader.getsampwidth() == 2 and reader.getnchannels() == 1
        data = np.frombuffer(reader.readframes(reader.getnframes()), dtype="<i2") / 32768
        data = signal.resample_poly(data, RATE, reader.getframerate())
    # Speaker bandwidth and one brief original attention tone before the voice.
    speech = signal.sosfilt(signal.butter(2, [220, 5200], fs=RATE, btype="bandpass", output="sos"), data)
    t = np.arange(round(.24 * RATE)) / RATE
    notice = .075 * (np.sin(2*np.pi*645*t) + .4*np.sin(2*np.pi*967.5*t)) * np.sin(np.pi*t/.24)**2
    return np.concatenate([notice, np.zeros(round(.10*RATE)), speech])[:, None]


def rain_audio():
    rng = np.random.default_rng(2027)
    size = int(RATE * 8.5)
    air = signal.sosfilt(signal.butter(2, [380, 6600], fs=RATE, btype="bandpass", output="sos"), rng.normal(0, .13, size))
    # Many small impacts with unique spectra over a continuous bed of spray.
    for pos in rng.integers(0, size - RATE//20, size=530):
        t = np.arange(RATE//20) / RATE
        drop = np.sin(2 * np.pi * rng.uniform(650, 4000) * t) * np.exp(-t*rng.uniform(140, 400))
        air[pos:pos+len(t)] += drop * rng.uniform(.03, .17)
    return dsp.loopify(air[:, None], RATE, .5)


def render(name, data, event, catalogue):
    out = OUTPUT / name
    # Match the studio's operating level without limiting narrow-band consonants.
    loudness = dsp.loudness(data, RATE)
    gain = min(10 ** ((-20 - loudness) / 20), .84 / np.max(np.abs(data)))
    dsp.export(data * gain, RATE, out)
    key = "asset:angers_2027/" + name
    catalogue[key] = {
        **dsp.analyze(out), "id": key, "importer_version": 2, "path": out.relative_to(ROOT).as_posix(),
        "name": name, "kind": "synthetic", "family": "angers", "event": event,
        "author": "TramSim contributors", "license": "LicenseRef-TramSim-Original",
        "license_url": "", "source_url": "https://github.com/CorbetQ/tramsim",
        "retrieved_at": None, "compatible_profiles": [], "derived_files": [],
        "quality": "synthetic", "validation_status": "technically_checked",
        "transformations": ["eSpeak NG French formant synthesis, original attention tone and speaker bandpass"
                            if event == "station_pa" else "seeded filtered noise and damped impacts, circular crossfade"],
        "provenance_evidence": ["tools/audio/build_angers_announcements.py", "data/audio/angers_2027/README.md"],
    }


def main():
    names = {s["name"] for s in json.loads((ROOT / "data/stations/angers.json").read_text())["stations"]}
    sources = json.loads((AUDIO / "sources.json").read_text())
    manifest = {}
    OUTPUT.mkdir(exist_ok=True)
    for name in sorted(names):
        filename = "pa-" + slug(name) + ".ogg"
        render(filename, pa_audio(name), "station_pa", sources["catalogue"])
        manifest[name] = filename
    render("rain.ogg", rain_audio(), "rain", sources["catalogue"])
    write_json(OUTPUT / "announcements.json", manifest)
    write_json(AUDIO / "sources.json", sources)


if __name__ == "__main__":
    main()
