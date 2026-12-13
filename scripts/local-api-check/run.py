#!/usr/bin/env python3
"""Build and exercise the actual socket and bundled CLI on a macOS desktop."""

import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import plistlib
import shutil
import socket
import stat
import subprocess
import tempfile
import time
import uuid


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def inject(path, old, new):
    text = path.read_text()
    if text.count(old) != 1:
        raise RuntimeError(f"Test hook moved in {path}")
    path.write_text(text.replace(old, new))


def build(output, packages):
    source = output / "source"
    source.mkdir(exist_ok=True)
    for item in ("Sources", "Resources", "project.yml"):
        original = ROOT / item
        if original.is_dir():
            shutil.copytree(original, source / item, dirs_exist_ok=True)
        else:
            shutil.copyfile(original, source / item)
    app = source / "Sources/iTERMiNAL"
    shutil.copyfile(HERE / "LocalAPICheck.swift", app / "App/LocalAPICheck.swift")
    inject(app / "App/iTERMiNALApp.swift", "        AutomationEngine.shared.start()",
           "        AutomationEngine.shared.start()\n        LocalAPICheck.shared.start()")
    inject(app / "Security/KeychainStore.swift", 'static let service = "com.jupiterjvck.iterminal"',
           'static let service = ProcessInfo.processInfo.environment["ITERMINAL_API_TEST_SERVICE"] ?? "iTERMiNAL.tests"')
    keychain = app / "Security/KeychainStore.swift"
    inject(keychain, "    static let apiSharedAccount =", """    static var testAppOnly = false

    private static func fixtureAccess() -> SecAccess? {
        guard service.hasPrefix("iTERMiNAL.tests."), let executable = Bundle.main.executablePath,
              let cli = Bundle.main.url(forResource: "iterminalctl", withExtension: nil) else { return nil }
        var app: SecTrustedApplication?
        var tool: SecTrustedApplication?
        var access: SecAccess?
        guard SecTrustedApplicationCreateFromPath(executable, &app) == errSecSuccess,
              SecTrustedApplicationCreateFromPath(cli.path, &tool) == errSecSuccess,
              let app, let tool else { return nil }
        let trusted = testAppOnly ? [app] : [app, tool]
        guard SecAccessCreate("iTERMiNAL API fixtures" as CFString, trusted as CFArray, &access) == errSecSuccess
        else { return nil }
        return access
    }

    static let apiSharedAccount =""")
    inject(keychain, "        let addStatus = perform(allowInteraction: true) { SecItemAdd(insert as CFDictionary, nil) }", """        guard let access = fixtureAccess() else { return false }
        insert.removeValue(forKey: kSecAttrAccessible as String)
        insert[kSecAttrAccess as String] = access
        let addStatus = perform(allowInteraction: true) { SecItemAdd(insert as CFDictionary, nil) }""")
    inject(app / "Settings/AppSettings.swift", "private let defaults = UserDefaults.standard",
           "private let defaults = APITestClock.defaults")
    access = app / "API/APIAccess.swift"
    text = access.read_text().replace("Date()", "APITestClock.wall").replace("clock.now", "APITestClock.monotonic")
    access.write_text(text.replace("        let clock = ContinuousClock()\n", "")
                      .replace("UserDefaults.standard", "APITestClock.defaults"))
    with (output / "build.log").open("w") as log:
        subprocess.run(["xcodegen", "generate"], cwd=source, stdout=log, stderr=subprocess.STDOUT, check=True)
        subprocess.run(["xcodebuild", "-project", "iTERMiNAL.xcodeproj", "-scheme", "iTERMiNAL",
                        "-configuration", "Debug", "-destination", "platform=macOS",
                        "-derivedDataPath", str(output / "derived"),
                        *([] if packages is None else ["-clonedSourcePackagesDirPath", str(packages)]),
                        "-jobs", "5", "ONLY_ACTIVE_ARCH=YES",
                        "PRODUCT_BUNDLE_IDENTIFIER=com.jupiterjvck.iterminal.apitest", "build"],
                       cwd=source, stdout=log, stderr=subprocess.STDOUT, check=True)
    return output / "derived/Build/Products/Debug/iTERMiNAL.app"


class Profile:
    def __init__(self, path, bundle):
        self.path = path
        self.binary = bundle / "Contents/MacOS/iTERMiNAL"
        self.cli = bundle / "Contents/Resources/iterminalctl"
        self.support = path / "Library/Application Support/iTERMiNAL"
        self.support.mkdir(parents=True)
        self.sock = self.support / "api.sock"
        self.mirror = self.support / "api.token"
        self.fixture_service = f"iTERMiNAL.tests.{uuid.uuid4()}"
        self.env = {
            **os.environ, "CFFIXED_USER_HOME": str(path),
            "ITERMINAL_API_TEST_PROFILE": str(path),
            "ITERMINAL_API_TEST_SERVICE": self.fixture_service,
        }
        self.proc = None
        self.keys = {"local-api-token"}

    def start(self):
        with (self.path / "app.log").open("a") as log:
            self.proc = subprocess.Popen([str(self.binary), "-ApplePersistenceIgnoreState", "YES",
                                          "-shellPath", "/bin/sh", "-defaultDirectory", str(self.path),
                                          "-shellIntegration", "NO", "-restoreSession", "YES"],
                                         env=self.env, stdout=log, stderr=subprocess.STDOUT)
        self.control("status")

    def control(self, action, **arguments):
        request = self.path / "request.json"
        stage = request.with_suffix(".tmp")
        stage.write_text(json.dumps({"action": action, **arguments}))
        stage.replace(request)
        response = self.path / "response.json"
        error = self.path / "fixture-error.txt"
        for _ in range(500):
            if error.exists():
                raise RuntimeError(error.read_text())
            if response.exists():
                value = json.loads(response.read_text())
                response.unlink()
                return value
            if self.proc.poll() is not None:
                raise RuntimeError(f"Test app exited. See {self.path / 'app.log'}")
            time.sleep(.025)
        raise RuntimeError(f"No response for {action}. See {self.path / 'app.log'}")

    def stop(self):
        if self.proc is not None and self.proc.poll() is None:
            try:
                self.control("quit")
                self.proc.wait(timeout=12)
            except (RuntimeError, subprocess.TimeoutExpired):
                self.proc.terminate()
                try:
                    self.proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    self.proc.kill()
                    self.proc.wait(timeout=5)
        self.proc = None

    def connect(self):
        client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        client.settimeout(5)
        client.connect(str(self.sock))
        return client

    def request(self, command, token, args=None, ok=True):
        with self.connect() as client, client.makefile("rb") as stream:
            return exchange(client, stream, command, token, args, ok)

    def tool(self, command, *args, token=None, passed=True, timeout=10):
        options = ["--token-stdin"] if token else []
        done = subprocess.run([str(self.cli), command, "--raw", *args, *options],
                              input=(token + "\n") if token else "", capture_output=True,
                              text=True, env=self.env, timeout=timeout)
        assert (done.returncode == 0) is passed, (command, done.returncode, done.stderr)
        return json.loads(done.stdout) if done.stdout else {}


def exchange(client, stream, command, token, args=None, ok=True):
    client.sendall(json.dumps({"id": "test", "command": command, "token": token,
                               "params": args or {}}).encode() + b"\n")
    result = json.loads(stream.readline())
    assert result["ok"] is ok, (command, result)
    return result.get("result", result)


def test(p, interactive_keychain):
    p.mirror.write_text("unused-legacy-fixture")
    p.start()
    status = p.control("status")
    assert not p.mirror.exists() and not p.sock.exists(), status
    p.control("enable")
    assert not p.mirror.exists() and stat.S_IMODE(p.sock.stat().st_mode) == 0o600
    assert stat.S_IMODE(p.support.stat().st_mode) == 0o700
    shared = p.control("shared")["token"]
    assert shared
    assert p.tool("ping", token=shared)["ok"]
    print("Disabled launch, owner-only socket, Keychain-only setup and explicit CLI access passed.", flush=True)
    assert not p.tool("ping", "--client", str(uuid.uuid4()), "--no-keychain-prompt", passed=False)
    if interactive_keychain:
        assert p.tool("ping", "--keychain", timeout=60)["ok"]
    app_only = p.control("newAppOnlyGrant")
    p.keys.add("local-api-client." + app_only["id"])
    p.request("ping", app_only["token"])
    assert not p.tool("ping", "--client", app_only["id"], "--no-keychain-prompt", passed=False)
    p.request("ping", "invalid-test-secret", ok=False)
    p.request("tab.create", shared, ok=False)
    p.control("sharedAccess", value="on")
    p.request("workspace.list", shared)
    p.control("sharedAccess", value="off")
    p.request("workspace.list", shared, ok=False)
    p.control("mirror", value="on")
    assert stat.S_IMODE(p.mirror.stat().st_mode) == 0o600
    assert p.tool("ping")["ok"]
    p.control("disable")
    assert not p.mirror.exists() and not p.sock.exists()
    p.control("enable")
    assert p.mirror.exists() and p.tool("ping")["ok"]
    p.control("mirror", value="off")
    assert not p.mirror.exists()
    p.mirror.mkdir()
    p.control("disable")
    assert "Could not remove api.token" in p.control("status")["status"]
    p.control("enable")
    p.request("ping", shared, ok=False)
    p.mirror.rmdir()
    p.control("disable")
    p.control("enable")
    p.request("ping", shared)
    print("Mirror migration, cleanup failure reporting, and legacy re-enable passed.", flush=True)

    setup = p.control("setup")
    p.keys.update("local-api-client." + setup[name]["id"] for name in ("first", "second", "expiry", "global"))
    first, second, expires, global_client = (setup[k]["token"] for k in ("first", "second", "expiry", "global"))
    scope = setup["workspaceA"]
    assert [item["id"] for item in p.request("workspace.list", first)["workspaces"]] == [scope]
    assert [item["id"] for item in p.request("tab.list", first)["tabs"]] == [setup["tabA"]]
    assert "host.exec" not in p.request("help", first)["commands"]
    cli_tabs = (p.tool("tab.list", "--client", setup["first"]["id"], timeout=60) if interactive_keychain
                else p.tool("tab.list", token=first))
    assert [t["id"] for t in cli_tabs["result"]["tabs"]] == [setup["tabA"]]
    p.request("tab.select", first, {"id": setup["tabB"]}, ok=False)
    p.request("terminal.capture", first, {"session": setup["sessionB"]}, ok=False)
    p.request("terminal.capture", first, {"session": "Unknown"}, ok=False)
    p.request("tab.create", first, {"workspace": setup["workspaceB"]}, ok=False)
    p.request("browser.open", first, ok=False)
    p.control("allowBrowser")
    p.request("browser.navigate", first, {"pane": "panel", "url": "about:blank"}, ok=False)
    pane = p.request("browser.open", first)["pane"]
    p.request("browser.screenshot", first, {"pane": pane, "path": str(p.path / "unexpected.png")}, ok=False)
    assert not (p.path / "unexpected.png").exists()
    p.request("terminal.send", first, {"text": "unused-fixture-payload"}, ok=False)
    p.control("allowTerminal")
    p.request("terminal.send", first, {"text": ""})
    p.request("host.exec", first, {"host": "missing"}, ok=False)
    p.request("host.exec", global_client, {"host": "missing"}, ok=False)
    assert p.request("files.list", global_client, {"path": str(p.path)})["items"]
    p.request("subscribe", first, {"events": ["tool.started"]}, ok=False)

    with ExitStack() as stack:
        a, b, e = [stack.enter_context(p.connect()) for _ in range(3)]
        ra, rb, re = [stack.enter_context(client.makefile("rb")) for client in (a,b,e)]
        for connection, reader, token in [(a,ra,first),(b,rb,second),(e,re,expires)]:
            exchange(connection, reader, "subscribe", token, {"events": ["tab.created"]})
        assert p.control("status")["clients"] >= 3
        p.request("tab.create", first)
        assert json.loads(ra.readline())["data"]["workspace"] == scope
        assert json.loads(re.readline())["data"]["workspace"] == scope
        # The other workspace receives a normal response, with no intervening event.
        exchange(b, rb, "ping", second)
        waiting = stack.enter_context(p.connect())
        queue = [
            {"command": "browser.wait", "token": first, "params": {"pane": pane, "selector": "#never-in-fixture", "timeout": 20}},
            {"command": "tab.create", "token": first},
        ]
        waiting.sendall(b"".join(json.dumps(request).encode() + b"\n" for request in queue))
        for _ in range(25):
            queued_status = p.control("status")
            if queued_status["inFlight"]:
                break
        assert queued_status["inFlight"] >= 1
        p.control("disconnect", id=setup["first"]["id"])
        assert ra.readline() == b"" and waiting.recv(1) == b""
        assert p.control("status")["tabs"] == queued_status["tabs"]
        p.request("ping", first, ok=False)
        exchange(b, rb, "ping", second)
        p.control("advanceMonotonic", seconds="601")
        assert re.readline() == b"" and rb.readline() == b""
        p.request("ping", expires, ok=False)

    print("Workspace isolation, live streams, revocation of queued work, and simulated wake expiry passed.", flush=True)
    p.control("advanceMonotonic", seconds="0")
    wall = p.control("newClockGrant")
    p.keys.add("local-api-client." + wall["id"])
    with p.connect() as conn, conn.makefile("rb") as stream:
        exchange(conn, stream, "subscribe", wall["token"])
        p.control("advanceWall", seconds="601")
        assert stream.readline() == b""
        p.request("ping", wall["token"], ok=False)
    p.control("advanceWall", seconds="0")
    assert p.control("rotate")["ok"]
    p.request("ping", shared, ok=False)
    assert "unused-fixture-payload" not in json.dumps(p.control("status")["activity"])
    assert "invalid-test-secret" not in json.dumps(p.control("status")["activity"])

    persisted = p.control("newClockGrant")
    p.keys.add("local-api-client." + persisted["id"])
    assert p.control("status")["automationSchedules"] == 1
    p.control("stop")
    assert p.control("status")["automationSchedules"] == 0
    assert not p.sock.exists()
    p.stop()
    p.start()
    status = p.control("status")
    assert status["stopped"] and not status["running"] and status["automationSchedules"] == 0
    p.control("resume")
    assert p.control("status")["running"] and p.control("status")["automationSchedules"] == 1
    p.request("ping", expires, ok=False)
    p.request("ping", persisted["token"])
    p.request("ping", p.control("shared")["token"])
    p.control("cleanup")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--packages", type=Path)
    parser.add_argument("--app", type=Path, help="Reuse a build produced by this test")
    parser.add_argument("--interactive-keychain", action="store_true",
                        help="Also allow macOS to prompt for CLI permission to read the test credentials")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, mode=0o700)
    bundle = args.app or build(output, args.packages.resolve() if args.packages else None)
    plist = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    assert plist["CFBundleIdentifier"] == "com.jupiterjvck.iterminal.apitest"
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(bundle)], check=True)
    # Unix socket paths have a platform length limit.
    profile = Profile(Path(tempfile.mkdtemp(prefix="itapi-", dir="/private/tmp")), bundle)
    print(f"Test profile {profile.path}", flush=True)
    try:
        test(profile, args.interactive_keychain)
        print("Native API lifecycle, CLI, scope, streams, clocks, and emergency-stop checks passed.")
        if args.interactive_keychain:
            print("Interactive CLI Keychain reads passed.")
    finally:
        try:
            if profile.proc is not None and profile.proc.poll() is None:
                try:
                    profile.control("cleanup")
                finally:
                    profile.stop()
        finally:
            shutil.copyfile(profile.path / "app.log", output / "app.log")
            for key in profile.keys:
                subprocess.run(["/usr/bin/security", "delete-generic-password", "-s", profile.fixture_service, "-a", key],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            shutil.rmtree(profile.path)


if __name__ == "__main__":
    main()
