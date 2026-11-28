"""Tests for the collector's price rules: python3 -m unittest collector/test_collect.py"""
import json
import unittest

from collect import snapshot, to_deal, update_history

BRAND = {"id": "limelight", "name": "Limelight", "domain": "www.limelight.pk"}


def product(*variants):
    return {"id": 1, "title": "Lawn Shirt-Printed (Pret)", "handle": "a1905", "product_type": "Pret",
            "tags": [], "body_html": "", "options": [{"name": "Size"}], "created_at": "2025-03-02T10:00:00+05:00",
            "variants": [{"option1": s, "price": str(p), "compare_at_price": str(w) if w else None,
                          "available": True} for s, p, w in variants]}


class TypoOldPrice(unittest.TestCase):
    def test_one_size_with_a_typo_old_price_is_ignored(self):
        # real Limelight listing seen on 28 Nov 2026
        d = to_deal(BRAND, product(("S", 1999, 3699), ("M", 1999, 3699), ("L", 1999, 3699), ("XL", 1999, 377638)))
        self.assertEqual((d["price"], d["was"], d["off"]), (1999, 3699, 46))
        self.assertNotIn("XL", d["sizes"])

    def test_real_size_differences_are_kept(self):
        # stitched vs unstitched at different old prices is a real difference
        d = to_deal(BRAND, product(("Unstitched", 5370, 6950), ("S", 5370, 8950), ("M", 5370, 8950)))
        self.assertEqual(d["was"], 8950)

    def test_only_typo_sizes_means_no_deal(self):
        self.assertIsNone(to_deal(BRAND, product(("S", 1999, 0), ("M", 1999, 0), ("XL", 1999, 377638))))


class Snapshot(unittest.TestCase):
    def test_most_common_price_and_listing_date(self):
        snap = snapshot(product(("S", 1999, 3699), ("M", 1999, 3699), ("XL", 1999, 377638)))
        self.assertEqual(snap, (1999, 3699, "2025-03-02"))

    def test_full_price_item_has_no_old_price(self):
        self.assertEqual(snapshot(product(("S", 3699, 3699)))[:2], (3699, 0))


class History(unittest.TestCase):
    def test_records_only_changes(self):
        lines = update_history([], {"1": (6990, 0, "2026-10-01")}, "2026-10-01T09")
        lines = update_history(lines, {"1": (6990, 0, "2026-10-01")}, "2026-10-01T10")   # same price
        lines = update_history(lines, {"1": (8490, 0, None)}, "2026-10-20T09")           # raised
        lines = update_history(lines, {"1": (5990, 8490, None)}, "2026-11-01T09")        # "29% off"
        h = json.loads(lines[0])
        self.assertEqual(h["listed"], "2026-10-01")
        self.assertEqual(h["p"], [["2026-10-01T09", 6990, 0], ["2026-10-20T09", 8490, 0],
                                  ["2026-11-01T09", 5990, 8490]])

    def test_keeps_products_that_left_the_shop_and_sorts_by_id(self):
        lines = update_history([], {"2": (100, 0, None), "1": (200, 0, None)}, "t1")
        lines = update_history(lines, {"1": (150, 200, None)}, "t2")
        self.assertEqual([json.loads(x)["id"] for x in lines], ["1", "2"])
        self.assertEqual(len(json.loads(lines[1])["p"]), 1)


if __name__ == "__main__":
    unittest.main()
