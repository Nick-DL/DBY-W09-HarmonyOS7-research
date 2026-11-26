from pathlib import Path
p = Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7_drm_probe.c")
s = p.read_text()
first = s.find("static long raw6(")
second = s.find("static long raw6(", first + 10)
print("first", first, "second", second)
if second > 0:
    end = s.find("\n}\n", second)
    end = end + 3
    s = s[:second] + s[end:]
    p.write_text(s)
    print("removed duplicate; remaining:", s.count("static long raw6("))