"""Generate an isolated predecessor with a local release for emulator tests."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import zipfile

archive, work = map(Path, sys.argv[1:])
plugin = "bluetoothconfigurator.koplugin"
dst = work / plugin
with zipfile.ZipFile(archive) as z:
    assert all(Path(n).parent == Path(plugin) and n.endswith(".lua") for n in z.namelist())
    assert z.testzip() is None
    assert not dst.exists()
    z.extractall(work)
meta = dst / "_meta.lua"
text = meta.read_text()
version = re.search(r'version = "([0-9.]+)"', text)[1]
repo = re.search(r'update_repo = "([^"]+)"', text)[1]
meta.write_text(text.replace(f'version = "{version}"', 'version = "0.0.1"'))
name = f"{plugin}-v{version}.zip"
shutil.copyfile(archive, work / "fixture.zip")
release = dict(tag_name="v"+version, body="Offline installation test", assets=[dict(
    name=name, digest="sha256:"+hashlib.sha256(archive.read_bytes()).hexdigest(),
    browser_download_url=f"https://github.com/{repo}/releases/download/v{version}/{name}")])
(dst / "bt_http.lua").write_text("""
return { get = function(url)
    if url:match("/latest$") then return [==[%s]==] end
    local f = assert(io.open("/sdcard/fixture.zip", "rb"))
    local bytes = f:read("*a")
    f:close()
    return bytes
end }
""" % json.dumps(release))
