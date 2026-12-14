"""Loopback-only Rozbook item hints. No audio, persisted text or transaction writes."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import re
import threading
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

AUTH = "https://ohrnkvzemgfrxcuknamh.supabase.co/auth/v1/user"
MODEL = "http://127.0.0.1:11434/api/chat"
slot = threading.Lock()
last_request = {}


def user_id(token):
    req = Request(AUTH, headers={"apikey": os.environ["PUBLISHABLE_KEY"],
                                 "Authorization": token})
    with urlopen(req, timeout=6) as resp:
        user = json.load(resp)
    if user.get("is_anonymous") or user.get("role") != "authenticated":
        return None
    return user.get("id")


def items(text):
    payload = dict(model="qwen3:1.7b", stream=False, think=False,
                   options=dict(temperature=0, num_ctx=2048, num_predict=100),
                   format={"type":"object","properties":{"items":{"type":"array",
                           "items":{"type":"string"}}},"required":["items"]},
                   messages=[{"role":"system","content":
                              "Extract only purchased item names from Urdu, Roman Urdu or English. "
                              "Copy exact words from the original. No numbers. Return JSON with items array."},
                             {"role":"user","content":text}])
    req = Request(MODEL, data=json.dumps(payload).encode(),
                  headers={"Content-Type":"application/json"})
    with urlopen(req, timeout=38) as resp:
        names = json.loads(json.load(resp)["message"]["content"])["items"]
    if not isinstance(names, list):
        return []
    result = []
    for s in names:
        if isinstance(s, str):
            name = re.sub(r"\d+(?:[.,]\d+)*", "", s).strip()
            if 0 < len(name) <= 60 and name.casefold() in text.casefold() and name.isprintable():
                result.append(name)
    return result[:8]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, status, value=None):
        data = json.dumps(value or []).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json")
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        self.connection.settimeout(8)
        speech = self.path in ("/speech/ur", "/speech/en")
        if not speech and self.path != "/items":
            return self.reply(404)
        token = self.headers.get("Authorization", "")
        if not re.fullmatch(r"Bearer [A-Za-z0-9._-]{20,6000}", token):
            return self.reply(401)
        try:
            size = int(self.headers.get("Content-Length","0"))
            if not 0 < size <= (384000 if speech else 2400):
                return self.reply(413)
            raw = self.rfile.read(size)
            if len(raw) != size or (speech and (size < 8000 or size % 2)):
                return self.reply(400)
            text = "" if speech else raw.decode().strip()
            if not speech and not 0 < len(text) <= 600:
                return self.reply(400)
        except ValueError:
            return self.reply(400)
        try:
            uid = user_id(token)
        except HTTPError as e:
            return self.reply(401 if e.code in (400,401,403) else 503)
        except (OSError, ValueError):
            return self.reply(503)
        if not uid:
            return self.reply(401)
        if not slot.acquire(blocking=False):
            return self.reply(429)
        try:
            now = time.monotonic()
            if now - last_request.get(uid, -60) < 3:
                return self.reply(429)
            last_request[uid] = now
            if speech:
                with urlopen("http://127.0.0.1:18767"+self.path, data=raw, timeout=42) as response:
                    return self.reply(200, json.load(response))
            return self.reply(200, items(text))
        except (OSError, ValueError, KeyError, TypeError):
            return self.reply(503)
        finally:
            slot.release()


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", 18766), Handler).serve_forever()
