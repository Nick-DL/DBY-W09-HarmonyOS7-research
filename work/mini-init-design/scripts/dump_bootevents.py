#!/usr/bin/env python3
"""Extract boot event inventory and boot-completion expectations."""
import json
p = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/data/h7-service-tables.json"
d = json.load(open(p))
ev = {}
for name, defs in d["all_services"].items():
    for rec in defs:
        be = rec.get("bootevents")
        if be:
            items = be if isinstance(be, list) else [be]
            for e in items:
                ev.setdefault(e, []).append((name, rec.get("cfg", "").split("/")[-1]))
print("declared bootevents:", len(ev))
for k in sorted(ev):
    print("  %-46s <- %s" % (k, ", ".join("%s(%s)" % (n, c) for n, c in ev[k])))
