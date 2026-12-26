#!/usr/bin/env python3
"""The prices behind the big window's Auction house and Trading desk: Questicus/MarketData.lua.

  python3 tools/market.py build [--from DIR]   write it from forever-db's economy history (release "economy"; DIR: files already downloaded)
  python3 tools/market.py check                is it whole, small enough and not older than it says?

The release workflow builds it anew before packaging, so players get yesterday's prices; the one in the repository is a snapshot.
In it: every auction house's daily price and number on sale of the goods worth trading, what the same good costs in the other houses, and what
really happened to a price after it was far over or under its usual one. Everything the addon says about chances is counted here, nothing is guessed.
Only goods (tools/goods.txt), no gear. No player, no seller is in it.
"""
import datetime, gzip, json, math, os, re, statistics, sys, urllib.request
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Questicus", "MarketData.lua")
URL = "https://github.com/foreverfraddons/forever-db/releases/download/economy/"
DAYS = 30                 # the days kept
WORTH = 200000            # 20 gold: that much of a good on sale at once, or it isn't worth trading (cheap junk jumps all day long)
AUCTIONS = 15             # fewer than that say little about a price
OTHERS, FRESH = 5, 4      # so many houses, seen in the last days, make "what it costs elsewhere"
MOST = 1_600_000          # bytes
ABC = "".join(chr(c) for c in range(33, 127) if chr(c) not in '"\\=;')        # 90 signs
PK, QK = 430.0, 6.5       # a price: two signs, steps of 0.23%; a number: one sign, steps of 17%
# the kinds, as Market.lua sorts them (its numbers are read from the file)
RULE = {"buyDev": -0.16, "buyGap": -0.30, "buyFlood": 0.35, "sellDev": 0.18, "sellGap": 0.40, "flood": 0.60, "calm": 0.15, "wild": 0.40}
EDGE = [0.5, 0.7, 0.85, 1.15, 1.5, 2.0]


def goods():
    ids = set()
    for line in open(os.path.join(ROOT, "tools", "goods.txt"), encoding="utf-8"):
        if line.startswith("#"): continue
        for w in line.split():
            a, _, b = w.partition("-")
            ids.update(range(int(a), int(b or a) + 1))
    return ids


def load(name, folder):
    if folder:
        raw = open(os.path.join(folder, name), "rb").read()
    else:
        with urllib.request.urlopen(URL + name, timeout=120) as r: raw = r.read()
    if raw[:2] == b"\x1f\x8b": raw = gzip.decompress(raw)
    return json.loads(raw)


def two(v):
    n = max(0, min(len(ABC) ** 2 - 1, round(math.log(max(1, v)) * PK)))
    return ABC[n // len(ABC)] + ABC[n % len(ABC)]
def one(q): return ABC[max(0, min(len(ABC) - 1, round(math.log(q + 1) * QK)))]
def quart(l, p):
    l = sorted(l); k = (len(l) - 1) * p; i = int(k)
    return l[i] + (l[min(i + 1, len(l) - 1)] - l[i]) * (k - i)


def usual(rows, i, at):
    """the middle one of the seven days before; at least three days are needed"""
    l = [math.log(r[at]) for r in rows[max(0, i - 7):i] if rows[i][0] - r[0] <= 7]
    return statistics.median(l) if len(l) >= 3 else None


def build(folder):
    index = load("index.json", folder)
    keep = goods()
    names = sorted(k for k in index["houses"] if not k.endswith("|Neutral") and not k.startswith("?"))
    data = {}                                   # house -> item -> [(day, price, number, auctions, median)]
    for h in names:
        f = "history-" + re.sub(r"[^A-Za-z0-9-]+", "_", h).strip("_") + ".json.gz"
        out = data[h] = {}
        for it, days in load(f, folder).items():
            if not it.isdigit() or int(it) not in keep: continue
            rows = []
            for d, v in sorted(days.items()):
                p = v[4] or v[1] or v[0]
                if p > 0 and v[6] > 0: rows.append((datetime.date.fromisoformat(d).toordinal() - 719163, int(p), int(v[6]), int(v[7]), int(v[1] or p)))
            if rows: out[int(it)] = rows
    last = max(r[-1][0] for h in data.values() for r in h.values())
    first = max(min(r[0][0] for h in data.values() for r in h.values()), last - DAYS + 1)
    # what a good costs in all houses, day by day
    each = {}
    for h in data.values():
        for it, rows in h.items():
            for r in rows: each.setdefault((it, r[0]), []).append(math.log(r[4]))
    mid = {k: statistics.median(v) for k, v in each.items() if len(v) >= OTHERS}
    # ---- what happened after
    then = {}; every = {1: [], 3: [], 5: []}; jump = {1: [0, 0], 3: [0, 0]}
    houses = set()
    for hn, h in data.items():
        for it, rows in h.items():
            at = {r[0]: r for r in rows}
            for i, r in enumerate(rows):
                if r[3] < AUCTIONS or r[1] * r[2] < WORTH: continue
                houses.add(hn)
                p = math.log(r[1])
                f = {k: math.log(at[r[0] + k][1]) - p for k in (1, 3, 5) if r[0] + k in at}
                for k in f: every[k].append(f[k])
                b = rows[i - 1] if i else None
                if b and p - math.log(b[1]) > 0.4 and r[2] < 0.6 * b[2]:
                    up = p - math.log(b[1])
                    for k in jump:
                        if k in f: jump[k][1] += 1; jump[k][0] += (f[k] + up) > 0.5 * up
                u = usual(rows, i, 1)
                if u is None: continue
                uq = usual(rows, i, 2); fl = math.log(r[2]) - uq if uq is not None else 0
                ch = [math.log(rows[j][1] / rows[j - 1][1]) for j in range(max(1, i - 7), i + 1)]
                vol = statistics.stdev(ch) if len(ch) >= 4 else None
                vb = 1 if vol is None else 0 if vol <= RULE["calm"] else 1 if vol <= RULE["wild"] else 2
                dev = p - u
                m = mid.get((it, r[0])); gap = p - m if m is not None else None
                if dev < RULE["buyDev"]: kind = "buy" if gap is not None and gap < RULE["buyGap"] and fl < RULE["buyFlood"] else "flood" if fl > RULE["flood"] else "fall"
                elif dev > RULE["sellDev"]: kind = "sell" if gap is not None and gap > RULE["sellGap"] and vb > 0 else "high"
                else: kind = "steady" if vb == 0 else "none"
                band = sum(math.exp(dev) > e for e in EDGE)
                for key in (kind, kind + str(vb), "b" + str(band), "b" + str(band) + str(vb)):
                    t = then.setdefault(key, {1: [], 3: [], 5: []})
                    for k in f: t[k].append(f[k])
    cut = math.log(1 / 0.95)
    def line(key, back):
        out = []
        for k in (1, 3, 5):
            l = then.get(key, {}).get(k, [])
            if len(l) < 60: l = then.get(back, {}).get(k, [])
            if len(l) < 60: l = every[k]
            out += [math.exp(quart(l, .25)), math.exp(quart(l, .5)), math.exp(quart(l, .75))]
        return "{" + ",".join(f"{x:.3f}" for x in out) + "}"
    ranges = [f'["{a}{v}"]={line(a + str(v), a)}' for a in ["buy", "sell"] + ["b%d" % i for i in range(7)] for v in range(3)]
    odds = []
    for key in ("buy", "sell", "high", "flood", "fall", "steady", "none"):
        l = then.get(key, {}).get(3, [])
        if len(l) >= 60:
            r = sorted(0.95 * math.exp(x) - 1 for x in l)
            odds.append("%s={n=%d,win=%d,down=%d,lo=%d,hi=%d}" % (key, len(l), round(100 * sum(x > cut for x in l) / len(l)), round(100 * sum(x < 0 for x in l) / len(l)), round(100 * quart(r, .25)), round(100 * quart(r, .75))))
    l = every[3]
    odds.append("any={n=%d,win=%d,down=%d}" % (len(l), round(100 * sum(x > cut for x in l) / len(l)), round(100 * sum(x < 0 for x in l) / len(l))))
    odds.append("jump={n=%d,one=%d,three=%d}" % (jump[3][1], round(100 * jump[1][0] / max(1, jump[1][1])), round(100 * jump[3][0] / max(1, jump[3][1]))))
    # ---- the houses
    lists = []
    for h in names:
        out = []
        for it, rows in sorted(data[h].items()):
            rows = [r for r in rows if r[0] >= first]
            if not any(r[1] * r[2] >= WORTH and r[3] >= AUCTIONS // 2 for r in rows): continue
            at = {r[0]: r for r in rows}
            # (few auctions on its last day: marked, its price says little - Market.lua knows better only after a scan of your own)
            out.append(f"{it}{'-' if rows[-1][3] < AUCTIONS else ''}=" + "".join(two(at[d][1]) + one(at[d][2]) if d in at else "   " for d in range(first, last + 1)).rstrip())
        if out: lists.append(f'["{h}"]="{";".join(out)}"')
    # ---- the other houses: the newest price of each in the last days
    others = []
    ids = sorted({it for h in data.values() for it in h})
    for it in ids:
        l = [h[it][-1][4] for h in data.values() if it in h and h[it][-1][0] > last - FRESH]
        if len(l) >= OTHERS and statistics.median(l) >= 1: others.append(f"{it}={two(statistics.median(l))}")
    iso = datetime.date.fromordinal(last + 719163).isoformat()
    text = f"""-- Made by tools/market.py from ForeverDB's auction house history (github.com/foreverfraddons/forever-db, release "economy"). Do not edit.
-- day0, days: counted from 1970; houses: item (-: few auctions)=price (two signs) and number on sale (one) a day; others: the middle price over all houses;
-- range: after 1, 3 and 5 days a quarter was under the first, half under the second, a quarter over the third; odds: after 3 days, 5% cut taken off
Questicus.MarketData = {{
made="{iso}",day0={first},days={last - first + 1},abc=[=[{ABC}]=],pk={PK:g},qk={QK:g},houseCount={len(houses)},
rule={{{",".join(f"{k}={v:g}" for k, v in RULE.items())},worth={WORTH},auctions={AUCTIONS}}},
edge={{{",".join(f"{x:g}" for x in EDGE)}}},
range={{{",".join(ranges)}}},
odds={{{",".join(odds)}}},
others="{";".join(others)}",
houses={{
{(","+chr(10)).join(lists)}
}}}}
"""
    if not lists or len(text) > MOST: sys.exit(f"market: {len(lists)} houses, {len(text)} bytes - not written")
    open(OUT, "w", encoding="utf-8", newline="\n").write(text)
    print(f"market: {iso}, {len(lists)} houses, {len(others)} goods elsewhere, {len(text)} bytes"); print("  " + "\n  ".join(odds))


def check():
    t = open(OUT, encoding="utf-8").read()
    bad = []
    if len(t) > MOST: bad.append("too big")
    if not re.search(r'made="\d{4}-\d\d-\d\d"', t): bad.append("no date")
    for k in ("buy", "sell", "high", "flood", "fall", "any", "jump"):
        if not re.search(r"[{,]" + k + r"=\{n=\d+", t): bad.append("no odds for " + k)
    n = len(re.findall(r'^\["[^"]+\|(?:Horde|Alliance)"\]="\d', t, re.M))
    if n < 10: bad.append(f"only {n} houses")
    if re.search(r"[^\x20-\x7e\n]", t): bad.append("a sign that isn't plain")
    if bad: sys.exit("MarketData.lua: " + ", ".join(bad))
    print(f"MarketData.lua: {n} houses, {len(t)} bytes")


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["build"]: build(a[a.index("--from") + 1] if "--from" in a else None)
    elif a[:1] == ["check"]: check()
    else: sys.exit(__doc__)
