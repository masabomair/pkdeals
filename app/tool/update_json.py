"""update.json for a release: python3 update_json.py <apk> <code> <version> <url>"""
import hashlib
import json
import sys

apk, code, version, url = sys.argv[1:]
data = open(apk, "rb").read()
print(json.dumps({"code": int(code), "version": version, "url": url,
                  "sha256": hashlib.sha256(data).hexdigest(), "size": len(data)}))
