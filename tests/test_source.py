"""Offline checks for the checked-in catalog and its editing inputs."""
import csv
import hashlib
import re
import unittest
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def rows(path):
    with (ROOT / path).open(encoding="utf-8-sig") as file:
        return list(csv.reader(file, delimiter="\t"))[1:]


class Source(unittest.TestCase):
    def test_header(self):
        digest = hashlib.sha256((ROOT / "vendor/vise/vise.h").read_bytes()).hexdigest()
        self.assertEqual(digest, "e8956c8a520f7b3cde3e92d83b610c3c504784583f7cfb638f90f392158fae17")

    def test_catalog(self):
        source = (ROOT / "src/Catalog.inc").read_text(encoding="utf8")
        triggers, rest = source.split("struct Take ")
        takes, banks = rest.split("struct Bank ")
        requested = rows("data/Contexts.tsv")
        groups = {k: group for group, k in requested}
        rules = re.findall(r'\{0x(\w{8})u,"([^"]+)",(true|false)\}', triggers)
        self.assertEqual(len(requested), len(groups))
        self.assertEqual([k for k, _, _ in rules], sorted(groups))
        for k, _, road in rules:
            self.assertEqual(road == "true", groups[k] == "road")
        targets = re.findall(r'\{0x(\w{8})u,"[^"]+",(\d+)\}', takes)
        picks = defaultdict(list)
        for v, k, n, pool, key in rows("data/Picks.tsv"):
            self.assertNotIn(k, groups)
            self.assertRegex(key, "^[0-9A-F]{8}$")
            self.assertIn(pool, ("sweet", "thanks", "car"))
            picks[v].append((pool, k, int(n)))
        counts = Counter()
        voices = re.findall(r'\{0x(\w{8})u,\{([^}]+)\},(\d+),(\d+),(\d+)\}', banks)
        self.assertEqual(len(voices), 704)
        self.assertEqual(len(picks), 402)
        position = 0
        for v, mask, start, cars, other in voices:
            bits = sum(int(word[:-3], 16) << (64 * j) for j, word in enumerate(mask.split(",")))
            self.assertLessEqual(bits.bit_length(), len(rules))
            active = [k for j, (k, _, _) in enumerate(rules) if bits >> j & 1]
            self.assertEqual(bool(active), v in picks)
            counts.update(active)
            road = any(groups[k] == "road" for k in active)
            choices = sorted(p for p in picks.get(v, []) if road or p[0] != "car")
            self.assertEqual(int(start), position)
            self.assertEqual(int(cars), sum(p[0] == "car" for p in choices))
            self.assertEqual(int(other) + int(cars), len(choices))
            self.assertEqual(targets[position:position+len(choices)], [(k, str(n)) for _, k, n in choices])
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
