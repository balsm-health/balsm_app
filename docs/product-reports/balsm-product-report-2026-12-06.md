# Balsm Product Report: Sat 28 Nov – Fri 4 Dec 2026

*Patient app (Flutter), PostHog project "Balsm App" (286220, EU). Compared with Sat 21 – Fri 27 Nov 2026. Timezone Africa/Cairo. Generated 2026-12-06 by the scheduled analytics routine.*

> **Read this first.** The analytics can't yet measure real patients. About 70% of this week's "users" are person IDs created by **4 devices** signing in and out repeatedly, which looks like QA. The internal-user filter matches **0** people. The report's main finding is that measurement is broken. Behavioural numbers below are shown for completeness and should not drive product decisions.

## 1. Executive summary
- **State:** PostHog counted 232 active person IDs this week (87 last week). They came from only **~27 distinct devices** (device model + OS version + screen width). Core health actions came from **5 devices**, all iOS. That is too few to say anything about patient behaviour.
- **Biggest win:** the privacy redaction works. Medication names and IDs, dose IDs and times, the profile fields changed, check-in IDs, user IDs, emergency QR token IDs and the sign-in provider all arrive as `[redacted]`. No PHI was found in event or person properties.
- **Biggest problem:** one device produces many person IDs. On 20 Nov, 172 person IDs came from 4 devices; on 4 Dec, 65 came from 3 devices, with 33 sign-outs. The cohort "Internal / Test users" matches 0 people because nothing sets `$internal_or_test_user`. Every per-user metric (activation, retention, funnels, churn) is inflated and can't be trusted.
- **Latest version (0.9.0, iOS from 27 Nov, Android from 30 Nov):** too early to call, and too little data. No regression is visible. Errors and rage clicks are flat. Verdict: **continue the rollout (ship)**, reassess next week.
- **Top recommendation:** fix identity and internal tagging this week. Stop creating a new person on sign-out and session expiry, call identify on every sign-in, and set `$internal_or_test_user` on team devices and accounts. Until then, no KPI can be scored.

## 2. Critical
1. **PHI audit: none found.** I checked every custom key on 35 event types and on persons. The health-adjacent keys (`medication.added.name/medicationId/userId`, `dose.*.medicationId/doseEventId/scheduledAt`, `health_profile_updated.field_changed/user_id`, `checkIn.saved.checkInId`, `emergency_qr_token_minted.jti`) are all `[redacted]`. One residual risk: `app_error.log_message` is free text and is **not** redacted. A scan found 7 fixed code strings and no digit runs, emails or Arabic text, but it is an open channel (see §13).
2. **Tracking is broken for user-level analysis (high confidence).**
   - The 4 busiest devices account for 163 of 232 person IDs this week.
   - Over 30 days in Egypt on iOS: 508 person IDs, 69 installs, 9 device models.
   - Only 37 `$identify` events for 65 `user_signed_in` events this week.
   - The internal cohort (id 254064) matches 0 people.
3. **`screen_view` carries no screen name.** `route` is always `/` (`push`/`pop`), and `$screen_name` is empty. The `screen` super property and the `app/<tab>` names don't reach PostHog. Per-screen analysis, paths and feature screens can't be measured.
4. **The `flavor`/`brand` super properties are missing on ~81% of events** (30 days: 4,771 without them vs 1,129 with). So dev/staging builds can only be excluded when a person also sent a flavored event.

*No crash cluster:* `app_error` shows 14 events from 5 person IDs this week, all on 0.8.0 iOS (`_Exception` ×8, `_AssertionError` ×6). The last fatal (`StateError`) was on 26 Nov.

## 3. KPI scorecard
The run's settings left the targets and the north-star metric unset, so no target status is given. "Active" means at least one core action (definition in the Appendix). The percentage change for active person IDs is (232 − 87) ÷ 87 = **+167% relative**.

| Metric | This week | Last week | Δ | Significance | Status | Note |
|---|---|---|---|---|---|---|
| Person IDs with any event | 232 | 87 | +145 (+167%) | — | n/a | Inflated by identity resets |
| Distinct devices (fingerprint) | 27 | 14 | +13 (+93%) | too little data | n/a | Best proxy for reach |
| Core-active person IDs | 30 | 4 | +26 | too little data | n/a | From 5 devices (prev 4) |
| Installs (person IDs) | 30 | 18 | +12 (+67%) | too little data | n/a | Store installs aren't visible in PostHog |
| Sign-ins (events) | 65 | 19 | +46 | — | n/a | 51 sign-outs from 4 devices: QA pattern |
| Disclosure accepted (person IDs) | 36 | 16 | +20 | too little data | n/a | Onboarding proxy |
| `app_error` person IDs | 5 | 0 | +5 | too little data | n/a | 0.8.0 iOS only |
| Rage-click person IDs | 8 | 10 | −2 | too little data | n/a | — |
| D1/D7 retention, activation, churn | — | — | — | — | **can't compute** | Person fragmentation |

## 4. Version comparison
| Metric (this week) | 0.1.0 | 0.8.0 | 0.9.0 | Δ 0.9 vs 0.8 | Significance |
|---|---|---|---|---|---|
| Person IDs (iOS / Android) | 0 / 2 | 136 / 35 | 48 / 14 | — | — |
| Sign-ins (events) | — | 54 | 11 | — | too little data |
| Quick log saved (person IDs) | — | 7 | 1 | — | too little data |
| Check-ins started (person IDs) | — | 0 | 1 | — | too little data |
| `app_error` person IDs | — | 5 | 0 | — | too little data |
| Rage-click person IDs | — | 4 | 4 | — | too little data |

- **Regressions and improvements:** none can be detected. 0.9.0 is inside its 3-day preliminary window on Android (released 30 Nov). The `mother_child` flag went to 100% on 27 Nov, the same day 0.9.0 reached iOS, so the two can't be told apart.
- **Verdict: ship / continue the rollout.** There is no negative signal, and the evidence is weak.
- **Outdated versions:** 0.1.0 has 2 person IDs this week, below 10% of users. No update prompt is needed.
- A by-first-version cohort comparison can't be done while person IDs reset.

## 5. Platform comparison
| Metric (this week) | iOS | Android | Web | Desktop | Gap | Significance |
|---|---|---|---|---|---|---|
| Person IDs | 182 | 51 | 0 | 0 | — | — |
| Devices | 18 | 9 | 0 | 0 | — | — |
| Core-active devices | 5 | 0 | — | — | 5 | too little data |
| Check-in completion (30 days, person IDs) | 1 of 8 starters (13%) | 6 of 11 starters (55%) | — | — | 42 pp | too little data |

- **Web and desktop send no events.** In the last 60 days the only non-mobile traffic was 2 macOS person IDs on 0.1.0 (17 Oct), and there was no `posthog-js` traffic at all. Either analytics is off on those platforms or they have no users. Worth confirming.
- **Weakest platform: Android.** It had 0 core actions this week. Over 30 days, though, Android completes check-ins better than iOS (6 of 11 starters vs 1 of 8). All 9 iOS abandons happened at step 0 (low confidence, tiny sample).
- **Cross-platform users:** can't be measured while person IDs fragment.
- **Markets:** after exclusions, traffic is EG, SA and IQ. GCC vs Egypt and ar vs en comparisons are omitted because the samples are too small.

## 6. Growth & engagement
- **Top of funnel this week (person IDs):** 30 installs → 36 disclosure accepted → 52 signed in. The steps go up, not down, because of the identity resets. A conversion rate can't be stated.
- **Search, notifications and push opt-in:** not instrumented. There is a `quick_log_searched` event in the code docs, but none has been received.
- **Churn risk:** can't compute, because of the definition and identity problems.
- **Consent:** there is no analytics-consent event, so the opt-out share is unknown. `replay_consent_changed` fired 2 times, from 1 person.

## 7. Feature analytics
**(a) Usage this week.** Feature screens can't be measured (see §2.3), so this table is built from events.

| Feature | Person IDs | Devices | Uses | Prev person IDs | Platform |
|---|---|---|---|---|---|
| Medications (`medication.added`) | 19 | **2** | 19 | 1 | iOS |
| Quick log opened | 10 | 6 | 11 | 10 | iOS |
| Quick log saved | 8 | 4 | 8 | 0 | iOS |
| Check-in saved | 8 | 4 | 8 | 1 | iOS |
| Health profile updated | 3 | 3 | 9 | 1 | iOS |
| Account deletion requested | 3 | 3 | 6 | 1 | — |
| Nearby / locate | 2 | 2 | 5 | 0 | iOS (all `found`) |
| Check-in flow started | 1 | 1 | 1 | 5 | Android |
| Documents from quick log, full check-in, dose taken, emergency QR | 0 | 0 | 0 | ≤3 | — |

**(b) Abandonment over 30 days.** This week alone is too thin. Counts are events.

| Flow | Started | Completed | Abandoned / discarded | Worst step |
|---|---|---|---|---|
| Check-in | 22 | 7 (32%) | 14 (64%) | step 0 (13 of 14 abandons) |
| Quick log (item opened → saved) | 25 item opens | 14 saves (56%) | 2 discards (8%), both `vital`, from 1 person | — |

**(c) Commerce: not instrumented.** There are no cart, checkout or payment events. Proposed events are in §13.

**(d) Aha features:** can't be computed, because there is no reliable D7 retention.

## 8. Findings
1. **Most analytics traffic is QA, not patients.** 4 devices produce 70% of person IDs, and sign-in/out loops come in bursts on 19–20 Nov, 22 Nov, 28 Nov, 2 Dec and 4 Dec. *Likely cause:* the team tests prod builds on personal phones, and `reset()` runs on sign-out and session expiry. Confidence: **high**.
2. **Medication adoption looks like it jumped (1 → 19 person IDs), but all of it came from 2 devices.** It is not a real change. Confidence: **high**.
3. **On iOS, check-in drops at the first step** (1 of 8 completed vs 6 of 11 on Android over 30 days). Confidence: **low** (sample far below 100 per group).
4. **Over-redaction hides safe dimensions.** `user_signed_in.provider` and `server_reconfigured.preset` arrive as `[redacted]`, although a sign-in method is not PHI. Confidence: **high**.

## 9. UX friction from session replays
Not available. Session replay is **off** at project level (`session_recording_opt_in: false`), and no recordings exist. Rage clicks: 8 events from 8 person IDs this week, split evenly between 0.8.0 and 0.9.0 iOS. Without screen names they can't be located.

## 10. Experiments & flags
- No experiments and no surveys are running.
- **Cleanup candidates (recommendation only, no changes made):**
  - `sync` is at 100% for everyone and can be removed from code.
  - `beta_banner` and `sync_care` are active but at 0%; either delete them or decide.
  - `mother_child` reached 100% on 27 Nov; keep it for 2 weeks as a kill switch, then remove it.
- **Check:** `sign_in_google`, `sign_in_apple` and `account_delete_now` target the *person* property `flavor`. No person carries `flavor`; persons only have UTM properties. Unless the app sends `flavor` as a person property for flag evaluation, these flags evaluate false everywhere. `session_replay_support` targets `replay_support_consent`, which is not stored on persons either.

## 11. Recommendations
1. **Fix identity (S–M, highest impact).**
   - Don't call `reset()` on `session_expired`.
   - On sign-out, reset only once the user really switches accounts.
   - Call `identify` with the stable account ID on every sign-in. This week there were 65 sign-ins and only 37 identifies.
   - *Metric:* person IDs per device fingerprint, from ~8.6 to ≤1.2. *Validate:* 1 week after release.
2. **Tag internal traffic (S).** Set `$internal_or_test_user=true` for team accounts (on sign-in, from a server-side allowlist) and on dev/staging builds. The existing cohort 254064 and the project's test-account filter then start working. *Metric:* the cohort matches more than 0 people, and the burst days disappear from the trend.
3. **Send super properties on every event and name screens (S).**
   - Register `brand`, `flavor` and `screen` before the first capture, including lifecycle events.
   - Give `screen_view` real route names (`app/<tab>`, sheet `name`).
   - *Metric:* events with `flavor` go from 19% to 100%, and more than 1 distinct `route` appears.
4. **Turn on real error tracking (S).** Capture `$exception` via the logger and upload Dart obfuscation symbols. Exception types such as `_ZZa` and `_gbb` are unreadable minified names. *Metric:* every error groups to a readable stack.
5. **Un-redact non-PHI enums (S).** Add `provider` (apple / google / otp) and the server `preset` to `non_phi_allowlist.dart`.
6. **Look at the first iOS check-in step (S, low confidence).** Do this only once items 1–2 are done and at least 100 starters per platform exist. *Hypothesis:* a different first step on iOS lifts completion by 15 pp or more.

## 12. Follow-up on last report
No previous report was found: the report location is not configured and none exists in this environment. This is the baseline.

## 13. Instrumentation gaps (no PHI)
- **Search, push and consent:**
  - `quick_log_searched {count, result}`, where `result` is `has_results` or `zero`. Never send the search term unless it is mapped to a fixed list.
  - `push_permission_result {result}`
  - `notification_opened {type}`
  - `analytics_consent_changed {enabled}`
- **App lifecycle:**
  - `onboarding_step_viewed {step}` and `onboarding_completed {duration_ms}`
  - `sync_failed {reason}`
  - `app_start {duration_ms}`
- **Errors:** `app_error`: add `screen` and redact `log_message`, or send only its type and code.
- **Commerce:**
  - `cart_item_added`, `cart_viewed`, `cart_item_removed`, `checkout_started`, `payment_started`, `payment_succeeded`
  - `payment_failed {reason, method}`
  - `payment_cancelled {step, method}`
  - Properties only from `category, source, action, result, step, count, duration_ms, type, method, reason`.
- **Web and desktop:** confirm that analytics is initialised there, and add a `platform` super property (`ios / android / web-mobile / web-desktop / macos / windows / linux`).

## 14. Questions for the team
1. Are the 4 high-volume devices (3 iOS, 1 Android, Egypt) team phones running prod builds? Can they be tagged?
2. Does sign-out or session expiry call `Posthog().reset()` on purpose?
3. Are web and desktop builds shipping with analytics turned off?
4. What are the north-star metric, the targets, the store-review account IDs and the campaign calendar? This run's settings left them blank.
5. Where should reports be stored so next week's run can follow up?

---

## Appendix

**Metric definitions** (fixed defaults, because the run's definitions were left blank):
- *Active user:* a person with at least one of `quick_log_saved, check_in_completed, checkIn.saved, medication.added, dose.taken, dose.skipped, health_profile_updated, nearby_locate, emergency_qr_token_minted, quick_log_document_tapped` in the window. Opening the app does not count.
- *Activated user:* first core action within 7 days of `Application Installed`. **Not computed**, because of identity fragmentation.
- *Churned user:* active in the previous 30 days and inactive for the last 14. **Not computed**, for the same reason.
- *Device fingerprint:* `$device_model | $os_version | $screen_width`. This is coarse: two people with the same phone model count as one device.

**Filters applied to every query.** The project timezone is UTC, so every query converts timestamps with `toTimeZone(...,'Africa/Cairo')`. Excluded persons are any who ever:
- are in cohort 254064 "Internal / Test users" (matches 0 people), or
- sent `flavor` = `dev` or `staging`, or
- used a `sdk_gphone*` device (Play pre-launch emulators), or
- had GeoIP country CN, HK, US or DE. These are suspected store-review or test-lab traffic: Huawei AL00/LX9 models in CN/HK, Play emulators and an iPhone in the US, and a single-model cluster in DE. 30-day totals: CN 83, HK 76, US 56 and DE 10 person IDs.

**Windows:** this week is 2026-11-28 00:00 to 2026-12-05 00:00 Cairo time; last week is 2026-11-21 to 2026-11-28. The last 2 days of the window (3–4 Dec) and 0.9.0 Android (released 30 Nov) are preliminary.

**Data quality:**
- Ingestion lag is small: median 10 s and p95 30 s. 10 events this week arrived more than 24 h late.
- No events are timestamped in the future.
- `$screen`, `$pageview`, `$exception` and `$web_vitals` are not received.
- There are no events from `posthog-js`.

**Calendar:** no Ramadan or Eid in the window (Ramadan 2027 starts around early February). No Egyptian national holiday fell in the window. No campaigns were provided. There are no annotations in PostHog for the last 60 days.

**Significance:** every comparison has fewer than ~100 users per group, so all are marked *too little data*. No tests were run.

**Not instrumented / empty:** session replay, surveys and NPS, experiments, heatmaps and web analytics, search, push, commerce, Web Vitals, error tracking (`$exception`).

**Queries** (all HogQL via the PostHog SQL editor, https://eu.posthog.com/project/286220/sql). The core exclusion CTE is:
```sql
WITH excluded AS (SELECT DISTINCT person_id FROM events
  WHERE timestamp >= now() - INTERVAL 120 DAY AND (
    toString(properties.flavor) IN ('dev','staging')
    OR toString(properties.$device_model) LIKE 'sdk_gphone%'
    OR toString(properties.$geoip_country_code) IN ('CN','HK','US','DE')
    OR person_id IN COHORT 254064))
```
Main queries:
1. Weekly rollup by `$os`: `uniq(person_id)`, core-active, installs, sign-ins.
2. Version first and last seen by `$app_version × $os`.
3. Daily trend over 36 days, with device fingerprints per day.
4. Per-event usage for this week vs last week.
5. Feature property breakdowns (`result`, `category`, `step`).
6. PHI key audit (`JSONExtractKeys(properties)` per event), with redaction checks that use counts only.
7. Ingestion lag (`created_at − timestamp`).

Cohort: https://eu.posthog.com/project/286220/cohorts/254064 · Flags: https://eu.posthog.com/project/286220/feature_flags
