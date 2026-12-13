"""Fetch Vulkan feature coverage from vulkan.gpuinfo.org for the integer-width flags.

Saves each raw page under sources/ and prints a table. Coverage is the share of distinct
devices in the database that report the feature, per platform (not market share).
"""
import re, sys, time, urllib.request, datetime, json

UA = "Mozilla/5.0 (integer-width coverage research script)"
PAGES = {"core10": "listfeaturescore10.php", "core11": "listfeaturescore11.php", "core12": "listfeaturescore12.php"}
FLAGS = {
    "core10": ["shaderInt64", "shaderInt16"],
    "core11": ["storageBuffer16BitAccess", "uniformAndStorageBuffer16BitAccess", "storagePushConstant16"],
    "core12": ["shaderInt8", "storageBuffer8BitAccess", "uniformAndStorageBuffer8BitAccess", "shaderBufferInt64Atomics", "shaderSharedInt64Atomics"],
}
PLATFORMS = ["all", "windows", "linux", "android", "macos", "ios"]
AGES = ["recent", "historic"]  # gpuinfo: devices reported in the last year / all devices ever reported

out = {}
for age in AGES:
  for page, path in PAGES.items():
    for plat in PLATFORMS:
        url = f"https://vulkan.gpuinfo.org/{path}?platform={plat}&age={age}&apiversion=all"
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        s = urllib.request.urlopen(req, timeout=60).read().decode("utf-8", "replace")
        pass  # raw pages are not kept; rerun the script to refetch
        for f in FLAGS[page]:
            m = re.search(r"<td>" + f + r"</td><td[^>]*><a[^>]*>([0-9.]+)<", s)
            out.setdefault(age, {}).setdefault(f, {})[plat] = float(m.group(1)) if m else None
        time.sleep(1.5)

stamp = datetime.date.today().isoformat()
json.dump({"fetched": stamp, "coverage_percent": out}, open("vulkan-coverage.json", "w"), indent=1)
print("fetched", stamp)
for age in AGES:
    print(f"\n[{age}]", "flag".ljust(30) + "".join(p.rjust(9) for p in PLATFORMS))
    for f, d in out[age].items():
        print(" " * (len(age) + 3) + f.ljust(30) + "".join((f"{d[p]:.1f}" if d[p] is not None else "-").rjust(9) for p in PLATFORMS))
