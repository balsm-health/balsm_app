# Claude Code Instructions

Read and follow the shared agent instructions in [.agents/AGENTS.md](./.agents/AGENTS.md) (imported below) and this repo's own [CODING_STANDARDS.md](./CODING_STANDARDS.md) (Dart style, melos structure, localization, performance). The org-wide copies in the sibling `Balsm-Core/agents/rules/` repo (AGENTS.md, CODING_STANDARDS.md) apply as well when that repo is checked out next to this one; when it is not, `.agents/AGENTS.md` and this repo's files are the source.

@.agents/AGENTS.md

## Patient-App-Specific Notes

- **This is the PHI-heaviest repo.** Health data (profiles, medications, dose
  history, records) lives ON-DEVICE ONLY (drift/SQLCipher) and never goes to
  the cloud; the one exception is field-encrypted DOB. Never log, print, or
  transmit PHI; never fabricate sample PHI in code or fixtures.
- Melos monorepo: `packages/core` (shared kernel) + bounded-context modules
  under `modules/` + `app/` shell. Modules depend on core, never on each
  other; cross-module reads go through core contracts/ports
  (`application/ports/` in each module).
- PHI persistence goes through the scoped data-source contracts
  (`ProfileDataSource` — partitioned by `health_profile_id`;
  `UserDataSource` — by account). Domain/application layers depend on the
  module's port, never on `Drift*` concretes.
- Flutter runs via **fvm** (`fvm flutter …`, `fvm dart …`); version pinned in `.fvmrc`.
- UI strings live in i69n bundles (`app/lib/balsm_app/i18n/*.json`, core's
  `localization/i18n/`); after editing JSON run `dart run build_runner build`
  in that package. No inline bilingual `ar ? … : …` ternaries.
- **Every code change adds a changelog note**, in the same change and without
  being asked: a pull request that touches shipped code under `app/`,
  `packages/` or `modules/` adds one file,
  `changelog.d/<pr or issue>.<group>[.major|.minor].md` (group: added,
  changed, fixed, removed, security), whose text is the changelog line ending
  with its ticket as a link,
  `([#99](https://github.com/balsm-health/balsm_app/issues/99))` (the PR's
  `/pull/` link when there is no issue). See `changelog.d/README.md` and
  `CODING_STANDARDS.md` §9.
- **Never change `version:` in `app/pubspec.yaml` or add lines to
  `CHANGELOG.md` in a pull request.** The Promote workflow collects the notes
  and raises the version when the team releases. CI's **Changelog note** check
  requires the note and refuses a changed version, and the Claude
  changelog-note workflow writes a missing note on the pull request. Never add a version to the live
  `app/web/version/<brand>.json` outside a release.
- A feature that may need switching off without a release goes behind a flag
  (`CODING_STANDARDS.md` §8, `docs/feature-flags.md`).
- Reference data comes from core value objects: `LanguageCode`,
  `CountryCode` (structural), `CountryRegistry` (account jurisdictions).
  No private country/language lists in screens.

## Working Rules for Agents

- **Plan first** for anything with 3+ steps or an architectural choice: write the plan, get it agreed, then edit.
- **Read [docs/agent-lessons.md](./docs/agent-lessons.md) before touching code.** After the user corrects you,
  add the lesson there as a rule (what went wrong → what to do instead) in the same change.
- **Prove it before calling it done**: in every package you touched run `fvm flutter analyze` (zero new issues,
  zero errors) and `fvm flutter test`; for app-shell changes also the root `test/` suites you affected. Say what you
  ran. Ask: would a staff engineer approve this PR?
- **Simplest change that fixes the root cause** — no workarounds, no speculative abstractions, touch as little as
  possible.
- **Follow `CODING_STANDARDS.md` §10–§16** (lints, widgets, RTL, colors/assets, type safety, accessibility,
  persistence/testing) for every new or touched line.
- **Accessibility ships with every UI change, unasked** (`CODING_STANDARDS.md` §15). Any change that adds or edits a
  screen, sheet, dialog or widget, in `app/`, `packages/core` or a module, includes in the same PR:
  - a screen-reader role, label and state for every control (button, selected, checked, toggled, expanded, slider
    value), label + value rows read as one node, titles as headings, decorative visuals excluded;
  - state in words, never colour alone; touch targets ≥ 48×48 dp; text contrast ≥ 4.5:1;
  - a spoken path for anything visual-only (chart summary, list alternative) and an announcement for silent changes
    (saved, deleted, step changed);
  - new spoken text localized in English and Arabic (i69n bundles, generated files regenerated);
  - a test under `app/test/a11y/` (or the module's `test/`) running the four guidelines (`textContrastGuideline`,
    `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`) with data and empty, plus
    checks for the roles and labels the screen promises.

  Never skip or narrow a guideline to make a test pass: fix the widget, or if a shared widget you don't own blocks
  it, fix the shared widget in the same PR. Brief every subagent with this rule.
- **Never without explicit confirmation**: `git push --force` to `main`/release branches, publishing or promoting
  a release, editing signing keys, keystores, certificates or production credentials, destructive `rm -rf`.
