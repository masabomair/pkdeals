# Sale Mela website

A fast, plain-HTML website built from the collector's deals data. Every page is
real HTML (opens quickly on phones, readable by Google); `assets/site.js` adds
filters, sorting, endless scrolling, quick view, saved items and search on top.
No frameworks.

## Build and preview

```bash
python3 web/build.py DATA_DIR web/dist          # DATA_DIR: all.json, brands.json, logos/
python3 -m http.server 8765 --directory web/dist   # then open http://localhost:8765
```

Options: `--base /path/` when the site isn't at the root of its domain, and
`--site https://your-domain` so the sitemap has full addresses.

## What it makes

- `index.html`: home (live count, search, Women/Men/Boys/Girls, brands on sale, deal rails)
- `sale/<collection>/`: women, men, boys, girls, lawn, unstitched, kurta, formal,
  under-2000, 70-off, last-chance, new-today
- `brand/<id>/`: one page per brand (a "no sale right now" page when it has none)
- `brands/`, `search/`, `404.html`, `sitemap.xml`, `robots.txt`
- `d/<page>/<n>.json`: each page's deals in chunks of 800, loaded in the background

Pages show the first 48 deals in the HTML; the rest load as the visitor scrolls
or filters. Saved items stay in the visitor's browser.
