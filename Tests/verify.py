from pathlib import Path
import json,re,subprocess
root=Path(__file__).resolve().parents[1]
for script in root.glob("Libus/*.js"):
    subprocess.run(["node","--check",str(script)],check=True)
for path in root.glob("**/*.swift"):
    code=path.read_text()
    assert not re.search(r'\\n +(?:var|let|func) ',code),path
    for a,b in ['{}','()','[]']:
        assert code.count(a)==code.count(b),path
for host in json.loads((root/'filters.json').read_text()):
    assert re.fullmatch(r'[a-z0-9-]+(\.[a-z0-9-]+)+',host)
print("Static checks passed")
