# Agent Lessons

Rules learned from corrections. Every AI agent reads this before touching code (see `CLAUDE.md`), and adds an
entry in the same change whenever the user corrects it.

Format — one entry per lesson, newest first:

```
### <short rule title> (YYYY-MM-DD)
- **Mistake:** what was done wrong
- **Rule:** what to do instead, stated so it can be followed without context
```

---

### Stay in balsm_app; report other repos' bugs, don't fix them (2026-12-14)
- **Mistake:** reviewing Google/Apple sign-in, I found a bug in `Balsm-API-DotNet` (Apple's `account-deleted`
  event not handled), then switched that repo to a new branch and edited its handler, tests and changelog. The team
  only works in this repo.
- **Rule:** other repos next to this one (`Balsm-API-DotNet`, `website`, `Balsm-Core`) are read-only for agents
  working here: read them to check the contract (`git show origin/<branch>:<path>`), never switch their branch, edit,
  commit or push. Report what is wrong there, with file and line, for that repo's team to fix.

### No logical conditions in tests (2026-12-11)
- **Mistake:** to split text contrast out of the real-font sweeps, `ScreenHarness.verify` grew a
  `{bool textContrast = true}` flag checked with `if`, next to an existing `if (textScale >= largeTextScale)`, and the
  new sweep built its names with `highContrast ? … : …` / `ar ? 'ar' : 'en'`. A test that branches can silently skip
  the assertion it is meant to make.
- **Rule:** no `if`, ternary or other branching in tests or in the assertions of test helpers. Give each check its own
  method and have each test call exactly the checks it needs (`verifyLayout()`, `verifyNotCutShort()`,
  `verifyTapTargets()`, `verifyTextContrast()`); build parameterised test names from records
  (`for (final (language, ar) in [('en', false), ('ar', true)])`), and filter with `.where` rather than `if` in a loop.

### An `autoDispose` draft needs a holder that lives as long as the form (2026-11-27)
- **Mistake:** the add-member sheet kept its draft in an `autoDispose` family, but only the child bodies for the manual
  and found modes watched it. Switching to the scan mode left no listener, so the draft was disposed and the typed name
  was lost on the way back. The notifier tests passed because the test container held a listener for the whole run.
- **Rule:** the widget that owns a form (its `State`) holds its draft with `ref.listenManual(provider, (_, __) {})` or a
  `select` that never changes, not only the leaf widgets that read fields. A notifier test that listens for the whole run
  cannot see this; test a form that changes mode or step through the widget, or check it on a device. Related: a
  per-account provider that outlives the route (`mapViewProvider`, `careSearchProvider`) must `ref.watch(currentUserIdProvider)`
  so it resets on sign-out like the other per-account state; the same goes for any new session-long provider.

### An agreed plan is a go, not a stopping point (2026-11-27)
- **Mistake:** asked to replace data-bearing `setState` with Riverpod 3, I read the rules, classified all 486 calls,
  agreed the scope and PR shape with the user, then stopped and handed back a TODO and three questions. When asked
  "did we finish?", no call had been migrated.
- **Rule:** once the user has agreed scope and shape, execute it to the end in the same session. Open questions that
  have a safe default (keep existing behaviour, do not delete, do not add persistence) are decided by that default and
  listed in the PR body, not blocking. Report "done" only with the counts before and after and the analyze/test output.

### A signing-team change moves the iOS keychain (2026-11-27)
- **Mistake:** for the App Store transfer I replaced the Apple Team ID everywhere (#171) and checked signing, entitlements
  and deep links, but not data. Keychain items are stored in an access group that starts with the Team ID, so builds of
  the new team cannot read the database key the old team's builds saved: the app could not open its database and hung
  after sign-in (#172), on the simulator and for every App Store user who updates.
- **Rule:** before changing the Team ID, bundle id, App ID prefix or keychain/app-group entitlements, list what the app
  keeps in the keychain (`SecureStorageWrapper`, the database and vault keys, sessions) and say what happens to each on
  an installed copy that updates. Test it by installing the old build, then the new one over it, before merging.

### Check the Riverpod 3 rules before touching a provider (2026-11-25)
- **Mistake:** I fixed a failing record test as "a stale assertion" and wrote `await _ref.refresh(...)` with no disposed
  check, without first reading what Riverpod 3 changed. The user had to remind me the project is on Riverpod 3. The
  failing test was a real bug: Riverpod 3 filters provider updates with `==`, and `RecordDocument` defined `==` as
  "same id", so an edit never reached the detail screen.
- **Rule:** before changing a provider, a notifier or a test that reads one, read CODING_STANDARDS §7 and the
  package's `CHANGELOG.md` (`~/.pub-cache/hosted/pub.dev/riverpod-<version>/`) for the behaviour involved: `==`
  filtering, `Ref.mounted` after every `await`, `ProviderException`, retry, pausing. A test that fails after the
  Riverpod 3 upgrade is a suspect for one of these before it is a stale assertion; reproduce it without widgets first.
  Do not add `riverpod_generator`/`riverpod_annotation`: the generator needs `analyzer >=13`, which the
  `balsm_boundary_lint` and `drift_dev` pins block. Write `Notifier`s by hand.

### Name for the reader, not for the source file (2026-11-22)
- **Mistake:** the colour roles `fg1…fg4` and the `…Bg` suffix were carried over from the prototype's CSS variables. They
  are the app's most-used colours and still say nothing without the stylesheet.
- **Rule:** a token name states its role in words (`textPrimary`, `dangerBackground`), never a rank number or an
  abbreviation. Do this when porting, not as a later cleanup.

### Port names from the design source, don't transliterate them (2026-11-22)
- **Mistake:** the CSS scale `--pt-2xs … --pt-4xl` was ported as `FS.xs2 … FS.xl4` because Dart names cannot start with a
  digit. The result reads backwards (`xs2` is smaller than `xs`, `xl2` larger than `xl`) and `FS` says nothing.
- **Rule:** when a source name cannot be used as is, redesign the name for Dart (ordered scale or role names, a full
  class name) instead of shuffling characters. Check that a scale reads small to large in one direction.

### A bad name usually means a bad shape — fix the shape, not the label (2026-11-22)
- **Mistake:** the user said the one-letter token class `T` needed a better name. I renamed it to `AppTokens`, which was
  still a single catch-all class holding colours, radii, shadows, layout and three features' palettes.
- **Rule:** when asked for a better name for something that holds unrelated things, split it by responsibility first
  (one class and file per concern, feature palettes in their own class) and name each part for what it is. A rename
  that leaves the grab-bag intact is not an answer. If the scope of the request is unclear ("this class" vs "this
  file"), ask before applying a repo-wide rename.

### The state rule existed but nothing enforced it, so `setState` crept in (2026-11-22)
- **Mistake:** CODING_STANDARDS §7 already limited `setState` to view-local state, yet ~500 calls had accumulated,
  including picker results and form drafts. The random-input e2e then found `setState() called after dispose()` in three
  sheets, because a picker answered after the sheet closed. I fixed each with `if (mounted)` and moved on, treating a
  design problem as three isolated bugs.
- **Rule:** when a bug class appears in several places, name the rule it breaks and say whether anything enforces it. Data
  that arrives through an `await` belongs in a provider; a `setState` after an `await` needs a `mounted` guard. Do not
  add new `setState` for data; migrate a screen's state when touching it. Propose enforcement (a lint with a baseline)
  instead of relying on the sentence in the standards.

- **Rule (2026-12-06, replaces the 2026-12-04 no-`for` rule):** converting every loop (#198) made side-effect code harder to read: futures folded together, `Future.forEach` closures with `continue` turned into `return`, local functions declared only to satisfy the `forEach` lint. Use collection methods for transforms that build a new value; use `for-in` for side effects (sequential awaits, writes, disposals, test registration, early exits); collection-`for`/`if` in literals is fine. `.forEach` only with an existing tear-off. See `CODING_STANDARDS.md` §2. Brief every subagent with this rule.

- **Rule (2026-12-06):** the user asked for accessibility in every change after #200 found whole features (meds,
  logging, profile, settings, the body map) that TalkBack / VoiceOver could not use, plus ~15 contrast failures and
  many sub-48dp targets that no test had looked at. Treat accessibility as part of "done" for any UI change, not a
  later pass: add roles, labels, state and a guideline test in the same PR (see `CLAUDE.md`, Working Rules, and
  `CODING_STANDARDS.md` §15). Nested `Semantics` that set the same flag don't merge — use the shared widgets'
  `button:` / `semanticLabel:` parameters or wrap the call site, not both.

- **Rule (2026-12-13):** on #213 the user rejected suggested wording that was longer than the original, Arabic that
  only Egyptians use (`ألية`, `صورة دم`, `السونار`), formal Arabic (`صراحةً`, `لا تتم جدولة`), and a vague status
  (`كل شيء يعمل`). For any copy change: keep the new text within the original length + 10%; write simple, everyday
  Arabic that every Arab reader understands the same way; check each word for a second reading (unvowelled `أُخذ`,
  `مرفق`, `قادم` for a due dose); and have a doctor confirm medical words before they ship.


- **Rule (2026-12-21):** the first store upload under the `YYDDDHHMM` build-number scheme (the 0.10.0 alpha,
  `263542023`) went to TestFlight without anyone checking the numbers the stores already held, and a store never
  takes a smaller build number back (App Store Connect per version; Play and AppGallery for the app). Before any run
  that uploads to a store with a new numbering, version or channel, say the build number it will carry and what
  each store already holds, and get the user's go. Staging builds never go to a store.

- **Rule (2026-12-27):** about 720 screenshots and logs of cloud backup test runs were committed under
  `docs/qa/evidence/` and pushed, which buried the pull request (77 MB, in a public repo). Never commit screenshots,
  recordings or logs of a test run, nor renders of the design: they stay in the git-ignored `docs/qa/evidence/`.
  Commit the test, its steps and a short written result, link the design, and put a few key images in the pull
  request description. Golden images that a test compares against are the exception. When a push is unusually large,
  stop and ask what is in it instead of finding a way to get it through.

- **Rule (2026-12-27):** own-cloud sync marks a touched **row**, and the code stamped every field of it "changed now". On
  a phone that had just joined, one edit therefore beat the other phone's newer values, and blanks erased them. A mark
  is evidence that something was touched, never that a value changed: give a value a new time only when another value
  was known there before, and test "never filled in" and "cleared on purpose" as two cases.

- **Rule (2026-12-27):** several sync tests passed without proving their names: "both phones agree" held with both
  empty, "deletes nothing on the other phone" never read that phone, and the random test only checked that phones agree,
  which they also do after losing the same data. A test reads the very thing its name claims, compares it with exact
  contents, and is seen to fail on the broken code before it counts as proof or ticks a box in a plan.

- **Rule (2026-12-28):** CloudKit ended a refused save as a success of the whole operation and gave the reason only in
  the per-record block, so iCloud sync never made its zone and could not store anything, while every test on a pretend
  cloud passed. In every `CKModify…Operation` keep the per-item failure and answer with it first, and run the gated test
  against real iCloud (`app/integration_test/patrol/own_sync/`) before a change to the plugin counts as working.

- **Rule (2026-12-28):** the hint under the cloud list came, went and grew with every tick, and the sheet is as high as
  its content, so everything jumped under the user's finger. Text that changes while the patient chooses keeps its room
  from the start (`OwnSyncSteadyText`), a sheet whose content changes while it is open keeps its height
  (`StorageSheetChrome.isSteady`), and a test compares the position of what is tapped before and after.

- **Rule (2026-12-28):** forms compared what they hold with the stored value to see what the patient touched, but showed
  it rounded, or had opened empty, so an untouched field counted as typed and overwrote the other phone's. Compare with
  what the form itself showed when it opened, and test with a stored value finer than the form shows.

- **Rule (2026-12-28):** using a code read the copy's first object and wrote it back later, and so undid a password
  changed in between. What is read and written again in a cloud is checked once more after the write, or the short-lived
  part gets an object of its own; the test lets the other phone act before every call.

- **Rule (2026-12-28):** rows the design does not have ("Sync now", "Profiles and data" on a cloud's page) were added
  without saying so, and the user found them on the phone. Before adding a control, look for the same one on that screen
  or one step back; if the design has no place for something needed, name it as an addition when reporting.
- **A design section is one section.** The cloud page had sync's own rows, a status line and a second heading around the
  design's "Syncing here". Before calling a screen done, put its headings, rows and buttons beside the design's, in order;
  anything extra is left out, or asked about first.
- **Show where data is, not where it will go.** A record just added had the cloud's icon, because the icon followed the
  chosen location. A place mark names this device, and a cloud only once the item, as it is now and with its file, has
  reached it (`recordClouds`).
