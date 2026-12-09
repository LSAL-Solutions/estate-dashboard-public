"""Put the estate console on HTTPS: estate.quantlay.world → the console Service in quantlay-ops,
through the site's existing (token-managed) Cloudflare tunnel, behind Cloudflare Access.

  python deploy/cloudflare_console.py [--dry-run] [--allow-email you@example.com ...]

Without --allow-email the policy allows exactly the first address on the lab's "Owner and invited
readers" policy (the owner). Every existing ingress rule is kept; the console rule is inserted before
the catch-all (or replaced when present). Access is created before the route, so the hostname is
never public. Reads ~/.env/cloudflare.env; prints hostnames and counts, never addresses or the token.
"""
from __future__ import annotations

import argparse
import json
import urllib.error
import urllib.request
from pathlib import Path

HOST = "estate.quantlay.world"
SERVICE = "http://estate-console.quantlay-ops.svc.cluster.local:8080"
ZONE = "quantlay.world"
LAB = "lab.quantlay.world"


def env(path: Path) -> dict[str, str]:
    out = {}
    for line in path.read_text().splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-email", action="append", default=[])
    parser.add_argument("--tunnel")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    home = Path.home() / ".env"
    path = next((p for p in (home / "cloudflare.env", home / "cloudlfare.env") if p.exists()), home / "cloudflare.env")
    cfg = env(path)
    token = cfg.get("CLOUDFLARE_API_TOKEN") or cfg["API_TOKEN"]
    account = cfg.get("CLOUDFLARE_ACCOUNT_ID", "")

    def call(method: str, path: str, body: dict | None = None):
        req = urllib.request.Request("https://api.cloudflare.com/client/v4" + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None,
                                     headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:  # noqa: S310
                data = json.loads(r.read())
        except urllib.error.HTTPError as exc:
            raise SystemExit(f"{method} {path}: {exc.code} {exc.read().decode()[:300]}") from None
        if not data.get("success"):
            raise SystemExit(f"{method} {path}: {data.get('errors')}")
        return data["result"]

    if not account:
        zones = call("GET", f"/zones?name={ZONE}")
        if not zones:
            raise SystemExit(f"the token cannot read the {ZONE} zone")
        account = zones[0]["account"]["id"]
    tunnels = [t for t in call("GET", f"/accounts/{account}/cfd_tunnel?is_deleted=false") if t.get("status") != "deleted"]
    if args.tunnel:
        tunnels = [t for t in tunnels if t["id"] == args.tunnel]
    if len(tunnels) != 1:
        raise SystemExit(f"pick a tunnel with --tunnel: {[(t['id'], t['name'], t.get('status')) for t in tunnels]}")
    tunnel = tunnels[0]
    current = call("GET", f"/accounts/{account}/cfd_tunnel/{tunnel['id']}/configurations")
    config = (current or {}).get("config") or {}
    ingress = list(config.get("ingress") or [])
    kept = [r for r in ingress if r.get("hostname") != HOST]
    catch_all = [r for r in kept if not r.get("hostname")]
    named = [r for r in kept if r.get("hostname")]
    new_ingress = named + [{"hostname": HOST, "service": SERVICE, "originRequest": {}}] + (catch_all or [{"service": "http_status:404"}])
    zone = call("GET", f"/zones?name={ZONE}")[0]
    records = call("GET", f"/zones/{zone['id']}/dns_records?name={HOST}")
    all_apps = call("GET", f"/accounts/{account}/access/apps")
    apps = [a for a in all_apps if a.get("domain") == HOST]
    emails = [e.strip().lower() for e in args.allow_email]
    if not emails:
        lab = [a for a in all_apps if a.get("domain") == LAB]
        if not lab:
            raise SystemExit("no lab Access app to take the owner's address from; pass --allow-email")
        policies = call("GET", f"/accounts/{account}/access/apps/{lab[0]['id']}/policies")
        on_file = [i["email"]["email"].lower() for p in policies[:1] for i in p.get("include") or [] if "email" in i]
        if not on_file:
            raise SystemExit("the lab policy has no email includes; pass --allow-email")
        emails = on_file[:1]
    print(json.dumps({"tunnel": tunnel["name"], "before": [r.get("hostname") or "*" for r in ingress],
                      "after": [r.get("hostname") or "*" for r in new_ingress], "dns": "exists" if records else "create",
                      "access": "exists" if apps else "create", "allowed": len(emails), "origin": SERVICE}))
    if args.dry_run:
        return
    policy = {"name": "Owner only", "decision": "allow", "include": [{"email": {"email": e}} for e in emails]}
    if apps:
        app_id = apps[0]["id"]
    else:
        app_id = call("POST", f"/accounts/{account}/access/apps", {"name": "Quantlay estate console", "domain": HOST, "type": "self_hosted",
                                                                  "session_duration": "24h", "app_launcher_visible": False})["id"]
    policies = call("GET", f"/accounts/{account}/access/apps/{app_id}/policies")
    if policies:
        call("PUT", f"/accounts/{account}/access/apps/{app_id}/policies/{policies[0]['id']}", policy)
    else:
        call("POST", f"/accounts/{account}/access/apps/{app_id}/policies", policy)
    call("PUT", f"/accounts/{account}/cfd_tunnel/{tunnel['id']}/configurations", {"config": {**config, "ingress": new_ingress}})
    target = f"{tunnel['id']}.cfargotunnel.com"
    if records:
        call("PATCH", f"/zones/{zone['id']}/dns_records/{records[0]['id']}", {"type": "CNAME", "content": target, "proxied": True})
    else:
        call("POST", f"/zones/{zone['id']}/dns_records", {"type": "CNAME", "name": HOST, "content": target, "proxied": True})
    print(json.dumps({"done": True, "host": HOST, "access": "Owner only", "allowed": len(emails)}))


if __name__ == "__main__":
    main()
