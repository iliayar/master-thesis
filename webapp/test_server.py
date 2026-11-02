"""HTTP regression checks; all writes use an isolated temporary workspace."""
import http.cookiejar
import json
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
import urllib.request


class ReviewServerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.workspace = tempfile.TemporaryDirectory(prefix="review-api-tests-")
        cls.root = Path(cls.workspace.name)
        (cls.root / "issues").mkdir()
        (cls.root / "plan.typ").write_text("Initial document\n", encoding="utf-8")
        cls.process = subprocess.Popen(
            [sys.executable, str(Path(__file__).with_name("server.py")),
             "--root", str(cls.root), "--port", "0", "--token", "test-secret"],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            env={**os.environ, "PYTHONUNBUFFERED": "1"},
        )
        cls.addClassCleanup(cls.workspace.cleanup)
        cls.addClassCleanup(cls.stop_server)
        deadline = time.monotonic() + 10
        startup = []
        while time.monotonic() < deadline:
            if not select.select([cls.process.stdout], [], [], 0.2)[0]:
                continue
            line = cls.process.stdout.readline()
            startup.append(line)
            match = re.search(r"http://127\.0\.0\.1:(\d+)", line)
            if match:
                cls.base = match.group(0)
                return
            if cls.process.poll() is not None:
                break
        raise RuntimeError("Server did not start: " + "".join(startup))

    @classmethod
    def stop_server(cls):
        cls.process.terminate()
        try:
            cls.process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            cls.process.kill()
            cls.process.wait()
        cls.process.stdout.close()

    def setUp(self):
        (self.root / "plan.typ").write_text(
            '#let issue-statuses = ("R1.1": "open", "R1.2": "closed")\n'
            '#let global-issues = ()\n', encoding="utf-8")
        (self.root / "issues/R1.1.typ").write_text(
            '#let history(options, answer, followup) = [\n'
            '  *What should be verified?*\n'
            '  #answer[Original answer.]\n'
            '  #followup[Please clarify.]\n'
            '  #answer[]\n]\n', encoding="utf-8")
        (self.root / "issues/R1.2.typ").write_text(
            '#let history(options, answer, followup) = [Closed.]\n', encoding="utf-8")
        self.client = urllib.request.build_opener(
            urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
        self.request("/api/login", {"token": "test-secret"})
        self.assertEqual(self.request("/api/state")[0], 200)

    def request(self, route, data=None, *, client=None, origin=None):
        request = urllib.request.Request(self.base + route,
            data=None if data is None else json.dumps(data).encode(),
            headers={"Content-Type": "application/json", "Origin": origin or self.base})
        try:
            response = (client or self.client).open(request, timeout=5)
        except urllib.error.HTTPError as error:
            response = error
        with response:
            return response.status, json.loads(response.read())

    def test_authentication_and_cross_origin_writes(self):
        anonymous = urllib.request.build_opener()
        self.assertEqual(self.request("/api/state", client=anonymous)[0], 401)
        self.assertEqual(self.request("/api/login", {"token": "wrong"}, client=anonymous)[0], 401)
        status, file = self.request("/api/file?path=plan.typ")
        self.assertEqual(status, 200)
        for origin in ("https://untrusted.example", "null", self.base + ".untrusted"):
            with self.subTest(origin=origin):
                status, _ = self.request("/api/file", {**file, "content": "unauthorized change"},
                                         origin=origin)
                self.assertEqual(status, 403)
        self.assertNotEqual((self.root / "plan.typ").read_text(), "unauthorized change")

    def test_stale_save_does_not_overwrite_external_edit(self):
        status, file = self.request("/api/file?path=plan.typ")
        self.assertEqual(status, 200)
        (self.root / "plan.typ").write_text("External revision\n", encoding="utf-8")
        status, _ = self.request("/api/file", {**file, "content": "Stale browser revision"})
        self.assertEqual(status, 409)
        self.assertEqual((self.root / "plan.typ").read_text(), "External revision\n")

    def test_paths_outside_the_editable_workspace_are_denied(self):
        for path in ("../plan.typ", "AGENTS.md", "issues/../../plan.typ"):
            with self.subTest(path=path):
                status, _ = self.request("/api/file?path=" + urllib.parse.quote(path, safe=""))
                self.assertIn(status, (400, 403, 404))
        outside = self.root / "outside.typ"
        outside.write_text("Private file", encoding="utf-8")
        link = self.root / "issues/R1.99.typ"
        link.symlink_to(outside)
        try:
            status, _ = self.request("/api/file?path=issues/R1.99.typ")
            self.assertIn(status, (400, 403, 404))
        finally:
            link.unlink()

    def test_state_refresh_discovers_added_and_removed_issues(self):
        added = self.root / "issues/R1.99.typ"
        added.write_text("#let history(options, answer, followup) = [New question.]\n",
                         encoding="utf-8")
        try:
            status, state = self.request("/api/state")
            self.assertEqual(status, 200)
            self.assertIn("R1.99", {issue["id"] for issue in state["issues"]})
        finally:
            added.unlink()
        status, state = self.request("/api/state")
        self.assertEqual(status, 200)
        self.assertNotIn("R1.99", {issue["id"] for issue in state["issues"]})

    def test_answers_preserve_history_and_reject_stale_or_closed_submissions(self):
        status, file = self.request("/api/file?path=issues/R1.1.typ")
        self.assertEqual(status, 200, file)
        status, saved = self.request("/api/issues/R1.1/answer",
                                    {"answer": 'A literal answer: ] #panic("not code") — λ',
                                     "version": file["version"]})
        self.assertEqual(status, 200, saved)
        self.assertIn("Original answer.", saved["content"])
        self.assertIn("Please clarify.", saved["content"])
        self.assertNotEqual(saved["version"], file["version"])
        after_answer = (self.root / "issues/R1.1.typ").read_bytes()
        status, _ = self.request("/api/issues/R1.1/answer",
                                 {"answer": "Duplicate", "version": file["version"]})
        self.assertEqual(status, 409)
        self.assertEqual((self.root / "issues/R1.1.typ").read_bytes(), after_answer)
        _, closed = self.request("/api/file?path=issues/R1.2.typ")
        status, _ = self.request("/api/issues/R1.2/answer",
                                 {"answer": "New answer", "version": closed["version"]})
        self.assertIn(status, (400, 403, 409))


if __name__ == "__main__":
    unittest.main()
