"""Tests for robots.txt rules: python3 -m unittest collector/test_robots.py"""
import unittest

from robots import allowed, parse

SAPPHIRE = """
User-agent: Googlebot
User-agent: *
Disallow: /*?*cgid=
Disallow: /on/demandware.store/
Disallow: /*pmin*
"""

SHOPIFY = """
User-agent: *
Disallow: /admin
Disallow: /cart
Disallow: /collections/*sort_by*
Disallow: /*/collections/*sort_by*
Disallow: /checkout
Disallow: /search
Allow: /search/$

User-agent: AhrefsBot
Disallow: /
"""


class Robots(unittest.TestCase):
    def test_sapphire_grid_is_disallowed(self):
        r = parse(SAPPHIRE)
        self.assertFalse(allowed(r, "/on/demandware.store/Sites-Sapphire-Site/default/Search-UpdateGrid?cgid=sale"))
        self.assertTrue(allowed(r, "/sale"))

    def test_shopify_feed_is_allowed(self):
        r = parse(SHOPIFY)
        self.assertTrue(allowed(r, "/products.json?limit=250&page=1"))
        self.assertTrue(allowed(r, "/collections/apparel/products.json?limit=250&page=1"))
        self.assertTrue(allowed(r, "/products/lawn-shirt.js"))
        self.assertFalse(allowed(r, "/collections/all?sort_by=price"))

    def test_longest_rule_wins_and_allow_wins_ties(self):
        r = parse("User-agent: *\nDisallow: /search\nAllow: /search/$\n")
        self.assertFalse(allowed(r, "/search?q=x"))
        self.assertTrue(allowed(r, "/search/"))

    def test_our_own_group_beats_star(self):
        r = parse("User-agent: *\nDisallow: /\n\nUser-agent: PKDealsBot\nAllow: /\n")
        self.assertTrue(allowed(r, "/products.json"))

    def test_other_bots_groups_do_not_apply(self):
        r = parse(SHOPIFY)
        self.assertTrue(allowed(r, "/products.json"))   # AhrefsBot's "Disallow: /" isn't ours

    def test_disallow_everything(self):
        self.assertFalse(allowed(parse("User-agent: *\nDisallow: /\n"), "/products.json?page=1"))

    def test_no_rules_allows(self):
        self.assertTrue(allowed(parse(""), "/anything"))


if __name__ == "__main__":
    unittest.main()
