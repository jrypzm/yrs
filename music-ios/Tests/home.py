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
                "elements": [{"elementType": "widget", "containerBundleIdentifier": "com.yrs.music", "extensionBundleIdentifier": "com.yrs.music.widget", "widgetIdentifier": "pearl", "uniqueIdentifier": str(uuid.uuid4()).upper()}]}
    p["iconLists"] = [[widget("medium"), widget("large")], [widget("small")]] + lists
    plistlib.dump(p, open(f, "wb")); print("written", n)
