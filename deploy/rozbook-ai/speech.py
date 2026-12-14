from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import numpy as np
from faster_whisper import WhisperModel

model = WhisperModel("small", device="cpu", compute_type="int8", cpu_threads=1,
                     download_root="/model", local_files_only=True)


class Worker(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        size = int(self.headers.get("Content-Length", "0"))
        if self.path not in ("/speech/ur", "/speech/en") or not 8000 <= size <= 384000 or size % 2:
            return self.send_error(400)
        samples = np.frombuffer(self.rfile.read(size), dtype="<i2").astype(np.float32)/32768
        segments, _ = model.transcribe(samples, language=self.path[-2:], beam_size=3,
            vad_filter=True, condition_on_previous_text=False, max_new_tokens=128)
        data = json.dumps({"text": "".join(s.text for s in segments).strip()[:600]}).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


HTTPServer(("0.0.0.0", 18767), Worker).serve_forever()
