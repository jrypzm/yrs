# Puts Pearl's three widgets on the simulated iPhone's home screen, by adding them to the layout iOS keeps in a file.
import os, plistlib, sys, uuid
for n in ("IconState.plist", "DesiredIconState.plist"):
    f = os.path.join(sys.argv[1], n)
    if not os.path.exists(f): print("no", n); continue
    p = plistlib.load(open(f, "rb")); print(n, list(p))
    lists = p.get("iconLists")
    if not lists: continue
    def widget(size):
        return {"iconType": "custom", "gridSize": size, "uniqueIdentifier": str(uuid.uuid4()).upper(), "allowsSuggestions": False, "allowsExternalSuggestions": False,
                "elements": [{"elementType": "widget", "containerBundleIdentifier": "com.yrs.music", "bundleIdentifier": "com.yrs.music.widget", "widgetIdentifier": "pearl", "uniqueIdentifier": str(uuid.uuid4()).upper()}]}
    near = ["com.apple.Preferences", "com.yrs.music"]       # iOS comes back to the page that has the app it comes from
    keep = [l for l in lists if any(isinstance(i, str) for i in l)]
    p["iconLists"] = [[widget(s) for s in sys.argv[2:]] + near] + [[i for i in l if i not in near] for l in keep[-1:]]
    plistlib.dump(p, open(f, "wb")); print("written", n)
