"""HTTP regression checks; all writes use an isolated temporary workspace."""
import json
import os
from pathlib import Path
import re
import select
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock
import urllib.error
import urllib.request
from xml.etree import ElementTree

try:
    from . import server as review_server
except ImportError:
    import server as review_server


def start_server(root, *arguments):
    """Start an isolated server process; return (process, base URL)."""
    process = subprocess.Popen(
        [sys.executable, str(Path(__file__).with_name("server.py")),
         "--root", str(root), "--port", "0", *arguments],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
        env={**os.environ, "PYTHONUNBUFFERED": "1"},
    )
    deadline = time.monotonic() + 10
    startup = []
    while time.monotonic() < deadline:
        if not select.select([process.stdout], [], [], 0.2)[0]:
            continue
        line = process.stdout.readline()
        startup.append(line)
        match = re.search(r"http://127\.0\.0\.1:(\d+)", line)
        if match:
            return process, match.group(0)
        if process.poll() is not None:
            break
    stop_server(process)
    raise RuntimeError("Server did not start: " + "".join(startup))


def stop_server(process):
    process.terminate()
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
    process.stdout.close()


class PublicationTests(unittest.TestCase):
    def test_listings_remain_code_and_citations_land_on_the_source_line(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            site = root / "webapp"
            site.mkdir()
            (site / "research-classified-cursor.html").write_text(
                "<article><code><!-- source listing --></code><code><!-- proof listing --></code></article>")
            cj = root / "research/stdlib/classified-cursor.cj"
            vpr = root / "experiments/stdlib/classified-cursor.vpr"
            cj.parent.mkdir(parents=True)
            vpr.parent.mkdir(parents=True)
            source = "func next(): Option<T> {\n    // </code><script> &\n}\n"
            proof = "// CJ:2-3 <script> & CJ:1\n"
            cj.write_text(source)
            vpr.write_text(proof)
            article = ElementTree.fromstring(review_server._worked_example_page(site, "/research-classified-cursor.html"))
            code, commentary = article.findall("code")
            self.assertEqual("".join(code.itertext()), source)
            self.assertEqual("".join(commentary.itertext()), proof)
            self.assertIsNone(article.find(".//script"))
            targets = [a.attrib["href"][1:] for a in commentary.findall("a")]
            self.assertEqual([code.find(f".//*[@id='{t}']").text for t in targets],
                             [source.splitlines(keepends=True)[i] for i in (1, 0)])


class ReviewServerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.workspace = tempfile.TemporaryDirectory(prefix="review-api-tests-")
        cls.root = Path(cls.workspace.name)
        (cls.root / "issues").mkdir()
        (cls.root / "proposal.typ").write_text("Initial document\n", encoding="utf-8")
        # Default allowlist is loopback only, which covers this test client.
        cls.process, cls.base = start_server(cls.root)
        cls.addClassCleanup(cls.workspace.cleanup)
        cls.addClassCleanup(stop_server, cls.process)

    def setUp(self):
        (self.root / "proposal.typ").write_text(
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
        self.client = urllib.request.build_opener()
        self.assertEqual(self.request("/api/state")[0], 200)

    def request(self, route, data=None, *, client=None, origin=None, timeout=5):
        request = urllib.request.Request(self.base + route,
            data=None if data is None else json.dumps(data).encode(),
            headers={"Content-Type": "application/json", "Origin": origin or self.base})
        try:
            response = (client or self.client).open(request, timeout=timeout)
        except urllib.error.HTTPError as error:
            response = error
        with response:
            return response.status, json.loads(response.read())

    def test_published_proposal_and_research_are_static_pages(self):
        for route in ("/proposal-complete.html", "/research-contract-reuse.html", "/research-loop-entry.html",
                      "/research-stdlib.html"):
            with self.subTest(route=route), self.client.open(self.base + route, timeout=5) as response:
                self.assertEqual(response.headers.get_content_type(), "text/html")
                self.assertEqual(response.read(), Path(__file__).with_name(route[1:]).read_bytes())

    def test_math_assets_use_local_routes_and_strict_security_headers(self):
        for route in ("/katex.min.js", "/katex-auto-render.min.js", "/math.js"):
            with self.subTest(route=route), self.client.open(self.base + route, timeout=5) as response:
                self.assertIn(response.headers.get_content_type(), ("application/javascript", "text/javascript"))
                self.assertEqual(response.read(), Path(__file__).with_name(route[1:]).read_bytes())
                self.assertIn("script-src 'self'", response.headers["Content-Security-Policy"])
                self.assertNotIn("'unsafe-inline'", response.headers["Content-Security-Policy"])
                self.assertEqual(response.headers["Referrer-Policy"], "same-origin")

    def test_cross_origin_writes_are_rejected(self):
        status, file = self.request("/api/file?path=proposal.typ")
        self.assertEqual(status, 200)
        for origin in ("https://untrusted.example", "null", self.base + ".untrusted"):
            with self.subTest(origin=origin):
                status, _ = self.request("/api/file", {**file, "content": "unauthorized change"},
                                         origin=origin)
                self.assertEqual(status, 403)
        self.assertNotEqual((self.root / "proposal.typ").read_text(), "unauthorized change")

    def test_chat_is_unconfigured_and_checks_origin(self):
        self.assertEqual(self.request("/api/chat")[0], 503)
        self.assertEqual(self.request("/api/chat", {"message": "hello"})[0], 503)
        for origin in ("https://untrusted.example", "null"):
            self.assertEqual(self.request("/api/chat", origin=origin)[0], 403)
            self.assertEqual(self.request("/api/chat", {"message": "hello"}, origin=origin)[0], 403)

    def test_stale_save_does_not_overwrite_external_edit(self):
        status, file = self.request("/api/file?path=proposal.typ")
        self.assertEqual(status, 200)
        (self.root / "proposal.typ").write_text("External revision\n", encoding="utf-8")
        status, _ = self.request("/api/file", {**file, "content": "Stale browser revision"})
        self.assertEqual(status, 409)
        self.assertEqual((self.root / "proposal.typ").read_text(), "External revision\n")

    def test_paths_outside_the_editable_workspace_are_denied(self):
        for path in ("../proposal.typ", "webapp/proposal-complete.html", "AGENTS.md", "issues/../../proposal.typ"):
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

    def test_issue_preview_access_and_ids_are_confined(self):
        self.assertEqual(self.request("/api/issues/R1.1/preview", {},
                                      origin="https://untrusted.example")[0], 403)
        for identity in ("..", "%2e%2e", "R1.404", "R1.1%2F..", "bad!"):
            with self.subTest(identity=identity):
                status, _ = self.request(f"/api/issues/{identity}/preview", {})
                self.assertIn(status, (400, 404))
        outside = self.root / "outside.typ"
        outside.write_text("#panic(\"outside\")", encoding="utf-8")
        link = self.root / "issues/R1.99.typ"
        link.symlink_to(outside)
        try:
            self.assertIn(self.request("/api/issues/R1.99/preview", {})[0], (400, 404))
        finally:
            link.unlink()

    def test_issue_preview_rejects_stale_source_version_before_compiling(self):
        _, saved = self.request("/api/file?path=issues/R1.1.typ")
        (self.root / "issues/R1.1.typ").write_text(
            '#let history(options, answer, followup) = [Updated.]\n', encoding="utf-8")
        status, result = self.request("/api/issues/R1.1/preview", {"version": saved["version"]})
        self.assertEqual(status, 409, result)
        self.assertEqual(self.request("/api/issues/R1.1/preview", {"version": "invalid"})[0], 400)

    @unittest.skipUnless(shutil.which("typst"), "Typst is not installed")
    def test_issue_svg_is_real_typst_and_isolated_from_document_and_other_issues(self):
        (self.root / "proposal.typ").write_text('#panic("broken full document")\n', encoding="utf-8")
        (self.root / "issues/R1.2.typ").write_text('#let history( = [broken\n', encoding="utf-8")
        assets = self.root / "assets"
        assets.mkdir()
        diagram = assets / "review-diagram.svg"
        diagram.write_text(
            '<svg xmlns="http://www.w3.org/2000/svg" width="120" height="40">'
            '<circle cx="20" cy="20" r="15" fill="#de7a32"/></svg>', encoding="utf-8")
        try:
            (self.root / "issues/R1.1.typ").write_text(
                '#let history(options, answer, followup) = [\n'
                ' *Real typesetting*\n'
                ' $forall x in RR: x^2 >= 0$\n'
                ' #options[\n+ First choice\n+ Second choice\n]\n'
                ' #rect(width: 20pt, height: 10pt, fill: rgb("#27ae60"))\n'
                ' #image("../assets/review-diagram.svg", width: 100%)\n'
                ' #answer[Original reply.] #followup[Follow-up.] #answer[]\n'
                ']\n', encoding="utf-8")
            _, saved = self.request("/api/file?path=issues/R1.1.typ")
            status, preview = self.request("/api/issues/R1.1/preview",
                                           {"version": saved["version"]}, timeout=120)
            self.assertEqual(status, 200, preview)
            self.assertEqual(preview["version"], saved["version"])
            self.assertIsInstance(preview["diagnostics"], str)
            self.assertTrue(preview["pages"])
            self.assertNotIn("pdf", preview)
            for page in preview["pages"]:
                with self.client.open(self.base + page, timeout=5) as response:
                    svg = response.read()
                    self.assertEqual(response.headers.get_content_type(), "image/svg+xml")
                    self.assertIn(b"<svg", svg)
                    self.assertIn(b"<path", svg)
                    self.assertIn(b"#27ae60", svg)
                    self.assertNotIn(b"forall x", svg)
            status, updated = self.request("/api/issues/R1.1/answer",
                                           {"answer": "A saved new reply.", "version": saved["version"]})
            self.assertEqual(status, 200, updated)
            status, refreshed = self.request("/api/issues/R1.1/preview",
                                             {"version": updated["version"]}, timeout=120)
            self.assertEqual(status, 200, refreshed)
            self.assertEqual(refreshed["version"], updated["version"])
            self.assertNotEqual(refreshed["version"], preview["version"])
            status, broken = self.request("/api/issues/R1.2/preview", {}, timeout=120)
            self.assertEqual(status, 422, broken)
            status, broken_document = self.request("/api/compile", {}, timeout=120)
            self.assertEqual(status, 422, broken_document)
        finally:
            diagram.unlink()
            assets.rmdir()

    @unittest.skipUnless(shutil.which("typst"), "Typst is not installed")
    def test_closed_global_issue_renders_without_document_collapse_rules(self):
        (self.root / "proposal.typ").write_text(
            '#let issue-statuses = ("R1.2": "closed")\n'
            '#let global-issues = ("R1.2",)\n'
            '#panic("document must not be imported")\n', encoding="utf-8")
        (self.root / "issues/R1.2.typ").write_text(
            '#let history(options, answer, followup) = [\n'
            'Closed global history. #answer[Preserved author reply.]\n'
            '#followup[#rect(width: 17pt, height: 13pt, fill: rgb("#a143bd"))]\n'
            ']\n', encoding="utf-8")
        status, preview = self.request("/api/issues/R1.2/preview", {}, timeout=120)
        self.assertEqual(status, 200, preview)
        with self.client.open(self.base + preview["pages"][0], timeout=5) as response:
            self.assertIn(b"#a143bd", response.read())


class ClientAddressAllowlistTests(unittest.TestCase):
    def test_clients_outside_allowed_networks_cannot_read_or_write(self):
        workspace = tempfile.TemporaryDirectory(prefix="review-allowlist-tests-")
        self.addCleanup(workspace.cleanup)
        root = Path(workspace.name)
        (root / "issues").mkdir()
        (root / "proposal.typ").write_text("Private document\n", encoding="utf-8")
        # The loopback test client is deliberately outside this documentation network.
        process, base = start_server(root, "--allow", "192.0.2.0/24")
        self.addCleanup(stop_server, process)
        client = urllib.request.build_opener()
        for route, body in (("/", None), ("/app.js", None), ("/research.html", None), ("/api/state", None),
                            ("/research-r1-11.html", None), ("/research-r1-12.html", None),
                            ("/research-proof-constructs.html", None), ("/research-termination.html", None),
                            ("/research-overflow.html", None),
                            ("/proposal-complete.html", None), ("/research-contract-reuse.html", None),
                            ("/research-loop-entry.html", None), ("/research-stdlib.html", None),
                            ("/research-iterators.html", None), ("/research-generics.html", None),
                            ("/katex.min.js", None), ("/katex-auto-render.min.js", None), ("/math.js", None),
                            ("/research-classified-cursor.html", None), ("/research-raw-array.html", None),
                            ("/assets/10.1007@s10703-016-0243-x.pdf", None),
                            ("/api/file?path=proposal.typ", None),
                            ("/api/file", {"path": "proposal.typ", "content": "changed", "version": "0" * 64}),
                            ("/api/compile", {}), ("/api/chat", None), ("/api/chat", {"message": "hi"})):
            with self.subTest(route=route):
                request = urllib.request.Request(base + route,
                    data=None if body is None else json.dumps(body).encode(),
                    headers={"Content-Type": "application/json", "Origin": base})
                with self.assertRaises(urllib.error.HTTPError) as raised:
                    client.open(request, timeout=5)
                with raised.exception as response:
                    self.assertEqual(response.status, 403)
                    self.assertNotIn(b"Private document", response.read())
        self.assertEqual((root / "proposal.typ").read_text(encoding="utf-8"), "Private document\n")


class ReverseProxyHostTests(unittest.TestCase):
    def test_writes_accept_only_configured_proxy_hosts(self):
        workspace = tempfile.TemporaryDirectory(prefix="review-proxy-tests-")
        self.addCleanup(workspace.cleanup)
        root = Path(workspace.name)
        (root / "issues").mkdir()
        (root / "proposal.typ").write_text("Proxied document\n", encoding="utf-8")
        process, base = start_server(root, "--public-host", "review.example.test")
        self.addCleanup(stop_server, process)
        client = urllib.request.build_opener()

        def save(host, content, version):
            # A reverse proxy forwards the browser's Host and Origin unchanged.
            request = urllib.request.Request(base + "/api/file",
                data=json.dumps({"path": "proposal.typ", "content": content, "version": version}).encode(),
                headers={"Content-Type": "application/json", "Host": host, "Origin": "http://" + host})
            try:
                response = client.open(request, timeout=5)
            except urllib.error.HTTPError as error:
                response = error
            with response:
                return response.status, json.loads(response.read())

        with client.open(base + "/api/file?path=proposal.typ", timeout=5) as response:
            version = json.loads(response.read())["version"]
        for host in ("other.example.test", "review.example.test:8080", "review.example.test.evil"):
            with self.subTest(host=host):
                self.assertEqual(save(host, "rejected", version)[0], 403)
        self.assertEqual((root / "proposal.typ").read_text(encoding="utf-8"), "Proxied document\n")
        status, saved = save("review.example.test", "Saved through proxy\n", version)
        self.assertEqual(status, 200, saved)
        self.assertEqual((root / "proposal.typ").read_text(encoding="utf-8"), "Saved through proxy\n")



class ChatTests(unittest.TestCase):
    def setUp(self):
        self.workspace = tempfile.TemporaryDirectory(prefix="review-chat-tests-")
        self.addCleanup(self.workspace.cleanup)
        self.root = Path(self.workspace.name)
        self.session = self.root / "session.jsonl"
        self.session.write_bytes(b"")
        self.proposal = self.root / "proposal.html"
        self.proposal.write_text('<section id="motivation"></section>', encoding="utf-8")
        self.chat = review_server.Chat("wA:pJ", str(self.session), self.proposal)
        self.agent = {"pane_id": "wA:pJ", "agent": "omp", "agent_status": "idle",
                      "agent_session": {"agent": "omp", "kind": "path", "value": str(self.session)}}

    def response(self, result, code=0):
        return subprocess.CompletedProcess([], code, json.dumps({"result": result}), "")

    def info(self):
        return self.response({"type": "agent_info", "agent": self.agent})

    def entry(self, id_, parent, role, content, stop=None):
        return {"id": id_, "parentId": parent, "type": "message",
                "message": {"role": role, "content": content, "stopReason": stop}}

    def write_entries(self, entries, partial=b""):
        self.session.write_bytes(b"".join(json.dumps(item).encode() + b"\n" for item in entries) + partial)

    def assert_error(self, status, func, *args):
        with self.assertRaises(review_server.APIError) as raised:
            func(*args)
        self.assertEqual(raised.exception.status, status)

    def test_transcript_only_shows_current_branch_and_final_text(self):
        text = lambda value: [{"type": "text", "text": value}]
        entries = [
            self.entry("one", None, "user", text("first")),
            self.entry("other", "one", "assistant", text("abandoned"), "stop"),
            self.entry("two", "one", "assistant", [
                {"type": "thinking", "thinking": "private reasoning"},
                {"type": "text", "text": "answer <literal>"},
                {"type": "toolCall", "arguments": {"secret": "credential"}}], "stop"),
            self.entry("three", "two", "toolResult", text("tool secret")),
            self.entry("four", "three", "assistant", text("intermediate"), "toolUse"),
            self.entry("five", "four", "assistant", text("failed"), "error"),
            self.entry("six", "five", "assistant", text("aborted"), "aborted"),
            self.entry("seven", "six", "system", text("system secret")),
            self.entry("eight", "seven", "user", text("latest")),
        ]
        self.write_entries(entries, b'{"id":"partial"')
        with mock.patch.object(review_server.subprocess, "run", return_value=self.info()):
            self.assertEqual(self.chat.read(), {"status": "idle", "messages": [
                {"role": "user", "content": "first"},
                {"role": "assistant", "content": "answer <literal>"},
                {"role": "user", "content": "latest"}]})

    def test_tail_discards_incomplete_first_record(self):
        entries = [self.entry("one", None, "user", [{"type": "text", "text": "old"}]),
                   self.entry("two", "one", "user", [{"type": "text", "text": "new"}])]
        self.write_entries(entries)
        with mock.patch.object(review_server, "MAX_CHAT_LOG", len(json.dumps(entries[1]).encode()) + 12), \
             mock.patch.object(review_server.subprocess, "run", return_value=self.info()):
            self.assertEqual(self.chat.read()["messages"], [{"role": "user", "content": "new"}])

    def test_rejects_mismatched_agent_session_and_states(self):
        for key, value in (("pane_id", "wA:pOther"), ("agent", "codex"),
                           ("agent_session", {"agent": "omp", "kind": "path", "value": "wrong"})):
            original = self.agent[key]
            self.agent[key] = value
            with self.subTest(key=key), mock.patch.object(review_server.subprocess, "run", return_value=self.info()) as run:
                self.assert_error(409, self.chat.read)
                self.assert_error(409, self.chat.submit, "hello")
                self.assertEqual(run.call_count, 2)
            self.agent[key] = original
        for status in ("working", "blocked", "unknown"):
            self.agent["agent_status"] = status
            with self.subTest(status=status), mock.patch.object(review_server.subprocess, "run", return_value=self.info()) as run:
                self.assert_error(503 if status == "unknown" else 409, self.chat.submit, "hello")
                self.assertEqual(run.call_count, 1)

    def test_message_and_topic_validation(self):
        for message, code in ((None, 400), (" ", 400), ("\ud800", 400), ("\x1bhello", 400),
                              ("é" * (review_server.MAX_CHAT_MESSAGE // 2 + 1), 413)):
            with self.subTest(message=repr(message)[:30]):
                self.assert_error(code, self.chat.submit, message)
        for topic in ("not-present", "motivation\ninjected", "../motivation", 1, ""):
            self.assert_error(400, self.chat.submit, "hello", topic)

    def test_submit_checks_acceptance_and_serializes(self):
        accepted = self.response({"type": "agent_prompted", "agent": self.agent})
        with mock.patch.object(review_server.subprocess, "run", side_effect=[self.info(), accepted, self.info()]) as run:
            self.assertEqual(self.chat.submit("-hello 日本語", "motivation"), {"ok": True})
            self.assertEqual(run.call_args_list[1].args[0], [
                "herdr", "agent", "prompt", "wA:pJ",
                "Source: /proposal-complete.html#motivation\n\n-hello 日本語"])
            self.assert_error(409, self.chat.submit, "duplicate")
            self.assertEqual(run.call_count, 3)
        with self.chat.lock:
            self.assert_error(409, self.chat.submit, "concurrent")

    def test_failed_or_unconfirmed_prompt_is_not_success(self):
        for response in (self.response({"type": "error"}, 1),
                         self.response({"type": "unexpected"})):
            self.chat.pending_size = None
            with mock.patch.object(review_server.subprocess, "run", side_effect=[self.info(), response, self.info()]):
                self.assert_error(503, self.chat.submit, "hello")
                self.assert_error(409, self.chat.submit, "do not retry blindly")

    def test_cli_parse_rejection_does_not_leave_submission_pending(self):
        rejected = subprocess.CompletedProcess([], 2, "", "unknown option: message\n")
        accepted = self.response({"type": "agent_prompted", "agent": self.agent})
        with mock.patch.object(review_server.subprocess, "run",
                               side_effect=[self.info(), rejected, self.info(), accepted]) as run:
            self.assert_error(503, self.chat.submit, "first")
            self.assertEqual(self.chat.submit("second"), {"ok": True})
            self.assertEqual(run.call_args_list[3].args[0],
                             ["herdr", "agent", "prompt", "wA:pJ",
                              "Message from the web app:\n\nsecond"])


class ReviewStoreCompileTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory(prefix="review-compile-tests-")
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        (self.root / "issues").mkdir()
        (self.root / "proposal.typ").write_text("Document\n", encoding="utf-8")
        (self.root / "issues/R1.1.typ").write_text(
            "#let history(options, answer, followup) = [History.]\n", encoding="utf-8")
        self.store = review_server.ReviewStore(self.root)
        self.addCleanup(self.store.close)

    @staticmethod
    def compiler_output(command):
        output = Path(command[-1].replace("{p}", "1"))
        output.write_bytes(b"<svg/>" if output.suffix == ".svg" else b"%PDF")
        return subprocess.CompletedProcess(command, 0)

    def test_issue_changed_during_compilation_never_publishes_stale_pages(self):
        saved = self.store.read_file("issues/R1.1.typ")

        def compile_and_change(command, **kwargs):
            result = self.compiler_output(command)
            (self.root / "issues/R1.1.typ").write_text("External change\n", encoding="utf-8")
            return result

        with mock.patch.object(review_server.subprocess, "run", side_effect=compile_and_change):
            with self.assertRaises(review_server.APIError) as raised:
                self.store.compile(issue_id="R1.1", expected=saved["version"])
        self.assertEqual(raised.exception.status, 409)
        self.assertFalse(self.store.previews)

    def test_issue_and_document_compilers_are_serialized_not_rejected(self):
        entered = threading.Event()
        release = threading.Event()
        calls = []
        results = []
        failures = []

        def compile_snapshot(command, **kwargs):
            calls.append(command)
            if len(calls) == 1:
                entered.set()
                if not release.wait(5):
                    raise RuntimeError("Test did not release the first compiler")
            return self.compiler_output(command)

        def request_compile(**kwargs):
            try:
                results.append(self.store.compile(**kwargs))
            except Exception as error:
                failures.append(error)

        with mock.patch.object(review_server.subprocess, "run", side_effect=compile_snapshot):
            issue = threading.Thread(target=request_compile, kwargs={"issue_id": "R1.1"})
            document = threading.Thread(target=request_compile)
            issue.start()
            try:
                self.assertTrue(entered.wait(5))
                document.start()
                # The first subprocess is blocked; the document must wait, not reject or overlap.
                document.join(0.05)
                self.assertTrue(document.is_alive())
                self.assertEqual(len(calls), 1)
            finally:
                release.set()
                issue.join(5)
                if document.ident is not None:
                    document.join(5)
        self.assertFalse(issue.is_alive())
        self.assertFalse(document.is_alive())
        self.assertFalse(failures, failures)
        self.assertEqual(len(results), 2)


if __name__ == "__main__":
    unittest.main()
