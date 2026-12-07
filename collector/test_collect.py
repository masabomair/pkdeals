"""Tests for the collector's price rules: python3 -m unittest collector/test_collect.py"""
import json
import unittest

from collect import price_check, snapshot, to_deal, update_history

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


class PriceCheck(unittest.TestCase):
    NOW = "2026-12-20T12"

    def test_old_price_raised_before_sale(self):
        pts = [["2026-12-01T00", 3000, 0], ["2026-12-15T00", 2500, 5000]]
        self.assertEqual(price_check(pts, 2500, 5000, self.NOW), ["x", 3000])

    def test_real_discount(self):
        pts = [["2026-12-01T00", 5000, 0], ["2026-12-15T00", 2500, 5000]]
        self.assertEqual(price_check(pts, 2500, 5000, self.NOW), ["r", 5000])

    def test_too_short_at_full_price_to_judge(self):
        pts = [["2026-12-14T00", 3000, 0], ["2026-12-15T00", 2500, 5000]]
        self.assertIsNone(price_check(pts, 2500, 5000, self.NOW))

    def test_price_dropped_during_sale(self):
        pts = [["2026-12-15T00", 3500, 5000], ["2026-12-18T00", 2500, 5000]]
        self.assertEqual(price_check(pts, 2500, 5000, self.NOW), ["d", 3500])

    def test_lowest_after_two_weeks(self):
        pts = [["2026-12-01T00", 2500, 5000]]
        self.assertEqual(price_check(pts, 2500, 5000, self.NOW), ["l", 2500])

    def test_nothing_known_yet(self):
        self.assertIsNone(price_check([["2026-12-20T00", 2500, 5000]], 2500, 5000, self.NOW))
        self.assertIsNone(price_check(None, 2500, 5000, self.NOW))

    def test_raised_wins_over_drop(self):
        pts = [["2026-12-01T00", 3000, 0], ["2026-12-15T00", 2800, 5000], ["2026-12-18T00", 2500, 5000]]
        self.assertEqual(price_check(pts, 2500, 5000, self.NOW), ["x", 3000])


class SizeTotal(unittest.TestCase):
    def test_counts_sold_out_sizes(self):
        p = product(("S", 1999, 3699), ("M", 1999, 3699), ("L", 1999, 3699))
        p["variants"][0]["available"] = False
        p["variants"][1]["available"] = False
        d = to_deal({"id": "lime", "name": "Limelight", "domain": "x.pk"}, p)
        self.assertEqual((d["sizes"], d["size_total"]), (["L"], 3))


class KeepTypes(unittest.TestCase):
    def test_only_listed_product_types_are_kept(self):
        brand = {**BRAND, "keep_types": ["Girls Apparel"]}
        toy = {**product(("S", 1999, 3699)), "product_type": "Toys"}
        dress = {**product(("S", 1999, 3699)), "product_type": "Girls Apparel"}
        self.assertIsNone(to_deal(brand, toy))
        self.assertIsNotNone(to_deal(brand, dress))


class BeautyWords(unittest.TestCase):
    def test_garment_named_beauty_stays_clothing(self):
        from collect import classify
        for t in ["Girls Polyester Casual Frock Beauty - PINK", "Salt & Sun Graphic Tee",
                  "Infant Boys Salt & Pepper T-Shirt (Smiley)"]:
            self.assertNotEqual(classify({"title": t, "product_type": "", "tags": []})[1], "Fragrance & Beauty", t)

    def test_real_beauty_still_beauty(self):
        from collect import classify
        for t in ["Be The One Body Mist- Women", "OUD MASHRIQ Perfume"]:
            self.assertEqual(classify({"title": t, "product_type": "", "tags": []})[1], "Fragrance & Beauty", t)


class KidOf(unittest.TestCase):
    def test_boys_girls_or_both(self):
        from collect import kid_of
        self.assertEqual(kid_of({"title": "Girls Frock Cherry", "tags": []}), "G")
        self.assertEqual(kid_of({"title": "Infant Boys Romper", "tags": []}), "B")
        self.assertEqual(kid_of({"title": "Printed Tee", "product_type": "Boys Apparel", "tags": []}), "B")
        self.assertEqual(kid_of({"title": "Printed Tee", "tags": ["kids", "girls"]}), "G")
        self.assertIsNone(kid_of({"title": "Unisex Hoodie", "tags": ["boys", "girls"]}))
        self.assertIsNone(kid_of({"title": "Thermal Set", "tags": []}))


class KidsBetter(unittest.TestCase):
    def test_tags_vote(self):
        from collect import kid_of
        p = {"title": "Infant Kurta Shalwar", "product_type": "Infant Shalwar Kameez",
             "tags": ["Boys Shalwar Kameez", "boys-eastern", "girls-western&boys-eastern-western"]}
        self.assertEqual(kid_of(p), "B")

    def test_clothes_words(self):
        from collect import kid_of
        self.assertEqual(kid_of({"title": "Kids 2 Piece Suit", "tags": ["Dupatta", "Kids"]}), "G")
        self.assertEqual(kid_of({"title": "Brown Waist Coat KWC-11", "product_type": "Kids", "tags": []}), "B")

    def test_brand_pattern(self):
        from collect import settle_kids
        deals = [{"gender": "Kids", "kid": "G"} for _ in range(30)] + [{"gender": "Kids", "kid": None}]
        settle_kids(deals, {"id": "senorita"})
        self.assertEqual(deals[-1]["kid"], "G")
        only = [{"gender": "Kids", "kid": None}]
        settle_kids(only, {"id": "sheep", "kid_default": "G"})
        self.assertEqual(only[0]["kid"], "G")
        mixed = [{"gender": "Kids", "kid": "G"}] * 15 + [{"gender": "Kids", "kid": "B"}] * 15 + [{"gender": "Kids", "kid": None}]
        settle_kids(mixed, {"id": "x"})
        self.assertIsNone(mixed[-1]["kid"])

    def test_baby_pink_is_a_colour(self):
        from collect import classify
        g, _ = classify({"title": "Baby Pink Unstitched Fabric", "product_type": "Men", "tags": []})
        self.assertEqual(g, "Men")
        g, _ = classify({"title": "Baby Romper", "product_type": "", "tags": []})
        self.assertEqual(g, "Kids")


class KidsPattern(unittest.TestCase):
    def test_few_labels_dont_decide_for_many(self):
        from collect import settle_kids
        deals = [{"gender": "Kids", "kid": "B"} for _ in range(110)] + [{"gender": "Kids", "kid": None} for _ in range(480)]
        settle_kids(deals, {"id": "saya"})
        self.assertIsNone(deals[-1]["kid"])


class KidPages(unittest.TestCase):
    def test_gender_field_on_page(self):
        from collect import KID_FIELD
        self.assertEqual(KID_FIELD.search('<span>Gender:</span> <b>Girls</b>').group(1), "Girls")
        self.assertEqual(KID_FIELD.search('Gender Boys').group(1), "Boys")
        self.assertIsNone(KID_FIELD.search('Fabric: Lawn'))


class TypesAndGenders(unittest.TestCase):
    def kind(self, title, ptype="", tags=(), category="Ready to Wear"):
        from collect import pieces_and_kind
        return pieces_and_kind({"title": title, "product_type": ptype, "tags": list(tags)}, category)[1]

    def test_new_words(self):
        self.assertEqual(self.kind("Men Regular Fit Denim"), "Bottoms")
        self.assertEqual(self.kind("Girls Cotton Jumpsuit"), "Suits & Sets")
        self.assertEqual(self.kind("Baby Fleece Romper"), "Suits & Sets")
        self.assertEqual(self.kind("Girls High Waist Short"), "Bottoms")
        self.assertEqual(self.kind("Kids Sando Plain"), "Shirts & Tops")
        self.assertEqual(self.kind("Embroidered Velvet Formal VF-2017"), "Suits & Sets")
        self.assertEqual(self.kind("PLC-05", tags=["Kurta", "Sale"]), "Shirts & Tops")
        self.assertEqual(self.kind("Denim Jacket"), "Outerwear")
        self.assertEqual(self.kind("Denim Shirt"), "Shirts & Tops")

    def test_not_clothing(self):
        from collect import classify
        for t in ["Cloud Lux Slides - FAMSD6-038", "Pocket Square PS - 309", "Under Eye Gel"]:
            self.assertNotIn(classify({"title": t, "product_type": "", "tags": []})[1],
                             ("Ready to Wear", "Unstitched"), t)

    def test_clothes_decide_grown_up_gender(self):
        from collect import classify
        self.assertEqual(classify({"title": "Navy Blue Embroidered Kurti", "tags": []}, "Men")[0], "Women")
        self.assertEqual(classify({"title": "Printed Dupatta", "tags": []}, "Men")[0], "Women")
        self.assertEqual(classify({"title": "Basic Ban Polo", "tags": []}, "Women")[0], "Men")
        self.assertEqual(classify({"title": "Lawn Shirt", "tags": ["Women", "Sale"]}, "Men")[0], "Women")
        self.assertEqual(classify({"title": "Girls Kurti", "tags": []}, "Men")[0], "Kids")


class NoFalseRemovals(unittest.TestCase):
    def test_kept_as_clothing(self):
        from collect import classify
        for t in ["Tie Dye Cotton Shirt", "Tie-Dye Tee", "Cream Lawn Kurta", "Boot Cut Jeans", "Bootcut Trousers"]:
            self.assertIn(classify({"title": t, "product_type": "", "tags": []})[1],
                          ("Ready to Wear", "Unstitched"), t)


class AppointmentOnly(unittest.TestCase):
    def test_bridal_couture_is_skipped(self):
        p = {**product(("S", 385000, 850000)), "title": "Amaryllis", "product_type": "Bridals"}
        self.assertIsNone(to_deal(BRAND, p))
        q = {**product(("S", 9000, 15000)), "title": "Festive Formal", "product_type": "Formals"}
        self.assertIsNotNone(to_deal(BRAND, q))


class QaFindings(unittest.TestCase):
    """Items found in testing that aren't clothes (BUG-01, BUG-06)."""

    def cat(self, t, ptype=""):
        from collect import classify
        return classify({"title": t, "product_type": ptype, "tags": []}, "Kids")[1]

    def test_baby_extras_and_mats_are_dropped(self):
        from collect import DROP
        for t in ["Boys Islamic Prayer Mat -Blue", "Kids Prayer Mat", "Baby Wrapping Sheet",
                  "Infant Wrapping Sheet | 0M+", "Baby Mittens 0-3M", "Bibs Baby Deer - Powd.Blue",
                  "Baby Cotton Bib/Apron | 3M+", "Caps FAIRY HERE-Orch.Bloom", "Girl Booties (MTG-102)",
                  "Flower Scrunchie", "Custom Size"]:
            self.assertIn(self.cat(t), DROP, t)

    def test_clothes_that_mention_them_stay(self):
        from collect import DROP
        for t in ["Baby Soft Romper With Bib Crabs Orange - Sunshine", "EMBROIDERED BIB FROCK",
                  "Infant Boys Cotton Jersey Jungle Friends (T-Shirt+Pajama+Bib)- Off White/Grey",
                  "Baby Monkey Hooded Plush Romper With Booties Cream & Mustard - Sunshine",
                  "Cap Sleeve Lawn Shirt", "Blanket Stitch Sweater"]:
            self.assertNotIn(self.cat(t), DROP, t)

    def test_grown_up_item_priced_like_an_add_on_is_dropped(self):
        cheap = {**product(("S", 55, 110)), "title": "Bareeha", "product_type": ""}
        self.assertIsNone(to_deal(BRAND, cheap))
        kids = {**product(("2-3Y", 208, 695)), "title": "Infant Girls Basic Tights", "product_type": ""}
        self.assertIsNotNone(to_deal({**BRAND, "gender": "Kids"}, kids))


class Gallery(unittest.TestCase):
    def test_keeps_at_most_two_more_photos(self):
        p = product(("S", 1999, 3699))
        p["images"] = [{"src": f"https://cdn.shopify.com/a{i}.jpg?v=1"} for i in range(6)]
        d = to_deal(BRAND, p)
        self.assertEqual(d["more"], ["https://cdn.shopify.com/a1.jpg?v=1&width=900", "https://cdn.shopify.com/a2.jpg?v=1&width=900"])

    def test_one_photo_means_no_gallery(self):
        p = product(("S", 1999, 3699))
        p["images"] = [{"src": "https://cdn.shopify.com/a0.jpg"}]
        self.assertNotIn("more", to_deal(BRAND, p))
