# SPDX-License-Identifier: GPL-2.0-or-later
# Shared code for the Surface Pen tools: action catalog, running actions, typing keys, finding apps.
import glob, os, shlex, subprocess, configparser

NB = os.environ.get("LANG", "").startswith(("nb", "no", "nn"))
def t(en, nb): return nb if NB else en

CONF = os.path.expanduser("~/.config/sp9-pen.conf")
DEFAULTS = {"CLICK": "screenshot", "DOUBLE": "overview", "HOLD": "krunner",
            "SIDE_CLICK": "right-click", "SIDE_DOUBLE": "nothing", "SIDE_HOLD": "middle-click"}
GESTURES = ("CLICK", "DOUBLE", "HOLD", "SIDE_CLICK", "SIDE_DOUBLE", "SIDE_HOLD")
LAST = os.path.expanduser("~/.cache/sp9-pen-last")    # daemon writes the last button press here (for "learn" in the app)
LEARN = os.path.expanduser("~/.cache/sp9-pen-learn")  # while this file is fresh the daemon only reports, never acts

# Friendly keyboard shortcuts (Qt portable key names, also understood by KWin).
KEYS = [
    ("Ctrl+Z", t("Undo", "Angre")), ("Ctrl+Shift+Z", t("Redo", "Gjør om")),
    ("Ctrl+C", t("Copy", "Kopier")), ("Ctrl+V", t("Paste", "Lim inn")), ("Ctrl+X", t("Cut", "Klipp ut")),
    ("Ctrl+S", t("Save", "Lagre")), ("Ctrl+=", t("Zoom in", "Zoom inn")), ("Ctrl+-", t("Zoom out", "Zoom ut")),
    ("PgDown", t("Next slide / page", "Neste lysbilde / side")), ("PgUp", t("Previous slide / page", "Forrige lysbilde / side")),
    ("Esc", t("Escape / cancel", "Escape / avbryt")), ("Return", t("Enter / OK", "Enter / OK")), ("Del", t("Delete", "Slett")),
    ("Ctrl+A", t("Select all", "Merk alt")), ("Ctrl+F", t("Find on page", "Søk på siden")), ("Ctrl+P", t("Print", "Skriv ut")),
    ("Ctrl+T", t("New tab", "Ny fane")), ("Ctrl+W", t("Close tab", "Lukk fane")), ("Alt+Tab", t("Switch to the previous window", "Bytt til forrige vindu")),
    ("F11", t("Full screen on / off", "Fullskjerm av / på")), ("F5", t("Refresh / start slideshow", "Oppdater / start lysbildefremvisning")),
    ("Alt+F4", t("Close the window", "Lukk vinduet")),
]
# (id, label, hint)
INHERIT = ("inherit", t("Same as for all apps", "Samme som for alle programmer"), t("Uses the choice from “All apps”.", "Bruker valget fra «Alle programmer»."))
ACTIONS = [
    ("right-click", t("Right click (opens menus)", "Høyreklikk (åpner menyer)"), t("Clicks where the pen points. If you choose it for 'Press and hold', the button stays held while you move.", "Klikker der pennen peker. Velger du det for «Hold inne», holdes knappen nede mens du beveger pennen.")),
    ("middle-click", t("Middle click (pan/move in drawing and CAD apps)", "Midtklikk (panorer/flytt i tegne- og CAD-programmer)"), t("For 'Press and hold': hold the button and move the pen to pan.", "For «Hold inne»: hold knappen og beveg pennen for å panorere.")),
    ("left-click", t("Left click", "Venstreklikk"), t("Clicks where the pen points.", "Klikker der pennen peker.")),
    ("screenshot", t("Screenshot of an area", "Skjermklipp av et område"), t("Drag a box; the picture goes to the clipboard.", "Dra en firkant – bildet havner i utklippstavla.")),
    ("screenshot-full", t("Screenshot of the whole screen", "Skjermklipp av hele skjermen"), t("The picture goes to the clipboard.", "Bildet havner i utklippstavla.")),
    ("overview", t("Show all windows", "Vis alle vinduer"), t("See every open window and pick one.", "Se alle åpne vinduer og velg ett.")),
    ("show-desktop", t("Show the desktop", "Vis skrivebordet"), t("Hides all windows; press again to bring them back.", "Skjuler alle vinduer – trykk igjen for å få dem tilbake.")),
    ("krunner", t("Search", "Søk"), t("Search for apps, files and settings.", "Søk etter programmer, filer og innstillinger.")),
    ("play-pause", t("Play / pause music or video", "Spill av / pause musikk eller video"), ""),
    ("next-track", t("Next song", "Neste sang"), ""),
    ("mute", t("Sound on / off", "Lyd av / på"), ""),
    ("volume-up", t("Volume up", "Høyere lyd"), ""), ("volume-down", t("Volume down", "Lavere lyd"), ""),
    ("lock", t("Lock the screen", "Lås skjermen"), ""),
] + [("key:" + k, lbl + f"  ({k})", t("Works in the app you are using.", "Virker i programmet du bruker.")) for k, lbl in KEYS] + [
    ("key", t("Other key combination …", "Annen tastekombinasjon …"), t("Click the field and press the keys you want.", "Klikk i feltet og trykk tastene du vil bruke.")),
    ("app", t("Open an app …", "Åpne et program …"), t("Pick from the list (you can type to search).", "Velg fra listen (du kan skrive for å søke).")),
    ("cmd", t("Run a command (advanced) …", "Kjør en kommando (avansert) …"), t("Any terminal command.", "Hvilken som helst terminalkommando.")),
    ("nothing", t("Nothing", "Ingenting"), ""),
]
def read_conf():
    """Flat dict. Global keys: CLICK … SIDE_HOLD. Per-app keys: APP.<app id>.<gesture> (+ APP.<id>.NAME)."""
    d = dict(DEFAULTS)
    try:
        for l in open(CONF):
            if "=" in l:
                k, v = l.strip().split("=", 1); d[k] = shlex.split(v)[0] if v else ""
    except (FileNotFoundError, ValueError):
        pass
    return d

def write_conf(d):
    tmp = CONF + ".tmp"
    with open(tmp, "w") as f:
        for k in GESTURES: f.write(f"{k}={shlex.quote(d.get(k, 'nothing'))}\n")
        for k in sorted(k for k in d if k.startswith("APP.")): f.write(f"{k}={shlex.quote(d[k])}\n")
    os.replace(tmp, CONF)

def apps_in(d):
    """{app id: display name} of the per-app setups in a config dict."""
    return {k[4:-5]: v for k, v in d.items() if k.startswith("APP.") and k.endswith(".NAME")}

def action_for(d, gesture, active=()):
    """The action for a gesture, using the per-app setup of the active window when there is one."""
    for app, name in apps_in(d).items():
        if app in active or name.lower().replace(" ", "") in active:
            v = d.get(f"APP.{app}.{gesture}", "inherit")
            if v != "inherit": return v
    return d.get(gesture, "nothing")

# ---- typing keys through a virtual keyboard (uinput) ----
_ui = None
MOD = {"CTRL": "KEY_LEFTCTRL", "SHIFT": "KEY_LEFTSHIFT", "ALT": "KEY_LEFTALT", "META": "KEY_LEFTMETA"}
SPECIAL = {"DEL": "KEY_DELETE", "INS": "KEY_INSERT", "PGUP": "KEY_PAGEUP", "PGDOWN": "KEY_PAGEDOWN",
           "RETURN": "KEY_ENTER", "ENTER": "KEY_ENTER", "ESC": "KEY_ESC", "-": "KEY_MINUS", "=": "KEY_EQUAL",
           "SPACE": "KEY_SPACE", "BACKSPACE": "KEY_BACKSPACE", "TAB": "KEY_TAB"}

def keyboard():
    global _ui
    if _ui is None:
        from evdev import UInput, ecodes as e
        keys = [c for c in e.keys if 0 < c < 0x100 or 0x160 <= c < 0x2c0]   # keyboard keys only – no pen/mouse buttons
        _ui = UInput({e.EV_KEY: keys}, name="sp9-pen-keys")
    return _ui

def send_keys(seq):
    from evdev import ecodes as e
    parts = seq.split("+")
    if seq.endswith("++"): parts = parts[:-2] + ["="]       # "Ctrl++" -> Ctrl+=
    codes = []
    for p in parts:
        p = p.strip().upper()
        if not p: continue
        n = MOD.get(p) or SPECIAL.get(p) or "KEY_" + p
        if hasattr(e, n): codes.append(getattr(e, n))
    if not codes: return
    ui = keyboard()
    for c in codes: ui.write(e.EV_KEY, c, 1)
    ui.syn()
    for c in reversed(codes): ui.write(e.EV_KEY, c, 0)
    ui.syn()

_mouse = None
def mouse():
    global _mouse
    if _mouse is None:
        from evdev import UInput, ecodes as e
        _mouse = UInput({e.EV_KEY: [e.BTN_LEFT, e.BTN_RIGHT, e.BTN_MIDDLE], e.EV_REL: [e.REL_X, e.REL_Y]}, name="sp9-pen-mouse")
    return _mouse

BTN = {"left-click": "BTN_LEFT", "right-click": "BTN_RIGHT", "middle-click": "BTN_MIDDLE"}
def mouse_button(a, down):
    from evdev import ecodes as e
    m = mouse(); m.write(e.EV_KEY, getattr(e, BTN[a]), 1 if down else 0); m.syn()

def _kwin(name):
    subprocess.Popen(["gdbus", "call", "--session", "--dest", "org.kde.kglobalaccel", "--object-path", "/component/kwin",
                      "--method", "org.kde.kglobalaccel.Component.invokeShortcut", name],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def run(a):
    """Run one action value (as stored in the config)."""
    sp = lambda c: subprocess.Popen(c, start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    busy = lambda name: subprocess.run(["pgrep", "-x", name], stdout=subprocess.DEVNULL).returncode == 0
    if a in BTN: mouse_button(a, True); mouse_button(a, False)
    elif a.startswith("screenshot") and busy("spectacle"): return       # one screenshot at a time
    elif a == "krunner" and busy("krunner"):
        sp(["gdbus", "call", "--session", "--dest", "org.kde.krunner", "--object-path", "/App", "--method", "org.kde.krunner.App.toggleDisplay"])
    elif a == "screenshot":
        own = os.path.expanduser("~/.local/bin/bazzite-skjermbilde")
        sp([own] if os.access(own, os.X_OK) else ["spectacle", "-r", "-b", "-c", "-n"])
    elif a == "screenshot-full": sp(["spectacle", "-f", "-b", "-c", "-n"])
    elif a == "overview": _kwin("Overview")
    elif a == "show-desktop": _kwin("Show Desktop")
    elif a == "krunner": sp(["krunner"])
    elif a == "play-pause": sp(["playerctl", "play-pause"])
    elif a == "next-track": sp(["playerctl", "next"])
    elif a == "mute": sp(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
    elif a == "volume-up": sp(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+"])
    elif a == "volume-down": sp(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"])
    elif a == "lock": sp(["loginctl", "lock-session"])
    elif a.startswith("key:"): send_keys(a[4:])
    elif a.startswith("app:"): sp(["kioclient", "exec", a[4:]])
    elif a.startswith("cmd:"): sp(["bash", "-c", a[4:]])

def list_apps():
    """[(name, icon, path)] of visible desktop apps, sorted by name."""
    seen, out = set(), []
    dirs = [os.path.expanduser("~/.local/share/applications"), "/usr/share/applications",
            "/var/lib/flatpak/exports/share/applications", os.path.expanduser("~/.local/share/flatpak/exports/share/applications")]
    loc = [k for k in ("Name[nb]", "Name[no]") if NB] + ["Name"]
    for d in dirs:
        for p in sorted(glob.glob(d + "/*.desktop")):
            b = os.path.basename(p)
            if b in seen: continue
            seen.add(b)
            c = configparser.RawConfigParser(strict=False, interpolation=None); c.optionxform = str
            try: c.read(p, encoding="utf-8")
            except Exception: continue
            if not c.has_section("Desktop Entry"): continue
            s = c["Desktop Entry"]
            if s.get("Type") != "Application" or s.get("NoDisplay", "").lower() == "true" or s.get("Hidden", "").lower() == "true": continue
            name = next((s[k] for k in loc if k in s), b)
            out.append((name, s.get("Icon", ""), p))
    return sorted(out, key=lambda x: x[0].lower())

def pen_connected():
    for n in glob.glob("/sys/class/input/event*/device/name"):
        try:
            if open(n).read().strip() == "Surface Slim Pen 2 Keyboard": return True
        except OSError: pass
    return False

STYLUS = ("IPTSD Virtual Stylus", "Intel Touch Host Controller Stylus")
def side_device():
    """/dev/input/eventN of the digitizer that reports the side button (BTN_STYLUS), preferring iptsd's device."""
    found = {}
    for ev in glob.glob("/sys/class/input/event*/device"):
        try:
            n = open(ev + "/name").read().strip()
            val = 0
            for w in open(ev + "/capabilities/key").read().split(): val = (val << 64) | int(w, 16)
            if (val >> 331) & 1:
                for i, p in enumerate(STYLUS):
                    if n.startswith(p): found.setdefault(i, "/dev/input/" + ev.split("/")[4])
        except (OSError, ValueError): pass
    return found[min(found)] if found else None

def stylus_devices():
    names = []
    for ev in glob.glob("/sys/class/input/event*/device"):
        try:
            val = 0
            for w in open(ev + "/capabilities/key").read().split(): val = (val << 64) | int(w, 16)
            if (val >> 331) & 1:
                n = open(ev + "/name").read().strip()
                if n not in names and not n.startswith("sp9-pen"): names.append(n)
        except (OSError, ValueError): pass
    return names
