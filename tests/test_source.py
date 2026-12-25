"""Offline checks for the checked-in catalog and its editing inputs."""
import csv
import hashlib
import re
import unittest
from collections import Counter, defaultdict
from pathlib import Path
from tools.catalog import POOLS, PREFERRED, phrase, subtitle_key

ROOT = Path(__file__).resolve().parents[1]


def rows(path):
    with (ROOT / path).open(encoding="utf-8-sig") as file:
        return list(csv.reader(file, delimiter="\t"))[1:]


class Source(unittest.TestCase):
    def test_header(self):
        digest = hashlib.sha256((ROOT / "vendor/vise/vise.h").read_bytes()).hexdigest()
        self.assertEqual(digest, "e8956c8a520f7b3cde3e92d83b610c3c504784583f7cfb638f90f392158fae17")

    def test_short_thanks(self):
        self.assertEqual(phrase("谢谢你！"), phrase("噢，谢了。"))
        self.assertNotEqual(phrase("谢谢你！"), phrase("我喜欢你！"))

    def test_address_examples(self):
        labels = {key: address for _, _, _, key, address in rows("data/Picks.tsv")}
        # A shared context may contain both neutral and gendered recordings.
        for key in ("D3930BA7", "8C2CAE6A", "3189369E"):  # mami, including traffic
            self.assertEqual(labels[key], "female")
        for key in ("2AE4786F", "2F7DA312", "C0649D98"):  # papi, including traffic
            self.assertEqual(labels[key], "male")
        for key in ("9F09202F", "836A2A01"):  # sweetie, including traffic
            self.assertEqual(labels[key], "any")

    def test_catalog(self):
        source = (ROOT / "src/Catalog.inc").read_text(encoding="utf8")
        triggers, rest = source.split("struct Take ")
        takes, banks = rest.split("struct Bank ")
        requested = rows("data/Contexts.tsv")
        groups = {k: group for group, k in requested}
        rules = re.findall(r'\{0x(\w{8})u,"([^"]+)",(true|false),(\d+)\}', triggers)
        self.assertEqual(len(requested), len(groups))
        self.assertEqual([k for k, _, _, _ in rules], sorted(groups))
        for k, _, road, preferred in rules:
            self.assertEqual(int(preferred), sum(POOLS[g] for g in PREFERRED[groups[k]]))
            self.assertEqual(road == "true", groups[k] == "road")
        recordings = re.findall(r'\{0x(\w{8})u,"[^"]+",(\d+),(\d+),(\d+),Address::(Any|Male|Female)\}', takes)
        targets = [(k, n, a.lower()) for k, n, _, _, a in recordings]
        picks = defaultdict(list)
        families = {k: pool for pool,k in rows("data/Targets.tsv")}
        self.assertEqual(len(families),len(rows("data/Targets.tsv")))
        self.assertTrue(families.keys().isdisjoint(groups))
        self.assertEqual(set(families.values()),set(POOLS))
        for k, _, _, bit, _ in recordings:
            self.assertEqual(int(bit), POOLS[families[k]])
        for v, k, n, key, address in rows("data/Picks.tsv"):
            pool = families[k]
            self.assertEqual(int(key,16), subtitle_key(int(v,16),int(k,16),int(n)))
            self.assertNotIn(k, groups)
            self.assertRegex(key, "^[0-9A-F]{8}$")
            self.assertIn(address, ("any", "male", "female"))
            picks[v].append((pool, k, int(n), address))
        counts = Counter()
        voices = re.findall(r'\{0x(\w{8})u,\{([^}]+)\},(\d+),(\d+),(\d+)\}', banks)
        self.assertEqual(len(voices), 704)
        self.assertEqual(len(picks), 402)
        position = 0
        for v, mask, start, cars, other in voices:
            bits = sum(int(word[:-3], 16) << (64 * j) for j, word in enumerate(mask.split(",")))
            self.assertLessEqual(bits.bit_length(), len(rules))
            active = [k for j, (k, _, _, _) in enumerate(rules) if bits >> j & 1]
            self.assertEqual(bool(active), v in picks)
            counts.update(active)
            road = any(groups[k] == "road" for k in active)
            choices = sorted((p for p in picks.get(v, []) if road or p[0] != "car"),
                             key=lambda x: (POOLS[x[0]],x[1],x[2]))
            self.assertEqual(int(start), position)
            self.assertEqual(int(cars), sum(p[0] == "car" for p in choices))
            self.assertEqual(int(other) + int(cars), len(choices))
            self.assertEqual(targets[position:position+len(choices)], [(k, str(n), a) for _, k, n, a in choices])
            if active:
                self.assertGreaterEqual(int(other), 5)
                self.assertGreaterEqual(sum(pool != "car" and a == "any" for pool, _, _, a in choices), 4)
                phrases = {p for _, _, p, _, _ in recordings[position:position+len(choices)]}
                self.assertNotIn("0", phrases)
                self.assertEqual(len(phrases), len(choices))
            position += len(choices)
        self.assertEqual(position, len(targets))
        report = rows("Coverage.tsv")
        self.assertEqual(len(report), len(rules))
        self.assertEqual({row[1][2:]: int(row[4]) for row in report}, dict(counts))
        self.assertEqual(sum(int(row[5]) for row in report), 133562)
        self.assertEqual(sum(counts.values()), 113524)
        self.assertEqual(counts["C7A60290"], 181)


if __name__ == "__main__":
    unittest.main()
