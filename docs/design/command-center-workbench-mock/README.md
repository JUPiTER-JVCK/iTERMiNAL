# Command Center Workbench mock

Interactive HTML mock of the Command Center page with a bottom "Workbench" that
explains a command as it is typed: sentence, per-stage blueprint, and a
simulated preview on a made-up folder. Nothing is ever run.

- Open `workbench.html` through any static server (it fetches `data.json`).
- `python3 extract.py` regenerates `data.json` from `CommandCenterCuratedData.swift`
  and `CommandSpecs.swift`.
- `python3 build.py` assembles `workbench.html` from `style.css`, `body.html`,
  `engine.js`, `app.js`. `node test.js` checks the engine.
- `engine.js` is the reference for the Swift `CommandExplainer` port.
