#!/usr/bin/env python3
"""Dependency-free, local Typst review server. Run with --help for options."""

import argparse
import contextlib
import hashlib
import hmac
from html import escape
from html.parser import HTMLParser
import ipaddress
import json
import mimetypes
import os
from pathlib import Path
import re
import secrets
import shutil
import stat
import subprocess
import signal
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

MAX_BODY = 2 * 1024 * 1024
MAX_SOURCE = 2 * 1024 * 1024
ISSUE_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,95}\Z")
MAX_CHAT_MESSAGE = 16 * 1024
MAX_CHAT_LOG = 8 * 1024 * 1024
MAX_CHAT_MESSAGES = 100
CHAT_PANE = re.compile(r"w[A-Za-z0-9_-]+:p[A-Za-z0-9_-]+\Z")
CHAT_TOPIC = re.compile(r"[A-Za-z][A-Za-z0-9_-]{0,127}\Z")
STATIC = {"/": "index.html", "/index.html": "index.html", "/app.js": "app.js",
          "/style.css": "style.css", "/typst-editor.js": "typst-editor.js",
          "/chat.html": "chat.html", "/chat.js": "chat.js", "/chat.css": "chat.css",
          "/marked.min.js": "marked.min.js", "/purify.min.js": "purify.min.js",
          "/katex.min.js": "katex.min.js", "/katex-auto-render.min.js": "katex-auto-render.min.js",
          "/math.js": "math.js",
          "/typst-editor.css": "typst-editor.css", "/manifest.webmanifest": "manifest.webmanifest",
          "/icon-192.png": "icon-192.png", "/icon-512.png": "icon-512.png",
          "/proposal-complete.html": "proposal-complete.html",
          "/research.html": "research.html",
          "/research-search.js": "research-search.js",
          "/research-proof-constructs.html": "research-proof-constructs.html",
          "/research-termination.html": "research-termination.html",
          "/research-overflow.html": "research-overflow.html",
          "/research-contract-reuse.html": "research-contract-reuse.html",
          "/research-loop-entry.html": "research-loop-entry.html",
          "/research-stdlib.html": "research-stdlib.html",
          "/research-r1-11.html": "research-r1-11.html",
          "/research-r1-12.html": "research-r1-12.html"}
WORKED_EXAMPLES = {
    "/research-generics.html": ("experiments/generics/library.cj", "experiments/generics/library.vpr"),
    "/research-iterators.html": ("research/stdlib/iterators.cj", "experiments/stdlib/iterators.vpr"),
    "/research-classified-cursor.html": ("research/stdlib/classified-cursor.cj", "experiments/stdlib/classified-cursor.vpr"),
    "/research-raw-array.html": ("experiments/stdlib/raw-array.cj", "experiments/stdlib/raw-array.vpr"),
}


class APIError(Exception):
    def __init__(self, status, message):
        self.status = status
        self.message = message


class _PromptNotSent(APIError):
    """Herdr rejected the command before submitting input."""


@contextlib.contextmanager
def _public_file(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError as error:
        raise APIError(404, "File not found.") from error
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode):
            raise APIError(404, "File not found.")
        yield stream, info.st_size


def _worked_example_page(site, route):
    """Include the two checked-in listings in the HTML, outside the editable workspace."""
    def text(path):
        with _public_file(path) as (stream, _):
            return stream.read().decode("utf-8")

    cj_path, vpr_path = WORKED_EXAMPLES[route]
    page = text(site / route[1:])
    cj = text(site.parent / cj_path)
    vpr = text(site.parent / vpr_path)
    source = "".join(f'<span id="cj-{n}">{escape(line, quote=False)}</span>'
                     for n, line in enumerate(cj.splitlines(keepends=True), 1))
    cited = re.sub(r"\bCJ:([0-9]+)(?:-[0-9]+)?",
                   r'<a href="#cj-\1">\g<0></a>', escape(vpr, quote=False))
    return page.replace("<!-- source listing -->", source).replace("<!-- proof listing -->", cited)


def version(data):
    return hashlib.sha256(data).hexdigest()


def lexical_mask(source):
    """Blank strings/comments, preserving offsets and real Typst delimiters."""
    out = list(source)
    i = 0
    while i < len(source):
        if source.startswith("//", i):
            end = source.find("\n", i)
            end = len(source) if end < 0 else end
        elif source.startswith("/*", i):
            end, depth = i + 2, 1
            while end < len(source) and depth:
                if source.startswith("/*", end):
                    depth += 1
                    end += 2
                elif source.startswith("*/", end):
                    depth -= 1
                    end += 2
                else:
                    end += 1
        elif source[i] == '"':
            end = i + 1
            while end < len(source):
                if source[end] == "\\":
                    end += 2
                elif source[end] == '"':
                    end += 1
                    break
                else:
                    end += 1
        elif source[i] == "`":
            ticks = 1
            while i + ticks < len(source) and source[i + ticks] == "`":
                ticks += 1
            end = source.find("`" * ticks, i + ticks)
            end = len(source) if end < 0 else end + ticks
        elif source[i] == "\\" and i + 1 < len(source):
            end = i + 2
        else:
            i += 1
            continue
        out[i:end] = " " * (end - i)
        i = end
    return "".join(out)


def matching(mask, start, opening, closing):
    depth = 0
    for index in range(start, len(mask)):
        if mask[index] == opening:
            depth += 1
        elif mask[index] == closing:
            depth -= 1
            if depth == 0:
                return index
    raise APIError(422, "Unbalanced Typst source; edit the source before answering.")


def issue_metadata(proposal):
    # These declarations are authoritative data, never evaluated as code.
    statuses = {}
    globals_ = set()
    mask = lexical_mask(proposal)
    for name in ("issue-statuses", "global-issues"):
        match = re.search(r"#let\s+" + name + r"\s*=\s*\(", mask)
        if match:
            start = match.end() - 1
            end = matching(mask, start, "(", ")")
            body = proposal[start + 1:end]
            if name == "issue-statuses":
                statuses.update(re.findall(r'"([^"\n]+)"\s*:\s*"(open|closed)"', body))
            else:
                globals_.update(re.findall(r'"([^"\n]+)"', body))
    metadata = {}
    for match in re.finditer(r"#external-issue\s*\(", mask):
        start = match.end() - 1
        end = matching(mask, start, "(", ")")
        body = proposal[start + 1:end]
        identity = re.match(r'\s*"([^"\n]+)"', body)
        if not identity:
            continue
        kind = re.search(r'\bkind\s*:\s*"([^"\n]*)"', body)
        summary = ""
        summary_match = re.search(r"\bsummary\s*:\s*\[", lexical_mask(body))
        if summary_match:
            begin = summary_match.end() - 1
            finish = matching(lexical_mask(body), begin, "[", "]")
            summary = " ".join(body[begin + 1:finish].split())
        metadata[identity.group(1)] = {"kind": kind.group(1) if kind else "question", "summary": summary}
    return statuses, globals_, metadata


def add_answer(source, answer):
    if not isinstance(answer, str) or not answer.strip():
        raise APIError(400, "Answer must be nonempty text.")
    if any((ord(char) < 32 and char not in "\n\r\t") or 0xD800 <= ord(char) <= 0xDFFF or ord(char) == 127 for char in answer):
        raise APIError(400, "Answer contains unsupported control characters.")
    mask = lexical_mask(source)
    module = re.search(r"#let\s+history\s*\([^)]*\)\s*=\s*\[", mask)
    if not module:
        raise APIError(422, "Issue has no supported history module.")
    closing = matching(mask, module.end() - 1, "[", "]")
    if mask[closing + 1:].strip():
        raise APIError(422, "Unexpected source after the history module.")
    encoded = "#answer[#text(" + json.dumps(answer, ensure_ascii=False) + ")]"
    slot = re.search(r"#answer\[\s*\]\s*\Z", mask[module.end():closing])
    if slot:
        begin = module.end() + slot.start()
        # Require the actual trailing slot, not one hidden in a comment/string.
        actual = re.match(r"#answer\[\s*\]", source[begin:closing])
        if actual:
            return source[:begin] + encoded + source[begin + actual.end():]
    return source[:closing] + "  " + encoded + "\n" + source[closing:]


class ReviewStore:
    def __init__(self, root):
        self.root = Path(root).resolve(strict=True)
        self.lock = threading.RLock()
        self.compile_lock = threading.Lock()
        self.previews = {}
        self.temp = tempfile.TemporaryDirectory(prefix="typst-review-")
        self.root_fd = os.open(self.root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            self.issues_fd = os.open("issues", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=self.root_fd)
        except BaseException:
            os.close(self.root_fd)
            self.temp.cleanup()
            raise
        self.refresh_allowed()
        self.read_file("proposal.typ")

    def refresh_allowed(self):
        with self.lock:
            allowed = {"proposal.typ"}
            with os.scandir(self.issues_fd) as entries:
                for entry in entries:
                    if entry.name.endswith(".typ") and ISSUE_ID.fullmatch(entry.name[:-4]) and entry.is_file(follow_symlinks=False):
                        allowed.add("issues/" + entry.name)
            self.allowed = allowed

    def close(self):
        self.temp.cleanup()
        os.close(self.issues_fd)
        os.close(self.root_fd)

    def location(self, path):
        if not isinstance(path, str) or path not in self.allowed:
            raise APIError(400, "Path is not an allowed review file.")
        return (self.issues_fd, path[7:]) if path.startswith("issues/") else (self.root_fd, path)

    def read_file(self, path):
        directory, name = self.location(path)
        try:
            fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=directory)
            with os.fdopen(fd, "rb") as stream:
                if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                    raise APIError(400, "Only regular review files are allowed.")
                data = stream.read(MAX_SOURCE + 1)
        except OSError as error:
            raise APIError(400, "Review file is missing or unsafe.") from error
        if len(data) > MAX_SOURCE:
            raise APIError(413, "Review file exceeds the size limit.")
        try:
            content = data.decode("utf-8")
        except UnicodeDecodeError as error:
            raise APIError(422, "Review files must be UTF-8.") from error
        return {"path": path, "content": content, "version": version(data)}

    def state(self):
        with self.lock:
            self.refresh_allowed()
            document = self.read_file("proposal.typ")
            statuses, globals_, metadata = issue_metadata(document["content"])
            issues = []
            for path in sorted(self.allowed - {"proposal.typ"}, key=lambda value: [int(part) if part.isdigit() else part for part in re.split(r"(\d+)", value)]):
                item = self.read_file(path)
                identity = path[7:-4]
                question = re.search(r"(?m)^\s*\*([^*\n]+)\*", item["content"])
                item.update(id=identity, title=question.group(1).strip() if question else identity,
                            status=statuses.get(identity, "open"), **{"global": identity in globals_},
                            **metadata.get(identity, {"kind": "question", "summary": ""}))
                issues.append(item)
            return {"document": document, "issues": issues}

    def save(self, path, content, expected):
        if not isinstance(content, str) or not isinstance(expected, str):
            raise APIError(400, "Content and version must be strings.")
        if not re.fullmatch(r"[a-f0-9]{64}", expected):
            raise APIError(400, "Version must be a SHA256 digest.")
        try:
            data = content.encode("utf-8")
        except UnicodeEncodeError as error:
            raise APIError(400, "Content must be valid Unicode.") from error
        if len(data) > MAX_SOURCE:
            raise APIError(413, "Review file exceeds the size limit.")
        with self.lock:
            old = self.read_file(path)
            if not hmac.compare_digest(old["version"], expected):
                raise APIError(409, "File changed on disk. Reload and reconcile your draft before saving.")
            directory, name = self.location(path)
            temporary = ".review-" + secrets.token_hex(16)
            try:
                mode = stat.S_IMODE(os.stat(name, dir_fd=directory, follow_symlinks=False).st_mode)
                fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, mode, dir_fd=directory)
                with os.fdopen(fd, "wb") as stream:
                    stream.write(data)
                    stream.flush()
                    os.fsync(stream.fileno())
                # Recheck before replacement: never replace an externally changed file knowingly.
                if self.read_file(path)["version"] != expected:
                    raise APIError(409, "File changed during save; reload before retrying.")
                os.replace(temporary, name, src_dir_fd=directory, dst_dir_fd=directory)
                os.fsync(directory)
            finally:
                with contextlib.suppress(FileNotFoundError):
                    os.unlink(temporary, dir_fd=directory)
            return {"path": path, "content": content, "version": version(data)}

    def answer(self, identity, text, expected):
        if not ISSUE_ID.fullmatch(identity):
            raise APIError(400, "Invalid issue ID.")
        path = "issues/" + identity + ".typ"
        with self.lock:
            statuses, _, _ = issue_metadata(self.read_file("proposal.typ")["content"])
            if statuses.get(identity) == "closed":
                raise APIError(409, "Closed issues cannot receive answers.")
            current = self.read_file(path)
            return self.save(path, add_answer(current["content"], text), expected)

    def copy_assets(self, source_fd, destination):
        """Copy regular assets through directory descriptors; never follow symlinks."""
        with os.scandir(source_fd) as entries:
            for entry in entries:
                info = entry.stat(follow_symlinks=False)
                target = destination / entry.name
                if stat.S_ISDIR(info.st_mode):
                    fd = os.open(entry.name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=source_fd)
                    try:
                        target.mkdir()
                        self.copy_assets(fd, target)
                    finally:
                        os.close(fd)
                elif stat.S_ISREG(info.st_mode):
                    fd = os.open(entry.name, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW, dir_fd=source_fd)
                    with os.fdopen(fd, "rb") as stream, target.open("wb") as output:
                        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                            raise APIError(400, "Unsafe asset encountered.")
                        shutil.copyfileobj(stream, output)
                else:
                    raise APIError(400, "Compilation assets must not contain symlinks or special files.")

    def compile(self, expanded=False, issue_id=None, expected=None):
        issue_path = None
        if issue_id is not None:
            if not ISSUE_ID.fullmatch(issue_id):
                raise APIError(400, "Invalid issue ID.")
            issue_path = "issues/" + issue_id + ".typ"
            if expected is not None and (not isinstance(expected, str) or not re.fullmatch(r"[a-f0-9]{64}", expected)):
                raise APIError(400, "Version must be a SHA256 digest.")
            with self.lock:
                self.refresh_allowed()
                self.read_file(issue_path)
        # Issue auto-loads and full-document requests share one compiler queue.
        # Waiting rather than rejecting avoids a failed issue load during a document compile.
        self.compile_lock.acquire()
        work = Path(tempfile.mkdtemp(prefix="compile-", dir=self.temp.name))
        keep = False
        try:
            snapshot = work / "source"
            snapshot.mkdir()
            (snapshot / "issues").mkdir()
            with self.lock:
                self.refresh_allowed()
                paths = {issue_path} if issue_path else self.allowed
                files = {path: self.read_file(path) for path in paths}
                if issue_path and expected is not None and files[issue_path]["version"] != expected:
                    raise APIError(409, "Saved issue changed before compilation. Reload latest and refresh.")
                for path, item in files.items():
                    (snapshot / path).write_text(item["content"], encoding="utf-8", newline="")
                try:
                    assets_fd = os.open("assets", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=self.root_fd)
                except FileNotFoundError:
                    assets_fd = None
                if assets_fd is not None:
                    try:
                        (snapshot / "assets").mkdir()
                        self.copy_assets(assets_fd, snapshot / "assets")
                    finally:
                        os.close(assets_fd)
            entrypoint = "proposal.typ"
            inputs = ["--input", "expand-closed-issues=" + str(expanded).lower()]
            formats = (("page-{p}.svg", "svg"), ("document.pdf", "pdf"))
            if issue_path:
                entrypoint = "__issue-preview.typ"
                template = Path(__file__).with_name("issue-preview.typ").read_text(encoding="utf-8")
                (snapshot / entrypoint).write_text(template, encoding="utf-8")
                inputs = ["--input", "issue-path=" + issue_path]
                if (snapshot / "assets" / "cangjie.sublime-syntax").is_file():
                    inputs += ["--input", "cangjie-syntax=true"]
                formats = (("page-{p}.svg", "svg"),)
            output = work / "output"
            output.mkdir()
            diagnostics = []
            for filename, format_ in formats:
                command = ["typst", "compile", "--root", str(snapshot), *inputs, "--format", format_,
                           str(snapshot / entrypoint), str(output / filename)]
                # A file-backed log bounds memory even for a very noisy compiler.
                with tempfile.TemporaryFile() as log:
                    try:
                        completed = subprocess.run(command, cwd=snapshot, stdin=subprocess.DEVNULL,
                                                   stdout=log, stderr=log, timeout=90, check=False)
                    except FileNotFoundError as error:
                        raise APIError(503, "Typst executable is unavailable; install Typst and restart with it on PATH.") from error
                    except subprocess.TimeoutExpired as error:
                        raise APIError(504, "Typst compilation exceeded the 90-second timeout.") from error
                    log.seek(0)
                    diagnostic = log.read(128 * 1024).decode("utf-8", errors="replace")
                    diagnostics.append(diagnostic)
                    if completed.returncode:
                        raise APIError(422, diagnostic or "Typst compilation failed.")
            pages = sorted(output.glob("page-*.svg"), key=lambda path: int(path.stem[5:]))
            if not pages or (not issue_path and not (output / "document.pdf").is_file()):
                raise APIError(422, "Typst did not produce the requested preview output.")
            with self.lock:
                self.refresh_allowed()
                if ((not issue_path and self.allowed != set(files))
                        or any(self.read_file(path)["version"] != item["version"] for path, item in files.items())):
                    raise APIError(409, "Saved files changed during compilation. Refresh for a current preview.")
                identity = secrets.token_hex(16)
                kind = "issue" if issue_path else "document"
                self.previews[identity] = (work, output, kind)
                retained = [key for key, preview in self.previews.items() if preview[2] == kind]
                for oldest in retained[:-3]:
                    old_work, _, _ = self.previews.pop(oldest)
                    shutil.rmtree(old_work)
                keep = True
            result = {"pages": [f"/preview/{identity}/{page.name}" for page in pages],
                      "diagnostics": "\n".join(filter(None, diagnostics))}
            if issue_path:
                result["version"] = files[issue_path]["version"]
            else:
                result["pdf"] = f"/preview/{identity}/document.pdf"
            return result
        finally:
            if not keep:
                shutil.rmtree(work, ignore_errors=True)
            self.compile_lock.release()


class _FragmentIDs(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()

    def handle_starttag(self, tag, attrs):
        self.ids.update(value for name, value in attrs if name == "id" and value)


class Chat:
    """Access only the configured pane and the recent active session branch."""
    def __init__(self, pane, session, proposal):
        self.pane = pane
        self.session = str(session) if session else None
        self.proposal = proposal
        self.lock = threading.Lock()
        self.pending_size = None

    def _command(self, *args):
        try:
            result = subprocess.run(["herdr", "agent", *args], capture_output=True,
                                    text=True, encoding="utf-8", timeout=10)
            if (args[0] == "prompt" and result.returncode == 2
                    and (result.stderr or "").startswith("unknown option:")):
                raise _PromptNotSent(503, "Herdr rejected the chat command before sending it.")
            if result.returncode:
                raise APIError(503, "The agent request was rejected or the agent is unavailable.")
            value = json.loads(result.stdout)
            if not isinstance(value, dict) or not isinstance(value.get("result"), dict):
                raise ValueError("Invalid Herdr response")
            return value["result"]
        except (OSError, UnicodeError, ValueError, subprocess.TimeoutExpired) as error:
            raise APIError(503, "The agent is unavailable; submission may require checking the pane.") from error

    def _agent(self):
        if not self.pane or not self.session:
            raise APIError(503, "Chat is not configured.")
        result = self._command("get", self.pane)
        agent = result.get("agent")
        if result.get("type") != "agent_info" or not isinstance(agent, dict):
            raise APIError(503, "The configured agent is unavailable.")
        session = agent.get("agent_session")
        if (agent.get("pane_id") != self.pane or agent.get("agent") != "omp"
                or not isinstance(session, dict) or session.get("agent") != "omp"
                or session.get("kind") != "path" or session.get("value") != self.session):
            raise APIError(409, "The configured pane no longer contains the expected omp session.")
        status = agent.get("agent_status")
        if status not in ("idle", "done", "working", "blocked"):
            raise APIError(503, "The configured agent is unavailable.")
        return status

    def _size(self):
        try:
            return os.stat(self.session).st_size
        except OSError as error:
            raise APIError(503, "The chat session cannot be read.") from error

    def read(self):
        status = self._agent()
        try:
            with open(self.session, "rb") as stream:
                stream.seek(0, os.SEEK_END)
                size = stream.tell()
                start = max(0, size - MAX_CHAT_LOG)
                stream.seek(start)
                data = stream.read(MAX_CHAT_LOG)
        except OSError as error:
            raise APIError(503, "The chat session cannot be read.") from error
        if start:
            data = data.partition(b"\n")[2]
        # A writer may have left an incomplete final JSONL record.
        data = data[:data.rfind(b"\n") + 1]
        entries = {}
        head = None
        for line in data.splitlines():
            try:
                entry = json.loads(line)
            except (ValueError, UnicodeDecodeError):
                continue
            if not isinstance(entry, dict):
                continue
            entry_id = entry.get("id")
            if isinstance(entry_id, str) and "parentId" in entry:
                entries[entry_id] = entry
                head = entry_id
        messages = []
        seen = set()
        while head in entries and head not in seen and len(messages) < MAX_CHAT_MESSAGES:
            seen.add(head)
            entry = entries[head]
            head = entry.get("parentId")
            if not isinstance(head, (str, type(None))):
                break
            message = entry.get("message")
            if entry.get("type") != "message" or not isinstance(message, dict):
                continue
            role = message.get("role")
            if role not in ("user", "assistant"):
                continue
            if role == "assistant" and (message.get("stopReason") != "stop" or message.get("errorMessage")):
                continue
            content = message.get("content")
            if not isinstance(content, list):
                continue
            text = "\n".join(part["text"] for part in content if isinstance(part, dict)
                             and part.get("type") == "text" and isinstance(part.get("text"), str))
            if text:
                messages.append({"role": role, "content": text})
        messages.reverse()
        return {"messages": messages, "status": status}

    def submit(self, message, topic=None):
        if not isinstance(message, str) or not message.strip():
            raise APIError(400, "Message must not be empty.")
        try:
            encoded = message.encode("utf-8")
        except UnicodeEncodeError as error:
            raise APIError(400, "Message must be valid UTF-8.") from error
        if len(encoded) > MAX_CHAT_MESSAGE:
            raise APIError(413, "Message exceeds the size limit.")
        if any((ord(char) < 32 and char not in "\n\t") or 127 <= ord(char) <= 159 for char in message):
            raise APIError(400, "Message contains unsupported control characters.")
        if topic is not None:
            if not isinstance(topic, str) or not CHAT_TOPIC.fullmatch(topic):
                raise APIError(400, "Invalid proposal topic.")
            fragments = _FragmentIDs()
            try:
                fragments.feed(self.proposal.read_text(encoding="utf-8"))
            except OSError as error:
                raise APIError(503, "The proposal cannot be read.") from error
            if topic not in fragments.ids:
                raise APIError(400, "Unknown proposal topic.")
            message = f"Source: /proposal-complete.html#{topic}\n\n{message}"
        else:
            message = f"Message from the web app:\n\n{message}"
        if not self.lock.acquire(blocking=False):
            raise APIError(409, "Another chat submission is in progress.")
        try:
            status = self._agent()
            size = self._size()
            if status not in ("idle", "done"):
                raise APIError(409, "The agent is busy or waiting for input in its pane.")
            if self.pending_size is not None and size <= self.pending_size:
                raise APIError(409, "The previous chat submission is still pending.")
            # A timeout or malformed response may still mean delivery occurred.
            self.pending_size = size
            # The message has a fixed prefix, so it cannot be parsed as an option.
            try:
                result = self._command("prompt", self.pane, message)
            except _PromptNotSent:
                self.pending_size = None
                raise
            if result.get("type") != "agent_prompted":
                raise APIError(503, "The agent did not confirm the submission.")
            return {"ok": True}
        finally:
            self.lock.release()


class ReviewServer(ThreadingHTTPServer):
    daemon_threads = False
    block_on_close = True
    allow_reuse_address = True

    def __init__(self, address, store, allowed_networks, public_hosts=(), chat_pane=None, chat_session=None):
        self.store = store
        self.allowed_networks = tuple(allowed_networks)
        # (hostname, port) pairs a reverse proxy serves this app under.
        self.public_hosts = frozenset(public_hosts)
        self.static_root = Path(__file__).resolve().parent
        self.chat = Chat(chat_pane, chat_session, self.static_root / "proposal-complete.html")
        super().__init__(address, ReviewHandler)


class ReviewHandler(BaseHTTPRequestHandler):
    server_version = "TypstReview/1"
    sys_version = ""

    def setup(self):
        super().setup()
        self.connection.settimeout(15)

    def log_message(self, format_, *args):
        # Never log request URLs from malformed client requests.
        pass

    def headers_for(self, status, content_type, length):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(length))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        # no-referrer can turn same-origin POST Origin headers into "null".
        self.send_header("Referrer-Policy", "same-origin")
        self.send_header("Content-Security-Policy", "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'")
        self.send_header("Connection", "close")
        self.close_connection = True

    def json_response(self, status, payload):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.headers_for(status, "application/json; charset=utf-8", len(data))
        self.end_headers()
        self.wfile.write(data)

    def authorize(self):
        """Allow only clients whose source address is in a configured network."""
        try:
            address = ipaddress.ip_address(self.client_address[0].split("%", 1)[0])
        except ValueError as error:
            raise APIError(403, "Client address is not allowed.") from error
        if address.version == 6 and address.ipv4_mapped:
            address = address.ipv4_mapped
        if not any(address in network for network in self.server.allowed_networks):
            raise APIError(403, "Client address is not allowed.")

    def check_origin(self):
        host = self.headers.get("Host", "")
        parsed_host = urlsplit("http://" + host)
        bound_host, bound_port = self.server.server_address[:2]
        permitted_hosts = {bound_host}
        if bound_host in ("127.0.0.1", "::1"):
            permitted_hosts.update({"localhost", "127.0.0.1", "::1"})
        if not host or parsed_host.username or parsed_host.password or parsed_host.path or parsed_host.query or parsed_host.fragment:
            raise APIError(403, "Invalid request host.")
        try:
            port = parsed_host.port or 80
        except ValueError as error:
            raise APIError(403, "Invalid request host.") from error
        served_directly = port == bound_port and (bound_host in ("0.0.0.0", "::") or parsed_host.hostname in permitted_hosts)
        if not served_directly and (parsed_host.hostname, port) not in self.server.public_hosts:
            raise APIError(403, "Request host does not match this server.")
        origin = self.headers.get("Origin")
        if origin:
            parsed = urlsplit(origin)
            if parsed.scheme != "http" or parsed.netloc != host or parsed.path or parsed.query or parsed.fragment:
                raise APIError(403, "Cross-origin writes are not allowed.")
        elif self.headers.get("Sec-Fetch-Site") not in (None, "same-origin", "none"):
            raise APIError(403, "Cross-origin writes are not allowed.")

    def body(self):
        if self.headers.get("Transfer-Encoding"):
            raise APIError(400, "Transfer encoding is not supported.")
        if self.headers.get_content_type() != "application/json":
            raise APIError(415, "Send application/json.")
        lengths = self.headers.get_all("Content-Length", [])
        if len(lengths) != 1 or not re.fullmatch(r"[0-9]+", lengths[0]):
            raise APIError(400, "A single valid Content-Length is required.")
        if len(lengths[0]) > 8:
            raise APIError(413, "Request exceeds the size limit.")
        length = int(lengths[0])
        if length > MAX_BODY:
            raise APIError(413, "Request exceeds the size limit.")
        raw = self.rfile.read(length)
        if len(raw) != length:
            raise APIError(400, "Incomplete request body.")
        try:
            data = json.loads(raw)
        except (ValueError, UnicodeDecodeError) as error:
            raise APIError(400, "Malformed JSON.") from error
        if not isinstance(data, dict):
            raise APIError(400, "JSON body must be an object.")
        return data

    def do_GET(self):
        self.dispatch(False)

    def do_POST(self):
        self.dispatch(True)

    def do_HEAD(self):
        self.json_response(405, {"error": "Use GET or POST."})

    def do_OPTIONS(self):
        self.json_response(405, {"error": "Cross-origin access is not supported."})

    def do_PUT(self):
        self.json_response(405, {"error": "Use GET or POST."})

    do_DELETE = do_PUT
    do_PATCH = do_PUT
    do_TRACE = do_PUT
    do_CONNECT = do_PUT

    def dispatch(self, write):
        try:
            request = urlsplit(self.path)
            path = request.path
            store = self.server.store
            self.authorize()
            if write:
                self.check_origin()
                data = self.body()
                if path == "/api/file":
                    result = store.save(data.get("path"), data.get("content"), data.get("version"))
                elif path == "/api/compile":
                    expanded = data.get("expanded", False)
                    if not isinstance(expanded, bool):
                        raise APIError(400, "Expanded must be a boolean.")
                    result = store.compile(expanded)
                elif path == "/api/chat":
                    result = self.server.chat.submit(data.get("message"), data.get("topic"))
                else:
                    match = re.fullmatch(r"/api/issues/([^/]+)/(answer|preview)", path)
                    if not match:
                        raise APIError(404, "Unknown API endpoint.")
                    if match.group(2) == "preview":
                        result = store.compile(issue_id=match.group(1), expected=data.get("version"))
                    else:
                        result = store.answer(match.group(1), data.get("answer"), data.get("version"))
                self.json_response(200, result)
            elif path.startswith("/api/"):
                if path == "/api/state":
                    result = store.state()
                elif path == "/api/file":
                    query = parse_qs(request.query, keep_blank_values=True)
                    if set(query) != {"path"} or len(query["path"]) != 1:
                        raise APIError(400, "Provide exactly one path.")
                    with store.lock:
                        result = store.read_file(query["path"][0])
                elif path == "/api/chat":
                    self.check_origin()
                    result = self.server.chat.read()
                else:
                    raise APIError(404, "Unknown API endpoint.")
                self.json_response(200, result)
            elif path.startswith("/preview/"):
                match = re.fullmatch(r"/preview/([a-f0-9]{32})/(document\.pdf|page-[1-9][0-9]*\.svg)", path)
                if not match:
                    raise APIError(404, "Unknown preview.")
                with store.lock:
                    preview = store.previews.get(match.group(1))
                    if not preview:
                        raise APIError(404, "Preview expired; compile again.")
                    self.send_file(preview[1] / match.group(2))
            elif path in WORKED_EXAMPLES:
                data = _worked_example_page(self.server.static_root, path).encode("utf-8")
                self.headers_for(200, "text/html; charset=utf-8", len(data))
                self.end_headers()
                self.wfile.write(data)
            elif path == "/assets/10.1007@s10703-016-0243-x.pdf":
                self.send_file(store.root / "assets" / "10.1007@s10703-016-0243-x.pdf")
            elif path in STATIC:
                self.send_file(self.server.static_root / STATIC[path])
            else:
                raise APIError(404, "Not found.")
        except APIError as error:
            self.json_response(error.status, {"error": error.message})
        except (BrokenPipeError, ConnectionResetError, TimeoutError):
            self.close_connection = True
        except (OSError, ValueError, TypeError):
            self.json_response(500, {"error": "The server could not complete this request. Check file permissions and source data."})

    def send_file(self, path):
        with _public_file(path) as (stream, size):
            content_type = {".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
                            ".html": "text/html; charset=utf-8", ".svg": "image/svg+xml", ".pdf": "application/pdf",
                            ".png": "image/png", ".webmanifest": "application/manifest+json"}.get(path.suffix, mimetypes.guess_type(path.name)[0] or "application/octet-stream")
            self.headers_for(200, content_type, size)
            if path.suffix == ".pdf":
                self.send_header("Content-Disposition", f'attachment; filename="{path.name}"')
            self.end_headers()
            shutil.copyfileobj(stream, self.wfile)


def public_host(value):
    """Parse a reverse-proxy HOST[:PORT]; the port defaults to 80."""
    parsed = urlsplit("http://" + value)
    try:
        port = parsed.port or 80
    except ValueError as error:
        raise argparse.ArgumentTypeError(f"invalid host: {value}") from error
    if not parsed.hostname or parsed.username or parsed.password or parsed.path or parsed.query or parsed.fragment:
        raise argparse.ArgumentTypeError(f"invalid host: {value}")
    return parsed.hostname, port


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="127.0.0.1", help="Bind address (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8765, help="Port (default: 8765)")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent, help="Repository containing proposal.typ and issues/")
    parser.add_argument("--allow", action="append", metavar="CIDR", type=ipaddress.ip_network,
                        help="Client network allowed to use the app; repeatable (default: loopback only)")
    parser.add_argument("--public-host", action="append", default=[], metavar="HOST[:PORT]", type=public_host,
                        help="Name a reverse proxy serves the app under (port defaults to 80); repeatable. "
                             "The proxy must preserve the Host header and restrict clients itself.")
    parser.add_argument("--chat-pane", help="Exact Herdr pane ID for the existing omp agent")
    parser.add_argument("--chat-session", help="Exact session JSONL path reported by Herdr")
    args = parser.parse_args()
    if bool(args.chat_pane) != bool(args.chat_session):
        parser.error("--chat-pane and --chat-session must be supplied together")
    if args.chat_pane and not CHAT_PANE.fullmatch(args.chat_pane):
        parser.error("--chat-pane must be an explicit workspace-qualified pane ID")
    allowed = args.allow or [ipaddress.ip_network("127.0.0.0/8"), ipaddress.ip_network("::1/128")]
    store = ReviewStore(args.root)
    try:
        server = ReviewServer((args.host, args.port), store, allowed, args.public_host,
                              args.chat_pane, args.chat_session)
        print(f"Review app: http://{args.host}:{server.server_port}", flush=True)
        for name, port in args.public_host:
            print(f"Public URL: http://{name}" + ("" if port == 80 else f":{port}"), flush=True)
        print("Allowed clients: " + ", ".join(str(network) for network in allowed), flush=True)
        if args.host not in ("127.0.0.1", "localhost", "::1"):
            print("Warning: plain HTTP; use only on a trusted network or private VPN.", flush=True)
        try:
            def stop_server(signum, frame):
                raise KeyboardInterrupt
            signal.signal(signal.SIGTERM, stop_server)
            server.serve_forever(poll_interval=0.25)
        except KeyboardInterrupt:
            pass
        finally:
            server.server_close()
    finally:
        store.close()


if __name__ == "__main__":
    main()
