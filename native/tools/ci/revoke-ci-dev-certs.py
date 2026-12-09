import json, sys, time, urllib.request
import jwt

key_id, issuer, key_path = sys.argv[1:4]
token = jwt.encode({"iss": issuer, "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                   open(key_path).read(), algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})

def call(method, url):
    req = urllib.request.Request(url, method=method, headers={"Authorization": "Bearer " + token})
    with urllib.request.urlopen(req) as r:
        body = r.read()
        return json.loads(body) if body else None

base = "https://api.appstoreconnect.apple.com/v1/certificates"
certs = call("GET", base + "?limit=200")["data"]
made_by_ci = [c for c in certs
              if c["attributes"].get("certificateType") in ("DEVELOPMENT", "IOS_DEVELOPMENT")
              and "Created via API" in (c["attributes"].get("name") or "")]
for c in made_by_ci:
    call("DELETE", base + "/" + c["id"])
    print("revoked", c["attributes"].get("name"), c["attributes"].get("expirationDate"))
print("development certificates made by CI revoked:", len(made_by_ci), "of", len(certs), "certificates")
