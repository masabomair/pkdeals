"""Checks on an emulator that the APK really updates itself (test-update.yml).

apks/1.apk is installed as if downloaded from the website. Version 2 is then
offered: the app must ask, and install it after a tap. Version 3 must install
with no tap at all once the app has been left."""
import base64
import functools
import http.server
import os
import re
import subprocess
import threading
import time

PKG = "pk.salemela.app"


def sh(*a, check=True):
    return subprocess.run(["adb", "shell", *a], capture_output=True, text=True, check=check, timeout=60).stdout


def version():
    return int(re.search(r"versionCode=(\d+)", sh("dumpsys", "package", PKG)).group(1))


def offer(n):
    out = subprocess.run(["python3", "tool/update_json.py", f"apks/{n}.apk", str(9000 + n), f"9.0.{n}",
                          f"http://10.0.2.2:8000/{n}.apk"], capture_output=True, text=True, check=True).stdout
    open("apks/update.json", "w").write(out)


def screen():
    sh("rm", "-f", "/sdcard/ui.xml", check=False)   # never read an old screen
    sh("uiautomator", "dump", "/sdcard/ui.xml", check=False)
    return sh("cat", "/sdcard/ui.xml", check=False)


def shot(name):
    os.makedirs("shots", exist_ok=True)
    with open(f"shots/{name}.png", "wb") as f:
        subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=f, timeout=60)


def fail(why):
    """Prints what the phone was doing, for the workflow log."""
    shot("failed")
    print("SCREEN", base64.b64encode(open("shots/failed.png", "rb").read()).decode())
    print("FOCUS", sh("sh", "-c", "'dumpsys window | grep -E mCurrentFocus'", check=False))
    log = subprocess.run(["adb", "logcat", "-d"], capture_output=True, text=True, errors="replace").stdout
    for line in log.splitlines():
        if re.search(r"Updater|PackageInstall|PackageManager|InstallStaging|salemela|WM-|AndroidRuntime|Background activity", line):
            print("LOG", line[:400])
    raise SystemExit(f"{why} (version {version()})")


def tap(*labels, wait=90, optional=False):
    """Taps the first thing on screen with one of these labels."""
    end = time.time() + wait
    while time.time() < end:
        xml = screen()
        for want in labels:
            for node in re.findall(r"<node [^>]*>", xml):
                text = re.search(r' text="([^"]*)"', node).group(1)
                desc = re.search(r' content-desc="([^"]*)"', node).group(1)
                if want.lower() in (text.lower(), desc.lower()):
                    x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node).groups())
                    print("tap", want, flush=True)
                    sh("input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
                    return True
        time.sleep(2)
    if optional:
        return False
    fail(f"never saw {labels}")


def wait_version(code, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if version() == code:
            return
        time.sleep(3)
    fail(f"expected version {code}")


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        print("server:", fmt % args, flush=True)


srv = http.server.ThreadingHTTPServer(("0.0.0.0", 8000), functools.partial(Quiet, directory="apks"))
threading.Thread(target=srv.serve_forever, daemon=True).start()

subprocess.run(["adb", "install", "apks/1.apk"], check=True)
sh("appops", "set", PKG, "REQUEST_INSTALL_PACKAGES", "allow")   # the "allow from this source" switch
sh("pm", "grant", PKG, "android.permission.POST_NOTIFICATIONS", check=False)
sh("svc", "wifi", "enable")
offer(2)
sh("am", "start", "-n", f"{PKG}/pk.dealsapp.pk_deals.MainActivity")
tap("Skip")
tap("Update now")
shot("asked")
# Android's own question; it may let an app update itself without asking
tap("Update", "Install", wait=20, optional=True)
wait_version(9002, 120)
print("OK: updated to version 2 after a tap")

offer(3)
time.sleep(5)
sh("am", "start", "-n", f"{PKG}/pk.dealsapp.pk_deals.MainActivity")
time.sleep(25)
assert version() == 9002, "updated while the app was being used"
shot("second-open")
assert "Update now" not in screen(), "asked although it can update on its own"
sh("input", "keyevent", "KEYCODE_HOME")
wait_version(9003, 240)
print("OK: updated to version 3 with no tap")
