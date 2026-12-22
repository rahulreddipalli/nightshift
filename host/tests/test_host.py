import base64
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer
import json
from pathlib import Path
import tempfile
import threading
import unittest
from nightshift.library import load_games
from nightshift.state import SessionState
from nightshift.server import Controller, handler

class LibraryTests(unittest.TestCase):
    def test_allowlisted_covers_and_no_private_commands(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            covers = root / "art"
            covers.mkdir()
            good = b"\x89PNG\r\n\x1a\nmock"
            (covers / "good.png").write_bytes(good)
            (root / "private.png").write_bytes(good)
            config = root / "apps.json"
            config.write_text(json.dumps({"apps": [
                {"name": "Desktop"},
                {"name": "B", "uuid": "bdf1637f-1e7c-4ed1-883c-d3b4ac28562d", "image-path": "good.png", "cmd": "secret"},
                {"name": "A", "image-path": "../private.png"},
                {"name": "C", "image-path": str(root / "private.png")}
            ]}))
            out = load_games(config, [covers], ["Desktop"])
            self.assertEqual([g["name"] for g in out], ["A", "B", "C"])
            self.assertIsNone(out[0]["cover"])
            self.assertEqual(out[1]["cover"], base64.b64encode(good).decode())
            self.assertIsNone(out[2]["cover"])
            self.assertNotIn("secret", str(out))

    def test_bad_config_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "apps.json"
            f.write_text("{}")
            with self.assertRaises(ValueError):
                load_games(f, [], [])

class StateTests(unittest.TestCase):
    def test_disconnect_then_sleep(self):
        s = SessionState(grace=300)
        s.event("connect", "phone", 0, 10)
        s.event("disconnect", "phone", 10, 20)
        self.assertIsNone(s.tick(309, 20))
        self.assertEqual(s.tick(310, 20), "sleep")
        self.assertIsNone(s.tick(311, 20))

    def test_reconnect_cancels_sleep(self):
        s = SessionState()
        s.event("connect", "phone", 0, 10)
        s.event("disconnect", "phone", 1, 10)
        s.event("connect", "phone", 200, 10)
        self.assertIsNone(s.tick(400, 10))

    def test_multiple_clients(self):
        s = SessionState()
        s.event("connect", "phone", 0, 1)
        s.event("connect", "desktop", 0, 1)
        s.event("disconnect", "phone", 0, 1)
        self.assertIsNone(s.deadline)
        s.event("disconnect", "desktop", 10, 1)
        self.assertEqual(s.deadline, 310)

    def test_local_input_cancels(self):
        s = SessionState()
        s.event("connect", "phone", 0, 1)
        s.event("disconnect", "phone", 1, 2)
        self.assertEqual(s.tick(10, 3), "local")
        self.assertIsNone(s.tick(1000, 3))

    def test_unknown_disconnect_does_nothing(self):
        s = SessionState()
        s.event("disconnect", "phone", 0, 0)
        self.assertIsNone(s.deadline)

    def test_local_override(self):
        s = SessionState()
        s.event("connect", "phone", 0, 1)
        s.event("disconnect", "phone", 1, 2)
        s.event("local", "", 2, 2)
        self.assertIsNone(s.tick(1000, 2))

    def test_unknown_input_is_fail_safe(self):
        s = SessionState()
        s.event("connect", "phone", 0, 1)
        s.event("disconnect", "phone", 1, None)
        self.assertEqual(s.tick(9, None), "local")

class ApiTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        root = Path(self.temp.name)
        apps = root / "apps.json"
        apps.write_text(json.dumps({"apps": [{"name": "Test game", "cmd": "private"}]}))
        self.config = {"token": "private_token", "hook_token": "private_hook",
                       "apps_path": str(apps), "artwork_roots": [], "hidden_apps": [],
                       "host_name": "PC", "host_address": "pc.local", "auto_sleep": False}
        self.controller = Controller(self.config)
        self.servers = []
    def tearDown(self):
        for s in self.servers:
            s.shutdown()
            s.server_close()
        self.temp.cleanup()
    def serve(self, hooks=False):
        s = ThreadingHTTPServer(("127.0.0.1", 0), handler(self.config, self.controller, hooks))
        self.servers.append(s)
        threading.Thread(target=s.serve_forever, daemon=True).start()
        return s.server_address[1]
    def request(self, port, path, token=None, method="GET", data=None):
        c = HTTPConnection("127.0.0.1", port, timeout=3)
        headers = {} if token is None else {"Authorization": "Bearer "+token}
        try:
            c.request(method, path, body=json.dumps(data) if data is not None else None, headers=headers)
            r = c.getresponse()
            return r.status, json.loads(r.read())
        finally:
            c.close()
    def test_public_auth_and_library(self):
        port = self.serve()
        self.assertEqual(self.request(port, "/v1/library")[0], 401)
        self.assertEqual(self.request(port, "/v1/library", "private_hook")[0], 401)
        code, body = self.request(port, "/v1/library", "private_token")
        self.assertEqual(code, 200)
        self.assertEqual(body["games"][0]["name"], "Test game")
        self.assertNotIn("cmd", body["games"][0])
        self.assertEqual(self.request(port, "/event", "private_token", "POST", {"event":"connect"})[0], 404)
    def test_hooks_separate_from_public(self):
        port = self.serve(True)
        self.assertEqual(self.request(port, "/event", "private_token", "POST", {"event":"connect","client":"phone"})[0], 401)
        code, state = self.request(port, "/event", "private_hook", "POST", {"event":"connect","client":"phone"})
        self.assertEqual(code, 200)
        self.assertEqual(state["active_streams"], 1)
        self.assertEqual(self.request(port, "/event", "private_hook", "POST", {"event":"disconnect","client":"phone"})[0], 200)
        self.assertTrue(self.controller.status()["sleep_pending"])

if __name__ == "__main__":
    unittest.main()
