"""Disable this build's service and re-register a known prior Keyron rule, if any."""
from pathlib import Path
import os, plistlib, subprocess, time
home = Path.home()
support = home / "Library/Application Support/Keyron Desk"
label = "local.keyron.scout.modifiers"
domain = "gui/" + str(os.getuid())
dest = home / "Library/LaunchAgents" / (label + ".plist")
backup = support / "prior-agent.plist"
old = home / "Library/Application Support/KeyronScout/KeyronModifiers"
def owned(data,helper):
    p=plistlib.loads(data)
    return p.get("Label")==label and p.get("ProgramArguments")==[str(helper),"--on-connect"]
if not dest.exists() or not owned(dest.read_bytes(),support/"KeyronProfile"):
    raise SystemExit("Keyron Desk agent is not installed.")
if backup.exists() and (not owned(backup.read_bytes(),old) or not old.exists()):
    raise SystemExit("No usable prior agent. Nothing changed.")
def run(*cmd): subprocess.run(cmd,check=True)
job=domain+"/"+label
if subprocess.run(["launchctl","print",job],capture_output=True).returncode==0:
    run("launchctl","bootout",job)
    time.sleep(.25)
saved=support/"disabled-agent.plist"
os.replace(dest,saved)
try:
    if backup.exists():
        dest.write_bytes(backup.read_bytes())
        dest.chmod(0o600)
        run("launchctl","bootstrap",domain,dest)
except Exception:
    os.replace(saved,dest)
    run("launchctl","bootstrap",domain,dest)
    raise
if (support/"KeyronProfile").exists():
    os.replace(support/"KeyronProfile", support/"KeyronProfile.disabled")
print("Keyron Desk auto-apply disabled.")
