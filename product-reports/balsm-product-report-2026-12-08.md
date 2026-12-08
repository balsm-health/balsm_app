# Balsm Product Report: 1–7 Dec 2026 (vs 24–30 Nov)

PostHog project **Balsm App** (id 286220, EU). Window: the last 7 complete Cairo days, **Tue 1 Dec – Mon 7 Dec 2026**, compared with **24–30 Nov**. Timezone is Africa/Cairo (the project itself is set to UTC, and every query converts). 30-day context covers 8 Nov – 7 Dec. **Dec 6–7 are preliminary** because of offline batching.

> **Read this first.** About 75% of the users PostHog shows this week are our own dev, staging, CI and simulator builds plus app-store review devices. The internal cohort matches **0 people**, so nothing has been filtering them out. Every number below uses the *clean* filter in the Appendix (A3). After that filter, real usage is very small and almost every comparison is **too little data**. This report is mostly about measurement, not product verdicts.

## 1. Executive summary

- **Real usage is tiny and fell:** 52 real-device users this week (81 the week before, −36%), and only **1** of them did a core health action (4 the week before). Every other "core action" in PostHog came from simulators and test builds.
- **Biggest problem: analytics is polluted and fragmented.** Test traffic is not excluded. 966 of the ~1,000 people seen in 30 days appear on one day only, because anonymous IDs reset. `screen_view.route` is always `/`. So retention, funnels and screen-level analysis cannot be trusted yet.
- **Biggest win:** PHI scrubbing works. Every PHI-shaped property (medication name and id, profile field, language, country) arrives as `[redacted]`. 0.9.0 has had **zero** `app_error` events since it shipped.
- **0.9.0 verdict: ship (continue the rollout).** No regression we can detect. Users with rage clicks fell from 12.8% to 5.1%, but the sample is too small to call.
- **Top recommendation:** this week, tag every non-prod, CI and simulator build as internal (set `$internal_or_test_user`, or send them to a separate PostHog project) and stop the anonymous-ID churn. Until that is done, no growth or feature decision should rest on PostHog.

## 2. Critical

1. **PHI: none found.** No PHI values exist in events or person properties. Keys that look like PHI, such as `medication.added.name`/`medicationId`/`userId`, `dose.taken.medicationId`, `health_profile_updated.field_changed`/`user_id` and `disclosure_accepted.country_code`/`preferred_language`, all hold the single value `[redacted]`. The client scrubber does this; the only server transformation is GeoIP. *Watch item:* the keys are still sent, so they should be dropped at source (see §13).
2. **Broken filter: internal and test traffic counted as users.** [Cohort 254064](https://eu.posthog.com/project/286220/cohorts/254064) "Internal / Test users" depends on the person property `$internal_or_test_user`, which no person has, so it has **0 members**. With only that filter, this week shows 211 users and 19 core-active users. With dev/staging flavors, CI builds (`$app_build` > 1,000,000), iOS simulators (`$device_model = arm64`) and store-review farms (Huawei devices in CN/HK, Android in US) removed, it shows **52 users and 1 core-active user**.
3. **Broken identity: anonymous IDs do not persist.** Over 30 days, 966 of 998 persons were active on exactly one day. About 1,000 events are `propertyless`, against 96 `full` persons. New-vs-returning, retention, churn and funnels across sessions are unreliable.
4. **Broken screen tracking.** All 2,528 `screen_view` events in 30 days have `route = "/"` (only `push`/`pop` differ), so no feature screen can be measured. `$rageclick.$screen_name` is always `Flutter`.

## 3. KPI scorecard (clean filter)

No targets were configured for this run, so target status is **n/a** throughout.

| Metric | Current | Previous | Δ pp / Δ % | Significance | Note |
|---|---|---|---|---|---|
| Users with any event | 52 | 81 | −29 / −35.8% | too little data | inflated by ID resets |
| Identified users | 8 | 11 | −3 / −27% | too little data | |
| **North star: core-active users** | **1** | **4** | −3 / −75% | too little data | definition in A1 |
| Core-active share of users | 1.9% | 4.9% | −3.0 pp / −61% | too little data | |
| Installs (`Application Installed`) | 12 | 14 | −14% | too little data | |
| Signed in | 6 | 12 | −50% | too little data | |
| Sessions | 57 | 91 | −37% | too little data | ~4.2 events/session both weeks |
| Users with rage clicks | 2 | 7 | −71% | too little data | iOS only |
| Users with `app_error` | 0 | 1 | — | too little data | no app_error anywhere since 30 Nov 04:53 UTC |
| Egypt / GCC users | 30 / 12 | 41 / 38 | GCC −68% | too little data | GCC = SA in practice |

D7 retention, activation and crash-free users **cannot be computed** reliably (Critical #3). A partial view: of 32 *identified* new users (8–30 Nov), 2 (6%) returned on D1 and 7 (22%) within 7 days.

## 4. Version comparison (users grouped by first version, clean, 30 days)

| Metric | 0.1.0 (N-2) | 0.8.0 (N-1) | 0.9.0 (N) | Δ pp (N vs N-1) | Δ % | Sig. |
|---|---|---|---|---|---|---|
| Users | 5 | 235 | 78 | — | — | — |
| Disclosure accepted | — | 12.3% | 12.8% | +0.5 | +4% | too little data |
| Signed in | — | 14.0% | 12.8% | −1.2 | −9% | too little data |
| Opened a feature (quick log / check-in / nearby) | — | 10.2% | 5.1% | −5.1 | −50% | too little data (z≈1.4, ns) |
| Core action | — | 4.7% | 2.6% | −2.1 | −45% | too little data |
| Active on 2+ days | — | 6.0% | 2.6% | −3.4 | −57% | too little data |
| Rage-click users | — | 12.8% | 5.1% | −7.7 | −60% | too little data (z≈2.3 directional, but n<100) |
| `app_error` users | — | 1.3% | 0% | −1.3 | — | too little data |

- Release dates (first store build seen): 0.9.0 iOS on 27 Nov (builds 60/61), Android build 61 on 1 Dec. 0.8.0 store build is 29.
- **Caution:** the 0.8.0 cohort has had up to 30 days of exposure and 0.9.0 at most 11, so feature, core and multi-day rates are biased against 0.9.0. Android 0.9.0 is still preliminary (released fewer than 7 days ago).
- **No significant regression.** The sharp drop in errors and rage clicks on 0.9.0 fits the release fixing friction, but it could also be the error signal going silent (see §8 F4).
- **Verdict: ship / continue rollout.** **Update prompt:** 0.8.0 still serves 5 of 26 clean iOS users this week and more on Android, and 0.1.0 still has 2 Android users. 0.8.0 is only one version behind, so no forced prompt yet. Keep 0.1.0 on the optional-update path.

## 5. Platform comparison (clean)

| Metric | iOS | Android | Web | Desktop | Best→worst gap | Sig. |
|---|---|---|---|---|---|---|
| Users this week | 26 | 26 | 0 | 0 | — | — |
| 30d users (by first version) | 207 | 111 | 0 | 0 | — | — |
| Signed in (30d) | 14.5% | 11.7% | — | — | 2.8 pp | too little data |
| Core action (30d) | 3.4% | 6.3% | — | — | 2.9 pp | too little data |
| Check-in users (30d) | 7 | 12 | — | — | Android-led | too little data |
| Quick-log users (30d) | 15 | 3 | — | — | iOS-led | too little data |
| Rage-click users | 34 (30d) | 0 | — | — | not comparable | Android SDK does not emit `$rageclick` |

- **Web and desktop are not instrumented, or have no traffic.** There are no `posthog-js` events. macOS 0.8.0 was last seen 3 Nov. iPadOS has one device.
- Cross-platform users cannot be measured until identity works.
- There is no single weakest platform. The only visible asymmetry is check-in (Android) against quick log (iOS), on fewer than 20 users each.

## 6. Growth & engagement

- **Top of funnel (30d, store builds, person-level):** 318 users → 39 accepted the disclosure (12%) → 43 signed in (14%) → 28 opened a feature (9%) → 13 did a core action (4%). The largest drop is **app open → sign-in (~86% never sign in)**. That figure is inflated because people whose ID reset are counted again.
- **Acquisition source:** no UTM or `initial_utm_*` values arrived, so this is not measurable. Store installs are not visible in PostHog.
- **Search:** not instrumented (no search events). **Notifications:** not instrumented.
- **Churn risk:** cannot be computed (Critical #3).
- **Consent:** there is no analytics opt-out event, so the opt-out share is unknown. There were 2 `replay_consent_changed` events in 30 days.

## 7. Feature analytics (clean, 30 days)

**(a) Feature rating:** every feature was touched by **fewer than 30 users**, so every feature is **too little data** and no grade is issued. That applies to iOS, Android, web and desktop alike. This is the baseline for the next run.

**(b) Feature usage**, ranked (30d active = 318, inflated by ID resets):

| Feature | Users 30d | % of active | Uses/user | This wk / prev wk users | Top platform |
|---|---|---|---|---|---|
| Check-in | 19 | 6.0% | 5.5 | 2 / 3 | Android |
| Quick log | 18 | 5.7% | 2.9 | 0 / 4 | iOS |
| Health profile | 4 | 1.3% | 3.0 | 0 / 2 | iOS |
| Account deletion | 4 | 1.3% | 3.0 | 0 / 3 | iOS |
| Nearby / locate | 3 | 0.9% | 2.7 | 0 / 2 | iOS |
| Emergency QR | 1 | 0.3% | 4.0 | 1 / 0 | Android |
| Medications | 1 | 0.3% | 1.0 | 0 / 1 | Android |
| Records, family, pregnancy (Mother & Child), search | — | — | — | — | not instrumented |

**(c) Abandonment:**

| Flow | Started | Completed | Abandoned | Worst step |
|---|---|---|---|---|
| Check-in | 18 | 7 (39%); median 46 s | 10 at step 0 + 2 at step 2 = 12 (67%) | **step 0 → 1** (18 → 11) |
| Quick log | 18 opened | 2 saved (11%); median 9 s | 1 discarded (vital) | **open → pick item** (18 → 6) |
| Nearby | 3 users, 8 calls | all `found` | 0 denied | — |

**(d) Commerce:** not instrumented. **(e) Aha features:** cannot be determined (no reliable D7).

## 8. Findings

- **F1. Test traffic dominates PostHog** (confidence: high). This week, 159 of the 211 cohort-filtered users and 18 of 19 core-active users came from excluded sources. Simulators (`arm64`) alone produced 16 core-active users. Cause: dev, staging and CI builds report to the prod project, `flavor` is missing from about 78% of events, and the cohort property is never set.
- **F2. The sign-out spikes on 30 Nov and 4 Dec are QA, not patients** (high). On 4 Dec there were 33 sign-outs, almost all from a single iPhone 15 Pro (iPhone15,2, iOS 27.2.1) and a single Galaxy A17, across 10 CI builds installed that day. On 30 Nov, 16 sign-outs came from iPhone15,2 on store build 29. That is probably a team phone, but it is still counted.
- **F3. The 28 Nov spike (215 users) is store review** (high). 156 of those users were on Huawei models in CN/HK, reviewing the 0.9.0 submission.
- **F4. The error signal went silent after 30 Nov** (medium). There have been no `app_error` events on any version since 30 Nov 04:53 UTC. This may be genuine stability in 0.9.0, or reporting may have moved to Sentry. Verify in Sentry before calling 0.9.0 crash-free.
- **F5. Check-in loses 39% of starters before step 1** (low, n=18).

## 9. UX friction from session replays

**No usable recordings.** There are 650 replay sessions (8 Nov – 1 Dec), all with **0 s active time** and 0 clicks. They are stubs from the sign-in-only replay. Replay stopped on 1 Dec, which matches the consent-gated `session_replay_support` flag created that day. Nothing to watch.

## 10. Experiments & flags (read-only; no changes made)

- **Experiments:** none. **Surveys:** none exist, although surveys are enabled in the app.
- `sync` at 100% since 10 Oct: **clean up** (remove the flag check). `beta_banner` (0%, since 14 Oct) and `sync_care` (0%, since 10 Oct) are stale: **remove or schedule**.
- `mother_child` at 100% since 27 Nov: keep as a kill switch for one more release, then remove.
- `sign_in_google`, `sign_in_apple`, `account_delete_now` and `session_replay_support` are targeted by person property, which works as designed.

## 11. Recommendations (impact × confidence ÷ effort)

1. **Exclude internal traffic at source** (S). Problem: F1, Critical #2. Set the person property `$internal_or_test_user=true` for flavor ≠ prod, for CI builds and on simulators, or point non-prod builds at a separate PostHog project. Expected effect: user counts become trustworthy. Validate that cohort 254064 has more than 0 members and that next week's clean and unfiltered user counts are within 10% of each other.
2. **Fix anonymous-ID persistence** (M). Problem: Critical #3. Audit `Posthog().reset()` calls and persistence. Reset only on explicit sign-out or account switch, and keep the anonymous ID across launches. Expected effect: real D1/D7, funnels and churn. Validate that the share of one-day persons falls from 97% to below 70% within two weeks.
3. **Name every route** (S). Problem: Critical #4. Give GoRouter routes and sheets a `name` so `screen_view.route` reads like `app/<tab>`. Expected effect: feature reach and per-screen rage clicks. Validate that more than 0 `screen_view` events have a route other than `/` after the next release.
4. **Attach `flavor`/`brand` to every event** (S). Register them before the first capture, including native lifecycle events (currently missing on about 78% of events). Validate that missing `flavor` falls below 1%.
5. **Confirm the crash signal for 0.9.0** (S). Compare Sentry crash-free users with PostHog `app_error`.
6. **Check-in step 0** (S, after 1–3). Hypothesis: a shorter first step lifts start → step 1 from 61% to 80%. This needs at least 100 starters per arm, so it is not testable at current volume. Revisit once traffic is clean.

## 12. Follow-up on the last report

There is no previous report, so this run is the **baseline**. No earlier recommendations or feature grades exist to compare against.

## 13. Instrumentation gaps (no PHI)

- Drop at source the keys that are always `[redacted]`: `name`, `medicationId`, `userId`, `user_id`, `field_changed`, `country_code` and `preferred_language` on the events above. Replace them with non-PHI fields: `medication.added {source}`, `health_profile_updated {section}` (an enum such as `basics`/`contacts`), and `app_locale` (`ar`/`en`, as a super property).
- `analytics_consent_changed {enabled}`, to measure the opt-out share.
- `search_performed {source, count, result}` and `search_result_opened {source}`. No query text, because it may name a condition.
- `push_permission_result {result}`, `push_opened {type}`.
- `signup_started {source}`, `signup_completed {method}`, `onboarding_step_viewed {step}`, `onboarding_completed {duration_ms}`.
- Feature start events for records/documents, family and Mother & Child: `<feature>_opened {source}`, `<feature>_saved {type}`.
- Commerce, when it exists: `cart_item_added`, `cart_viewed`, `cart_item_removed`, `checkout_started`, `payment_started`, `payment_succeeded`, `payment_failed {reason, method}`, `payment_cancelled {step, method}`.

## 14. Questions for the team

1. Should dev, staging and CI builds report to PostHog at all, or go to a separate project?
2. Is the iPhone15,2 on store build 29 a team phone? If so, can it be added to the internal cohort?
3. Did crash reporting move from `app_error` to Sentry-only in 0.9.0?
4. Is replay meant to be fully off now unless a user consents to support replay?
5. What are the targets, the north-star definition, the known campaigns and the Discord role to tag? (These were not set for this run.)

---

## Appendix

**A1. Metric definitions.** The run configuration had no definitions, so these were chosen here; keep them fixed from now on.
- *Active user:* any event. *Core-active user:* performed one of `quick_log_saved`, `check_in_completed`, `checkIn.saved`, `medication.added`, `dose.taken`, `health_profile_updated`, `emergency_qr_token_minted`, `nearby_locate`.
- *Activated:* a core action within 7 days of first seen. Not computable (identity).
- *Churned:* active in the previous 30 days and inactive for the last 14. Not computable (identity).

**A2. Feature score formula** (fixed): Reach 30% + Frequency 20% + Completion 20% + Retention lift 20% (±20 pp cap) + Quality 10%. Each component is normalized 0–100 across features. Grades: A ≥ 80, B 65–79, C 50–64, D 35–49, F < 35. Fewer than 30 users means "too little data". This run, all features fall below 30 users, so no component scores were computed.

**A3. Filters applied to every query.** The person is excluded if, in any event since 1 Sep, it:
- is in cohort 254064, or
- has `flavor` in (dev, staging), or
- has `$app_build` > 1,000,000 (CI builds), or
- has `$device_model = 'arm64'` (iOS simulator / Mac), or
- has GeoIP country CN or HK, or
- is on Android with GeoIP country US (store-review farms).

Only `posthog-flutter` traffic exists. Windows are Cairo days in UTC terms: current 2026-11-30 22:00 → 2026-12-07 22:00, previous one week earlier.

**A4. Data-quality notes.**
- Ingestion lag is a median of 0 h, with outliers up to 372 h, which is offline batching.
- `flavor` and `brand` are missing on about 78% of events.
- Error types are obfuscated (`_gbb`, `_ZZa`), so symbol maps are needed.
- `$rageclick` carries no screen context.
- Project timezone is UTC, not Cairo.

**A5. Calendar.** 1–7 Dec 2026 has no Ramadan or Eid (Ramadan 2027 starts around early February) and no Egyptian public holiday. UAE National Day falls on 2 Dec. There are no PostHog annotations and no campaigns were provided.

**A6. Links.**
- [Project](https://eu.posthog.com/project/286220)
- [Internal cohort](https://eu.posthog.com/project/286220/cohorts/254064)
- [Feature flags](https://eu.posthog.com/project/286220/feature_flags)
- [Primary dashboard](https://eu.posthog.com/project/286220/dashboard/978958)
- [SQL editor](https://eu.posthog.com/project/286220/sql)

All figures come from HogQL queries run on 2026-12-08 against the `events`, `system.*` and `raw_session_replay_events` tables, using the A3 exclusion CTE. No queries or insights were saved, because this run is read-only.
