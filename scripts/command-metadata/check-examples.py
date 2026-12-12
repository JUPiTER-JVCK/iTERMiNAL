"""Ask zsh to parse each reference fixture independently without executing it."""

import json
import subprocess
import sys


def main():
    fixtures = json.load(sys.stdin)
    if not fixtures:
        raise SystemExit("No command examples were exported")

    failures = 0
    partial = 0
    for fixture in fixtures:
        label = f"{fixture['program']} example {fixture['index']}"
        result = subprocess.run(
            ["/bin/zsh", "-dfn"],
            input=fixture["command"] + "\n",
            text=True,
            capture_output=True,
            timeout=5,
        )
        if result.returncode:
            failures += 1
            print(f"{label}: {result.stderr.strip()}", file=sys.stderr)
        if fixture["limitations"]:
            partial += 1
            print(f"{label}: {', '.join(fixture['limitations'])}")

    print(f"{len(fixtures) - failures}/{len(fixtures)} examples parse in zsh; "
          f"{partial} have documented workbench limitations")
    return bool(failures)


if __name__ == "__main__":
    raise SystemExit(main())
