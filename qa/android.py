"""Drives Sale Mela on the Android emulator with adb: taps, swipes, screenshots
and the accessibility tree (what a screen reader would see)."""
import os, re, subprocess, sys, time, xml.etree.ElementTree as ET
PKG = "pk.salemela.app"
OUT = "shots/android"; os.makedirs(OUT, exist_ok=True)
N = [0]

def sh(cmd, check=False, timeout=60):
    r = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=timeout)
    if check and r.returncode: print("CMD-FAIL", cmd, r.stderr[-300:])
    return r.stdout.strip()

def adb(c, **k): return sh("adb " + c, **k)

def nodes():
    for _ in range(2):
        out = adb("exec-out uiautomator dump --compressed /dev/tty", timeout=25)
        i = out.find("<?xml")
        if i >= 0:
            try:
                root = ET.fromstring(out[i:out.rfind(">") + 1])
                res = []
                for n in root.iter("node"):
                    lab = (n.get("text") or "") or (n.get("content-desc") or "")
                    m = re.findall(r"\d+", n.get("bounds", ""))
                    if lab and len(m) == 4:
                        x1, y1, x2, y2 = map(int, m)
                        res.append((lab.replace("\n", " / "), (x1 + x2) // 2, (y1 + y2) // 2, n.get("clickable")))
                anr = [r for r in res if "isn't responding" in r[0] or "isn’t responding" in r[0] or "send you notifications?" in r[0]]
                if anr and not getattr(nodes, "busy", False):
                    w = [r for r in res if r[0] in ("Wait", "Close app", "Allow")]
                    if w:
                        print("ANR-DISMISS", anr[0][0]); adb(f"shell input tap {w[-1][1]} {w[-1][2]}"); time.sleep(2)
                        nodes.busy = True
                        try: return nodes()
                        finally: nodes.busy = False
                return res
            except ET.ParseError:
                pass
        time.sleep(1)
    print("DUMP-FAIL", out[:200]); return []

def ui(name=""):
    ns = nodes()
    print("UI", name, "|", " ¦ ".join(f"{l}@{x},{y}" for l, x, y, _ in ns)[:3500])
    return ns

def shot(name, dump=True):
    N[0] += 1
    fn = f"{OUT}/{N[0]:03d}-{name}.png"
    sh(f"adb exec-out screencap -p > '{fn}'")
    print("SHOT", fn)
    if dump: ui(name)

def find(label, ns=None, exact=False):
    ns = nodes() if ns is None else ns
    lo = label.lower()
    for l, x, y, c in ns:
        if (l.lower() == lo) if exact else (lo in l.lower()):
            return x, y
    return None

def tap(label, wait=2.0, exact=False, timeout=8):
    end = time.time() + timeout
    while time.time() < end:
        p = find(label, exact=exact)
        if p:
            adb(f"shell input tap {p[0]} {p[1]}"); print("TAP", label, p); time.sleep(wait); return True
        time.sleep(1)
    print("TAP-FAIL", label); return False

def tapxy(x, y, wait=2.0, why=""):
    adb(f"shell input tap {x} {y}"); print("TAPXY", x, y, why); time.sleep(wait)

def swipe(x1, y1, x2, y2, ms=300, wait=1.5):
    adb(f"shell input swipe {x1} {y1} {x2} {y2} {ms}"); time.sleep(wait)

def back(wait=1.5): adb("shell input keyevent 4"); time.sleep(wait)

def wait_for(label, timeout=30):
    end = time.time() + timeout
    while time.time() < end:
        if find(label): print("SEEN", label); return True
        time.sleep(2)
    print("NOT-SEEN", label); return False

def launch(wait=8):
    adb(f"shell monkey -p {PKG} -c android.intent.category.LAUNCHER 1"); time.sleep(wait)

def stop(): adb(f"shell am force-stop {PKG}"); time.sleep(1)

def version():
    v = adb(f"shell dumpsys package {PKG}")
    print("VERSION", re.findall(r"versionName=\S+|versionCode=\d+", v)[:2])

# --------------------------------------------------------------- scenarios
def s_explore():
    adb("install -r apk/old.apk", check=True, timeout=180); version()
    launch(1); shot("old-splash", dump=False); time.sleep(10); shot("old-welcome")
    tap("Get started"); shot("account")
    tap("Continue as guest"); shot("who")
    tap("Boys", exact=True); tap("Next"); time.sleep(3); shot("deck")
    swipe(540, 1100, 1000, 1150); shot("after-right")
    swipe(540, 1100, 80, 1150); shot("after-left")
    tap("Skip this step"); shot("brands")
    tap("Next"); shot("notify")
    tap("Allow notifications"); time.sleep(2); shot("permission")
    tap("Allow", exact=True); time.sleep(6); shot("home-old")
    stop()
    adb("install -r apk/SaleMela-3.4.1.apk", check=True, timeout=180); version()
    launch(10); shot("after-update")
    time.sleep(10); shot("after-update-20s")
    swipe(540, 1800, 540, 700); shot("home-scrolled")


def drag_hold(x1, y1, x2, y2, name):
    adb(f"shell input motionevent DOWN {x1} {y1}")
    for i in range(1, 6):
        adb(f"shell input motionevent MOVE {x1 + (x2 - x1) * i // 5} {y1 + (y2 - y1) * i // 5}")
    time.sleep(0.4); shot(name, dump=False)
    adb(f"shell input motionevent MOVE {x2 + (x2 - x1)} {y2}")
    adb(f"shell input motionevent UP {x2 + (x2 - x1)} {y2}"); time.sleep(1.5)

def net(on):
    v = "enable" if on else "disable"
    adb(f"shell svc wifi {v}"); adb(f"shell svc data {v}"); time.sleep(3); print("NET", v)

def first_card(skip=0):
    ns = nodes()
    cards = [(l, x, y) for l, x, y, _ in ns if "Rs " in l and "%" in l and y > 600]
    print("CARDS", [c[0][:60] for c in cards[:6]])
    if len(cards) > skip:
        l, x, y = cards[skip]; adb(f"shell input tap {x} {y}"); print("TAP card", l[:80]); time.sleep(3); return l
    return None

HEART, SHARE, SHOP = (600, 2236), (760, 2236), (944, 2236)

def ready(timeout=120):
    t0 = time.time()
    while time.time() - t0 < timeout:
        if nodes(): return round(time.time() - t0, 1)
        time.sleep(2)
    return None

def s_cold():
    adb("logcat -G 16M")
    adb("install -r apk/SaleMela-3.4.1.apk", check=True, timeout=180)
    for i, toggle in enumerate((False, False, True, False)):
        stop(); adb(f"shell pm clear {PKG}"); adb("logcat -c")
        if toggle: net(False); net(True)
        t0 = time.time(); launch(0)
        seen = None
        while time.time() - t0 < 150:
            if find("Get started"): seen = round(time.time() - t0, 1); break
            time.sleep(2)
        print("COLD", i, "net-toggled" if toggle else "", "welcome after", seen, "s")
        shot(f"cold-{i}", dump=False)
        open(f"{OUT}/../logcat-cold-{i}.txt", "w").write(adb("logcat -d", timeout=60)[-600000:])

def s_install():
    stop(); adb(f"uninstall {PKG}")
    adb("install -r apk/old.apk", check=True, timeout=180); version()
    launch(5); print("READY", ready()); tap("Skip", exact=True); time.sleep(5); shot("old-home")
    first_card(); time.sleep(2); tapxy(*HEART, 2, "heart"); shot("old-product-hearted")
    back(); tap("Profile"); tap("Dark", exact=True); time.sleep(2); shot("old-profile-dark")
    stop()
    adb("install -r apk/SaleMela-3.4.1.apk", check=True, timeout=180); version()
    launch(3); print("READY", ready()); time.sleep(5); shot("upd-home")
    tap("Saved"); time.sleep(2); shot("upd-saved")
    tap("Profile"); shot("upd-profile")
    tap("Light", exact=True); time.sleep(1); tap("System", exact=True); time.sleep(1); shot("theme-system")
    tap("Home"); time.sleep(2)
    stop(); launch(2); shot("second-open-2s", dump=False); time.sleep(4); shot("second-open-6s")
    adb(f"shell pm clear {PKG}"); net(False); launch(5); print("READY", ready())
    tap("Skip", exact=True); time.sleep(8); shot("fresh-offline-home"); net(True); time.sleep(5)
    for t in ("Try again", "Retry"):
        if find(t): tap(t); break
    time.sleep(8); shot("fresh-offline-retry")
    adb(f"shell pm clear {PKG}"); launch(5); print("READY", ready()); shot("fresh-welcome")

def s_setup():
    tap("Get started"); shot("account")
    tap("Sign up or log in with email"); time.sleep(2); shot("email-form"); back(); time.sleep(1); shot("after-back")
    tap("Continue as guest"); tap("Boys", exact=True); tap("Next"); time.sleep(3); shot("deck")
    drag_hold(540, 1100, 850, 1120, "deck-drag-right")
    shot("deck-after-right")
    drag_hold(540, 1100, 230, 1120, "deck-drag-left")
    tap("Save", exact=True); shot("deck-after-save")
    tapxy(540, 1000, 3, "card"); shot("deck-card-open"); back(2); shot("deck-after-back")
    for i in range(12):
        if find("tuned"): break
        swipe(540, 1100, 1000, 1150, wait=1.2)
    shot("deck-done")
    tap("Next"); time.sleep(2)
    ns = nodes(); tiles = [(l, x, y) for l, x, y, _ in ns if "Up to" in l][:3]
    for l, x, y in tiles: tapxy(x, y, 1, l)
    shot("brands-followed")
    tap("Next"); shot("notify")
    tap("Allow notifications", exact=True); time.sleep(2); shot("permission")
    tap("Allow", exact=True); time.sleep(8); shot("home-boys")
    swipe(540, 1900, 540, 700); shot("home-boys-scroll")

def s_home():
    swipe(540, 700, 540, 1900); swipe(540, 700, 540, 1900)
    tap("Boys", exact=True); shot("who-menu")
    tap("Girls", exact=True); time.sleep(3); shot("home-girls"); swipe(540, 1900, 540, 700); shot("home-girls-scroll"); swipe(540, 700, 540, 1900)
    tap("Girls", exact=True); tap("Women", exact=True); time.sleep(3); shot("home-women"); swipe(540, 1900, 540, 700); shot("home-women-scroll"); swipe(540, 700, 540, 1900)
    tap("Women", exact=True); tap("Everyone", exact=True); time.sleep(3); shot("home-everyone")
    tap("Last chance"); time.sleep(2); shot("chip-last-chance"); tap("Last chance"); time.sleep(2)
    tap("New today"); time.sleep(2); shot("chip-new-today"); tap("New today"); time.sleep(2)
    tap("Lawn", exact=True); time.sleep(2); shot("chip-lawn"); tap("Lawn", exact=True); time.sleep(2)
    tap("Just dropped"); time.sleep(2); shot("just-dropped-open")
    tap("See all"); time.sleep(3); shot("just-dropped-see-all")
    tap("Engine"); time.sleep(3); shot("brand-engine"); back(2)
    swipe(540, 600, 540, 1900, ms=600, wait=0.3); shot("pull-refresh", dump=False); time.sleep(4)
    for i in range(14): swipe(540, 2000, 540, 400, ms=200, wait=0.6)
    time.sleep(3); shot("scrolled-far")
    tap("Swipe", exact=True); time.sleep(3); shot("picks-deck")
    for i in range(12):
        if find("tuned") or find("Done", exact=True): break
        swipe(540, 1100, 1000, 1150, wait=1.2)
    shot("picks-done")
    for t in ("Done", "See my Home", "Close"):
        if find(t, exact=True): tap(t, exact=True); break
    time.sleep(3); swipe(540, 700, 540, 1900); swipe(540, 700, 540, 1900); shot("home-after-picks")


def typ(text):
    t = text.replace(" ", "%s").replace("'", "")
    sh(f"adb shell \"input text '{t}'\""); time.sleep(1)

def enter(wait=3): adb("shell input keyevent 66"); time.sleep(wait)

def home_top():
    tap("Home / Tab", exact=False); time.sleep(1)
    for _ in range(3): swipe(540, 700, 540, 1900, wait=0.5)

def s_search():
    home_top()
    tapxy(420, 209, 2, "search field"); shot("search-open")
    typ("lawn"); time.sleep(2); shot("search-lawn")
    ns = nodes(); sug = [(l, x, y) for l, x, y, _ in ns if "lawn" in l.lower() and y > 300]
    print("SUGGEST", [s[0] for s in sug[:8]])
    if sug: tapxy(sug[0][1], sug[0][2], 3, "suggestion " + sug[0][0]); shot("search-lawn-results")
    back(); in_app(); back(); in_app(); home_top()
    tapxy(420, 209, 2, "search field"); typ("engine"); time.sleep(2); shot("search-engine")
    back(); in_app(); back(); in_app(); home_top()
    tapxy(420, 209, 2, "search field"); shot("search-recent")
    if tap("Clear", exact=True, timeout=3): shot("search-recent-cleared")
    back(); in_app()

ASKS = ["lawn 3 piece under 3000", "mjhe bachu k bta den", "beti ke liye frock",
        "beta 5 saal ke liye jacket", "abbu ke liye kaala kurta 3 hazar tak",
        "is khaadi on sale?", "xyz qwe"]

def s_ask():
    home_top()
    tap("Ask", exact=True); time.sleep(2); shot("ask-open")
    for k, q in enumerate(ASKS):
        p = find("Send")
        if p: tapxy(p[0] - 450, p[1], 1, "input")
        typ(q)
        if not tap("Send", exact=True, timeout=3): enter()
        time.sleep(4); shot(f"ask-{k}")
    if tap("See all", timeout=3): time.sleep(3); shot("ask-see-all"); back()
    back(); in_app()

def s_filters():
    in_app(); home_top()
    tap("Filters"); time.sleep(2); shot("filters-1")
    for k in range(4): swipe(540, 1900, 540, 900); shot(f"filters-{k+2}")
    for _ in range(6): swipe(540, 900, 540, 1900, wait=0.4)
    for opt in ("Unstitched", "Lawn", "3 Piece"):
        tap(opt, exact=True, timeout=3); time.sleep(1); print("SHOW", [l for l, *_ in nodes() if l.startswith("Show ")])
    shot("filters-chosen")
    tap("Reset", exact=True, timeout=3); time.sleep(1); shot("filters-reset")
    back(); time.sleep(1)
    # boys + age
    tap("Everyone", exact=True); tap("Boys", exact=True); time.sleep(3)
    tap("Filters"); time.sleep(2)
    for _ in range(8):
        if find("4–6 years") or find("4-6 years"): break
        swipe(540, 1900, 540, 1200)
    tap("4–6 years", timeout=3) or tap("4-6 years", timeout=3); time.sleep(1); shot("filters-age")
    s_ = [l for l, *_ in nodes() if l.startswith("Show ")]; print("SHOW", s_)
    if s_: tap(s_[0]); time.sleep(3)
    shot("boys-age-4-6"); swipe(540, 1900, 540, 700); shot("boys-age-4-6-scroll")
    tap("Boys", exact=True); tap("Women", exact=True); time.sleep(3)
    tap("Filters"); time.sleep(2)
    for _ in range(8): swipe(540, 1900, 540, 1200, wait=0.5)
    shot("women-filters-bottom")
    back(); tap("Women", exact=True); tap("Everyone", exact=True); time.sleep(3)
    tap("Discount", exact=True); time.sleep(2); shot("sort-menu")
    for opt in ("Price: low to high", "Low to high", "Newest", "For you", "Most saved"):
        if tap(opt, timeout=2): time.sleep(3); shot("sort-" + opt.replace(" ", "_").replace(":", "")); tap(opt.split(":")[0].split()[0], timeout=2); time.sleep(1)
    back()

def s_product():
    in_app(); home_top()
    first_card(1); shot("p-immediate", dump=False); time.sleep(3); shot("p-3s")
    tapxy(1000, 1676, 3, "zoom"); shot("p-zoom"); back(2)
    swipe(540, 1900, 540, 900); shot("p-scrolled")
    if tap("Report a problem", timeout=3):
        shot("report-sheet"); tap("Wrong price", timeout=3); shot("report-chosen")
        tap("Send report", timeout=3); time.sleep(4); shot("report-sent")
    tapxy(*SHARE, 3, "share"); shot("p-share-sheet"); back(2)
    tapxy(*HEART, 2, "heart"); shot("p-hearted")
    tapxy(*SHOP, 6, "shop")
    print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'"))
    print("INTENT", sh("adb shell dumpsys activity activities | grep -E 'dat=|Intent' | head -8"))
    shot("p-shop-opened"); back(3); in_app()
    seen = {}
    for k in range(6):
        home_top(); first_card(2 + k); time.sleep(3)
        ls = [l for l, *_ in nodes()]
        pills = [l for l in ls if any(w in l for w in ("Lowest price", "Price dropped", "In stock", "Sold out", "Price updated", "Checking"))]
        print("PILLS", k, pills); back(2); in_app()
    tap("Saved"); time.sleep(2); shot("saved-tab")

def s_more():
    in_app()
    tap("Brands"); time.sleep(3); shot("brands-tab")
    p = find("Search"); 
    if p: tapxy(*p, 1, "brand search"); typ("khaadi"); time.sleep(2); shot("brands-khaadi")
    tap("Khaadi", timeout=3); time.sleep(4); shot("khaadi-open"); back(2); in_app()
    tap("Brands"); time.sleep(2); shot("brands-tab-2")
    tap("Home"); time.sleep(2); tap("Notifications"); time.sleep(2); shot("inbox"); back(); in_app()
    tap("Profile"); time.sleep(2)
    tap("Edit preferences"); time.sleep(3); shot("edit-prefs"); back(2); in_app(); shot("after-edit-prefs")
    tap("Profile"); time.sleep(1)
    tap("Saved item alerts"); time.sleep(1); shot("toggle-saved-alerts"); tap("Saved item alerts"); time.sleep(1)
    swipe(540, 1900, 540, 900)
    tap("Send feedback"); time.sleep(2); shot("feedback")
    tap("Love it", timeout=3); typ("QA test from Claude"); back(1)
    tap("Send feedback", exact=True, timeout=3); time.sleep(4); shot("feedback-sent")
    tap("Contact us"); time.sleep(4); shot("contact"); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'")); back(2); in_app()
    tap("Share Sale Mela"); time.sleep(3); shot("share-app"); back(2); in_app()
    swipe(540, 1900, 540, 900)
    tap("Clear recent searches"); time.sleep(2); shot("cleared-recent")


def in_app():
    f = adb("shell dumpsys window | grep mCurrentFocus")
    if PKG not in f:
        print("RELAUNCH (focus was", f[-80:], ")"); launch(6)

def s_prep():
    stop(); adb(f"uninstall {PKG}")
    adb("install apk/SaleMela-3.4.1.apk", check=True, timeout=180)
    launch(5); print("READY", ready()); tap("Skip", exact=True); time.sleep(8); shot("prep-home")

def time_to_cards(label):
    stop(); t0 = time.time(); launch(0); first = None
    while time.time() - t0 < 20:
        ns = nodes()
        if any("Rs " in l for l, *_ in ns): first = round(time.time() - t0, 1); break
        time.sleep(0.3)
    print("TIMING", label, "first deal card after", first, "s")

def s_timing():
    for k in range(3): time_to_cards(f"online-{k}")
    net(False)
    for k in range(2): time_to_cards(f"offline-{k}")
    net(True); time.sleep(5)

def s_home2():
    in_app(); home_top()
    tap("Engine"); time.sleep(4); shot("brand-engine"); back(2); in_app()
    home_top(); swipe(540, 700, 540, 1900, ms=700, wait=0.2); shot("pull-refresh", dump=False); time.sleep(4); shot("after-refresh")
    for i in range(15): swipe(540, 2000, 540, 400, ms=200, wait=0.5)
    time.sleep(3); shot("scrolled-far")
    home_top(); tap("Swipe", exact=True); time.sleep(3); shot("picks-deck")
    for i in range(12):
        if find("tuned"): break
        swipe(540, 1100, 1000, 1150, wait=1.2)
    shot("picks-done")
    for t in ("Next", "Done", "See my Home"):
        if find(t, exact=True): tap(t, exact=True); break
    time.sleep(3); in_app(); home_top(); shot("home-after-picks")
    stop(); launch(8); home_top(); shot("home-after-reopen")


def edits():
    out = adb("exec-out uiautomator dump --compressed /dev/tty", timeout=25)
    res = []
    for m in re.finditer(r'<node[^>]*class="android.widget.EditText"[^>]*>', out):
        b = re.findall(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', m.group(0))
        if b:
            x1, y1, x2, y2 = map(int, b[0]); res.append(((x1 + x2) // 2, (y1 + y2) // 2))
    print("EDITS", res); return res

def fill(values):
    es = edits()
    for (x, y), v in zip(es, values):
        tapxy(x, y, 0.8, "field"); typ(v)
    adb("shell input keyevent 111"); time.sleep(1)  # hide keyboard

def s_account():
    import random
    email = f"qa.salemela.{int(time.time())}@example.com"; pw = f"Qa{random.randint(10**7, 10**8)}x"
    print("ACCOUNT", email)
    stop(); adb(f"shell pm clear {PKG}"); launch(6); print("READY", ready())
    tap("Get started"); tap("Sign up or log in with email"); time.sleep(2)
    tap("New here? Create an account"); time.sleep(2); shot("signup-form")
    fill(["QA Test", email, pw, pw]); shot("signup-filled")
    tap("Create account", exact=True); time.sleep(8); shot("after-signup")
    tap("Skip", exact=True); time.sleep(8); in_app(); home_top()
    for k in (0, 1):
        first_card(k); time.sleep(2); tapxy(*HEART, 2, "heart"); back(2); in_app()
    tap("Saved"); time.sleep(2); shot("acct-saved")
    time.sleep(10)
    r = subprocess.run(["python3", "qa/web_sync.py", email, pw], capture_output=True, text=True, timeout=240)
    print(r.stdout[-4000:], r.stderr[-800:])
    tap("Profile"); time.sleep(2); shot("acct-profile")
    tap("Account options"); time.sleep(1); shot("acct-menu")
    tap("Sign out", exact=True); time.sleep(4); shot("signed-out")
    tap("Saved"); time.sleep(2); shot("saved-after-signout")
    tap("Profile"); time.sleep(2); tap("Use email instead"); time.sleep(2)
    fill([email, pw + "wrong"]); tap("Log in", exact=True); time.sleep(5); shot("wrong-password")
    es = edits()
    if len(es) >= 2:
        tapxy(*es[1], 0.5, "pw field"); adb("shell input keyevent 123")
        for _ in range(len(pw) + 8): adb("shell input keyevent 67")
        typ(pw); adb("shell input keyevent 111"); time.sleep(1)
    tap("Log in", exact=True); time.sleep(8); shot("logged-in-again")
    tap("Saved"); time.sleep(3); shot("saved-after-login")
    tap("Profile"); time.sleep(2); tap("Account options"); time.sleep(1)
    tap("Delete my account"); time.sleep(2); shot("delete-confirm")
    tap("Delete account", exact=True) or tap("Delete", exact=True); time.sleep(4); shot("delete-step2")
    if find("Confirm your password"):
        es = edits()
        if es: tapxy(*es[0], 0.5, "pw"); typ(pw)
        tap("Continue", exact=True); time.sleep(6)
    shot("deleted")

def s_notnow():
    stop(); adb(f"shell pm clear {PKG}"); launch(6); print("READY", ready())
    tap("Get started"); tap("Continue as guest"); tap("Everyone", exact=True); tap("Next"); time.sleep(3)
    tap("Skip this step"); time.sleep(2); tap("Next"); time.sleep(2); shot("notify-2")
    tap("Not now", exact=True); time.sleep(5); shot("after-not-now")


CLOSE = (985, 223)

def close_product(): tapxy(*CLOSE, 2, "close product"); in_app()

def s_home3():
    in_app(); home_top()
    tap("Engine"); time.sleep(4); shot("brand-engine")
    tap("Back", exact=True, timeout=3) or back(2); in_app(); home_top()
    swipe(540, 1000, 540, 2100, ms=900, wait=0.2); shot("pull-refresh", dump=False); time.sleep(5); shot("after-refresh")
    for i in range(18): swipe(540, 2000, 540, 400, ms=200, wait=0.5)
    time.sleep(4); shot("scrolled-far")

def s_ask2():
    in_app(); home_top()
    tap("Ask", exact=True); time.sleep(3); shot("ask-open")
    for k, q in enumerate(ASKS):
        es = edits()
        if es: tapxy(*es[-1], 0.8, "ask input")
        typ(q); adb("shell input keyevent 111"); time.sleep(0.5)
        if not tap("Send", exact=True, timeout=3): enter()
        time.sleep(4); shot(f"ask-{k}")
    if tap("See all", timeout=3): time.sleep(3); shot("ask-see-all"); back(2)
    back(2); in_app()

def show_button():
    for l, x, y, _ in nodes():
        if l.startswith("Show ") and "deals" in l: return l, x, y
    return None

def s_filters2():
    in_app(); home_top()
    tap("Everyone", exact=True); tap("Boys", exact=True); time.sleep(3)
    tap("Filters", exact=True); time.sleep(2)
    for _ in range(8):
        if find("4–6 years"): break
        swipe(540, 1900, 540, 1300)
    print("SHOW before", show_button()); tap("4–6 years"); time.sleep(1); b = show_button(); print("SHOW after", b)
    shot("filters-age")
    if b: tapxy(b[1], b[2], 3, b[0])
    shot("boys-4-6"); swipe(540, 1900, 540, 800); shot("boys-4-6-more")
    for k in range(3):
        first_card(k); time.sleep(2); ui(f"age-item-{k}"); close_product()
    tap("Boys", exact=True); tap("Women", exact=True); time.sleep(3); shot("women-after-age")
    tap("Filters", exact=True); time.sleep(2)
    for _ in range(8): swipe(540, 1900, 540, 1300, wait=0.5)
    shot("women-filters-bottom"); back(2); in_app()
    tap("Women", exact=True); tap("Everyone", exact=True); time.sleep(3)
    ns = nodes(); srt = [(l, x, y) for l, x, y, _ in ns if l in ("For you", "Discount", "Newest", "Most saved") or "Price" in l and y < 1300]
    print("SORT button", srt)
    if srt: tapxy(srt[-1][1], srt[-1][2], 2, "sort"); shot("sort-menu")
    opts = [(l, x, y) for l, x, y, _ in nodes() if y > 1000]
    print("SORT options", [o[0] for o in opts])
    for l, x, y in opts[:6]:
        tapxy(x, y, 3, "sort " + l); print("SORTED", l, [c[0][:70] for c in [(a,) for a, *_ in nodes() if "Rs " in a][:4]])
        shot("sort-" + re.sub(r"\W+", "_", l)[:20])
        ns = nodes(); srt = [(a, x2, y2) for a, x2, y2, _ in ns if a == l or a in ("For you", "Discount", "Newest", "Most saved") or a.startswith("Price")]
        if srt: tapxy(srt[0][1], srt[0][2], 2, "sort again")
    back(1); in_app()

def s_product2():
    in_app(); home_top()
    first_card(0); shot("p-0.3s", dump=False); time.sleep(3); shot("p-3s")
    tapxy(540, 800, 3, "photo"); shot("p-photo-tapped"); back(2)
    ui("after-photo-back")
    swipe(540, 1900, 540, 1300, ms=400); shot("p-scrolled")
    if tap("Report a problem", timeout=3):
        shot("report-sheet"); tap("Wrong price", timeout=3); time.sleep(1); shot("report-chosen")
        tap("Send report", timeout=3); time.sleep(5); shot("report-sent")
    tapxy(*SHARE, 3, "share"); shot("p-share-sheet"); back(2)
    ui("after-share")
    tapxy(*HEART, 2, "heart"); shot("p-hearted")
    tapxy(*SHOP, 8, "shop")
    print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'"))
    print("URL", sh("adb shell dumpsys activity activities | grep -oE 'dat=[^ ]+' | head -3"))
    shot("p-shop-opened")
    adb("shell am force-stop com.android.chrome"); in_app()
    tap("Saved / Tab"); time.sleep(3); shot("saved-with-item")
    first_card(0); time.sleep(2); tapxy(*HEART, 2, "unheart"); close_product(); time.sleep(1); shot("saved-after-unheart")
    tap("Home / Tab"); time.sleep(2)
    for k in range(10):
        first_card(k % 4 + (k // 4) * 2); time.sleep(3)
        pills = [l for l, *_ in nodes() if any(w in l for w in ("Lowest price", "Price dropped", "In stock", "Sold out", "Price updated", "Checking", "Only"))]
        print("PILLS", k, pills); close_product()
        if k == 4: swipe(540, 2000, 540, 600)

def s_brands2():
    in_app(); tap("Brands / Tab"); time.sleep(3); shot("brands-tab")
    tapxy(960, 741, 2, "Engine alert"); shot("engine-alert-on")
    es = edits(); print("BRAND SEARCH", es)
    if es: tapxy(*es[0], 1, "brand search"); typ("khaadi"); adb("shell input keyevent 111"); time.sleep(2); shot("brands-khaadi")
    k = find("Khaadi")
    if k: tapxy(*k, 5, "Khaadi"); shot("khaadi-open"); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'"))
    adb("shell am force-stop com.android.chrome"); in_app()
    tap("Brands / Tab"); time.sleep(2)
    for name in ("sapphire", "bareeze"):
        es = edits()
        if es:
            tapxy(*es[0], 1, "brand search"); adb("shell input keyevent 123")
            for _ in range(12): adb("shell input keyevent 67")
            typ(name); adb("shell input keyevent 111"); time.sleep(2); shot("brands-" + name)

def s_profile2():
    in_app(); tap("Profile / Tab"); time.sleep(2)
    tap("Dark", exact=True); time.sleep(2); shot("theme-dark", dump=False)
    tap("Light", exact=True); time.sleep(2); shot("theme-light", dump=False)
    tap("System", exact=True); time.sleep(1)
    shot("alerts-before"); tap("Sale alerts"); time.sleep(2); shot("sale-alerts-toggled"); tap("Sale alerts"); time.sleep(1)
    tap("Saved item alerts"); time.sleep(2); shot("saved-alerts-toggled"); tap("Saved item alerts"); time.sleep(1)
    swipe(540, 1700, 540, 700); time.sleep(1); shot("profile-mid")
    tap("Send feedback"); time.sleep(3); shot("feedback")
    tap("Love it", timeout=3); time.sleep(1)
    es = edits()
    if es: tapxy(*es[0], 1, "feedback text"); typ("QA test from Claude, please ignore"); adb("shell input keyevent 111"); time.sleep(1)
    shot("feedback-filled"); tap("Send feedback", exact=True, timeout=3); time.sleep(5); shot("feedback-sent")
    in_app(); tap("Profile / Tab"); time.sleep(1); swipe(540, 1700, 540, 700); time.sleep(1)
    tap("Contact us"); time.sleep(5); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'")); shot("contact"); back(2); in_app()
    tap("Profile / Tab"); time.sleep(1); swipe(540, 1700, 540, 700); time.sleep(1)
    tap("Share Sale Mela"); time.sleep(3); shot("share-app"); back(2); in_app()
    tap("Profile / Tab"); time.sleep(1); swipe(540, 1700, 540, 500); swipe(540, 1700, 540, 700); time.sleep(1); shot("profile-bottom")
    tap("Clear recent searches"); time.sleep(2); shot("cleared-recent")
    tap("Clear saved items and alerts"); time.sleep(2); shot("clear-all-confirm")
    tap("Clear", exact=True, timeout=3); time.sleep(2); shot("cleared-all")


def s_rest():
    adb("shell settings put global hide_error_dialogs 1")
    in_app(); home_top(); shot("rest-home")
    tap("Engine"); time.sleep(4); shot("brand-engine")
    tap("Back", exact=True, timeout=3); in_app(); home_top()
    swipe(540, 1000, 540, 2100, ms=900, wait=0.2); shot("pull-refresh", dump=False); time.sleep(5)
    # sort
    srt = [(l, x, y) for l, x, y, _ in nodes() if l in ("Discount", "For you", "Newest", "Most saved") or l.startswith("Price")]
    print("SORT button", srt)
    if srt:
        tapxy(srt[0][1], srt[0][2], 2, "sort"); ns = nodes(); shot("sort-menu")
        opts = [(l, x, y) for l, x, y, _ in ns if y > 900 and "Rs " not in l and "Tab" not in l and l != "Ask"]
        print("SORT options", [o[0] for o in opts])
        back(1)
        for l, x, y in opts[:6]:
            srt = [(a, x2, y2) for a, x2, y2, _ in nodes() if a in ("Discount", "For you", "Newest", "Most saved") or a.startswith("Price")]
            if not srt: break
            tapxy(srt[0][1], srt[0][2], 2, "sort"); tapxy(x, y, 3, "option " + l)
            print("SORTED", l, [a.split(" / Save")[0][-60:] for a, *_ in nodes() if "Rs " in a][:4])
    # ask lawn + see all
    home_top(); tap("Ask", exact=True); time.sleep(3)
    tapxy(474, 2253, 1, "ask input"); typ("lawn 3 piece under 3000"); adb("shell input keyevent 111")
    tap("Send", exact=True, timeout=3); time.sleep(4); shot("ask-lawn")
    sa = [(l, x, y) for l, x, y, _ in nodes() if "See all" in l]
    print("SEEALL", sa)
    if sa: tapxy(sa[-1][1], sa[-1][2], 3, "see all"); shot("ask-see-all"); back(2)
    back(2); in_app()
    # pills on 10 products
    home_top()
    for k in range(10):
        if k == 5: swipe(540, 2000, 540, 700)
        first_card(k % 5); time.sleep(3)
        pills = [l for l, *_ in nodes() if any(w in l for w in ("Lowest price", "Price dropped", "In stock", "Sold out", "Price updated", "Checking", "left"))]
        print("PILLS", k, pills); close_product()
    # saved: heart then remove
    home_top(); first_card(0); time.sleep(2); tapxy(*HEART, 2, "heart"); close_product()
    tap("Saved / Tab"); time.sleep(3); shot("saved-with-item")
    first_card(0); time.sleep(2); tapxy(*HEART, 2, "unheart"); close_product(); time.sleep(1); shot("saved-after-unheart")
    # brands
    tap("Brands / Tab"); time.sleep(3); shot("brands-tab")
    tapxy(960, 741, 2, "Engine alert"); shot("engine-alert")
    tapxy(540, 330, 1, "brand search"); typ("khaadi"); adb("shell input keyevent 111"); time.sleep(2); shot("brands-khaadi")
    k = [(l, x, y) for l, x, y, _ in nodes() if l.startswith("Khaadi")]
    print("KHAADI", k)
    if k:
        tapxy(k[0][1], k[0][2], 6, "Khaadi"); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'")); shot("khaadi-open", dump=False)
        adb("shell am force-stop com.android.chrome"); in_app()
    # profile
    tap("Profile / Tab"); time.sleep(2)
    tap("Dark", exact=True); time.sleep(2); shot("theme-dark", dump=False)
    tap("Light", exact=True); time.sleep(2); shot("theme-light", dump=False); tap("System", exact=True); time.sleep(1)
    tap("Saved item alerts"); time.sleep(2); shot("saved-alerts-off"); tap("Saved item alerts"); time.sleep(2); shot("saved-alerts-on")
    swipe(540, 1700, 540, 700); time.sleep(1)
    tap("Send feedback"); time.sleep(3); shot("feedback")
    tap("Love it", timeout=3); time.sleep(1); tapxy(540, 1700, 1, "comment?"); typ("QA test from Claude please ignore"); adb("shell input keyevent 111"); time.sleep(1)
    shot("feedback-filled")
    b = [(l, x, y) for l, x, y, _ in nodes() if l == "Send feedback"]
    if b: tapxy(b[-1][1], b[-1][2], 4, "send feedback")
    shot("feedback-sent"); in_app()
    tap("Profile / Tab"); time.sleep(1); swipe(540, 1700, 540, 700); time.sleep(1)
    tap("Contact us"); time.sleep(5); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'")); shot("contact", dump=False); back(2); in_app()
    tap("Profile / Tab"); time.sleep(1); swipe(540, 1700, 540, 700); time.sleep(1)
    tap("Share Sale Mela"); time.sleep(3); shot("share-app"); back(2); in_app()
    tap("Profile / Tab"); time.sleep(1); swipe(540, 1700, 540, 500); swipe(540, 1700, 540, 700); time.sleep(1); shot("profile-bottom")
    tap("Clear recent searches"); time.sleep(1); shot("cleared-recent")
    tap("Clear saved items and alerts"); time.sleep(2); shot("clear-all-confirm")
    tap("Clear", exact=True, timeout=3); time.sleep(2); shot("cleared-all")


def fresh(): stop(); launch(8); ready(); in_app()

def s_final():
    adb("shell settings put global hide_error_dialogs 1")
    # Ask: See all tile is at the end of the answer's card row
    fresh(); tap("Ask", exact=True); time.sleep(3)
    tapxy(474, 2253, 1, "ask input"); typ("lawn 3 piece under 3000"); adb("shell input keyevent 111")
    tap("Send", exact=True, timeout=3); time.sleep(4)
    ys = [y for l, x, y, _ in nodes() if "So Kamal" in l or "Rs 3,000" in l]
    y = ys[-1] if ys else 1200
    for _ in range(3): swipe(900, y, 150, y, ms=300, wait=1)
    shot("ask-row-end")
    sa = [(l, x, yy) for l, x, yy, _ in nodes() if "See all" in l]
    print("SEEALL", sa)
    if sa: tapxy(sa[-1][1], sa[-1][2], 4, "see all"); shot("ask-see-all")
    # Profile
    fresh(); tap("Profile / Tab"); time.sleep(2)
    tap("Dark", exact=True); time.sleep(2); shot("theme-dark", dump=False)
    tap("Light", exact=True); time.sleep(2); shot("theme-light", dump=False); tap("System", exact=True); time.sleep(1)
    shot("alerts-before", dump=False)
    tap("Saved item alerts"); time.sleep(2); shot("saved-alerts-toggled", dump=False); tap("Saved item alerts"); time.sleep(2)
    tap("Sale alerts"); time.sleep(3); shot("sale-alerts-toggled"); time.sleep(1)
    fresh(); tap("Profile / Tab"); time.sleep(2); swipe(540, 1700, 540, 700); time.sleep(1); shot("profile-mid")
    tap("Send feedback"); time.sleep(3); shot("feedback")
    tap("Love it", timeout=3); time.sleep(1); shot("feedback-star")
    es = edits()
    if es: tapxy(*es[0], 1, "comment"); typ("QA test from Claude please ignore"); adb("shell input keyevent 111"); time.sleep(1)
    shot("feedback-filled")
    b = [(l, x, y) for l, x, y, _ in nodes() if l == "Send feedback"]
    if b: tapxy(b[-1][1], b[-1][2], 2, "send feedback")
    shot("feedback-sent")
    fresh(); tap("Profile / Tab"); time.sleep(2); swipe(540, 1700, 540, 700); time.sleep(1)
    tap("Contact us"); time.sleep(5); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'")); shot("contact")
    # Brands
    fresh(); tap("Brands / Tab"); time.sleep(3); shot("brands-tab")
    p = find("Engine"); print("ENGINE ROW", p)
    if p: tapxy(960, p[1], 2, "Engine alert switch"); shot("engine-alert")
    tapxy(540, 330, 1, "brand search"); typ("khaadi"); adb("shell input keyevent 111"); time.sleep(2); shot("brands-khaadi")
    k = [(l, x, y) for l, x, y, _ in nodes() if l.startswith("Khaadi")]
    print("KHAADI", k)
    if k:
        tapxy(k[0][1], k[0][2], 6, "Khaadi"); print("FOCUS", adb("shell dumpsys window | grep -E 'mCurrentFocus'")); shot("khaadi-open")
    # Saved
    fresh(); tap("Home / Tab"); time.sleep(2); first_card(0); time.sleep(2); tapxy(*HEART, 2, "heart"); close_product()
    tap("Saved / Tab"); time.sleep(3); shot("saved-with-item")
    first_card(0); time.sleep(2); tapxy(*HEART, 2, "unheart"); close_product(); time.sleep(1); shot("saved-after-unheart")


def web(*args):
    r = subprocess.run(["python3", "qa/web_account.py", *args], capture_output=True, text=True, timeout=300)
    print(r.stdout[-5000:], r.stderr[-600:])

def type_field(xy, text):
    tapxy(*xy, 0.8, "field"); adb("shell input keyevent 123")
    for _ in range(40): adb("shell input keyevent 67")
    typ(text); adb("shell input keyevent 111"); time.sleep(0.8)

def email_login(email, pw, name):
    tap("Profile / Tab"); time.sleep(2)
    if not find("Use email instead"): swipe(540, 900, 540, 1800)
    tap("Use email instead"); time.sleep(2); ui("login-sheet")
    es = edits()
    em, pwf = (es[0], es[1]) if len(es) >= 2 else ((540, 1620), (450, 1770))
    type_field(em, email); type_field(pwf, pw); shot(name + "-filled")
    tap("Log in", exact=True); time.sleep(7); shot(name)

def s_acct2():
    import random
    email = f"qa.salemela.{int(time.time())}@example.com"; pw = f"Qa{random.randint(10**7, 10**8)}x"
    print("ACCOUNT", email)
    web("signup", email, pw)
    stop(); adb(f"shell pm clear {PKG}"); launch(6); ready(); tap("Skip", exact=True); time.sleep(8); in_app()
    email_login(email, pw + "no", "wrong-password")
    back(1); in_app()
    email_login(email, pw, "logged-in")
    tap("Saved / Tab"); time.sleep(5); shot("saved-synced")
    tap("Profile / Tab"); time.sleep(2); tap("Account options"); time.sleep(1); shot("acct-menu")
    tap("Sign out", exact=True); time.sleep(4); shot("signed-out")
    tap("Saved / Tab"); time.sleep(2); shot("saved-after-signout")
    email_login(email, pw, "logged-in-again")
    tap("Saved / Tab"); time.sleep(5); shot("saved-after-login")
    tap("Profile / Tab"); time.sleep(2); tap("Account options"); time.sleep(1)
    tap("Delete my account"); time.sleep(2); shot("delete-confirm")
    tap("Delete account", exact=True, timeout=4) or tap("Delete", exact=True, timeout=3); time.sleep(4); shot("delete-step2")
    if find("Confirm your password"):
        es = edits(); type_field(es[0] if es else (540, 1180), pw)
        tap("Continue", exact=True); time.sleep(7)
    shot("deleted")
    web("check", email, pw)


def s_gallery():
    stop(); adb(f"uninstall {PKG}")
    adb("install apk/SaleMela-3.4.3.apk", check=True, timeout=180); version()
    launch(5); print("READY", ready()); tap("Skip", exact=True); time.sleep(10); in_app(); shot("home")
    for k in range(4):
        home_top(); time.sleep(1)
        if not first_card(k): swipe(540, 1900, 540, 900); first_card(k)
        shot(f"p{k}-at-open", dump=True)
        time.sleep(6); shot(f"p{k}-after-6s")
        swipe(900, 700, 150, 700, ms=250, wait=2); shot(f"p{k}-swiped-1")
        swipe(900, 700, 150, 700, ms=250, wait=2); shot(f"p{k}-swiped-2")
        back(2); in_app()
    print("LOGCAT-FLUTTER"); print(adb("logcat -d -s flutter:V", timeout=30)[-6000:])

SCEN = {k[2:]: v for k, v in globals().items() if k.startswith("s_")}
if __name__ == "__main__":
    adb("wait-for-device"); print("SIZE", adb("shell wm size"), adb("shell getprop ro.build.version.release"))
    for name in re.findall(r"\[android:([\w,]+)\]", os.environ.get("MSG", ""))[0].split(","):
        print("=== SCENARIO", name)
        if name not in ("cold", "install", "prep"): print("READY", ready()); in_app()
        try: SCEN[name]()
        except Exception as e: print("SCENARIO-ERROR", name, repr(e)); shot(f"error-{name}")
    open(f"{OUT}/../logcat-app.txt", "w").write(adb("logcat -d", timeout=60)[-400000:])
