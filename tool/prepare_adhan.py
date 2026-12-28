"""Prepare a licensed or user-supplied adhan recording for the Flutter app.

Run from the project folder with FFmpeg installed:
  python tool/prepare_adhan.py naqshbandi "path/to/recording.mp3"
Then run dart run tool/configure_platforms.dart before building.
"""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("voice", choices=["makkah", "naqshbandi", "rifaat", "minshawi", "banna", "abdulbasit", "husary", "athb", "athb2"])
parser.add_argument("recording", type=Path)
args = parser.parse_args()

source = args.recording.resolve(strict=True)
destination = Path(__file__).resolve().parent.parent / "assets" / "audio"
destination.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    full = Path(tmp) / f"{args.voice}_adhan.mp3"
    alert = Path(tmp) / f"{args.voice}_alert.caf"
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(source),
                    "-map", "0:a:0", "-ac", "1", "-ar", "44100", "-b:a", "96k",
                    str(full)], check=True)
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(full),
                    "-t", "25", "-ac", "1", "-ar", "22050", "-c:a", "pcm_s16le",
                    str(alert)], check=True)
    if full.stat().st_size == 0 or alert.stat().st_size == 0:
        raise RuntimeError("Invalid audio output")
    for generated in (full, alert):
        (destination / generated.name).write_bytes(generated.read_bytes())
print("Recording ready. Verify its speaker, sound and distribution permission before publishing.")
