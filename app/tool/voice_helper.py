"""Run on the paired Windows PC while testing the Rozbook Voice APK."""
import json
import os
import re
from pathlib import Path
from http.server import BaseHTTPRequestHandler, HTTPServer
import subprocess
import sys

PORT = 18765
ADB = Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk/platform-tools/adb.exe"
SSH = ["ssh.exe", "-i", str(Path.home()/".ssh/duebook_vps_ed25519"),
       "-o", "BatchMode=yes", "-o", "IdentitiesOnly=yes",
       "-o", "ConnectTimeout=6", "-o", "StrictHostKeyChecking=yes",
       "root@2.24.11.90",
       "curl -fsS --max-time 36 -H 'Content-Type: application/json' --data-binary @- http://127.0.0.1:11434/api/chat"]


def hints(text):
    payload = dict(model="qwen3:1.7b", stream=False, think=False,
                   options=dict(temperature=0, num_ctx=2048, num_predict=100),
                   format={"type":"object","properties":{"items":{"type":"array",
                           "items":{"type":"string"}}},"required":["items"]},
                   messages=[{"role":"system","content":
                              "Extract only purchased item names from Urdu, Roman Urdu or English. "
                              "Copy exact words from the original. No numbers. Return JSON with items array."},
                             {"role":"user","content":text}])
    response = subprocess.run(SSH, input=json.dumps(payload).encode(),
                              stdout=subprocess.PIPE, timeout=43, check=True)
    content = json.loads(response.stdout)["message"]["content"]
    items = json.loads(content)["items"]
    cleaned = [re.sub(r"\d+(?:[.,]\d+)*", "", s).strip() for s in items if isinstance(s,str)]
    return [s for s in cleaned if 0 < len(s) <= 60
            and s.casefold() in text.casefold() and not any(c.isdigit() for c in s)][:8]


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if (self.path != "/items" or self.headers.get("Origin") or
                self.headers.get("Host") != f"127.0.0.1:{PORT}" or
                self.headers.get("X-Rozbook") != "voice"):
            return self.send_error(403)
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= 2400:
                return self.send_error(400)
            text = self.rfile.read(size).decode()
            items = hints(text)
            data = json.dumps(items).encode()
        except (ValueError, KeyError, TypeError, subprocess.SubprocessError, OSError):
            return self.send_error(503)
        self.send_response(200)
        self.send_header("Content-Type","application/json")
        self.send_header("Content-Length",str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    if "--check" in sys.argv:
        print(hints("500 milk and 200 tea"))
    else:
        with HTTPServer(("127.0.0.1", PORT), Handler) as server:
            addr = f"tcp:{PORT}"
            device = ["-s", "emulator-5562"] if "--emulator" in sys.argv else ["-d"]
            subprocess.run([ADB, *device, "reverse", addr, addr], check=True)
            try:
                print("Rozbook USB helper ready. Press Ctrl+C to stop.")
                if "--once" in sys.argv:
                    server.timeout = 180
                    server.handle_request()
                else:
                    server.serve_forever()
            except KeyboardInterrupt:
                pass
            finally:
                subprocess.run([ADB, *device, "reverse", "--remove", addr])
