"""Respect each shop's robots.txt: the file where a site says what automated
tools may read. The collector checks it before reading a brand and skips any
brand whose rules disallow the address it would read.

Follows RFC 9309 (the robots.txt standard): the group for our user agent if
there is one, else the "*" group; "*" and "$" wildcards; the longest matching
rule wins, and Allow wins a tie.
"""
import re
import urllib.error
import urllib.request

AGENT = "pkdealsbot"   # our token, as in the collector's User-Agent


def parse(text, agent=AGENT):
    """The rules that apply to us: [(allow, pattern), ...]."""
    groups, cur, in_rules = [], None, False
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if ":" not in line:
            continue
        key, val = (x.strip() for x in line.split(":", 1))
        key = key.lower()
        if key == "user-agent":
            if cur is None or in_rules:   # a new group starts
                cur = {"agents": [], "rules": []}
                groups.append(cur)
                in_rules = False
            cur["agents"].append(val.lower())
        elif key in ("allow", "disallow") and cur is not None:
            in_rules = True
            if val:   # an empty Disallow allows everything
                cur["rules"].append((key == "allow", val))
    mine = [g for g in groups if any(a != "*" and a in agent for a in g["agents"])]
    star = [g for g in groups if "*" in g["agents"]]
    return [r for g in (mine or star) for r in g["rules"]]


def _regex(pattern):
    end = pattern.endswith("$")
    body = re.escape(pattern[:-1] if end else pattern).replace(r"\*", ".*")
    return re.compile(body + ("$" if end else ""))


def allowed(rules, path):
    """May we read this path (with its query string)?"""
    best = (-1, True)   # (length of the matching rule, allow?)
    for allow, pattern in rules:
        if _regex(pattern).match(path):
            n = len(pattern)
            if n > best[0] or (n == best[0] and allow):
                best = (n, allow)
    return best[1]


_cache = {}


def rules_for(domain, ua):
    """The domain's rules for us; none (everything allowed) when it has no
    robots.txt. If it can't be fetched at all, nothing is assumed blocked,
    but the error is reported so it shows in the logs."""
    if domain not in _cache:
        req = urllib.request.Request(f"https://{domain}/robots.txt", headers={"User-Agent": ua})
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                _cache[domain] = parse(r.read().decode("utf-8", "ignore"))
        except urllib.error.HTTPError as e:
            _cache[domain] = []
            if e.code >= 500:
                print(f"  ? {domain}: robots.txt answered {e.code}")
        except Exception as e:  # noqa: BLE001
            _cache[domain] = []
            print(f"  ? {domain}: robots.txt not read ({e})")
    return _cache[domain]
