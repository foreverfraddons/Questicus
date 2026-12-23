#!/usr/bin/env python3
"""The big window's Blue notes and Economy posts.

  python3 tools/feed.py check    is feed/feed.json sound, and is Questicus/Feed.lua made from it?
  python3 tools/feed.py build    write Questicus/Feed.lua from feed/feed.json

feed.json is written by hand or by the daily job, in our own words and in plain English - never copied from a post. Only
plain text gets into the addon: no colour or link codes, no backslashes, short lines, known words for kinds and states,
http links to the source. An entry that doesn't fit is an error, not a guess.
"""
import json, os, re, sys, datetime
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC, OUT = os.path.join(ROOT, "feed", "feed.json"), os.path.join(ROOT, "Questicus", "Feed.lua")
CLASSES = {"WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"}
PROFS = {129, 164, 165, 171, 182, 185, 186, 197, 202, 333, 393}
BLUE = {"hotfix", "class", "raid", "item", "release", "issue"}
SECTIONS = {"Classes", "Dungeons and raids", "Quests and items", "Economy", "World"}
ECO = {"nerf", "hotfix", "news", "class", "skip", "unusual"}
STATES = {"works", "changed", "closed", "better", "falls"}
MAX_BLUE, MAX_ECO = 14, 24


def check(f):
    bad = []
    def text(where, t, most):
        if not isinstance(t, str) or not t.strip(): bad.append(f"{where}: no text"); return
        if len(t) > most: bad.append(f"{where}: {len(t)} characters, {most} at most")
        if re.search(r"[|\\\n\r\t<>{}]", t): bad.append(f"{where}: a character that can't be in a text")
    def day(where, d):
        try: datetime.date.fromisoformat(d)
        except Exception: bad.append(f"{where}: date {d!r}")
    def common(e, where):
        text(where + " title", e.get("title"), 48); day(where, e.get("date"))
        if not re.match(r"^[a-z0-9]{3,20}$", str(e.get("id"))): bad.append(f"{where}: id")
        if not re.match(r"^https://[\w./%~+-]+$", str(e.get("url"))): bad.append(f"{where}: url")
    def who(e, where):
        if "c" in e and (not e["c"] or set(e["c"].split()) - CLASSES): bad.append(f"{where}: class {e['c']}")
        if "p" in e and e["p"] not in PROFS: bad.append(f"{where}: profession {e['p']}")
        for k in ("a", "area", "lv", "low"):
            if k in e and not isinstance(e[k], int): bad.append(f"{where}: {k}")
    day("feed", f.get("date"))
    ids = [e.get("id") for e in f["blue"] + f["eco"]]
    if len(ids) != len(set(ids)): bad.append("the same id twice")
    if len(f["blue"]) > MAX_BLUE: bad.append(f"{len(f['blue'])} blue notes, {MAX_BLUE} at most: drop the oldest")
    if len(f["eco"]) > MAX_ECO: bad.append(f"{len(f['eco'])} economy posts, {MAX_ECO} at most: drop the oldest")
    for e in f["blue"]:
        w = f"blue {e.get('id')}"; common(e, w)
        if set(e) - {"id", "date", "title", "kind", "url", "lines"}: bad.append(f"{w}: unknown field")
        if e.get("kind") not in BLUE: bad.append(f"{w}: kind {e.get('kind')}")
        if not 1 <= len(e.get("lines") or []) <= 14: bad.append(f"{w}: 1 to 14 lines")
        for i, l in enumerate(e.get("lines") or []):
            text(f"{w} line {i + 1}", l.get("t"), 170); who(l, w)
            if l.get("s") not in SECTIONS: bad.append(f"{w}: section {l.get('s')}")
    for e in f["eco"]:
        w = f"eco {e.get('id')}"; common(e, w); who(e, w)
        if set(e) - {"id", "date", "title", "kind", "state", "url", "intro", "steps", "need", "risk", "instead", "gold", "run", "lv", "area", "c", "p"}: bad.append(f"{w}: unknown field")
        if e.get("kind") not in ECO: bad.append(f"{w}: kind {e.get('kind')}")
        if e.get("state") not in STATES: bad.append(f"{w}: state {e.get('state')}")
        text(w + " intro", e.get("intro"), 240)
        for k, n, most in (("steps", 7, 200), ("need", 4, 100)):
            if len(e.get(k) or []) > n: bad.append(f"{w}: {n} {k} at most")
            for t in e.get(k) or []: text(f"{w} {k}", t, most)
        if "risk" in e: text(w + " risk", e["risk"], 140)
        if "run" in e: text(w + " run", e["run"], 24)
        g = e.get("gold")
        if g is not None and not (len(g) == 2 and all(isinstance(x, int) for x in g) and 0 < g[0] <= g[1] < 1000): bad.append(f"{w}: gold")
        for i in e.get("instead") or []:
            if i not in ids: bad.append(f"{w}: instead {i} isn't there")
    return bad


def lua(v):
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, (int, float)): return str(v)
    if isinstance(v, str): return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list): return "{ " + ", ".join(lua(x) for x in v) + " }"
    return "{ " + ", ".join(f"{k} = {lua(x)}" for k, x in v.items()) + " }"


def build(f):
    o = ["-- Made by tools/feed.py from feed/feed.json - don't edit by hand. Blizzard's posts and the economy in short, in our own",
         "-- words; each with a link to where it comes from. ForeverDB can carry a newer copy (ForeverDB.feed): the newer one shows.",
         "local Q = Questicus", f"Q.FEED = {{ date = {lua(f['date'])},", "  blue = {"]
    for k in ("blue", "eco"):
        for e in sorted(f[k], key=lambda e: e["date"], reverse=True): o.append("    " + lua(e) + ",")
        o.append("  },")
        if k == "blue": o.append("  eco = {")
    return "\n".join(o) + "\n}\n"


def main():
    f = json.load(open(SRC, encoding="utf-8"))
    bad = check(f)
    if bad: print("\n".join(bad)); sys.exit(1)
    if len(sys.argv) > 1 and sys.argv[1] == "build":
        open(OUT, "w", encoding="utf-8").write(build(f))
    elif not os.path.exists(OUT) or open(OUT, encoding="utf-8").read() != build(f):
        print("Questicus/Feed.lua isn't made from feed/feed.json: python3 tools/feed.py build"); sys.exit(1)
    print(f"feed ok: {len(f['blue'])} blue notes, {len(f['eco'])} economy posts, {f['date']}")


if __name__ == "__main__": main()
