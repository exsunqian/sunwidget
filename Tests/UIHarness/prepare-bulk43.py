# Prepare only an empty, temporary directory. No user data, installed app or device.
from pathlib import Path
import shutil,subprocess,sys
root=Path(__file__).resolve().parents[2]
dest=Path(sys.argv[1]).resolve()
if dest.exists() or dest.parent!=Path("/tmp").resolve():raise SystemExit("use a new directory in /tmp")
shutil.copytree(root,dest,ignore=shutil.ignore_patterns(".git","build","*.xcuserstate","Local.xcconfig"))
tests=dest/"Tests/UIHarness"
(dest/"UIRegression.swift").write_text((tests/"LibraryBulk43UITests.swift").read_text())
entry=dest/"App/WidgetHostApp.swift";s=entry.read_text();needle="HostUI(store:store)";assert s.count(needle)==1
entry.write_text(s.replace(needle,needle+".task{await seedBulk43(store)}")+"\n"+(tests/"LibraryBulk43Fixture.swift").read_text())
subprocess.run(["python3",str(root/"Tests/UIHarness/prepare.py"),str(dest)],check=True)
