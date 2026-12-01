# Balsm Product Report — 24–30 Nov 2026 (vs 17–23 Nov)

PostHog project **Balsm App** (286220, EU). Timezone Africa/Cairo. Run date 1 Dec 2026.
Filters on every query: internal/test cohort 254064 excluded, **plus** emulators/simulators, TestFlight builds, sideloaded builds and non-MENA/GCC geo (store-review and device-farm traffic) excluded. See Appendix for why the extra filters were needed.

> **Read this first:** the real audience is tiny — ~19 devices / 56 person IDs in the current week. Every comparison below is **"too little data"** (< 100 users per group) under our significance rule. Treat numbers as directional; the main output of this report is the **data-quality fixes**, not product verdicts.

## 1. Executive summary

- **State:** real usage is very small and flat-to-down: 56 person IDs (≈19 devices) this week vs 75 (≈23) last week; only **4 people did a core action** (north-star, provisional definition). Over 90% of raw PostHog traffic is not patients (simulators, Huawei/OnePlus test farms, TestFlight).
- **Biggest win:** v0.9.0 (Mother & Child, first seen 27 Nov) shows **zero real-user errors** in its first 4 days and sign-in conversion no worse than 0.8.0 (22.7% vs 18.8%, too little data).
- **Biggest problem:** **analytics can't answer the founder's questions yet** — the internal-user cohort has 0 members, `Application Installed` lands on an orphan person (only 1 of 303 installers links to later activity), sign-out spawns new person IDs (~3 person IDs per real device), every `screen_view` has route `/`, and error types are obfuscated.
- **Latest version verdict:** **Ship / continue rollout of 0.9.0** — no regression signal; data is preliminary (< 3 days old for most of the window, n = 22 new users).
- **Top recommendation:** this week, fix identity + exclusions (populate the internal cohort, stop resetting the PostHog distinct ID on sign-out, send `Application Installed` after the SDK has its persisted ID) so next week's numbers are trustworthy.

## 2. Critical

1. **PHI check — no leak found (verified).** Candidate fields: `medication.added.name` (55/55 events carry the scrubbed value `[redacted]`), `health_profile_updated.field_changed` (137/137 `[redacted]`), `app_error.log_message` (only 3 distinct generic framework strings, no personal data). Values were not reproduced here. Note: `medication.added` and `health_profile_updated` still send an internal account ID (`userId`/`user_id`) — pseudonymous, not PHI, but redundant with the PostHog person.
2. **Tracking broken / misleading (high impact on every metric):**
   - Internal/test cohort **254064 has 0 members** — the standard test-account filter excludes nobody.
   - Non-patient traffic dominates: this week 156 person IDs from sideloaded Huawei devices in CN/HK on 0.9.0 (store review farms), 31 from a single OnePlus model in the US (Play pre-launch style), and last week **278 iOS-simulator person IDs** in Egypt (likely CI/dev). Unfiltered, "users" would read 330 this week vs 354 last — almost all noise.
   - **Identity split:** 169 of 303 `Application Installed` persons (60d) have no other event, and only **1** of them ever signs in. Approx. 56 person IDs map to ~19 devices this week.
   - `screen_view` carries route `/` on 100% of events → no screen-level funnels or paths possible.
   - `app_error.type` is obfuscated (`_gbb`, `Mka`, …) → errors can't be triaged by type from PostHog.
3. No crash spike among real users (0 `app_error` events this week after filters).

## 3. KPI scorecard (real-user filter; targets not configured)

| Metric | 24–30 Nov | 17–23 Nov | Δ pp / Δ % | Significance | Target status | Note |
|---|---|---|---|---|---|---|
| North-star: persons doing a core action | 4 | 5 | −1 / −20% | too little data | n/a (no target set) | ≈5 devices both weeks |
| Active persons (any event) | 56 | 75 | −25.3% | too little data | n/a | ≈19 vs 23 devices (−17%) |
| New persons (first seen) | 38 | 59 | −35.6% | too little data | n/a | last 2 days preliminary |
| Sign-in conversion (new persons) | 21.1% (8/38) | 18.6% (11/59) | +2.4 pp / +12.9% | too little data (p=0.77) | n/a | sign-in is optional (offline-first) |
| Activation: core action ≤7d of first seen | 7.9% (3/38) | 8.5% (5/59) | −0.6 pp / −6.8% | too little data (p=0.92) | n/a | current cohort window incomplete |
| D7+ return (first seen 3–16 Nov vs Oct) | 3.8% (4/104) | 4.5% (13/292) | −0.7 pp / −15% | too little data | n/a | Oct cohort is the comparison |
| Persons with a rage click | 8.9% (5/56) | 16.0% (12/75) | −7.1 pp / −44% | too little data (p=0.23) | n/a | all on iOS 0.8.0, screen name `Flutter` |
| Persons hitting `session_expired` | 14.3% (8/56) | 13.3% (10/75) | +1.0 pp / +7% | too little data | n/a | high for a 2-week-old app |
| Real-user `app_error` events | 0 | 1 user | — | too little data | n/a | crash-free proxy |

Targets were not provided in the routine config, so on-track / at-risk / off-track can't be assigned.

## 4. Version comparison (users by first version seen)

| Metric | 0.1.0 (Oct cohort) | 0.8.0 (new 24–30 Nov) | 0.9.0 (new 24–30 Nov) | Δ pp (0.9 vs 0.8) | Δ % | Significance |
|---|---|---|---|---|---|---|
| New persons | 287 | 16 | 22 | — | — | — |
| Sign-in | 20.6% | 18.8% | 22.7% | +4.0 | +21% | too little data (p=0.77) |
| Core action ≤7d | 4.9% | 12.5% | 4.5% | −8.0 | −64% | too little data (2 vs 1 people) |
| D1 return | 3.1% | 0% | 4.5% | +4.5 | — | too little data |
| Real-user errors | — | 0 | 0 | 0 | — | — |

- 0.9.0 first seen 27 Nov 01:42 UTC (Android) / 02:37 (iOS); real users on it this week: 28 iOS, 4 Android person IDs. Its 198 Android person IDs are 94% Huawei-farm/US-farm traffic.
- No significant regression or improvement can be shown. The `mother_child` flag (created 27 Nov, 100% rollout) ships with 0.9.0 — no Mother & Child events exist yet to measure its adoption.
- **Verdict: ship (continue rollout).** No outdated version holds >10% of users while 2+ versions behind (0.1.0 has 0 real users this week; 0.8.0 is one behind with 26/56 person IDs — let the existing optional-update prompt work).

## 5. Platform comparison (new persons first seen 3–30 Nov)

| Metric | iOS | Android | Web | Desktop | Best→worst gap | Significance |
|---|---|---|---|---|---|---|
| New persons | 134 | 77 | 0 | 0 | — | — |
| Share of active persons (this week) | 80% (45/56) | 23% (13/56)* | — | — | — | — |
| Sign-in conversion | 23.1% | 11.7% | n/a | n/a | 11.4 pp | too little data (p=0.04) |
| Core action ≤7d | 4.5% | 9.1% | n/a | n/a | 4.6 pp | too little data (p=0.18) |
| D1 return | 3.0% | 3.9% | n/a | n/a | 0.9 pp | too little data |

*Overlap: a few person IDs appear on both OSes in different sessions.

- **The iOS/Android sign-in gap is a market effect, not a platform one:** iOS new users are 72% GCC (Saudi, Arabic locale), and GCC users sign in at 26.7% vs Egypt 11.8% (p=0.006, too little data) while Egypt users *activate* more (8.2% vs 4.0%). Android is almost all Egypt.
- **Web and desktop are not instrumented in this project** (no `posthog-js` events; 1 macOS person in early Nov). Cross-platform journeys can't be measured.
- Weakest platform for activation: **iOS (4.5% core action ≤7d)** — GCC users sign in but don't log anything. Focus: first-session guidance for Saudi Arabic users.

## 6. Growth & engagement

- **Top of funnel:** `Application Installed` can't be joined to later steps (identity split), so install → sign-in isn't measurable. First-seen → sign-in is 21.1% this week.
- **Acquisition source:** 100% of real Nov persons have no UTM/campaign value — attribution isn't working or no campaigns ran.
- **Search:** not instrumented (no search events). **Notifications:** no push permission/open events.
- **Check-in funnel (1–30 Nov, all non-simulator, n tiny):** started 19 → step 0 viewed 19 → step 1 12 (**−37%, biggest drop**) → step 2 11 → completed 8 (42% of starters). 10 people abandoned at step 0.
- **Churn risk:** can't use the 30/14-day definition reliably with fragmented person IDs; ≈5 devices did a core action in each of the last two weeks.
- **Consent:** 2 `replay_consent_changed` events (1 on, 1 off). There is no analytics opt-out event, so the share of opted-out users is unknown.

## 7. Findings

1. **Data is dominated by non-patients.** Unfiltered weekly "users" 330 vs real ≈19 devices. *Likely reason:* store review farms (AppGallery/Play) on new builds, simulator CI runs, and an empty internal cohort. *Confidence: high.*
2. **One device = ~3 person IDs.** 56 person IDs → ≈19 devices; Riyadh devices show up to 8 person IDs on one model. *Likely reason:* `reset()` on sign-out / session expiry plus installs captured before the persisted ID. *Confidence: high.*
3. **GCC users sign in, Egypt users log.** GCC sign-in 26.7% vs EG 11.8%; core-action 4.0% vs 8.2%. *Likely reason:* offline-first lets Egyptian users log without an account; GCC users may expect an account-first app. *Confidence: low (n ≈ 100 each).*
4. **Check-in step 0 → 1 loses ~37%.** *Likely reason:* step 0 asks too much before value is shown. *Confidence: low (19 starters).*
5. **`session_expired` hits ~14% of person IDs weekly.** *Likely reason:* short token lifetime or the expiry-on-reinstall path. *Confidence: medium.*

## 8. UX friction from session replays

5 recordings reviewed with Replay Vision ([rage clicks on iOS 0.8.0](https://eu.posthog.com/project/286220/replay/01a1f284-afdf-7d2b-ab44-300ccf67b4a3), [2](https://eu.posthog.com/project/286220/replay/01a21adc-1478-7cbc-9770-42ca9ecee9f4), [3](https://eu.posthog.com/project/286220/replay/01a2115a-3a66-7f1f-bdc4-20e78777e78a); check-in abandon [4](https://eu.posthog.com/project/286220/replay/01a21ca1-53ed-7d61-94ae-e024c89e6a23), [5](https://eu.posthog.com/project/286220/replay/01a204bf-ad4e-78f1-aecf-16af63ffdb76)). **All 5 had 0 s of recorded interaction** — replay is opt-in and masked to the sign-in screens only, so it can't show friction in the app itself. No concrete UX friction can be reported from replays this week.

## 9. Experiments & flags

- Experiments: **none**. Surveys: **none** exist (onboarding was completed, no survey created).
- `sync` — 100% since 10 Oct → **cleanup candidate** (remove flag, keep code path).
- `mother_child` — 100% since 27 Nov → keep for ~2 weeks as a kill switch, then clean up.
- `beta_banner` (0% since 14 Oct) and `sync_care` (0% since 10 Oct) → stale; decide ship or delete.
Recommendations only — nothing was changed.

## 10. Recommendations (impact × confidence ÷ effort)

1. **Populate the internal cohort and auto-exclude non-patients** (S). Add `$is_emulator`, `$is_testflight`, `$is_sideloaded` conditions and the team's accounts to cohort 254064 (or set `is_internal`). Solves: every metric. Validate: next week's unfiltered vs filtered counts should differ by < 10%.
2. **Fix identity** (M): don't call PostHog `reset()` on sign-out/session expiry; capture `Application Installed` after the persisted anonymous ID exists; `identify()` on sign-in. Solves: inflated users, broken install funnel, retention. Validate: person IDs per device → ~1.0; installers with a later event > 90%.
3. **Send real route names in `screen_view`** (S) and **upload Dart obfuscation symbols** / send unobfuscated error type (S). Solves: paths, screen funnels, error triage.
4. **Simplify check-in step 0** (M) once 1–3 land. Hypothesis: showing step 0 as a single tap raises check-in completion from 42% to 60%. Needs ≈ 100 starters per arm → not testable at current volume; ship and watch.
5. **GCC first-session nudge** (M): after Saudi users sign in, prompt one quick log. Metric: core action ≤7d for GCC (now 4.0%). Same sample caveat.

## 11. Follow-up on last report

No previous report was found (the previous-report location in the routine config is unset, and this container doesn't keep files). This is the baseline.

## 12. Instrumentation gaps (no PHI)

- `screen_view {route, previous_route}` with real go_router paths.
- `onboarding_step_viewed {step, step_name}`, `onboarding_completed {duration_ms}`.
- `push_permission_prompted {platform}`, `push_permission_result {granted}`, `notification_opened {type}`.
- `search_performed {surface, result_count_bucket}` (no query text), `search_result_tapped {position}`.
- `analytics_consent_changed {enabled}` to size the opted-out share.
- `sync_completed {result, duration_ms, items_bucket}` / `sync_failed {error_code}` for offline-sync health.
- `mother_child_*` journey events (opened, profile_created, entry_saved — kinds only).
- Web: add the PostHog web SDK with `$lib=posthog-js` and a `release` super property.
- Super properties `flavor`/`brand` are null on most events — set them on every event.

## 13. Questions for the team

- Is the Riyadh iOS cluster (≈13 devices, mostly Arabic) real patients, a pilot, or a tester group?
- Which accounts/devices are internal so they can go in cohort 254064?
- Did any marketing or outreach run in Nov? No UTM values were seen.
- What are the intended definitions and targets for active / activated / churned and the north-star?

## Appendix

**Metric definitions (provisional — the routine's placeholders were not filled; not redefined, just made explicit):**
- Core action = `checkIn.saved`, `check_in_completed`, `quick_log_saved`, `medication.added`, `dose.taken`, `dose.skipped`, `health_profile_updated`, `emergency_qr_token_minted`.
- Active user = person with ≥1 core action in the window (north-star). Activated = core action within 7 days of first seen. Churned (active prior 30d, inactive 14d) — **not computed**: person fragmentation makes it unreliable.
- New person = first event since 1 Oct in the window, excluding orphan install-only persons.
- Devices ≈ distinct (device model, OS version, screen size, city) — an estimate.

**Filters:** `person_id NOT IN COHORT 254064` (0 members), `$is_emulator != true`, `$is_testflight != true`, `$is_sideloaded != true`, `$geoip_country_code` in EG + Arab League/GCC. Windows: 24–30 Nov 2026 Cairo (23 Nov 22:00 → 30 Nov 22:00 UTC) vs 17–23 Nov. Note: the PostHog project timezone is UTC, not Africa/Cairo.

**Data quality:** 98% of events sent < 1 min after occurring; 0.5% arrive > 1 day late, so offline batching is minor. 0.9.0 is < 3 days old and 29–30 Nov are preliminary. `flavor`/`brand` super properties are mostly null.

**Calendar:** no Ramadan/Eid/national holiday in the window. No known campaigns (none configured). 0.9.0 release (Mother & Child, store pipeline) + `mother_child` flag at 100% on 27 Nov. No PostHog annotations exist.

**Not instrumented / empty:** web & desktop, search, push notifications, surveys, experiments, onboarding steps, acquisition source, web vitals/heatmaps (mobile only), usable replays.

**Links:** [Project](https://eu.posthog.com/project/286220) · [Patient journeys dashboard](https://eu.posthog.com/project/286220/dashboard) · [Replays](https://eu.posthog.com/project/286220/replay) · [Feature flags](https://eu.posthog.com/project/286220/feature_flags). All figures come from HogQL queries run on 1 Dec 2026 (not saved as insights, per the read-only rule).
