#!/usr/bin/env python3
"""validate_skills.py — Single-Skill Structural & Two-Way 63-Lint Parity Validator for roblox-video-skills v1.2.0."""
from __future__ import annotations

import json
import pathlib
import re
import sys

for _st in (sys.stdout, sys.stderr):
    if hasattr(_st, "reconfigure"):
        try:
            _st.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[1])
errors: list[str] = []
warns: list[str] = []

REQ_TOP_DIRS = {"skills", "standards", "engine", "tools", "rules", "hooks", "roles", "schemas", "tests", "assets", ".claude-plugin"}
REQ_TOP_FILES = {"plugin.json", "hooks.json", "README.md", "CHANGELOG.md", "CONVENTIONS.md", "requirements.txt"}

for d in REQ_TOP_DIRS:
    if not (ROOT / d).is_dir():
        errors.append(f"E01 missing top-level directory: {d}/")
for f in REQ_TOP_FILES:
    if not (ROOT / f).is_file():
        errors.append(f"E01 missing top-level file: {f}")

# 1. Enforce exactly ONE unified skill: skills/roblox-video/
skill_dirs = sorted(p for p in (ROOT / "skills").iterdir() if p.is_dir()) if (ROOT / "skills").is_dir() else []
if len(skill_dirs) != 1 or skill_dirs[0].name != "roblox-video":
    errors.append(f"E02 expected single unified skill ['roblox-video'], found {[p.name for p in skill_dirs]}")

docs: dict[pathlib.Path, str] = {}
skill_only_docs: dict[pathlib.Path, str] = {}
for sd in skill_dirs:
    sk = sd / "SKILL.md"
    if not sk.is_file():
        errors.append(f"E04 {sd.name}: missing SKILL.md")
        continue
    txt = sk.read_text(encoding="utf-8-sig")
    m = re.match(r"^---\r?\n(.*?)\r?\n---\r?\n", txt, re.S)
    if not m:
        errors.append(f"E05 {sd.name}: missing YAML frontmatter")
        continue
    fm = dict(re.findall(r"^(\w+):\s*(.*)$", m.group(1), re.M))
    if fm.get("name") != sd.name:
        errors.append(f"E06 {sd.name}: frontmatter name '{fm.get('name')}' != directory")
    desc = fm.get("description", "").strip()
    if not (150 <= len(desc) <= 1024):
        errors.append(f"E07 {sd.name}: description length {len(desc)} outside [150, 1024]")
    if "<" in desc or ">" in desc:
        errors.append(f"E08 {sd.name}: description contains forbidden < or >")
    if not desc.startswith("Use when "):
        errors.append(f"E09 {sd.name}: description must start with 'Use when '")
    if txt.count("\n") > 500:
        errors.append(f"E10 {sd.name}: SKILL.md exceeds 500 lines")
    ref_dir = sd / "references"
    ref_files = sorted(ref_dir.glob("*.md")) if ref_dir.is_dir() else []
    if len(ref_files) < 5:
        errors.append(f"E11 {sd.name}: expected >= 5 gate reference playbooks in references/, found {len(ref_files)}")
    for rf in ref_files:
        if rf.name not in txt:
            errors.append(f"E11 {sd.name}: reference '{rf.name}' not cited in SKILL.md")
        rtxt = rf.read_text(encoding="utf-8-sig")
        docs[rf] = rtxt
        skill_only_docs[rf] = rtxt
    docs[sk] = txt
    skill_only_docs[sk] = txt

for extra in ("README.md", "CONVENTIONS.md", "rules/AGENTS.md"):
    ep = ROOT / extra
    if ep.is_file():
        docs[ep] = ep.read_text(encoding="utf-8-sig")

# 2. Two-way lint parity: every XX-NN in docs exists in rv_lint.py, AND every XX-NN in rv_lint.py is documented in skills/roblox-video/!
lint_src = (ROOT / "engine" / "scripts" / "rv_lint.py").read_text(encoding="utf-8-sig") if (ROOT / "engine" / "scripts" / "rv_lint.py").is_file() else ""
LINT_TOK_RE = re.compile(r"\b(?:SC|VO|WD|SH|AU|DL|LG)-\d{2}\b")
RANGE_RE = re.compile(r"\b(SC|VO|WD|SH|AU|DL|LG)-(\d{2})\.\.(?:\1-)?(\d{2})\b")


def extract_lint_codes(text: str) -> set[str]:
    found = set(LINT_TOK_RE.findall(text))
    for pfx, s_num, e_num in RANGE_RE.findall(text):
        for n in range(int(s_num), int(e_num) + 1):
            found.add(f"{pfx}-{n:02d}")
    return found


# Extract actual _issue("XX-NN", ...) calls in rv_lint.py so docstring comments cannot fake implementation!
impl_full = set(re.findall(r'_issue\(\s*"((?:SC|VO|WD|SH|AU|DL|LG)-\d{2})"', lint_src))

for dp, dtxt in docs.items():
    for code in sorted(extract_lint_codes(dtxt)):
        if code not in impl_full:
            errors.append(f"E12 {dp.relative_to(ROOT)}: cites unimplemented lint ID '{code}'")

documented_in_skill: set[str] = set()
for stxt in skill_only_docs.values():
    documented_in_skill.update(extract_lint_codes(stxt))
undocumented = sorted(impl_full - documented_in_skill)
if undocumented:
    errors.append(f"E12b rv_lint.py implements lint IDs missing from skills/roblox-video/: {undocumented}")

# 3. Verify scripts/<name>.py and tools/<name>.py references exist
for dp, dtxt in docs.items():
    for sm in re.findall(r"\bscripts/([a-z0-9_]+\.py)\b", dtxt):
        if not (ROOT / "engine" / "scripts" / sm).is_file():
            errors.append(f"E13 {dp.relative_to(ROOT)}: missing engine/scripts/{sm}")
    for tm in re.findall(r"\btools/([a-z0-9_]+\.py)\b", dtxt):
        if not (ROOT / "tools" / tm).is_file():
            errors.append(f"E14 {dp.relative_to(ROOT)}: missing tools/{tm}")

# 4. Version parity
p1 = json.loads((ROOT / "plugin.json").read_text(encoding="utf-8-sig")).get("version")
p2 = json.loads((ROOT / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8-sig")).get("version")
chg = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8-sig") if (ROOT / "CHANGELOG.md").is_file() else ""
m_chg = re.search(r"^##\s+`?v(\d+\.\d+\.\d+)`?", chg, re.M)
v_chg = m_chg.group(1) if m_chg else None
if len({p1, p2, v_chg}) != 1:
    errors.append(f"E15 version mismatch: plugin.json={p1}, .claude-plugin={p2}, CHANGELOG.md={v_chg}")

if errors:
    for e in errors:
        print(f"ERROR: {e}")
    sys.exit(1)

print(f"validate_skills: {len(skill_dirs)} unified skill (/roblox-video), {len(impl_full)} lint rules verified two-way, 0 errors, {len(warns)} warnings")
