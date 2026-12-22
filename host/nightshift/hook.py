"""Invoke from Apollo's client connect/disconnect commands or a local shortcut."""
import argparse
import json
from pathlib import Path
from urllib.request import Request, urlopen

def main():
    p = argparse.ArgumentParser()
    p.add_argument("event", choices=["connect", "disconnect", "local"])
    p.add_argument("client", nargs="?", default="")
    p.add_argument("--config", required=True)
    a = p.parse_args()
    c = json.loads(Path(a.config).read_text(encoding="utf-8"))
    r = Request("http://127.0.0.1:8766/event",
        data=json.dumps({"event": a.event, "client": a.client}).encode(),
        headers={"Authorization": "Bearer " + c["hook_token"], "Content-Type": "application/json"})
    with urlopen(r, timeout=40) as response:
        print(response.read().decode())

if __name__ == "__main__":
    main()
