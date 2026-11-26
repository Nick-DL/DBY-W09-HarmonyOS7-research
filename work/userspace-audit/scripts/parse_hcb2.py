#!/usr/bin/env python3
"""Parse HDF hcb string pool into host -> [modules/services/devices] table."""
import sys, json, re

def strings(data, minlen=3):
    out, i, n = [], 0, len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127:
                j += 1
            if j - i >= minlen:
                out.append(data[i:j].decode("ascii", "replace"))
            i = j
        else:
            i += 1
    return out

def main(path, outjson=None):
    ss = strings(open(path, "rb").read())
    # Resolve token+value pairs sequentially
    hosts = []           # list of dict(host, devices, modules, services)
    cur = None
    i = 0
    while i < len(ss):
        s = ss[i]
        if s == "hostName" and i + 1 < len(ss):
            cur = {"host": ss[i + 1], "devices": [], "modules": [], "services": [], "gids": []}
            hosts.append(cur)
            i += 2
            continue
        if cur is not None:
            if s == "moduleName" and i + 1 < len(ss):
                cur["modules"].append(ss[i + 1]); i += 2; continue
            if s == "serviceName" and i + 1 < len(ss):
                cur["services"].append(ss[i + 1]); i += 2; continue
            if s.endswith("_device") or s.endswith("_driver") or s.endswith("_manager") or s.endswith("_service"):
                if s not in cur["devices"]:
                    cur["devices"].append(s)
            if s.startswith("lib") and s.endswith(".so") and s not in cur["modules"]:
                cur["modules"].append(s)
        i += 1
    print(f"# host count: {len(hosts)}")
    for h in hosts:
        print(f"\n## host: {h['host']}")
        if h["modules"]:  print("   modules :", ", ".join(h["modules"]))
        if h["services"]: print("   services:", ", ".join(h["services"]))
    if outjson:
        json.dump(hosts, open(outjson, "w"), indent=1)

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
