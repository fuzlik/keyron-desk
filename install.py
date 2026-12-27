"""Local macOS installer for this build. No sudo, no downloads."""
import os, plistlib, subprocess, shutil, tempfile, time
from pathlib import Path
root = Path(__file__).resolve().parent
user = Path.home()
support = user / "Library/Application Support/Keyron Desk"
label = "local.keyron.scout.modifiers"
domain = "gui/" + str(os.getuid())
job = domain + "/" + label
launch = user / "Library/LaunchAgents" / (label + ".plist")
helper = support / "KeyronProfile"
app = user / "Applications/Keyron Desk.app"
original = user / "Library/Application Support/KeyronScout/KeyronModifiers"
for p in (support, launch.parent, app.parent):
    p.mkdir(exist_ok=True, parents=True, mode=0o700)
def run(*cmd):
    subprocess.run(cmd, check=True)
def write_atomic(path,data,mode):
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as t:
        t.write(data)
        os.chmod(t.name, mode)
    os.replace(t.name, path)
def trigger(name,vid,pid,usage):
    return {"IOMatchLaunchStream":True, "IOProviderClass":"AppleUserHIDEventService",
       "IOPropertyMatch":{"PrimaryUsage":usage,"PrimaryUsagePage":1,"Product":name,"ProductID":pid,"VendorID":vid}}
events={"KeyronScoutConnected":trigger("KEYRON Scout 5.0 ",14,13330,6),
        "MouseConnected":trigger("KRN WM-T08-1",12994,18,2)}
config={"Label":label,"LaunchEvents":{"com.apple.iokit.matching":events},
        "ProgramArguments":[str(helper),"--on-connect"], "ProcessType":"Background",
        "RunAtLoad":True,"LimitLoadToSessionType":"Aqua","ThrottleInterval":2}
prior = launch.read_bytes() if launch.exists() else None
if prior:
    prev = plistlib.loads(prior)
    if prev.get("ProgramArguments") not in ([str(original),"--on-connect"],[str(helper),"--on-connect"]):
        raise SystemExit("Another task owns this LaunchAgent. Stopping.")
    if prev["ProgramArguments"][0] == str(original) and not (support/"prior-agent.plist").exists():
        write_atomic(support/"prior-agent.plist",prior,0o600)
before = helper.read_bytes() if helper.exists() else None
run("codesign","--verify","--strict",root/"build/KeyronProfile")
run(root/"build/KeyronProfile","--initialize")
if app.exists() and plistlib.loads((app/"Contents/Info.plist").read_bytes()).get("CFBundleIdentifier")!="local.keyron.desk":
    raise SystemExit("Unrelated app at destination.")
with tempfile.TemporaryDirectory(dir=app.parent) as tmp:
    stage = Path(tmp)/app.name
    run("ditto","--noextattr","--norsrc",root/"build"/app.name,stage)
    run("codesign","--verify","--strict",stage)
    if app.exists():
        run(root/"build/KeyronProfile","--prepare-update")
        # Swap the bundle without writing into an executable mapped by the running app.
        import ctypes
        libc = ctypes.CDLL(None,use_errno=True)
        if libc.renamex_np(os.fsencode(stage),os.fsencode(app),2)!=0:
            raise OSError(ctypes.get_errno(),"Cannot exchange application bundles")
    else:
        stage.rename(app)
run("codesign","--verify","--strict",app)
loaded = subprocess.run(["launchctl","print",job],capture_output=True).returncode==0
if loaded:
    run("launchctl","bootout",job)
    time.sleep(.25)
try:
    write_atomic(helper,(root/"build/KeyronProfile").read_bytes(),0o700)
    write_atomic(launch,plistlib.dumps(config),0o600)
    run("plutil","-lint",launch)
    run("codesign","--verify","--strict",helper)
    run(helper,"--add-rules")
    run("launchctl","bootstrap",domain,launch)
except Exception:
    if before is not None: write_atomic(helper,before,0o700)
    else: helper.unlink(missing_ok=True)
    if prior:
        write_atomic(launch,prior,0o600)
        if loaded: run("launchctl","bootstrap",domain,launch)
    else: launch.unlink(missing_ok=True)
    raise
print("Installed",app)
