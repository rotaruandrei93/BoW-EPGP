#!/usr/bin/env python3
"""Builds Loot/srdb.lua: the items each raid boss drops, for picking soft-reserves
in game.

Source: pfQuest and pfQuest-turtle by Shagu (MIT licence). Their databases
list each item's drop sources (units, objects, reference loot). The files are
read as data (a small parser for Lua table constructors); nothing in them is
run. Bosses per raid come from Raid/BossAwards.lua, plus the soft-reserve raids
listed below.

Usage (from the repository root):
  python3 -I scripts/make_srdb.py /path/to/pfQuest /path/to/pfQuest-turtle > Loot/srdb.lua
"""
import re
import sys

MIN_CHANCE = 1.0  # percent: leaves out the odd potion, cloth and the like
MAX_SOURCES = 8   # an item that more mobs drop is no boss loot


class LuaData:
    """Reads `pfDB["a"]["b"] = { ... }` assignments: tables, strings, numbers."""

    TOKEN = re.compile(r'\s*(?:(--\[\[.*?\]\])|(--[^\n]*)|("(?:\\.|[^"\\])*")|(\'(?:\\.|[^\'\\])*\')|'
                       r'(-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)|([A-Za-z_][A-Za-z0-9_]*)|(.))', re.S)

    def __init__(self, text):
        self.toks = []
        for m in self.TOKEN.finditer(text):
            if m.group(1) or m.group(2):
                continue
            if m.group(3) or m.group(4):
                self.toks.append(("s", self.unquote((m.group(3) or m.group(4))[1:-1])))
            elif m.group(5):
                self.toks.append(("n", float(m.group(5))))
            elif m.group(6):
                self.toks.append(("w", m.group(6)))
            elif m.group(7) and not m.group(7).isspace():
                self.toks.append(("p", m.group(7)))
        self.i = 0

    @staticmethod
    def unquote(s):
        return re.sub(r'\\(.)', lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), s)

    def peek(self):
        return self.toks[self.i] if self.i < len(self.toks) else (None, None)

    def take(self, kind=None, value=None):
        t = self.peek()
        if kind and t[0] != kind or value is not None and t[1] != value:
            raise ValueError("expected %s %s, got %s at token %d" % (kind, value, t, self.i))
        self.i += 1
        return t

    def value(self):
        k, v = self.peek()
        if k == "p" and v == "{":
            return self.table()
        if k in ("s", "n"):
            self.i += 1
            return v
        if k == "w" and v in ("true", "false", "nil"):
            self.i += 1
            return {"true": True, "false": False, "nil": None}[v]
        raise ValueError("unexpected %s at token %d" % ((k, v), self.i))

    def table(self):
        self.take("p", "{")
        out, n = {}, 1
        while self.peek() != ("p", "}"):
            if self.peek() == ("p", "["):
                self.take()
                key = self.value()
                self.take("p", "]")
                self.take("p", "=")
                out[int(key) if isinstance(key, float) and key.is_integer() else key] = self.value()
            elif self.peek()[0] == "w" and self.toks[self.i + 1] == ("p", "="):
                key = self.take()[1]
                self.take("p", "=")
                out[key] = self.value()
            else:
                out[n] = self.value()
                n += 1
            if self.peek() in (("p", ","), ("p", ";")):
                self.take()
        self.take("p", "}")
        return out

    def assignments(self):
        """{ (key1, key2): table } for each `pfDB["key1"]["key2"] = {...}`."""
        out = {}
        while self.i < len(self.toks):
            if self.peek() == ("w", "pfDB"):
                self.take()
                keys = []
                while self.peek() == ("p", "["):
                    self.take()
                    keys.append(self.take("s")[1])
                    self.take("p", "]")
                self.take("p", "=")
                out[tuple(keys)] = self.value()
            else:
                self.i += 1
        return out


def load(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return LuaData(f.read()).assignments()


def boss_awards(path):
    """Boss name -> (zone, id) from BossAwards.lua (read as text)."""
    out = {}
    pat = re.compile(r'\[\s*"((?:\\.|[^"\\])*)"\s*\]\s*=\s*\{([^}]*)\}')
    with open(path, encoding="utf-8") as f:
        for m in pat.finditer(f.read()):
            body = m.group(2)
            z = re.search(r'zone\s*=\s*"((?:\\.|[^"\\])*)"', body)
            i = re.search(r'\bid\s*=\s*(\d+)', body)
            if z:
                out[LuaData.unquote(m.group(1))] = (LuaData.unquote(z.group(1)), int(i.group(1)) if i else 0)
    return out


RAIDS = [
    {"zone": "Zul'Gurub", "short": "ZG", "bosses": [
        "High Priestess Jeklik", "High Priest Venoxis", "High Priestess Mar'li", "Bloodlord Mandokir",
        "Gri'lek", "Hazza'rah", "Renataki", "Wushoolay", "Gahz'ranka", "High Priest Thekal",
        "High Priestess Arlokk", "Jin'do the Hexxer", "Hakkar"]},
    {"zone": "Ruins of Ahn'Qiraj", "short": "AQ20", "bosses": [
        "Kurinnaxx", "General Rajaxx", "Moam", "Buru the Gorger", "Ayamiss the Hunter", "Ossirian the Unscarred"]},
    {"zone": "Tower of Karazhan", "short": "KARA10", "label": "Lower Karazhan Halls", "bosses": [
        "Master Blacksmith Rolfen", "Brood Queen Araxxna", "Grizikil", "Clawlord Howlfang",
        "Lord Blackwald II", "Moroes"]},
    {"zone": "Molten Core", "short": "MC", "chests": ["Cache of the Firelord"]},
    {"zone": "Onyxia's Lair", "short": "ONY"},
    {"zone": "Blackwing Lair", "short": "BWL"},
    {"zone": "Emerald Sanctum", "short": "ES"},
    {"zone": "Temple of Ahn'Qiraj", "short": "AQ40"},
    {"zone": "Naxxramas", "short": "NAXX", "chests": ["Four Horsemen Chest"]},
    {"zone": "Tower of Karazhan", "short": "KARA40", "label": "Upper Karazhan Halls", "awards": "upper"},
]


def main():
    pfq, turtle = sys.argv[1], sys.argv[2]
    db = {}
    for path in [pfq + "/db/items.lua", pfq + "/db/refloot.lua", pfq + "/db/enUS/items.lua",
                 pfq + "/db/enUS/units.lua", pfq + "/db/enUS/objects.lua",
                 turtle + "/db/items-turtle.lua", turtle + "/db/refloot-turtle.lua",
                 turtle + "/db/enUS/items-turtle.lua", turtle + "/db/enUS/units-turtle.lua",
                 turtle + "/db/enUS/objects-turtle.lua"]:
        db.update(load(path))

    def merged(kind, base, tur):
        out = dict(db.get((kind, base), {}))
        out.update(db.get((kind, tur), {}))
        return out

    items = merged("items", "data", "data-turtle")
    refloot = merged("refloot", "data", "data-turtle")
    item_names = merged("items", "enUS", "enUS-turtle")
    unit_names = merged("units", "enUS", "enUS-turtle")
    object_names = merged("objects", "enUS", "enUS-turtle")

    awards = boss_awards("Raid/BossAwards.lua")
    lower_kara = set(RAIDS[2]["bosses"])
    for r in RAIDS:
        if "bosses" not in r:
            names = [n for n, (z, _) in awards.items() if z == r["zone"] and n not in lower_kara]
            r["bosses"] = sorted(names, key=lambda n: (awards[n][1], n))

    def by_name(names):
        out = {}
        for i, n in names.items():
            if isinstance(n, str):
                out.setdefault(n, []).append(i)
        return out

    unit_ids, object_ids = by_name(unit_names), by_name(object_names)

    by_unit, by_object = {}, {}
    for item, d in items.items():
        if item not in item_names or not isinstance(d, dict):
            continue
        u, o = {}, {}
        def tab(x):
            return x if isinstance(x, dict) else {}
        for i, c in tab(d.get("U")).items():
            u[i] = max(u.get(i, 0), c)
        for i, c in tab(d.get("O")).items():
            o[i] = max(o.get(i, 0), c)
        # reference loot (a boss's shared loot table) lists its items with
        # chance 0: in the table, sharing its drops. Those always count.
        for ref in tab(d.get("R")):
            r = refloot.get(ref)
            if not isinstance(r, dict):
                continue
            for i in tab(r.get("U")):
                u[i] = 100.0
            for i in tab(r.get("O")):
                o[i] = 100.0
        # dropped by many different mobs: trash mats, coins, world drops
        if len(u) > MAX_SOURCES:
            continue
        for i, c in u.items():
            if c >= MIN_CHANCE:
                by_unit.setdefault(i, set()).add(item)
        for i, c in o.items():
            if c >= MIN_CHANCE:
                by_object.setdefault(i, set()).add(item)

    def q(s):
        return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

    out, names, missing = [], {}, []
    w = out.append
    w("-- srdb.lua: generated by scripts/make_srdb.py. Do not edit by hand.")
    w("-- The items each raid boss drops, for picking soft-reserves in game.")
    w("-- Data: pfQuest and pfQuest-turtle by Shagu, MIT licence.")
    w("SEPGP_SRDB = {")
    for r in RAIDS:
        w("  { zone = %s, short = %s, label = %s, bosses = {" % (q(r["zone"]), q(r["short"]), q(r.get("label", r["zone"]))))

        def add(label, found):
            if not found:
                missing.append(r["short"] + ": " + label)
                return
            for i in found:
                names[i] = item_names[i]
            w("    { name = %s, items = { %s } }," % (q(label), ", ".join(str(i) for i in sorted(found))))

        for boss in r["bosses"]:
            found = set()
            for i in unit_ids.get(boss, []):
                found |= by_unit.get(i, set())
            add(boss, found)
        for chest in r.get("chests", []):
            found = set()
            for i in object_ids.get(chest, []):
                found |= by_object.get(i, set())
            add(chest, found)
        w("  } },")
    w("}")
    w("SEPGP_SRDB_NAMES = {")
    for i in sorted(names):
        w("  [%d] = %s," % (i, q(names[i])))
    w("}")
    print("\n".join(out))
    for m in missing:
        sys.stderr.write("no drops found: " + m + "\n")


if __name__ == "__main__":
    main()
