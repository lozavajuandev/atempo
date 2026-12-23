"""Development relay for encrypted Atempo snapshots. Bind only to loopback."""
import argparse
import hashlib
import json
import os
import re
import sqlite3
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MAX_BYTES = 512 * 1024
MAX_DEVICES = 12


class Relay(BaseHTTPRequestHandler):
    # Avoid recording request paths, identifiers, headers or bodies.
    def log_message(self, *args):
        pass

    def setup(self):
        super().setup()
        self.connection.settimeout(10)

    def respond(self, status, value=None):
        data = json.dumps(value).encode() if value is not None else b""
        self.send_response(status)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def handle_request(self):
        auth = self.headers.get("Authorization", "")
        if not re.fullmatch(r"Bearer [a-f0-9]{64}", auth):
            return self.respond(401)
        account = hashlib.sha256(auth[7:].encode()).digest()
        if self.headers.get("Origin") or self.headers.get("Transfer-Encoding"):
            return self.respond(403)
        body = None
        if self.command == "PUT":
            size = self.headers.get("Content-Length", "")
            if not re.fullmatch(r"[0-9]{1,7}", size) or not 40 <= int(size) <= MAX_BYTES:
                return self.respond(413)
            body = self.rfile.read(int(size))
            if len(body) != int(size) or not re.fullmatch(rb"[a-zA-Z0-9+/]+={0,2}", body):
                return self.respond(400)
        try:
            with closing(sqlite3.connect(self.server.database)) as db, db:
                db.execute("PRAGMA foreign_keys=ON")
                db.execute("BEGIN IMMEDIATE" if self.command != "GET" else "BEGIN")
                status, result = self.route(db, account, body)
            self.respond(status, result)
        except sqlite3.Error:
            self.respond(503)

    def route(self, db, account, body):
        if self.command == "POST" and self.path == "/v1/account":
            created = db.execute("INSERT OR IGNORE INTO accounts VALUES (?)", (account,)).rowcount
            return (201 if created else 409), None
        if not db.execute("SELECT 1 FROM accounts WHERE id=?", (account,)).fetchone():
            return 401, None
        if self.path == "/v1/account":
            if self.command == "GET":
                return 200, None
            if self.command == "DELETE":
                db.execute("DELETE FROM accounts WHERE id=?", (account,))
                return 204, None
        if self.command == "GET" and self.path == "/v1/devices":
            rows = db.execute("SELECT device, payload FROM devices WHERE account=?", (account,))
            return 200, dict(rows)
        match = re.fullmatch(r"/v1/devices/([a-f0-9]{64})", self.path)
        if not match:
            return 404, None
        device = match[1]
        if self.command == "DELETE":
            db.execute("DELETE FROM devices WHERE account=? AND device=?", (account, device))
            return 204, None
        if self.command == "PUT":
            count = db.execute("SELECT COUNT(*) FROM devices WHERE account=? AND device<>?",
                               (account, device)).fetchone()[0]
            if count >= MAX_DEVICES:
                return 409, None
            db.execute("""INSERT INTO devices VALUES (?,?,?)
                          ON CONFLICT(account,device) DO UPDATE SET payload=excluded.payload""",
                       (account, device, body.decode("ascii")))
            # The answer saves the client a second request.
            rows = db.execute("SELECT device, payload FROM devices WHERE account=?", (account,))
            return 200, dict(rows)
        return 405, None

    do_GET = do_POST = do_PUT = do_DELETE = handle_request


def serve(database, port):
    with closing(sqlite3.connect(database)) as db:
        db.executescript("""
            CREATE TABLE IF NOT EXISTS accounts(id BLOB PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS devices(
                account BLOB REFERENCES accounts(id) ON DELETE CASCADE,
                device TEXT, payload TEXT NOT NULL, PRIMARY KEY(account, device)
            );
        """)
    # Every device of an account can arrive at once. By default only five can wait and macOS refuses the rest.
    ThreadingHTTPServer.request_queue_size = 32
    server = ThreadingHTTPServer(("127.0.0.1", port), Relay)
    server.database = database
    print(server.server_port, flush=True)
    server.serve_forever()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--database", default="atempo-sync.sqlite")
    parser.add_argument("--port", type=int, default=8743)
    options = parser.parse_args()
    os.umask(0o077)
    serve(options.database, options.port)
