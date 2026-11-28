#!/usr/bin/env bash
# Local checks for the Gryz Antigravity plugin. Run before every release, then
# run `agy plugin validate --strict .` (the official validator).
set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

python3 - <<'PY'
import json, re
from pathlib import Path

def fail(msg):
    raise SystemExit(f"validate: {msg}")

# plugin.json: fields the Marketplace requires
allowed = {"$schema","name","displayName","display_name","description","version","disabled","logo",
           "suggestedPrompts","suggested_prompts","skills","author","homepage","repository","license",
           "keywords","extensions"}
p = json.loads(Path("plugin.json").read_text())
extra = set(p) - allowed
if extra: fail(f"plugin.json has unknown keys: {sorted(extra)}")
for k in ("name","displayName","description","version","logo","author"):
    if not p.get(k): fail(f"plugin.json missing {k} (required for a Marketplace listing)")
if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", p["name"]): fail("name must be kebab case")
if re.match(r"(?i)(antigravity|gemini|claude|cursor)", p["name"]): fail("name must not start with a vendor name")
if re.search(r"(?i)\b(plugin|mcp)\s*$", p["displayName"]): fail("displayName must not end in Plugin or MCP")
n = len(p["description"])
if not 120 <= n <= 160: fail(f"description is {n} characters, keep it 120 to 160")
if not re.fullmatch(r"\d+\.\d+\.\d+", p["version"]): fail("version must be x.y.z")
if not Path(p["logo"]).is_file(): fail(f"logo file {p['logo']} not found")
a = p["author"]
if not (isinstance(a, dict) and a.get("name") and str(a.get("url","")).startswith("https://")):
    fail("author needs a name and an https url")
if len(p.get("suggestedPrompts", [])) > 3: fail("at most 3 suggestedPrompts")

# mcp_config.json: one remote server, exact URL, no secrets
m = json.loads(Path("mcp_config.json").read_text())
servers = m.get("mcpServers") or {}
if list(servers) != ["app"]: fail("mcp_config.json must define exactly one server, 'app'")
s = servers["app"]
if s.get("url") != "https://www.gryz.ai/api/mcp": fail("server url must be https://www.gryz.ai/api/mcp (no trailing slash)")
if "headers" in s or "oauth" in s: fail("no headers or oauth block: sign-in uses OAuth with dynamic registration")

# files the Antigravity validator warns about
for bad in ("AGENTS.md","GEMINI.md",".mcp.json","mcp.json","commands"):
    if Path(bad).exists(): fail(f"remove {bad} from the plugin root (validator warning)")

# README documents every tool in expected-tools.json
readme = Path("README.md").read_text()
tools = json.loads(Path("expected-tools.json").read_text())["tools"]
c = re.search(r"<!--\s*gryz-mcp-tools:\s*(.*?)\s*-->", readme, re.S)
if not c: fail("README.md missing the gryz-mcp-tools comment")
listed = {x.strip() for x in c.group(1).split(",") if x.strip()}
names = {t["name"] for t in tools}
if listed != names: fail(f"README tool comment drift: missing {sorted(names-listed)}, extra {sorted(listed-names)}")
for t in tools:
    if t["readmeLabel"] not in readme or f"`{t['name']}`" not in readme:
        fail(f"README.md must document {t['name']} ({t['readmeLabel']})")
if "—" in readme or " -- " in readme: fail("README.md uses an em dash; use a colon or a period")
print("validate: OK")
PY
