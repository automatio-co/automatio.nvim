"""Answers in place of automatio.ai while the tests run."""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

polls = {}
goals = {}
FIRST_START_FAILS = {"left": 1}


class Handler(BaseHTTPRequestHandler):
    def answer(self, body, status=200):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def is_refused(self):
        if self.headers["Authorization"] == "Bearer good-key":
            return False
        self.answer({"error": "Invalid API key", "remedy": {"action": "Make a new one."}}, 401)
        return True

    def do_GET(self):
        if self.is_refused():
            return None
        if self.path == "/api/v1/me":
            return self.answer({"balance": 1000})
        if self.path.startswith("/api/v1/agent/jobs"):
            return self.answer({"jobs": [{"jobId": "old", "status": "completed", "title": "An old task"}]})
        job = self.path.rsplit("/", 1)[-1]
        if job == "old":
            return self.answer({"jobId": job, "status": "completed", "result": "The old result"})
        polls[job] = polls.get(job, 0) + 1
        if polls[job] == 1:
            return self.answer({"jobId": job, "status": "running", "result": None})
        return self.answer({"jobId": job, "status": "completed", "result": f"The goal was:\n{goals[job]}"})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.is_refused():
            return None
        if self.path == "/api/v1/tools/web_search":
            return self.answer({"data": {"results": [{"title": "Desks", "url": "https://example.com/desks", "description": body["query"]}]}})
        if self.path == "/api/v1/tools/web_read_url":
            if body["url"].endswith("/long"):
                return self.answer({"_storedFull": {}})
            return self.answer({"data": {"url": body["url"], "title": "Example", "content": "Some text"}})
        job = body["idempotencyKey"]
        if FIRST_START_FAILS["left"]:
            FIRST_START_FAILS["left"] -= 1
            return self.answer({"error": "Busy"}, 503)
        goals[job] = body["goal"]
        return self.answer({"jobId": job, "status": "running"})

    def log_message(self, *_):
        pass


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
