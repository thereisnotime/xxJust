#!/usr/bin/env python3
"""Minimal Terraform/OpenTofu http state backend for tests: one state, one lock, kept in memory.

    python3 state_server.py PORT

GET/POST/DELETE /state, LOCK/UNLOCK /lock (the backend's default methods), GET /lock shows the
current lock (204 when there is none) so tests can assert on it.
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = {"body": None, "lock": None}


class Handler(BaseHTTPRequestHandler):
    def _body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def _send(self, code, body=b""):
        self.send_response(code)
        self.send_header("Content-Length", str(len(body)))
        if body:
            self.send_header("Content-Type", "application/json")
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/state"):
            if STATE["body"] is None:
                self._send(404)
            else:
                self._send(200, STATE["body"])
        elif self.path.startswith("/lock"):
            if STATE["lock"] is None:
                self._send(204)
            else:
                self._send(200, STATE["lock"])
        else:
            self._send(404)

    def do_POST(self):
        STATE["body"] = self._body()
        self._send(200)

    def do_DELETE(self):
        STATE["body"] = None
        self._send(200)

    def do_LOCK(self):
        body = self._body()
        if STATE["lock"] is not None:
            # 423 with the holder's lock info, which the binary prints (ID, Who, Created, ...)
            self._send(423, STATE["lock"])
            return
        STATE["lock"] = body
        self._send(200)

    def do_UNLOCK(self):
        body = self._body()
        if STATE["lock"] is None:
            self._send(200)
            return
        held = json.loads(STATE["lock"]).get("ID")
        asked = json.loads(body).get("ID") if body else None
        # force-unlock sends no body (or the holder's ID); a normal unlock sends its own lock info
        if asked in (None, held):
            STATE["lock"] = None
            self._send(200)
        else:
            self._send(409, STATE["lock"])

    def log_message(self, fmt, *args):
        sys.stderr.write("state_server: " + (fmt % args) + "\n")


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
