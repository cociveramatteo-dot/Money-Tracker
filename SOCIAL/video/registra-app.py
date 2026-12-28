"""Registra il simulatore di prova mentre SocialDemoRecordingUITests usa l'app.
Uso: python3 SOCIAL/video/registra-app.py  ->  SOCIAL/clip-social/tino/ai/app.mp4.
Dopo una nuova registrazione ricontrolla i tagli SCREENS in tino_video.py."""
import pathlib
import subprocess
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
AI = ROOT / "SOCIAL" / "clip-social" / "tino" / "ai"
SIM = "0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654"  # iPhone 18 Pro B, mai quello di Matteo


def sim(*args, check=True):
    subprocess.run(["xcrun", "simctl", *args], check=check, capture_output=True)


base = ["xcodebuild", "-project", str(ROOT / "MoneyTracker.xcodeproj"), "-scheme", "MoneyTracker",
        "-destination", f"id={SIM}", "OTHER_SWIFT_FLAGS=$(inherited) -D COCI",
        "-only-testing:MoneyTrackerUITests/SocialDemoRecordingUITests"]
build = subprocess.run(base[:1] + ["build-for-testing"] + base[1:], capture_output=True, text=True)
if build.returncode:
    raise SystemExit(build.stdout[-4000:])
sim("boot", SIM, check=False)
sim("bootstatus", SIM, "-b")
sim("uninstall", SIM, "com.bucktrail.app", check=False)
sim("ui", SIM, "appearance", "light")
sim("status_bar", SIM, "override", "--time", "9:41", "--cellularBars", "4", "--wifiBars", "3",
    "--batteryLevel", "100", "--batteryState", "charged")

raw = AI / "app.mov"
rec = subprocess.Popen(["xcrun", "simctl", "io", SIM, "recordVideo", "--codec", "h264", "--force", str(raw)],
                       stderr=subprocess.PIPE, text=True)
for line in rec.stderr:
    if "Recording started" in line:
        break
t0 = time.time()
threading.Thread(target=rec.stderr.read, daemon=True).start()
test = subprocess.run(base[:1] + ["test-without-building"] + base[1:], capture_output=True, text=True)
rec.send_signal(2)
rec.wait()
marks = {p[1]: float(p[2]) - t0 for p in (l.split() for l in test.stdout.splitlines()) if p[:1] == ["MARK"]}
if "fine" not in marks:
    raise SystemExit(test.stdout[-4000:])
# fotogrammi a frequenza fissa: il simulatore registra solo quando lo schermo cambia
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(raw), "-vf", "fps=30,scale=604:-2",
                "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", str(AI / "app.mp4")], check=True)
raw.unlink()
print(marks)
