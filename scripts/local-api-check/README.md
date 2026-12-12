# Local scripting API checks

Run on macOS with Xcode, XcodeGen and an unlocked desktop.

```sh
python3 scripts/local-api-check/run.py --output build/api-check
python3 scripts/api-lists-check.py
```

The macOS runner stages a Debug build with a fixture helper. It uses a
disposable profile, separate bundle ID, and a unique Keychain service. It
checks the real socket protocol and bundled CLI, including auth failures,
Keychain and legacy mirror use, workspace isolation, stream ownership,
revocation, expiry, and persistence through relaunch. Clock and wake tests
inject test clocks and notifications without changing macOS time. The
production build does not include the fixture helper.

The test verifies the bundled CLI's signature, authentication using an
explicit credential, and unattended Keychain denial. Run with
`--interactive-keychain` to also test successful CLI reads directly from
Keychain. macOS can prompt in that mode. Production Keychain authorization
depends on macOS and the signing identity of the installed CLI. Use a new output directory for each run. To reuse the same
instrumented bundle, pass `--app` with its path and choose a new output directory.
