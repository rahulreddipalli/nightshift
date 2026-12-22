"""Authenticated TLS read-only library API plus separate loopback lifecycle hooks."""
import argparse
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import logging
from pathlib import Path
import ssl
import subprocess
import threading
import time
from .library import load_games
from .state import SessionState
from . import windows

LOG = logging.getLogger("nightshift")
class Controller:
    def __init__(self, config):
        self.config = config
        self.state = SessionState(max(60, float(config.get("grace_seconds", 300))))
        self.lock = threading.RLock()

    def run_commands(self, key):
        # Only administrator-local config can supply argv. No shell or request data.
        for argv in self.config.get(key, []):
            if not isinstance(argv, list) or not argv or not all(isinstance(x, str) for x in argv):
                raise ValueError("Commands must be nonempty argument arrays")
            subprocess.run(argv, shell=False, timeout=30, check=True)

    def event(self, event, client):
        with self.lock:
            prior = self.state.mode
            self.state.event(event, client, time.monotonic(), windows.input_marker())
            if self.state.mode != prior:
                try:
                    self.run_commands("remote_commands" if self.state.mode == "remote" else "local_commands")
                except Exception:
                    self.state.event("local", "", time.monotonic(), None)
                    LOG.exception("Mode transition failed; sleep disarmed")
                    raise

    def status(self):
        with self.lock:
            return {"mode": self.state.mode, "active_streams": len(self.state.active),
                    "sleep_pending": self.state.deadline is not None,
                    "auto_sleep": bool(self.config.get("auto_sleep"))}

    def tick(self):
        with self.lock:
            action = self.state.tick(time.monotonic(), windows.input_marker())
            if action == "local":
                self.run_commands("local_commands")
            elif action == "sleep" and self.config.get("auto_sleep"):
                try:
                    self.run_commands("before_sleep_commands")
                    # Recheck input after executing commands.
                    if windows.input_marker() != self.state.input_marker:
                        self.state.event("local", "", time.monotonic(), None)
                        self.run_commands("local_commands")
                        return
                    windows.sleep()
                except Exception:
                    self.state.event("local", "", time.monotonic(), None)
                    LOG.exception("Sleep failed; returning to local mode")

def handler(config, controller, hooks=False):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):
            LOG.debug(fmt, *args)
        def send_json(self, code, value):
            body = json.dumps(value, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

        def authorized(self):
            key = "hook_token" if hooks else "token"
            expected = "Bearer " + config[key]
            return hmac.compare_digest(self.headers.get("Authorization", "").encode(), expected.encode())

        def do_GET(self):
            if not self.authorized():
                self.send_json(401, {"error": "unauthorized"})
                return
            if hooks:
                self.send_json(404, {"error": "not found"})
                return
            if self.path == "/v1/status":
                self.send_json(200, {"version": 1, **controller.status()})
            elif self.path == "/v1/library":
                try:
                    games = load_games(Path(config["apps_path"]),
                        [Path(p) for p in config["artwork_roots"]], config["hidden_apps"])
                    self.send_json(200, {"version": 1, "host_name": config["host_name"],
                        "host_uuid": config.get("host_uuid", ""), "host_address": config["host_address"],
                        "games": games})
                except (OSError, ValueError):
                    LOG.exception("Cannot read Apollo app list")
                    self.send_json(503, {"error": "Apollo library unavailable"})
            else:
                self.send_json(404, {"error": "not found"})

        def do_POST(self):
            if not self.authorized():
                self.send_json(401, {"error": "unauthorized"})
                return
            if not hooks or self.path != "/event":
                self.send_json(404, {"error": "not found"})
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
                if not 0 < length <= 1024:
                    raise ValueError("Invalid length")
                data = json.loads(self.rfile.read(length))
                event, client = data["event"], data.get("client", "")
                if event not in {"connect", "disconnect", "local"}:
                    raise ValueError("Invalid event")
                if not isinstance(client, str) or len(client) > 100 or (event != "local" and not client):
                    raise ValueError("Invalid client")
                controller.event(event, client)
                self.send_json(200, controller.status())
            except (ValueError, KeyError, TypeError):
                self.send_json(400, {"error": "invalid event"})
            except Exception:
                LOG.exception("Hook error")
                self.send_json(500, {"error": "hook failed"})
    return Handler

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", default="config.json")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO)
    config = json.loads(Path(args.config).read_text(encoding="utf-8"))
    for key in ("token", "hook_token"):
        if len(config[key]) < 32:
            raise ValueError("Use the setup tool to generate a strong token")
    controller = Controller(config)
    public = ThreadingHTTPServer((config["bind"], config["port"]), handler(config, controller))
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.minimum_version = ssl.TLSVersion.TLSv1_2
    tls.load_cert_chain(config["cert"], config["key"])
    public.socket = tls.wrap_socket(public.socket, server_side=True)
    hooks = ThreadingHTTPServer(("127.0.0.1", 8766), handler(config, controller, True))
    def monitor():
        while True:
            try:
                controller.tick()
            except Exception:
                LOG.exception("Controller tick failed")
            time.sleep(1)
    threading.Thread(target=hooks.serve_forever, daemon=True).start()
    threading.Thread(target=monitor, daemon=True).start()
    LOG.info("Nightshift ready; auto sleep: %s", config["auto_sleep"])
    try:
        public.serve_forever()
    finally:
        public.server_close()
        hooks.shutdown()
        hooks.server_close()

if __name__ == "__main__":
    main()
