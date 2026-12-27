"""Independent exhaustive synthetic build preflight matrix (no device or private API)."""
from itertools import product
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1]) if len(sys.argv)>1 else Path(".")
script = root / "Scripts/validate-personal-glass.sh"
h = "com.example.glassdescriptorlab.device20261226"
k, u, p = h + ".sunwidget07.render", h + ".sunwidget07.wpack", h + ".widget"
n = 0
for sw, ob, config, sdk, host, kind, uti, bundle, rogue in product(
    ["DEBUG", "DEBUG SUNWIDGET_GLASS_CANDIDATE", "DEBUG SUNWIDGET_GLASS_CANDIDATE SUNWIDGET_GLASS_CANDIDATE",
     "SUNWIDGET_GLASS_CANDIDATE", "DEBUG DEBUG SUNWIDGET_GLASS_CANDIDATE"],
    ["DEBUG=1", "DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=1", "DEBUG=1 SUNWIDGET_GLASS_CANDIDATE", "DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=2",
     "SUNWIDGET_GLASS_CANDIDATE=1", "DEBUG=0 SUNWIDGET_GLASS_CANDIDATE=1", "DEBUG SUNWIDGET_GLASS_CANDIDATE=1", "DEBUG=1 DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=1"],
    ["Debug", "Release"], ["iphoneos27.3", "iphonesimulator27.3"],
    [h, "com.example.sunwidget"], [k, "other"], [u, "other"], [p, "other"],
    ["", "-DSUNWIDGET_GLASS_CANDIDATE=1", "-UDEBUG"],
):
    env = dict(SWIFT_ACTIVE_COMPILATION_CONDITIONS=sw, GCC_PREPROCESSOR_DEFINITIONS=ob,
        CONFIGURATION=config, SDK_NAME=sdk, SUNWIDGET_HOST_BUNDLE_ID=host,
        SUNWIDGET_WIDGET_KIND=kind, SUNWIDGET_PACKAGE_UTI=uti,
        PRODUCT_BUNDLE_IDENTIFIER=bundle, OTHER_CFLAGS=rogue)
    wanted = (
        (sw=="DEBUG" and ob=="DEBUG=1" and rogue != "-DSUNWIDGET_GLASS_CANDIDATE=1") or
        (not rogue and sw=="DEBUG SUNWIDGET_GLASS_CANDIDATE" and ob=="DEBUG=1 SUNWIDGET_GLASS_CANDIDATE=1"
         and config=="Debug" and sdk.startswith("iphoneos") and host==h and kind==k and uti==u and bundle==p)
    )
    got = subprocess.run(["/bin/sh", str(script)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    assert got==wanted, (got, wanted, env)
    n+=1
assert n==7680
print("PASS", n, "independent preflight combinations")
