"""PreToolUse hook for Bash: refuse `xcodebuild ... test` outside /tmp.

The unit tests run inside the app, so running them from the real tree would
touch the owner's own preferences, history and Keychain. They belong in the
copy made by ui-qa/mirror.sh. Exit 2 blocks the call and shows stderr to
Claude; exit 0 leaves the normal permission flow alone.

This reads the command text. It is a guard against a slip, not a sandbox: a
script that runs xcodebuild itself is not seen.
"""
import json
import os
import re
import shlex
import sys

ACTIONS = {"test", "test-without-building"}
WRAPPERS = {"env", "time", "command", "exec", "nohup", "caffeinate", "xcrun", "sudo",
            "then", "do", "else", "if", "!", "{"}
SHELLS = {"sh", "bash", "zsh"}
HEREDOC = re.compile(
    r"""^(?P<line>.*?<<-?[ \t]*(?P<q>['"]?)(?P<end>\w+)(?P=q).*)\n(?P<body>(?:.*\n)*?)\t*(?P=end)$""",
    re.M)


def in_tmp(path):
    return path is not None and os.path.realpath(path).startswith("/private/tmp/")


def resolve(path, cwd):
    """The folder `path` names from `cwd`, or None when the text cannot say."""
    if cwd is None and not path.startswith("/"):
        return None
    if "$" in path or "`" in path or path == "-":
        return None
    return os.path.normpath(os.path.join(cwd or "/", os.path.expanduser(path)))


def without_text(command):
    """Drop heredoc bodies, which are text (a commit message, a file), unless a shell runs them."""
    def keep(match):
        runs = re.search(r"\b(sh|bash|zsh)\b", match["line"])
        return match["line"] + ("\n" + match["body"] if runs else "")
    return HEREDOC.sub(keep, command)


def unsafe(command, cwd):
    """Whether any part of `command` runs the tests outside /tmp."""
    lexer = shlex.shlex(command.replace("\\\n", " "), posix=True, punctuation_chars=";&|()\n")
    lexer.whitespace = " \t\r"
    lexer.commenters = ""
    outer = []  # folders to return to when a ( ... ) closes
    words = []
    for token in [*lexer, ";"]:
        if token.strip(";&|()\n"):
            words.append(token)
            continue
        while words and (words[0] in WRAPPERS or re.match(r"\w+=", words[0])):
            words.pop(0)
        name = os.path.basename(words[0]) if words else ""
        if name == "cd":
            cwd = resolve(words[1] if len(words) > 1 else "~", cwd)
        elif name == "xcodebuild" and ACTIONS & set(words):
            projects = [words[i + 1] for i, w in enumerate(words[:-1])
                        if w in ("-project", "-workspace")]
            if not all(in_tmp(p) for p in [cwd, *(resolve(p, cwd) for p in projects)]):
                return True
        elif name in SHELLS and "-c" in words[:-1]:
            if unsafe(words[words.index("-c") + 1], cwd):
                return True
        words = []
        for mark in token:
            if mark == "(":
                outer.append(cwd)
            elif mark == ")" and outer:
                cwd = outer.pop()
    return False


event = json.load(sys.stdin)
command = without_text(event.get("tool_input", {}).get("command", ""))
try:
    blocked = unsafe(command, event.get("cwd"))
except ValueError:  # unbalanced quotes: judge by the words alone
    blocked = bool(re.search(r"\bxcodebuild\b.*\stest\b", command, re.S))
if blocked:
    print("Blocked: xcodebuild test outside /tmp would use the owner's real preferences, "
          "history and Keychain. Run ui-qa/mirror.sh \"$PWD\" /tmp/ws-<phase>, then "
          "cd /tmp/ws-<phase> && xcodebuild ... -skip-testing:UIQATests test, "
          "with the folder written out in full.", file=sys.stderr)
    sys.exit(2)
