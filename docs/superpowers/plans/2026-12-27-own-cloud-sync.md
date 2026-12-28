# Own-Cloud Sync (per kind, per profile) Implementation Plan

> **For agentic workers:** the user gave the go-ahead for the whole design on 2026-12-27, and then for all phases without
> being asked again. It does not settle the open decisions, turn the flag on for patients, approve the privacy texts, or
> cover signing files and the Apple console. Steps use checkbox (`- [ ]`) syntax. Test-first throughout.

**Goal:** The patient chooses, per kind of data and per profile, which of their own clouds (iCloud, Google Drive) it
syncs to, and two of their phones really stay the same.

**Architecture:** Database triggers mark changed items; an engine in `packages/core` compares, stamps and merges them;
encrypted, never-edited objects live in the patient's cloud behind one `SyncStore` interface (Drive, CloudKit, and an
in-memory fake). Each cloud holds one encrypted choice list that every phone reads first.

**Spec:** [`../specs/2026-12-27-own-cloud-sync-design.md`](../specs/2026-12-27-own-cloud-sync-design.md)

Status: go-ahead 2026-12-27; phases 1 to 6 built and reviewed, phase 7 built; all wait for the test on real phones.
What is open is one list: [What is open for the user](#what-is-open-for-the-user).
"Continue implementing all phases without my permission" (the user, 2026-12-27), so phase 3 did not wait. The user's
words: "Everything in the design: profile chips, Sync all, Own choice, Mixed, Use the same as all profiles and the
new-profiles switch. (Balsm cloud still will be gray)". Nothing in the design may be dropped, and nothing is ever sent
to Balsm Cloud.

## Decisions

Numbers match the summary given to the user.

**Settled:** decision 1, against the recommendation. The work stays on `feat/cloud-backup` and in #230; there are no
follow-up pull requests.

**Open:** decisions 2 to 18. The user has not confirmed them one by one. Each is built as written here as a working
default, and kept easy to change.

1. **Where the work goes.** Settled: everything stays on `feat/cloud-backup` in #230.
2. **"Add new profiles automatically".** Concerns sync only; the backup always has every profile.
3. **Turning a kind off** applies to all the patient's phones on that cloud. Disconnecting asks "this phone" or "all".
4. **Medicines changed on two phones.** Use the newer plan and ask. An allergy or medicine deleted on one phone and
   edited on the other is kept, and asked about.
5. **Restoring an old backup** does not undo kinds that sync.
6. **Password.** One for backup and sync; required for Google Drive and on Android, optional on iPhone with iCloud.
7. **Data the design has no kind for.** Vaccinations and pregnancy under Conditions; growth under Vitals; pregnancy
   scans and documents under Scans and Reports. Name, date of birth and relationship go with any synced profile.
8. **Adult family members** sync only after a new, one-time confirmation that they agree.
9. **Order and release.** Google Drive first, medicines last, and patients get it only after phase 6.
10. **Privacy texts** need the privacy owner's approval, and the PDPL question an answer, before the flag goes on.

11. **What was changed while sync was stopped on a phone** is recognised when it joins again: edits and deletions keep
    their own time and are sent (spec section 4, "Joining again after a stop"). The other way is to ask about each.
12. **A child who becomes an adult** while syncing: sending stops for them and their agreement is asked for. Nothing is
    deleted, in the cloud or on a phone. The other ways: go on until they say no, or remove their data from the cloud.
13. **A copy made before the cloud account was remembered** (test builds only) is taken to belong to the account in use
    once it is found there. If it is not found there the app says that another account is in use, never that the copy
    is gone.
14. **A check-in deleted on one phone and changed later on the other** comes back whole, with both halves and its photo,
    and the patient is asked. Deleted later than the change, it is gone without a question. The other ways: the later
    action always wins silently, or every such check-in is asked about.
15. **The check-in asks per medicine, not per planned dose**, so "Taken" there closes no planned dose. Asking per planned
    dose is for the product and a clinician to decide; described in `docs/qa/own-cloud-sync-clinical-review.md`.
16. **"Snooze 15 min" sounds like an alarm.** It only notes that the dose was put off. Left as it is; the sheet now says
    that Balsm does not ring. The other ways: another word, or real reminders.
17. **A plan changed on one phone and the note on the other** come together without a question, although the note may be
    about the former plan. The other way: ask whenever one has not seen the other.
18. **The store listings promise "Gentle reminders for every dose"** (`docs/store/listing-copy.md`, `fastlane/metadata`
    for the App Store and Google Play). The app sends none. The texts in the app are corrected; the listings are the
    owner's to change.

## Global constraints

- Flag `own_cloud_sync`, fallback off; effective only with `cloud_backup` on, never on web.
- Health data leaves the phone only encrypted, only to the patient's own iCloud or Drive. Never to Balsm Cloud.
- No health data, ids, kinds, profile counts or file names in logs or telemetry. Telemetry is limited to cloud, result
  and error class.
- Invented test data only. No screenshots or run logs in git. No real accounts, signing files or credentials.
- Never touch `version:` or `CHANGELOG.md`; each pull request adds a `changelog.d/` note.
- Modules never depend on each other; engine and table map live in core, screens in `app/`.
- Text in i69n bundles, English and Arabic; accessibility ships with every screen (`CODING_STANDARDS.md` §15).
- Before a phase is called done: `fvm flutter analyze` and `fvm flutter test` in every touched package, results
  written in the pull request.
- A kind that cannot sync yet says so. No control appears before it works.

## Review focus

1. Killed at any point: nothing lost, nothing half-applied.
2. Two phones write the same bucket at once: both changes survive.
3. A sign-out, account removal, merge or restore never becomes a deletion on the other phone.
4. After a delete or a turn-off, the data is really gone from that cloud.
5. "Synced" is never shown while something is waiting.

## Phases at a glance

Sizes are relative to each other, not dates. Every phase ships dark behind the flag and can be released on its own.

| # | Phase | What it gives | Size | Main risk |
|---|---|---|---|---|
| 1 | Engine on a pretend cloud | Nothing visible; the merge rules proven with simulated phones | Large | Getting the rules wrong; cheapest to fix here |
| 2 | First real sync | Google Drive; Care team, and Conditions, allergies and emergency card; every choice and state in the design | Large | A wrong deletion reaching another phone |
| 3 | iCloud | The same on iPhone with iCloud; moving between clouds | Medium | Apple set-up; Production schema |
| 4 | Vitals, and Check-ins | Daily readings on both phones | Medium | One row split between two kinds |
| 5 | Lab tests, scans, reports, prescriptions | Files as well as data | Medium | Size, storage limits, mobile data |
| 6 | Medicines and doses | The last kind with data | Medium | Patient safety: missed or repeated doses |
| 7 | Comfort | Faster iPhone updates, joining by scanning a code | Small | New Apple permission |

Phase 2 is the smallest useful one. Patients should get the feature after phase 6, so that "Sync all" means all;
staging can use it from phase 2.

---

## Phase 1: engine on a pretend cloud

New folder `packages/core/lib/src/own_sync/`.

| File | Responsibility |
|---|---|
| `model/sync_kind.dart`, `model/sync_entity.dart` | The ten kinds; the map from tables to kinds, field groups, child rows and files |
| `clock/sync_stamp.dart` | Stamps, order, correction against cloud time |
| `track/sync_schema.dart`, `track/change_capture.dart` | Tables and triggers; compare and stamp; deletion guard |
| `merge/item_merge.dart` | Pure merge rules per kind; conflict records |
| `crypto/sync_keys.dart`, `crypto/sync_envelope.dart` | Sync key, per-object keys, padding, tags; set header |
| `store/sync_store.dart`, `store/memory_sync_store.dart` | `changes(cursor)`, `get`, `putNew`, `delete`, `serverTime`; the fake with fault switches |
| `policy/sync_policy.dart` | Choice list: default, own choice, taking part, scope ids |
| `engine/sync_engine.dart`, `engine/sync_apply.dart` | One run: choices, read, merge, apply, write, tidy, state |
| `status/scope_status.dart` | The states in spec section 9 and the "most needs attention" rule |

- [x] Repeat the trigger check on the app's own SQLCipher (`INSERT OR REPLACE`, cascade, `ON CONFLICT`, `IGNORE`)
- [x] Table map, and a test that fails for any table that is neither mapped nor listed as never synced
- [x] Clock: order, wrong clocks, correction, a stamp from the future
- [x] New tables and triggers after `_ensurePainSitePk`; upgrade test from the previous version; nothing recorded while
      sync is off
- [x] Capture: real changes only, soft and hard deletes, type change (withdrawn), first scan, scan after a gap
- [x] Suspend tracking in `owner_rekey.dart` helpers and restore; deletion guard. `clear`/`clearAll` moved to phase 2
      (below). *Ticked too early: see the review below.*
- [x] Merge: every row of the spec's table; random edits in random order converge. *Ticked too early.*
- [x] Envelope and keys: round trip, swapped or damaged object refused, nothing readable in names or tags
- [x] Choice list: default, own, reset, off wins a tie, new scope id, unknown profile means off
- [x] Engine with two and three simulated phones; a stop after every store call; two phones on one bucket. *Ticked too
      early.*
- [x] Deletion proof: decrypt all that remains and search for the item. *Ticked too early.*
- [x] Unknown fields and item types pass through; a format too new stops without writing
- [x] Measure bucket counts with invented data for ten years of use; record the numbers in the spec

### What a review found after these were ticked

The boxes marked above were ticked on tests that did not prove what their names said. They are ticked now because these
tests do. Each was seen to fail on the code before the fix, except where a line says that code was already right.

| Box | What was not proven | Proven now by |
|---|---|---|
| Suspend tracking, guards | No test ran two phones after going online, merging and carrying on, or adding an account as a family profile; what was added while the guard waited; two answers for the two halves of a check-in | `sync_owner_guards_test.dart`, "two phones after an account change" (a missing full comparison was found; the rest was right); `sync_long_run_test.dart`, the two guard groups |
| Merge | Phones with different data from before sync; the random runs left out medicines, family profiles, kind changes, restores and links, and only checked that phones agree | `sync_starting_versions_test.dart`, `sync_random_test.dart`, `item_merge_test.dart` |
| Two phones on one bucket | "Both phones agree" also passed with both empty, and both added the same id | `sync_faults_test.dart`: exact contents of both (the code was right) |
| A stop after every call, late listings | A copy not listed yet was called gone; an object that could not be read for a while was forgotten | `sync_faults_test.dart`, `store/sync_store_contract.dart` |
| Deletion proof | A phone in the middle of a run could leave an object behind after "Delete the copy for all my phones" | `sync_choices_test.dart`, "while the other phone is in the middle of a run" |

What phase 1 decided or found, for the phases after it:

- **Files.** The engine is `engine/own_sync_engine.dart` (what the app calls), `sync_run.dart`, `sync_apply.dart`,
  `cloud_objects.dart` and `sync_accounts.dart`; the clock is `clock/sync_stamp.dart`. The app imports
  `package:core/own_sync.dart`, not `core.dart`.
- **Versions waiting for an answer travel inside the item**, so there is no `own_sync_conflict` table (spec section 4).
- **`clear`/`clearAll`** in the modules' data sources have no callers in the app. If one is ever called, wrap it in
  `withoutSyncTracking`; until then the deletion guard is what protects the other phones. Do it in phase 2.
- **"Same person?" has one limit.** A family profile that already syncs in one cloud under its own id cannot be linked
  to a different one in a second cloud. `linkProfile` refuses with `OwnSyncProfileInUseException`; phase 2 needs a text
  for it, or a design for merging the two.
- **A prenatal link to a baby this phone does not know** can be lost if the same item's babies are edited here before
  the baby's profile arrives.
- **The first look at ten years of data** holds the database for about ten seconds, and joining for longer, because
  each is one transaction. The look now belongs to turning on and to joining themselves, not to the first run. Phase 2
  needs a progress screen for turning on and joining, or the work split into parts.
- **Every new store runs `test/own_sync/store/sync_store_contract.dart`** (Drive in phase 2, iCloud in phase 3). `get`
  gives null for an object it cannot give now, and only `changes` may say that one was removed.
- **An item that waits for another** (a dose whose medicine has not arrived) is not on the phone yet, so it cannot be
  deleted there. It appears once the other arrives.
- **"Add what's missing"** brings back items deleted while syncing, on this phone only, until phase 2 leaves them out.
- **A phone that joined a copy which was then deleted before it ever found it** stays at "Not synced yet". Phase 2's
  joining screen reads the copy before joining, which closes this.
- **Left for phase 2:** the flag's entry in `flags.dart` and `docs/feature-flags.md` (its constant is in core), leaving
  out deleted items from "add what's missing", and the reload event.

**Done when** the simulation suite passes and nothing in the app has changed for a patient.

### What a second review found, fixed at the start of phase 2

| Found | Rule now | Proven by |
|---|---|---|
| One incomplete full listing made a phone delete the synced copy | Leftovers are removed only on proof that the header was deleted | `sync_missing_header_test.dart` |
| Edits made while sync was stopped were lost when joining again | They keep their own time (decision 11) | `sync_rejoin_test.dart` |
| "Add what's missing" brought a deleted item back on one phone only | Left out and counted; for kinds that do not sync, added again | `sync_add_missing_test.dart` |

## Phase 2: first real sync

Google Drive; `care` and `medical` (with vaccinations and the pregnancy row), profile card and groups. Care-team links
sync; its attached files say "Files stay on this device for now" until phase 5.

- [x] `store/drive_sync_store.dart`: `changes.list`, remembered ids, back-off, quota and signed-out errors; passes
      `sync_store_contract.dart`
- [x] `app/lib/balsm_app/own_sync/`: wiring, settings, triggers, separate lock, daily task, mobile-data rule
- [x] Flag in `flags.dart` and `docs/feature-flags.md`
- [x] Turn on: what it does, the one-time consent record, password (checks the backup's when there is one)
- [x] Join: found, "Is this yours?", unlock, "Same person?" for family members, what arrives and what is sent
- [x] "Profiles and data" sheet: profile chips, own choice and Mixed badges, new-profiles switch, Sync all
- [x] Kind editor as designed: Stored in, Connect, Save & sync, removal warning, use the same as all profiles
- [x] Adult family consent; adults left out until confirmed
- [x] Turn off, waiting to be removed, Disconnect with its two choices, "Delete the synced copy", new key
- [x] Sign-out, remove account, go online, merge, account deletion and its cancel, vanished copy
- [x] Restore: replace and add-what's-missing rules and texts; `kMergeSkippedTables`; new phone id
- [x] Review card "Changed on two phones"
- [x] Reload event for the profile, care team, vaccination and family screens
- [x] Every state on rows, pills and cloud pages; delete confirmations name the other phones and the cloud
- [x] Privacy texts drafted in English and Arabic for approval; shown only with the flag on
- [x] Accessibility tests; `docs/architecture.md`, a set-up page and a device test sheet

**Notes from building it**

- The new-profiles switch is always shown, as designed. What is chosen before sync is set up is kept, and set-up uses it.
- "Sign-out … account deletion": what could not be deleted yet is said in Storage & sync, not on the deletion screen.
- The recovery key can open a synced copy in the engine, but no screen offers it. A phone that still works can set a new
  password.
- Restoring needs no change to the backup. The privacy texts are drafts; the disclosure's version was not raised.
- Not proved yet: two real phones and a real Google account ([test sheet](../../qa/own-cloud-sync-test-sheet.md)).

### What a review of phase 2 found

Each was fixed with a test that fails without the fix.

| Found | Rule now | Proven by |
|---|---|---|
| An adult could sync without agreeing, by "Use the same as all profiles" or by turning a kind off for them | Whoever may not sync never takes part, whatever the screen asks for | `own_sync_controller_test.dart`, `sync_choices_test.dart` |
| Edits made after "Stop", or after the app was killed during set-up, lost to older ones | The first look at the data is local and is finished before anything is sent. An item it had not reached is kept in both versions, and asked about | `test/own_sync/` in core |
| Nothing checked which cloud account was in use | The account is kept with the copy and with each owed deletion. Another account: nothing is sent or deleted, and the app says so | `sync_store_contract.dart`, `own_sync_controller_test.dart` |
| Deleting the account did not wait for a run under way | The deletion is recorded, the run stopped, the lock taken, then the copy deleted | `own_sync_controller_test.dart` |
| A state that needs an answer made a full run every 30 seconds | After any run that did not end in "Synced", the normal interval | `own_sync_triggers_test.dart` |
| Choosing, joining, unlocking and carrying on ignored "use mobile data" | Only "Sync now" is exempt | `own_sync_controller_test.dart` |
| Turning the flag off let a run finish; "Start again" offline lost track of the old copy | The run stops; the new copy is made first, and the old one is owed | `own_sync_controller_test.dart` |
| Messages under the sheet, one child's sync shown as everyone's, two cards for one cloud, a silent close, and other wording | Said where they can be seen, and of whom | `app/test/own_sync/ui/`, `app/test/a11y/own_sync_a11y_test.dart` |

### For a native Arabic reviewer

Not decided here. Each is used as it stands in `app/lib/balsm_app/i18n/strings_ar.i69n.jsonc`.

| Text | Question |
|---|---|
| "حسابك غير متصل" | For "device-only account": it can be read as "disconnected", as if something were wrong. It means an account that is kept only on this device |
| "استخدم نفس اختيار كل الملفات" | Is it natural as a button, and is the imperative right beside texts that avoid it? |
| "خاص" | As the badge for "Own choice": is it read as "private"? |
| "وحده" | Used when several profiles are picked too |
| "أنت و" | Joined to a name in Latin letters ("أنت وSara") |
| "هل وافق صاحب ملف X؟" | "The owner of X's profile" for "Did X agree?" |
| "سلسلة مفاتيح آي كلاود تعمل على الجهازين" | For "iCloud Keychain is on, on both": is it clear that it is a setting? |
| "X فقط: تمت المزامنة…", "بيانات X" | New: who syncs, and whose details differ |
| "الهاتف على حساب جوجل درايف آخر" | For "Signed in to another Google Drive account": is "the phone is on an account" natural? |
| "كل ملف بلا اختيار خاص يتبع هذا" | For "Every profile without its own choice follows this"; now also "لكل ملف بلا اختيار خاص" |
| "بدء نسخة جديدة" | The English says "Start a new copy **instead**": is that lost? |
| "Apple" beside "آي كلاود" | Apple is in Latin letters while iCloud is in Arabic ones, also in the new text about its password |
| "لا يستجيب آي كلاود", "النسخة المتزامنة ليست في آي كلاود هذا" | New: iCloud isn't answering; the copy isn't in this iCloud |
| "ستتم مزامنة «X» مع Y لـ Z", "ولا يتغيّر شيء في Y" | New: what saving will do, for whom and where |
| "لهذه المتابعة صورة لم تصل إلى هذا الهاتف بعد.", "أي صورة تُضاف هنا تحل محلها" | New: a check-in's photo that is not on this phone yet |
| "ما زال الملف يُرفع…", "لم يصل هذا الملف إلى هذا الهاتف بعد…", "وصل هذا الملف تالفًا…", "الملف أكبر من حد المزامنة…" | New: where a record's file is |
| "تمت المزامنة. ما زالت الملفات تُرفع", "إرسال الملفات", "استلام الملفات" | New: the state of a kind, and what a run is doing |
| "وتُحذف أيضًا من هواتفك الأخرى ومن X", "«X»: الحذف يشمل هواتفك الأخرى وY" | New: deleting several things, and when only one kind of them syncs. Is "وGoogle Drive" joined well? |
| "قراءة X", "متابعة X", "قياس X" (X is a date and time) | New: names for a reading, a check-in and a measurement in "Changed on two phones". Is "متابعة" alone clear? |
| "تبدأ المزامنة بعد موافقة X" (and in all plural forms) | New: nothing of theirs syncs before they agree |
| "بدأ هاتفك الآخر تشغيل المزامنة هنا ولم يُكمله…" | New: set-up did not finish on the other phone |
| "إضافة هاتف آخر", "مسح رمز من هاتفك الآخر", "الفتح برمز" | New in phase 7: does "مسح" read as scanning a code, or as erasing it? |
| "تعذّر المسح؟ عرض رمز للكتابة", "يُكتب هذا على الهاتف الآخر:" | New in phase 7: the code for a phone that cannot scan |
| "يستخدم بلسم بصمة الوجه…" | New in phase 7: Apple's question about Face ID (`ar.lproj/InfoPlist.strings`) |
| "هي من قبل إعادة تثبيت بلسم على هذا الهاتف…", "رؤية ما فيها" | New: an old copy that may be the only good one |
| "صورة على هذا الهاتف", "صورة على الهاتف الآخر" | New: the two answers when a photo differs |
| "تمت المزامنة، لكن تعذّر حفظ بعضها هنا" | New: an item could not be stored on this phone |
| "ملفان موجودان في X فقط" (all plural forms) | New: files that would be lost with the copy in a cloud |
| "الملف 2 من 3: …", "$n من $total من الملفات لم يصل إلى هذا الهاتف بعد" | New: which file of a set |
| "أُغلق بلسم أثناء تجهيز هذا الملف. تتكرر المحاولة غدًا…" | New: a file the phone ended Balsm for |
| "هذا الملف ليس على هذا الهاتف، ولا في سحابتك…" | New: a file in no cloud |
| "مساحة هذا الهاتف ممتلئة…", "لم يُحفظ على هذا الهاتف", "يحتاج إلى تحديث بلسم" | New: a full phone, and items that are not in the app |
| "عند الإيقاف: الواي فاي فقط. وللنسخ أيضًا", "المزامنة الآن تستخدم بيانات الهاتف…" | New: mobile data, for sync and backups |
| "ربما يطلب الجهاز كلمة مرور حساب Apple: يلزم فتح الإعدادات" | New: the backup's iCloud does not answer |
| "$n ملفات لبالغين لا تُزامَن قبل موافقتهم", "في انتظار موافقة X" | New: adults who have to agree, in all plural forms |
| "مسجلة كمأخوذة أكثر من مرة", "مسجلة بشكل مختلف: …", "مسجلة خارج مواعيدها" | New: what a dose's row says. Is "مسجلة كمأخوذة" natural? |
| "سُجلت هذه الجرعة بشكل مختلف، ربما على هاتفين. ماذا حدث؟" | New: the question when phones do not agree on a dose |
| "تراجع، الجرعة غير مسجلة", "لم تعد مسجلة", "لم يعد محسوبًا" | New: undoing a dose, and an entry that no longer counts |
| "كل 8 ساعات بدءًا من 06:00", "متوقف. آخر يوم: …", "بلا كمية", "المختلف: …" | New: a medicine's plan in words |
| "ربما تنقص جرعات سُجلت على هاتفك الآخر." | New: the warning before logging a dose |
| "مسجل كمأخوذ" beside "مسجلة كمأخوذة" | The medicine is meant in one and the dose in the other, sometimes on one screen: should both be the same? |
| "كل يوم الساعة 08:00، 20:00" | Is the singular "الساعة" right before two times? |
| "يلزم التحقق: مسجل الساعة 10:17" | New: in place of "Missed" where a dose may be taken already |
| "كانت جرعة واحدة", "التراجع عن الاثنتين", "التراجع عن التسجيلين؟" | New: a dose logged on both phones |
| "لا يصدر بلسم تنبيهًا، ولن يذكّرك بهذه الجرعة." | New: beside "تأجيل 15 دقيقة" |
| "الدواء نفسه مرتان؟", "عند الاحتفاظ بواحد يتوقف الباقي…" | New: one medicine typed in on two phones |
| "حُذف من هاتف. يلزم اختيار الاحتفاظ به أو حذفه أعلاه." | New: a medicine deleted on one phone only |
| "الملف 2 من 3: لا تتوفر على هذا الهاتف بعد", "ليصلها الباقي، تلزم مزامنة بلسم على كل منها قبل الحفظ" | New: which file is missing, and before files stop syncing |

**User needed:** two Android phones, then an iPhone and an Android phone, on one test Google account.

## Phase 3: iCloud

- [x] `CloudKitSyncPlugin.swift`: zone, change tokens, atomic replace, bytes or asset, batch split, time, errors.
      Proven against real iCloud (Development) on a simulator by
      `app/integration_test/patrol/own_sync/icloud_sync_store_test.dart`
- [x] `store/cloudkit_sync_store.dart`; the same store tests as Drive and the fake
- [x] Key through iCloud Keychain; Keychain off leads to the password page. A copy made without a password says what
      brings its key, can be tried again, or left for a new one
- [x] Two clouds at once; relay through both; moving a kind (upload, check, then delete), also after being cut short
- [x] iCloud selectable on iPhone in every sheet; grey on Android
- [x] `docs/cloud-backup-setup.md`, `docs/own-cloud-sync-setup.md`: schema steps and release checklist

How a move works: the kind is turned on in the new cloud, and a note of the move is kept in the phone's secure
storage. When a run ends with everything the same here, in the former cloud and in the new one, a second, separate
look opens every object of the new copy and compares it with this phone. Only then is the kind turned off in the
former cloud, which deletes it there. Any later choice for the same people and kind replaces the note. Only the phone
that made the change finishes the move, and only while Balsm is open.

**User needed:** deploy `SyncObject` to Production; two iPhones on one test Apple Account; a Mac to run it, with the
iCloud part of the test sheet.

### What a review of phase 3 found

Fixed at the start of phase 4, each with a test that fails without the fix.

| Found | Rule now | Proven by |
|---|---|---|
| When iOS wants the Apple Account password again, iCloud calls do not answer at all, and a run holds the lock for ever | Every call has a limit without progress and one in all, in the plugin and again in Dart. `accountStatus` is asked first. "iCloud isn't answering", never "gone" | `cloudkit_sync_store_test.dart`, `sync_on_icloud_test.dart`. The Swift part needs a Mac |
| A "Start again" that broke off left a note that could later delete the good copy, also after installing again | The note is dropped when the start fails, and for a copy in use at every start and run. A note of an earlier installation is asked about | `sync_start_again_test.dart`, `own_sync_controller_test.dart` |
| With iCloud full nothing was received, turning off freed nothing, and a move finished without having read iCloud | Without the cloud's time the last known correction serves for reading and removing. Former data goes first, to make room. A move needs a run that really read everything | `sync_full_cloud_test.dart`, `moving_between_clouds_test.dart` |
| A first object left by a failed start hid the real copy from other phones | It is removed, and a copy that has more than its first object is found before an empty one | `sync_start_again_test.dart` |
| A copy from before the account was kept said "another account" for ever | "The synced copy isn't in this iCloud": choose the account, start again, or stop here | `sync_account_test.dart`, `attention_test.dart` |
| "Same person?" hid people, a cloud that cannot sync looked connected, "Connect" started a backup between texts about sync, ten adults filled the screen, "Mixed" turned on clouds nobody ticked | All are shown and counted; one state in every place; every button names what it starts; one row for the adults; only what was ticked changes, and it is said first | `app/test/own_sync/ui/`, `app/test/a11y/own_sync_a11y_test.dart` |

## Phase 4: vitals and check-ins

- [x] Check-in halves: each alone, both, arriving in either order, deleting with one half not synced; a kind turned on
      or off later; two clouds with different choices (`sync_check_in_halves_test.dart`, `sync_random_test.dart`)
- [x] Growth entries and pregnancy measurements under Vitals (`sync_vitals_test.dart`)
- [x] Charts, home and history with a check-in that has no mood; reload events (`check_in_without_mood_test.dart`,
      `reload_test.dart`). The app has no reminder that reads check-ins
- [x] Two readings at the same time both show, and one never twice (`vitals_round_trip_test.dart`)
- [x] Every vital's value, unit, moment and person, through the app's own code on two phones
      (`vitals_round_trip_test.dart`)
- [x] Both kinds selectable everywhere; "Sync all" names them; deletions name the other phones and every cloud
- [x] A photo in a check-in stays on its phone until phase 5, said in words on both phones and in the edit form
      (`day_records_sync_test.dart`, `own_sync_day_a11y_test.dart`)
- [x] "Changed on two phones" shows readings and check-ins in words, with units and times (`review_measures_test.dart`)
- [x] Ten years of data: times and sizes in the spec, section 5
- [ ] The test sheet's rows 47 to 58 on two real phones

### What a review of phase 4 found

Fixed at the start of phase 5, each with a test that fails without the fix.

| Found | Rule now | Proven by |
|---|---|---|
| Sync stopped for good on a phone that took in a person with more than 100 waiting check-ins; one item that could not be stored stopped all others | Times are given only to rows that have one. What cannot be stored is set aside, said in words and tried again | `sync_many_check_ins_test.dart`, `sync_set_aside_test.dart` |
| A screen opened before a merge undid the other phone's change | Only what the patient changed is written, onto the stored row; screens are read again after each merge and on resume | `medical_profile_sync_test.dart`, `day_records_delete_test.dart`, tests in the modules |
| "Changed on two phones" cut its answers off | The whole answer, wrapped, what differs first; photos "on this phone" or "on the other phone" | `review_measures_test.dart` |
| A kind that is not built yet read like a fault | It says why, with the kind's name | `editor_test.dart` |
| An allergy or condition that syncs went at one tap | Asked first, naming where it also goes from | `medical_profile_sync_test.dart` |
| After a reinstall the good copy could be offered for deletion | Only after joining a copy or seeing what is in this one | `attention_test.dart` |
| After "yes, on purpose" some untouched items came back | Items of a kind that was just paused are skipped | `sync_paused_test.dart` |
| A copy whose set-up broke off could be joined | Not offered; it says that set-up did not finish | `sync_start_again_test.dart` |
| A check-in deleted here and edited there came back in part | Decision 14 | `sync_check_in_halves_test.dart` |
| "sync · waiting for X" when nothing of theirs syncs | "will sync once X agrees" | `data_sheet_test.dart` |
| The backup's iCloud calls had no limits | The limits sync has, and "iCloud isn't answering", never "no backup" | `cloudkit_backup_store_test.dart`; the Swift part needs a Mac |
| Files of records that sync deleted stayed for ever and were lost to a record that came back | "Files that nothing uses", spec section 4: 30 days | `left_files_test.dart`, `sync_removed_files_test.dart` |

## Phase 5: lab tests, scans, reports, prescriptions

- [x] File objects: upload before the item, download on arrival, resume, missing file, "still uploading" state
      (`sync_files_test.dart`, `file_standing_test.dart`, `own_sync_files_test.dart`)
- [x] Large files: Drive sends and receives them in parts from and to a file; a clear message over the limit
      (`sync_store_contract.dart`, `drive_sync_store_test.dart`)
- [x] Wi-Fi rule asked before every file, cloud full in the middle, sizes shown before turning a kind on
      (`file_states_test.dart`)
- [x] Type change between kinds; check-in photos with Check-ins; pregnancy items by kind; care-team files
- [x] Deleting a record removes its file from the cloud; proof test (`sync_files_test.dart`)
- [x] Screens: the state in words, for a screen reader too (`own_sync_files_a11y_test.dart`)
- [ ] The Swift part (`has`, `getFile`, `putFile`) built on a Mac, and `icloud_sync_store_test.dart` run there
- [ ] The test sheet's rows 59 to 70 on two real phones

### What the work on files found

| Found | Rule now | Proven by |
|---|---|---|
| A record whose file one phone could not read lost it there after an edit on the other phone | "No file" is said only of an item that was known to have one | `sync_two_phones_test.dart` |
| A PDF was never shown as one: its stored name ends in `.enc` | The kind is read from the name without it (`isVaultPdf`) | `vault_references_test.dart` |
| Two care-team or pregnancy files picked under the same name were one file | Each gets a name of its own (`uniqueVaultName`) | `vault_references_test.dart` |

### What a review of phase 5 found

All fixed before phase 6, each with a test that failed first.

| Found | Rule now | Proven by |
|---|---|---|
| The only copy of a file was deleted by turning a kind off, a new key, or deleting the copy | Fetched first, or counted and asked about | `sync_only_copy_test.dart`, `only_copy_test.dart` |
| A file still needed was deleted when a record was refiled, a phone stopped half way, or a bucket could not be read | At once only after everything was read, and only if it is here or its record is gone; else after 7 days | `sync_refiled_file_test.dart` |
| Three phones differed for ever after a change of type, an edit and a deletion | A withdrawn mark has the time of the choice of type | `sync_refiled_test.dart`, `sync_random_records_test.dart` |
| A synced record said "Local only" | Records, their list and Profile name the clouds | `file_states_test.dart`, `around_sync_test.dart` |
| Two different answers of "Changed on two phones" read the same | Doses, notes and files are shown; what would still read the same says which phone it is from | `told_apart_test.dart` |
| A 99 MB file took 1.9 GB and held up the screens | 25 MB, beside the screens; a file Balsm was ended for rests a day | `sync_files_test.dart` |
| "Sync now" used mobile data without asking | The backup's question, with words of its own | `attention_test.dart` |
| The size of the files was everyone's | Only of the people and kinds picked, and only what syncs | `sync_file_bytes_test.dart` |
| A set of files did not say which is missing; with sync off a file was said to come | Counted, a sign and words on the tile; "not on this phone"; "not in your cloud" | `file_states_test.dart` |
| A full phone was "failed"; items set aside had no name | Said, with what to do; named, also those that need a newer Balsm | `sync_set_aside_test.dart`, `attention_test.dart` |
| One look by a clock months ahead deleted a file | Five separate days; the date is forgotten when it is used | `left_files_test.dart` |
| The Dart limit of the wait for iCloud counted sleep | Counted in steps while Balsm runs | `awake_timeout_test.dart` |
| A picture named .pdf did not open | What it holds decides, then its name | `vault_file_viewer_test.dart` |

**Known and left:** a deletion on one phone together with an old withdrawn mark, while the new kind is off, can leave the
item in place on a phone. It errs on the side of keeping.

## Phase 6: medicines and doses

- [x] Plan as one block; the review card for medicines, also shown on the medicines screen, with both plans in full
      (`medicines_round_trip_test.dart`, `plan_words_test.dart`, `ui/medicines_test.dart`)
- [x] Dose rules: taken once, both times in the history, taken beats skipped when unseen; undo; a dose keeps the plan it
      was logged for (`dose_log_test.dart`, `today_doses_test.dart`, `medicines_round_trip_test.dart`)
- [x] Change the "latest wins" reading rule in `modules/medications/lib/src/presentation/providers.dart`, tested
      without sync too
- [x] The to-take list after a change arrives: none for a stopped medicine, none twice, none missing, on a day the clock
      changes and in another time zone, and for phones that were apart for days. **There are no notifications to
      rebuild and no stock count to subtract from: the app has neither**
- [x] "Last synced…" warning before logging a dose, in the check-in too; spoken to screen readers
      (`own_sync_medicines_a11y_test.dart`)
- [x] `docs/qa/own-cloud-sync-clinical-review.md`: every rule and text to approve
- [ ] A clinical reviewer reads the rules and the wording
- [ ] Full device test sheet on all phone pairs

**Then:** decide on the flag, with decision 10 settled.

### What the work on medicines found

| Found | Rule now | Proven by |
|---|---|---|
| The medicines list kept the plan from before a sync while it was open: a drift stream hands on the rows it read last | The list is read again each time | `reload_test.dart` |
| A dose marked in the check-in was in no list, so it could be taken again | A row of its own, named on the doses still open | `today_doses_test.dart`, `ui/medicines_test.dart` |
| The check-in asked about medicines that were stopped | Only those still taken | `ui/medicines_test.dart` |
| A slot that a clock change makes twice was listed twice | Once | `dose_schedule_test.dart` |
| A mark could not be taken back, and the dose history could not be opened | Undo and Dose history in the sheet of a dose | `ui/medicines_test.dart` |

### What a review of phase 6 found

All fixed before phase 7, each with a test that failed first.

| Found | Rule now | Proven by |
|---|---|---|
| An edit form that was open while the other phone changed the item wrote its old values back; a stopped medicine started again | Save writes only what the patient touched, for every form of a kind that syncs. A plan that changed under the form is asked about, and so is one that was stopped or deleted | `ui/edit_meanwhile_test.dart`, `edit_medication_use_case_test.dart`, `care_provider_edit_test.dart`, `edit_check_in_reading_use_case_test.dart`, `pregnancy_edges_test.dart`, `vaccinations_data_source_test.dart` |
| "Missed" was shown for a dose that was logged in the check-in | "Check: logged at 10:17" | `ui/dose_rules_test.dart` |
| The check-in made extra doses | A medicine logged today is done, with its time; "Another dose?" comes first; the check-in's own date | `ui/dose_rules_test.dart`, `check_in_draft_test.dart` |
| Snoozed here and skipped there could not be marked taken | Taken and Skip wherever the entries disagree | `ui/dose_rules_test.dart` |
| In Arabic, "5 mg · 08:00" was shown as "mg · 08:00 5" | Amounts, times and readings are isolated (`isolated.dart` in core) | `isolated_test.dart`, `ui/dose_rules_test.dart` |
| A medicine typed in on both phones was there twice, and nothing said so | Doses of the same name are named on an open dose; a card offers to keep one | `ui/dose_rules_test.dart`, `today_doses_test.dart` |
| A dose was shown under the medicine's later name | The name and amount it was logged with | `dose_history_test.dart`, `ui/dose_rules_test.dart` |
| A plan could end up beside the other phone's note | Notes are asked about too. Each plan is shown with the note of its phone, and the answer takes both | `item_merge_test.dart`, `ui/dose_rules_test.dart` |
| "Undo" removed both entries of one dose; an answer replaced the real time | "It was one dose"; undoing both asks; a matching entry stays | `today_doses_test.dart`, `ui/dose_rules_test.dart` |
| Two versions were not said where a dose is logged; a deleted medicine had the wrong note | Both said in the sheet and the check-in; the plan that would be kept is in the card | `ui/dose_rules_test.dart` |
| Files over 25 MB that an earlier build sent never arrived, and "Sync now" was advised where it cannot help | Fetched; advised only where the copy can be opened and reached | `sync_files_test.dart`, `ui/attention_test.dart` |
| Turning a kind off left other phones without its files | Said before it is saved | `ui/file_states_test.dart` |
| A medicine stopped on both phones was asked about; a dose this phone could not store was not said | No question; "Doses … may be missing" | `item_merge_test.dart`, `ui/dose_rules_test.dart` |
| Texts promised reminders the app does not send | Corrected in the app; see decision 18 | |

**With `own_cloud_sync` off** the medicines screens look as they did before phase 6: `syncedDoseRulesProvider` picks
what is shown and asked. What counts for a dose never depends on the flag (`DoseLog`, `doses_after_sync_test.dart`). What everyone gets, whatever the flag says:

- To be seen, each with its own changelog note: the check-in does not ask about stopped medicines; a form that was open
  during a change does not undo it; amounts in Arabic; the texts about reminders and "Balsm doesn't ring"; a logged
  dose keeps its amount, and the list shows the plan as it is now.
- Not to be seen: the list is read again when the app comes back and after a sync; the time a dose was logged is stored
  in UTC; a time that a clock change makes twice is listed once; the name and amount of a dose, and the entry that a
  correction belongs to, are stored.

## Phase 7: comfort (optional)

- [x] Join by a short-lived code from the first phone, scanned or typed: works once, for five minutes, after the phone's
      lock (spec section 5, "A code for another phone"; `sync_join_code_test.dart`, `ui/join_code_test.dart`,
      `own_sync_controller_test.dart`). *The native half (`PrivateScreenPlugin`, Kotlin and Swift) is written and has not
      run on a phone.*
- [x] iCloud silent push: the subscription, the handler and the switch `own_cloud_sync_push`, off
      (`own_sync_push_test.dart`). *It has not run: the capability, profiles and background mode are the user's to add
      ([set-up](../../own-cloud-sync-setup.md#silent-push-not-set-up)).*
- [ ] Appointments: left as they are. The app has a table for them and no screen, so there is nothing to sync; the row
      says so

**Why no new package.** The lock and the hidden screen are a small plugin of the app's own. `local_auth` would need
another kind of Android activity for the whole app, and hiding the screen needs native code either way. The QR packages
were in the app already.

### What a review of phase 7 found

Each with a test that failed first, or as noted.

| Found | Rule now | Proven by |
|---|---|---|
| Turning the flag off after use showed a taken dose as not taken | What counts for a dose is read from the entries (`DoseLog`), never from the flag | `doses_after_sync_test.dart`, `ui/doses_flag_off_test.dart` |
| Each phone kept another of the same medicine: both stopped, no question | The answer is stored with the medicine it stopped; a circle of answers keeps the lowest id and asks again | `same_medicine_test.dart`, `medicines_round_trip_test.dart` |
| Using a code could undo a password changed at the same moment | A code never touches the header; two header changes at once are both kept | `sync_join_code_test.dart`, `sync_header_race_test.dart` |
| The key wrapped with a code stayed in the cloud for ten minutes or more | An object of its own, deleted before the key is given, or when the sheet closes | `sync_join_code_test.dart` |
| A good code was ignored after a connection error | Only a refused code is remembered | `ui/join_code_test.dart` |
| "No longer works" was said although the code could not be stopped; hints for a camera that may not be used | Said only once it is so; typing is offered instead | `ui/join_code_test.dart` |
| A dose logged as Taken and Skipped was a plain "Logged as taken" in the check-in | "Recorded differently" with it; "Undo all" for more than two | `ui/dose_rules_test.dart` |
| With the flag off, Dose history had lost "Corrected" and its line | Both are back while it is off | `dose_history_test.dart` |
| Saving a height, a note or a first weight wrote back the other phone's weight or height: the forms show some values rounded, or opened empty | What was not typed is not written (growth, check-in, medical profile). Pregnancy visit and records already held | `ui/edit_meanwhile_forms_test.dart` |

### What the review after that found

Each with a test that failed first.

| Found | Rule now | Proven by |
|---|---|---|
| One phone kept a medicine, the other deleted just that one before it synced: both stopped, no question | A stop stores what it knew; when it did not know of the answer the patient is asked, and nothing is started unasked | `same_medicine_test.dart`, `medicines_round_trip_test.dart`, `ui/dose_rules_test.dart` |
| A lost connection used up a good join code: the phone took its own claim for another phone's | A phone remembers its claims for a code while Balsm is open; an offer that is gone asks for a new code | `sync_join_code_test.dart`, `sync_join_code_break_test.dart` |
| An offer of an earlier build stayed in the copy's header | The header is stored again without it when it is seen, with what other phones change at that moment | `sync_former_offer_test.dart` |
| A code that the cloud listed late was refused until the camera sheet was opened again | It is tried again after five seconds | `ui/join_code_test.dart` |

## What is open for the user

**Before patients get it**

- [ ] The [test sheet](../../qa/own-cloud-sync-test-sheet.md) on real phones: Android with Android, iPhone with Android,
      iPhone with iPhone
- [ ] A clinical reviewer reads [the rules and the wording](../../qa/own-cloud-sync-clinical-review.md)
- [ ] The privacy owner approves the texts (`own_sync_texts.dart`), the disclosure's version is raised, and the question
      about Egypt's PDPL has an answer (decision 10)
- [ ] The website's privacy policy, the App Store privacy labels and the Play Data safety form
- [ ] Apple: `SyncObject` with its three fields deployed to Production, then the iCloud rows again with a TestFlight build
- [ ] Google: the Drive quota of our project, and whether use above it is charged
- [ ] A native Arabic reviewer: the table in phase 2, the texts `jc_*` and `js_*` of phase 7, and
      `md_same_both`, `dose_undo_all`, `dose_undo_all_t`, `md_none_*`, `js_gone`
- [ ] The camera text of iOS (`NSCameraUsageDescription`, `Info.plist` and `ar.lproj/InfoPlist.strings`) speaks only of
      prescriptions and records. Proposed, not changed: "Balsm uses the camera so you can photograph a prescription or
      health record, and scan a code from another phone." / «يستخدم بلسم الكاميرا لتصوير وصفة طبية أو سجل صحي، ولمسح رمز
      من هاتف آخر.»
- [ ] Turning on `own_cloud_sync`

**To decide**

- [ ] Decisions 2 to 17: confirm them, or say otherwise
- [ ] Decision 18: the store listings still promise "Gentle reminders for every dose"

**Only if wanted**

- [ ] Silent push: the capability, new profiles, the background mode, then `own_cloud_sync_push`

---

## Pull request #230

The recommendation was follow-up pull requests after #230 merges. **The user did not approve it: the work stays on
`feat/cloud-backup` in #230.** What follows from that:

- The phases, their order and the flag stay the same. Each phase is its own group of small commits.
- #230 should not merge between the start of phase 2 and its end.
- The known cost is a later backup and a larger review. #230 already changed 321 files before sync began.

**2026-12-28, the user's choice:** no progress card in "Profiles and data" (the list and a kind's editor), as in the
design: the main button says "Syncing…". The card with Stop stays in set-up and in Storage & cloud.
What will happen, and what went wrong, is said shortly in the row of the cloud it is about, not in boxes under the list.
Design update of 2026-12-28 (`storage.jsx` so9): a kind says "Backup · Synced 5 min ago" without place names, which only a screen reader still hears; a cloud losing its copy says so in red in its row.
The sheet can be closed while a choice is saved: the choice is kept on the phone first, and the run goes on without the sheet. Set-up and joining still stay open until they are done.
Choices are made one after the other, and a move looks again at what is chosen right before it takes the data off the former cloud (`_inTurn`, `moving_between_clouds_test.dart`).
Leaving a cloud, or deleting its copy, first drops the moves that go to it. A joined copy takes no choice until it was read.
A cloud whose copy could not be deleted takes the moves to it up again, unless the patient chose something since.
2026-12-28, the user's choice: "Profiles and data" is only in Storage & cloud, not on each cloud's page (the design shows it there to read only).
