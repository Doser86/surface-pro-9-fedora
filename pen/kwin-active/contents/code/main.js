// Tell sp9-pen-daemon which app is in front (resource class + desktop file name).
function tell(w) {
    callDBus("no.sp9pen", "/", "no.sp9pen", "Active",
             w ? String(w.resourceClass || "") : "", w ? String(w.desktopFileName || "") : "");
}
workspace.windowActivated.connect(tell);
tell(workspace.activeWindow);
