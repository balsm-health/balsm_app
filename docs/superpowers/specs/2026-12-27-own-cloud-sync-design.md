# Sync to the patient's own iCloud / Google Drive, per kind and per profile — design

Status: go-ahead for the whole design 2026-12-27. All seven phases are built, behind a flag that is off; decisions 2 to
18 in the plan are working defaults the user has not confirmed one by one. What is open is listed at the end of the plan.
Repos: `balsm_app` only (no API changes).
Plan: [`../plans/2026-12-27-own-cloud-sync.md`](../plans/2026-12-27-own-cloud-sync.md)
Builds on: [`2026-12-06-cloud-backup-design.md`](2026-12-06-cloud-backup-design.md)
Design source: `storage.jsx` (whole) and the changed parts of `backup.jsx` (`BkProfilesSheet`).

## Intent

A patient chooses, for each of ten kinds of data and for each profile, which of their own clouds that data syncs to,
and it really happens: another phone of theirs shows the same data, and turning a kind off really removes it from that
cloud.

Decided already, not reopened here: Balsm Cloud stays grey and "Coming soon", and nothing is ever sent there. The
targets are the patient's own iCloud and Google Drive.

## 1. What sync promises

In plain words, for the patient:

> **Sync keeps the kinds you choose the same on all your phones.** Add a reading on one phone and it shows on the
> other. Delete it on one and it goes from the other, and from the cloud.

| | Backup | Sync |
|---|---|---|
| What for | Getting everything back after losing a phone | Using Balsm on more than one phone |
| What it holds | Always every profile, all data, every file | Only the kinds and profiles you choose |
| Older copies | Yes, about five weeks of history | No, only the current state |
| A mistake (a wrong delete) | Can be undone from an older copy | Is copied to every phone |
| Where | One cloud, or two ("Also back up here", 2026-12-29) | Any mix of your clouds |
| How many phones | One phone writes each backup | All your phones read and write |

What each case sees:

- **Two phones, same person.** Each has a full copy and works without internet. Changes cross when both have been
  online with Balsm open, or when the phone allows a background run. We say "when you open Balsm", never "instantly".
- **A second phone joining.** It finds the synced data, asks whether it is yours, opens it with the key or password,
  shows what will arrive and what this phone will add, then does it.
- **One phone only.** Works, and the chosen kinds have an up-to-date copy that a next phone can join. It is not a
  backup: no history, and only what was chosen. The screen keeps recommending backup.
- **Two people, one patient** (both parents of a child): **not covered**. Sync is for one person's own phones. Family
  links are the feature for that.

### Limits stated to the patient

Another phone may be behind. For medicines that is a safety matter: a phone that has not synced can show a dose as not
taken when it was taken on the other phone. See [Doses](#doses).

## 2. What the code has today

Verified on `feat/cloud-backup` at `f0eb435`.

| Fact | Where | Consequence |
|---|---|---|
| Rows are written by raw SQL in about ten data sources, several with `INSERT OR REPLACE`; there is no shared write path | modules' `infrastructure/drift/` | Track changes in the database itself, not in each module |
| Most tables have no usable `updated_at`; many deletes are hard | `app_database.dart` | Sync keeps its own versions and deletion marks |
| Vitals are nullable columns **on the check-in row** | `check_in` | One row belongs to two kinds; it must be split for sync |
| Check-in photos are `health_record` rows with `source = 'check-in'` | `record_document.dart` | They belong to Check-ins, not to Scans or Reports |
| `dose_events` and `entry_provenance` are append-only, by trigger | `app_database.dart` | Merge by union, never by update |
| A medicine "delete" sets `end_date`; it is an edit | `drift_medications_data_source.dart` | No deletion to send; it syncs as an edit |
| Each phone creates its own id for the account's self profile | `ensureSelfHealthProfile` | The same person has different ids on two phones; needs mapping |
| Device-only accounts have a different account id on each phone | `docs/offline-account.md` | Joining needs a person to say "this is mine" |
| `appointment` has a table but no screen and nothing writes it | the screen was removed | The Appointments kind has nothing to sync today |
| Vaccinations, growth, pregnancy and family groups are in no kind | same file | Must be placed (section 3) |
| Drive `put` looks a file up by name and overwrites it, with no concurrency check | `drive_backup_store.dart` | Fine for one writer, unsafe for two phones |
| CloudKit backup records are in the default zone and found by query | `CloudKitBackupPlugin.swift` | The default zone has no change tokens; sync needs its own zone |
| The care-team mirror sends to Balsm's server, is last-writer-wins on the phone's clock, and is switched off | `care_team_sync_service.dart` | Left alone. Its outbox and cursor tables are not reused: their meaning is "Balsm Cloud" |
| `ConflictResolver` has a five-minute duplicate rule for doses and is not wired in | `concurrent_conflict_resolver.dart` | Superseded by [Doses](#doses); not used |

SQLite's behaviour with these writes was checked on SQLite 3.55 with foreign keys on: `INSERT OR REPLACE` fires the
insert trigger but not the delete trigger, does cascade to child rows, and fires their delete triggers;
`INSERT OR IGNORE` on an existing row fires nothing. So a trigger must only mean "look at this item again", and the
engine must compare the item's real state. The app bundles its own SQLCipher; the same check there (SQLite 3.55, cipher
4.22) gives the same results and is now a test, `app/test/own_sync/sync_triggers_sqlcipher_test.dart`.

## 3. Data model: what each kind holds

"Item" is the unit that syncs: one main row with its child rows.

| Kind | Items | Files |
|---|---|---|
| `labs` | `health_record`, `type = lab`, not from a check-in | `file_path` |
| `scans` | `health_record`, `type = scan`, not from a check-in; `pregnancy_item`, `kind = scan` | `file_path`, `attachment_ref` |
| `reports` | `health_record`, `type = report`, not from a check-in; `pregnancy_item`, `kind = doc` | same |
| `rx` | `prescription` | `attachment_path` |
| `meds` | `medications`; `dose_events` | none |
| `vitals` | the vitals half of `check_in`; `growth_entry`; `pregnancy_item`, `kind = measure` | none |
| `checkins` | the other half of `check_in` (mood, pain, note) with `check_in_symptom` and `check_in_pain_region`; `health_record` with `source = check-in` | the photo |
| `medical` | `allergy`; `chronic_condition`; `emergency_contact`; blood type, weight and height on `health_profile`; `vaccination_record`; `pregnancy` | none |
| `care` | `care_provider` with `care_provider_file` | files; links as text |
| `appts` | `appointment` (empty today) | none |

`entry_provenance` ("added by…") travels inside the item it describes, so it is removed from the cloud with it.

**Belongs to no kind, but travels as needed:**

- **Profile card**: name, date of birth, sex, relationship, group, colour, open/closed, prenatal link. Sent for a
  profile as soon as any of its kinds syncs to a cloud, because the other phone cannot show data without knowing whose
  it is. The screen says so. Date of birth stays inside the encryption like everything else.
- **Account details** (`account_details`): first and last name, handle, bio, gender, nationality, phone, date of birth
  and national ID of an account that is only on the patient's phones. They go with the account holder's medical profile
  (kind `medical`), never with a family member's. The item is called `self`; the account's id is not sent.
  An online account's details are kept by Balsm's server: it neither sends its own nor writes any here. What another
  phone sent it passes on unread, like an item only a newer app knows, or that phone's details would leave the cloud.
  Removing the row on a phone (going online, removing the account) removes nothing elsewhere.
- **Account settings** (`account_settings`): the language, for every account, also with the medical profile. The country is
  not in it (user, 2026-12-30): it says where a device is and which emergency numbers fit. What
  the app only started with is dated 0, so a choice made on any device beats it. What belongs to the device (permissions,
  analytics consent, backup settings) is not in it.
- **One cloud at a time (user, 2026-12-29).** The medical profile, with the details and settings above, syncs to one cloud
  only, so that two cannot disagree (`SyncKind.isInOneCloud`). Choosing another cloud moves it. "Sync all" to a second
  cloud leaves it where it is. Two devices that each chose another cloud end in the one chosen last. The profile card
  (name, date of birth, sex) still goes wherever any kind syncs. Balsm Cloud follows the same rule once it opens.
- **Home cloud (design 1798620469-2932).** One row, "Home cloud", under "Whole account" holds what is in one cloud at a
  time: who the family is, basic info, medical profiles and settings. It is the kind `medical` in the policy, chosen for
  the whole account: a person has no choice of their own for it, and choosing it clears one made before. Moving it is
  asked once more. "Sync all" is about the records only and does not change it.
- **The Home cloud row has one icon (user, 2026-12-31; not in the design):** the home cloud's, or this device's while
  there is none. The copies are in its text, the backup in what is spoken.
- **iCloud as the home cloud (user, 2026-12-30; not in the design).** iCloud syncs on iPhone only, so an Android device
  never gets the medical profile from there. The sheet says so while iCloud is ticked.
- **Copies of basic info.** The design calls the copy that goes with records in another cloud read-only. It is not: a
  device that only has that cloud can edit it, and the edit is merged like any other. So the app says "a copy".
- **Family groups** (`member_group`): sent when a family member's profile card is.
- **The least a dependent item needs**: a pregnancy item takes its pregnancy's row; a half check-in takes only its id
  and time.

**Never synced:** `active_profile`, `disclosure_acceptance`, `cache_entry`, `map_pack_*`, `sync_outbox`, `sync_cursor`,
sync's own tables, app settings and all keys. A test fails when a new table is in neither list, so every new table is a
decision.

### Rows shared between kinds

- **Check-in.** Two halves with separate versions and separate places. If only Vitals arrives, the phone creates the
  row with the existing "mood not reported" value (`_moodNotReported`); the rest is filled in if it arrives. A delete
  clears only the halves whose kind syncs, and removes the row once nothing is left. A row has one time. When its
  halves arrive with two, because the time was edited on one phone while only one kind synced, the half edited last
  decides, and the other half follows it; no value is changed by that.
- **Check-in photos.** The photo's record belongs to Check-ins. It syncs with its picture, as any
  record with its file does. Until the picture is here, the phone says in words that there is one, never a broken
  picture, and the edit form says that a new photo replaces it. A photo
  and its check-in are two items. When the check-in stays because it was edited later than it was deleted, its photo is
  put back too, by the phone that still has it ("Files that nothing uses", section 4).
- **A record whose type is changed** (lab to scan) leaves one kind and enters another. If the new kind does not sync to
  that cloud, the item is removed from the cloud as *withdrawn*, not *deleted*: the other phone keeps its copy.
  The withdrawn mark carries the time at which the **type** was chosen and is compared with that alone. With the time of
  the newest edit of any field it beat a newer choice of type, and three phones then differed for ever.
- **Profile.** Name and personal details are the profile card; blood type, weight and height are `medical`.

### Identity

- Items use their existing random ids; the same item has the same id everywhere.
- Profiles are translated at the edge: the cloud has its own profile id, and `own_sync_profile` maps it to the local
  one. Local ids are never rewritten. Self maps to self. When both phones have family members, joining asks "Same
  person?" for each one, and never guesses from a name.
- Default groups map by `system_key`.
- Account ids and file paths are never sent; the receiving phone fills in its own.
- The same thing typed on both phones before joining has two ids and **shows twice**. Joining says so. Automatic
  duplicate removal is left out: guessing wrong about a medicine is worse than a visible duplicate.

## 4. Tracking changes, merging and conflicts

### Tracking

- Triggers on the tables above write `(item type, item id, time)` to `own_sync_dirty`, inside the patient's own write
  and only while sync is on. Every writer is covered, now and later, with no change in the modules.
- Before each run the engine reads each marked item, compares it field group by field group with the hash it last saw
  (`own_sync_version`), and stamps only the groups that really changed. An item that was known and is gone gets a
  deletion mark.
- Turning sync on, joining, and starting after a gap run the same comparison over everything. Triggers make it fast;
  the comparison makes it right. When turning on or joining, it is part of that same step, so whatever the patient
  edits afterwards can be told from what was here before.
- Data arriving from the cloud is written in one transaction with tracking suspended, so phones never echo each other.
  A core event then tells screens to reload. Today's change streams are private to each module, so each module needs a
  small listener.

### What counts as changed now

A mark says that a row was touched, not that every field in it changed. So a field gets the time of a change only when
sync had seen another value there before. Everything else is dated as follows:

| What is found | Its date |
|---|---|
| A value sync never looked at: turning on, joining, linking a family profile, a field a newer app version adds | A **starting version**: the item's own date where it has one, else the oldest possible. Never "now" |
| A difference, or a missing row, that no trigger marked (after a gap, a restore, tracking suspended) | Just after the version it replaces: it beats what this phone knew, and no edit made since |
| What the app decides by itself: a second primary contact made ordinary, a profile added automatically | The same. It never beats the patient |
| "Keep it", for an item deleted on another phone | The item's fields keep their own dates; they only now know of the deletion |

**Never filled in is not cleared.** An empty starting version loses to any filled one of the same date, so a joining
phone's blanks never empty the other phone. A field that held a value and was then cleared is a change like any other,
and the clearing syncs.

**Starting versions that differ.** The same value gives the same stamp on every phone, so equal items join without a
question. A medicine's plan, a check-in report or a reading that differs is asked about, as an edit would be. For
the other fields the later date is used. An edit answers only the versions it had seen: if a phone edits a plan before
it has read the other phone's, the patient is still asked.

Not exact, on purpose: the mark is per row and keeps only the last time. Two fields of one item edited an hour apart,
with no look in between, both get the later time.

### Joining again after a stop

Stopping on a phone ("Stop on this phone", "Delete the copy for all my phones", a copy that vanished) does not make it
forget. What sync knew of each item stays in the phone's own encrypted database, and the triggers go on marking what is
touched. Nothing is sent. When the phone joins again, or starts a new copy, it compares everything:

- **An edit made while stopped has its own time.** It wins over an earlier edit on another phone and loses to a later
  one, exactly as if the phone had only been offline. Before this, such an edit was dated by the item's creation and
  was lost without a word.
- **An item deleted while stopped is deleted on the other phones too**, under the rules for deletions, and the deletion
  guard asks first when there are many. The joining screen says so before it happens.
- **What was not touched** keeps the date it had, and undoes nothing.

Signing out or removing the account ends this memory together with the data. The working default is "recognise"; the
other way is to ask about each difference. **Open: decision 11 in the plan.**

### Not every disappearance is a deletion

`discardOwner`, `rekeyOwner`, `mergeOwner`, `adoptOwnerAsDependent`, `clear`, `clearAll`, a restore and a reinstall
remove or move rows without the patient deleting anything. These paths suspend tracking and end or carry over that
account's sync state explicitly. As a last guard, if more than 20 items **and** more than half of one kind of one
profile vanish in one look, nothing is sent: that kind pauses and asks, "Were these deleted on purpose?" What is added
or edited in that kind while it waits is kept and sent after the answer. The two halves of a check-in wait separately,
and one answer leaves the other half's question as it was.

### Clocks

- Each change is stamped with a hybrid logical clock: time, counter, random phone id. A later change that has seen an
  earlier one always sorts after it, even if a phone's clock is wrong.
- Both clouds return their own time (record or file dates). Changes waiting to be sent are corrected by the difference
  to the phone's clock, and so are choices and answers made between runs, never ahead of the cloud's time. A stamp that claims to be later than the
  cloud's own time for that upload is treated as that time, in items and in choices alike, so a phone set to 2030 cannot win forever.
- **Changed while building.** Differences under five minutes were to be left alone. A test showed that a phone four
  minutes ahead then wins against an edit made elsewhere after seeing its change, so every difference is corrected.

### Merging

Every phone reaches the same result whatever the order of arrival. That also lets data relay: Android to Drive to
iPhone to iCloud to another iPhone.

| Data | Two phones, both offline | Result |
|---|---|---|
| Dose events, provenance | Both add | Both kept |
| A reading or check-in | Both add | Both kept; they are two readings |
| | Both edit the same one | Newer wins per half; the other is kept for review |
| | Deleted on one, one half edited **later** on the other | Both halves come back, and **the patient is asked** about the whole check-in, once. Deleted later than the edit: it is gone, without a question |
| Records, prescriptions, care team, profile card | Edit different fields | Both edits kept |
| | Edit the same field | Newer wins |
| A medicine | Edit its notes on one, dose on the other | Both kept |
| | Both change dose or schedule | Newer is used and **the patient is asked**, with both plans in full, also on the medicines screen. Name, dose, schedule, start and end move as one block, so half of each plan is never mixed. Whether a plan had ended is worked out by UTC, the same on every phone |
| Blood type; date of birth, gender and national ID of a device-only account | Different ones on each phone when they first meet, or changed on both | **The patient is asked.** Until then each phone keeps showing its own, and neither is given the other's. One that was never filled in takes the other without a question. A new phone shows none until the answer |
| Allergy, condition, emergency contact, medicine | Deleted on one, edited on the other | **Kept**, and the patient is asked. An extra allergy is safer than a missing one |
| Anything else | Deleted on one, edited on the other | The later action wins |
| Primary emergency contact | Two after merging | The newer stays primary |

"The patient is asked" means a review card, "Changed on two phones", with both versions and the time of each. It stays
until answered.

**Changed while building.** The first design kept the version not in use on the phone only, in `own_sync_conflict`. Then
only the phone that saw both could ask, and an answer given elsewhere could not reach it. So all versions that did not
know of each other travel inside the item, encrypted like the rest, until an answer that has seen them all replaces them.
Any of the patient's phones can ask, and one answer ends the question on all. There is no `own_sync_conflict` table;
`own_sync_version.needs_review` marks the items. An ordinary edit of a waiting item keeps the question open, unless the
edit would lose to the other version.

### The same medicine kept differently

The answer to "The same medicine twice?" stops the others and stores with each which one was kept (`replaced_by`) and
the end it had of its own (`end_date_before`), as part of the plan. Two phones that each kept another one leave a circle:
each is stopped because of the other. A circle is no answer. `SameMedicine` in `modules/medications` reads it, from the
data alone, so it is the same on every phone, in any order, and with the flag off: the lowest id runs on, and the patient
is asked again, unless the plans are equal. Any answer, saving the plan, or deleting it ends the circle.

One phone can also stop, with an ordinary "Delete", just the one that the other phone kept. Then none runs. An ordinary
stop therefore stores which medicines it knew to be stopped because this one was kept (`stopped_knowing`, also through
another one, empty for none), and the own end, in the plan too. When one is there that the stop did not know of, the
patient is asked "Is this medicine stopped?", on every phone, with the plans as they were:

- **Nothing is started unasked.** Until the answer, none of them runs.
- **"Yes, they are all stopped"** stops the kept one again, now knowing of the others. **"No, put this one back"** is the
  answer "keep this one". Either ends the question on all phones.
- **A stop after the answer had arrived was meant** and asks nothing. Nor does a plan that ended on its own day, one that
  was edited to end, or a group whose plans were all over before.
- Saving a note of a stopped medicine leaves the question; saving its plan with another end answers it.

Not covered: a stop from a build before this column says nothing of what it knew, and is taken as meant.

### Doses

Entries are only ever added. An entry made by someone who saw another one names it (`parent_event_id`) and counts
instead of it. An undo is an entry too (`outcome` = `correction`). The rule is `DoseLog` in `modules/medications`, and
it holds without sync as well.

- Entries that do not know of each other all stand, in this order: **taken, snoozed, skipped, missed**. The first one
  counts, because a taken dose that reads as open is taken again.
- The same slot marked **taken** on both phones counts once. Both times are shown, because it may be a real double dose.
- **Taken** on one and **skipped, missed or snoozed** on the other: shown as taken, with "Recorded differently: Taken
  08:02, Skipped 08:05". The patient is asked which is right, and the answer ends it on both phones. (The first design
  said "Recorded differently on your phones". It can also happen on one phone, so the text names no phones.)
- A dose keeps the name and amount it was logged for (`dose_events.medication_name`, `dose_amount`; empty in entries
  from before). A dose logged at a time that is not in the plan, from the check-in or from a plan that changed
  meanwhile, is a row of its own, and the doses still open that day name it.
- `recorded_at` and `snooze_until` are moments (UTC). `scheduled_at` is the time on the patient's clock, so 08:00 stays
  the same dose on a phone in another time zone.
- If medicines sync and this phone has not synced for over an hour, today's medicines, the sheet of a dose and the
  check-in show "Last synced 3 hours ago. Doses logged on your other phone may be missing", with "Sync now". It informs
  and never blocks logging. With two clouds the one that is furthest behind counts.
- Balsm sends **no notifications** about doses and keeps **no stock count**. The to-take list is the only reminder; it
  is built again after every sync.

### Deletion that really removes

- Cloud objects are never edited in place. A change writes a new object, then deletes the ones it replaces. Nothing we
  store in Drive has older revisions, because no file is ever updated.
- Deleting an item rewrites its object without the item and deletes the old object and any file, from whichever phone
  deletes, even if the other phone wrote it. What remains is a deletion mark: a random id and a stamp, no health data,
  encrypted like the rest.
- Deletion marks are kept while that kind syncs there. They are tiny, and dropping them is what would let a phone that
  was off for a year bring deleted data back.
- Vaccinations, growth and pregnancy items are soft-deleted on the phone; in the cloud they are removed fully.
- Two things we say plainly: **older backups still contain the item** until they age out (about five weeks), and Apple
  and Google may keep internal copies for a time, which stay encrypted.

### Whole forms from an old screen

A screen may have been open while a run brought a change. Saving it writes only what the patient changed since the
screen was opened, onto the row as it is stored now (`editedSince`); deleting one reading of a check-in takes away that
reading and nothing else. Lists, charts and Home are read again right after each merge and when the app is opened again.

### Files that nothing uses

One rule for every encrypted file on the phone (scans, PDFs, photos), whatever left it behind: another phone's
deletion, a record given another file, a screen that removed the entry alone, or an earlier version of the app.

- A file is **used** while any record, prescription, pregnancy item or care-team entry that is not deleted names it. By
  its name alone, so an account that went online since does not make its files look unused.
- A file that nothing uses is noted with the day it was first seen so, and deleted **30 days** later (`LeftFiles.wait`),
  if it was also found unused on **five separate days** (`LeftFiles.days`): one look by a clock that is months ahead
  deletes nothing. Used again before that, it starts over; a trigger forgets the date at once, not only at the next
  look. A clock that was set back starts it over too.
- When sync removes a record that has a file, the row is kept as it was for the same 30 days. If the record comes back,
  it finds its file again. If a check-in stays while its photo's record was removed, the record is put back and sent
  again; if that check-in goes after all, the photo's record goes with it.
- While it waits, the file is left out of new backups. It still counts as storage, because it still takes room.
- Looked at once a day when Balsm is opened, never while a backup is being restored, and only with the flag on.
- The patient's own "delete" in Records deletes the file at once, as before.

### Sync's own tables

In the encrypted database, and part of its backup. Nothing is written to them until sync is turned on.

| Table | Holds |
|---|---|
| `own_sync_installation` | This installation's random id. Emptied by a restore, which makes the next run take a new one and read everything again |
| `own_sync_account` | Which accounts sync, whether one is paused, whether everything must be compared |
| `own_sync_cloud` | The synced copy used in each cloud, whether it was ever found there, its choice list, how far it was read, the name of its header and since when that is missing |
| `own_sync_profile` | Which profile here is which in the cloud, where the ids differ |
| `own_sync_version` | Stamps and hashes of each item; values only where the item's own row does not hold them |
| `own_sync_object` | The objects known to be in the cloud. Emptied by a restore |
| `own_sync_agreed` | Who agreed to syncing (the patient; each adult), and when |
| `own_sync_paused` | Kinds waiting for "Were these deleted on purpose?" |
| `own_sync_removed_row` | Rows with a file that sync removed here, as they were, for 30 days |
| `own_sync_left_file` | Files on this phone that nothing uses, and since when |
| `own_sync_file` | The hash, size and name of each file that takes part, by its path here, and what went wrong with it |
| `own_sync_upload` | Uploads that broke off, to go on with. Emptied by a restore |
| `own_sync_waiting` | Files that a cloud does not have yet. Emptied by a restore |
| `own_sync_dirty`, `own_sync_suspended` | The triggers' marks (time 0: touched, time unknown); whether tracking is suspended |

A backup made while another account is being deleted leaves out that account's rows and its marks, and keeps the marks
of the others: they hold the time of changes not sent yet.

## 5. How it is stored in the cloud

### Objects

A *bucket* is one share of one kind of one profile. Items are spread over buckets by a hash of their id: 32 for doses,
16 for readings and check-ins, 4 for the rest. Logging one dose then rewrites a few kilobytes, not the history.

Measured in phase 1 with invented data for ten years (5 doses, one reading and one check-in a day: 25,555 items), as
the encrypted size of one bucket, which is what one change uploads:

| Kind | Buckets → size |
|---|---|
| Medicines and doses | 8 → 115 KB, 16 → 57 KB, **32 → 29 KB**, 64 → 13 KB |
| Vitals | 4 → 37 KB, 8 → 18 KB, **16 → 9 KB**, 32 → 5 KB |
| Check-ins | 4 → 37 KB, 8 → 18 KB, **16 → 9 KB**, 32 → 5 KB |

The starting numbers stay: more buckets save little and add files to list and fetch when a phone joins. All ten years
come to 1.2 MB in 68 objects. On a cloud container in debug mode, with a pretend cloud that answers at once: the first
sync took about 10 seconds, a second phone joining about 16, a run with nothing to do or one new dose under half a
second. Real phones and clouds are still to be measured.

After phase 2's work on speed, on the same machine: turning on 6.6 s (the longest time the app does not answer 0.33 s),
the first sync 1.4 s, joining 14.6 s (longest 0.17 s), a run with nothing to do 0.26 s.

Phase 4, with the kinds the app offers now, measured through the app's own controller on the same kind of machine: ten
years of one full check-in and one reading a day (7,300 rows with vitals, moods, notes and symptoms) are 35 objects,
404 KB in all, the largest 18 KB. Turning on 4.7 s (longest hold-up 0.14 s), the first sync 0.8 s, joining 6.8 s
(longest 0.06 s), a run with nothing to do 0.1 s, one new reading out 0.14 s and in 0.18 s. The app then reads all of
them in 0.06 s. Real phones and clouds are still to be measured.

**Progress, stop, carry on.** Setting up works in small steps and says what it does and how many items are done. The
app stays usable. "Stop" ends it after the current step: what is done stays, the copy stays on, and "Carry on" or the
next run goes on from there. The first look at the data is local, so a run finishes it before it sends anything. The
same holds when the app is killed. One limit: an edit made after turning on, but
before the first look has reached that item, has a known time but not a known content. Both versions are then kept and
the person is asked; one deleted in that time counts as deleted then.

```text
sync/<set id>/<random name>      encrypted object
  tag                            keyed hash naming its bucket, meaningless without the key
```

Two phones can write the same bucket at once, and neither cloud gives us a lock on Drive. So:

1. A phone reads **all** current objects of a bucket, merges them with its own state and uploads the result under a new
   random name.
2. It deletes only the objects it merged.
3. If another phone wrote meanwhile, both objects remain, and the next phone to look merges them.

Nothing is lost if a run is cut short between steps 1 and 2; there is only an extra object to tidy.

**An object that is listed but cannot be read just now** is not gone. The phone keeps it as unread, tries again at each
run, does not say "Synced" and does not delete it, until a listing says it was removed. If it is the choice list,
nothing is sent. **A listing that leaves an object out** does not prove it is gone either: full listings lag and can be incomplete. For
each object it knew, the phone asks the cloud directly, and forgets it only when the cloud has none. For the copy's
first object (its header) one such answer is not enough: the copy counts as deleted only when a listing of changes names
the header as removed, or when the cloud has none in two runs at least ten minutes apart. Until then the state is "Not
synced yet" and nothing is deleted. A header that is replaced (a new password) stays beside the new one for at least ten
minutes, so its removal is never read as the end of the copy.

Every store must keep these apart; `test/own_sync/store/sync_store_contract.dart` in
`packages/core` holds the promises each store is tested against.

**Files** (scans, PDFs, photos) are separate encrypted objects.

- **One object per content.** Its tag is a keyed hash of the content alone, so two records that share a file share one
  object, and it goes when the last of them stops naming it. (The first draft had item and field in the hash; then the
  same file would have been sent once for each.) Name, type and exact size are inside the encryption; the size is
  padded.
- **What an item says of its file:** the content's hash, its size and the name the patient gave it. Never a path. The
  row gets a path at once, and the file follows.
- **Up:** the data that names no unsent file first, then the files, then the items that name them. So no phone hears of
  a file that is not there. Before every file the phone asks again whether it may use the network.
- **Down:** after the data, to the app's cache folder, encrypted as it came. It is opened, checked by size and hash, and
  only then stored in the encrypted vault. One that is missing or damaged is said to be so and tried again, a
  damaged one after an hour at the earliest.
- **Broken off:** Google Drive goes on where it stopped, in both directions (parts of 2 MB, for files of 5 MB and more on
  the way up). iCloud's API has no way to go on with a file, so that file starts again; finished ones are never sent
  again.
- **Limit: 25 MB a file** (`kSyncFileLimitMb`). To encrypt a file for the vault or for the cloud the phone holds it in
  memory several times over: a 99 MB file took 1.9 GB. A larger one stays where it was added, which both phones say, and
  it is in the backup. Its size is looked up; it is never read. The first draft had 100 MB; the limit can go up once
  files are encrypted in parts.
- **Beside the screens:** files of 256 KB and more are encrypted, decrypted and hashed in an isolate.
- **A file Balsm was ended for:** before a file of 1 MB and more is taken into memory, that is noted
  (`own_sync_attempt`), and the note goes when the work ends. A note that is still there when the next run begins means
  that the phone ended Balsm meanwhile. The file rests for a day, the record says so, and everything else goes on.
- **Deleted from the cloud** when no item there names it any more: the record was deleted, given another file, or its
  kind or person turned off. It goes **at once** only after a run that could read everything, and only when the file is
  on this phone or its record was really deleted. A file that a record here still waits for stays, whatever became of
  its kind, until it is here. An object that nothing explains may belong to an item that another phone is about to send,
  so it waits 7 days, and goes only after a run that could read everything.
- **Before a copy goes, its files come.** "Start again with a new key", "Delete the copy for all my phones" and "Stop on
  this phone" first look for files that are only in that cloud. They are fetched; what cannot be is counted, and the
  patient is asked. No text promises more than "what is on this phone stays".
- **In no cloud:** when a file is not here and the only cloud there is does not have it either, the record says so. With
  two clouds the other one may have it, and it is "not on this phone yet".
- **A file that cannot be read here** is no change. The item goes without a word about it, no other phone reads that as
  "removed", and the cloud's copy stays.

### Turning off, moving, and different choices on two phones

**The choice belongs to the cloud, not to the phone.** Each cloud holds one encrypted choice list: a default per kind
("All profiles"), a profile's own choice where it has one, and which profiles take part. Every phone using that cloud
reads the list first and only then sends data. This matches the design's "one choice for the whole account".

| Action | What happens |
|---|---|
| Turn a kind on | The list changes, data uploads, and the other phones fetch it on their next sync |
| Turn a kind off | The list changes first, then that data is deleted from that cloud. Every phone keeps its own copy and stops syncing it there |
| Change made offline | Shown as "Waiting to be removed" until the cloud confirms |
| Move from one cloud to another | Upload to the new one, check it is complete, then delete from the old. If the first part fails, nothing is removed. Until then the old cloud says "Will be removed once it is all in iCloud". The note of it survives closing the app |
| Different choices made on two phones | The later change wins per kind and profile; if equal, "off" wins |
| A phone was offline when it was turned off | It reads the list first, sees "off", and does not send |
| Turned off and on again | A new random scope id is used, so leftovers from before are recognised and deleted |
| iPhone and Android with different clouds | Each shows the clouds it can use. An Android phone has no iCloud; it neither shows nor changes iCloud's list |

**"All profiles", own choice, Mixed.** As in the design. An own choice replaces the default for that kind; "Use the
same as all profiles" removes it. "Mixed" is worked out from the selected profiles and never stored. "Sync all" applies
to every kind that can sync. A profile that is not in the list is **not** synced: the safe default when phones
disagree.

**Disconnect.** The design says the copy is deleted. With another phone still using it, that would stop the other phone
as well, so the sheet asks: "Stop on this phone" or "Delete the copy for all my phones". With one phone it is the
design's text. A backup in the same cloud is not touched.

"Delete the copy for all my phones" lists the copy again after deleting, for what another phone wrote meanwhile. What a
phone writes later still, in a run that was already under way, it removes itself at its next run, when it finds the copy
gone: only objects it wrote or had read. If that phone never runs again, those objects stay, encrypted, and can be
deleted in the cloud's own settings.

### Encryption and keys

- Everything is encrypted on the phone before upload: AES-256-GCM, with a separate key per object derived from the sync
  key. The set id, object name and tag are authenticated, so objects cannot be swapped.
- **Its own key.** Sync gets a random 256-bit key, not the backup's. Backup keys belong to one phone's backup and are
  removed with it; sharing one key would let deleting a backup break sync. The code is reused (`BackupKeys`,
  `WrappedKey`, `RecoveryKey`, `CloudKeyStore`) with new labels and entry names.
- **How a second phone gets the key:**

| Second phone | Key comes from |
|---|---|
| iPhone, iCloud or Drive, a copy with this account's owner tag | iCloud Keychain, silently; otherwise the password |
| A copy with another owner tag (a device-only account's other phone) | The password or a code, always, unless this account stored the key here itself |
| Android, Drive | The password. Block Store hands keys to a phone being set up from a Google backup; we do not count on it between two phones in use |
| Any, password forgotten | The recovery key, or adding a password on the phone that still works |
| Any, with the first phone at hand | A code shown there, scanned or typed ([below](#a-code-for-another-phone)) |

- **Password:** required when Drive is used or on Android; optional on iPhone with iCloud, where we recommend it. One
  password for backup and sync. The app never stores it, so turning sync on asks for the existing one and checks it.
- **Everything lost** (all phones, password, recovery key): the synced copy cannot be opened by anyone. While one phone
  works, nothing is lost: "Start sync again with a new key" makes a new set and deletes the old one.
- **Whose key it is:** two people may share a phone or its Apple or Google account, so a key that lies there proves
  nothing. The phone notes with each key the tag of the account that stored it, and gives it to no other. The synced
  entry, and one kept before owners were noted, count only for the account whose tag the copy has. An account that goes
  online takes its key along.
- **Where the phone keeps it:** in its secure storage, one entry per copy and account, apart from the backup's. A copy that is
  still to be deleted, and a new password still to be written to it, are remembered there too and tried again, also
  after the account has left the phone.
- **One at a time:** sync has its own lock file (`own_sync/run.lock`), so the app and the background task never run
  together, and a restore takes both locks.
- **Lost or stolen phone:** it already holds the data and the key. The patient removes it from their Apple or Google
  account; "Start sync again with a new key" stops it reading anything new.
- **What the provider can still see:** that Balsm stores data, how many objects, their rough sizes and when they
  change. Sizes are padded. No names, kinds, profiles or phone models appear in file names or record fields.

#### A code for another phone

"Add another phone" in Storage & cloud shows a QR code; the other phone scans it where it would ask for the password.

- **The code is not the key.** It is 80 random bits. For five minutes the key lies in the patient's own cloud, in an
  object of its own (tag `join`), wrapped with the code (Argon2id, then AES-256-GCM). Opening needs the code **and** the cloud
  account. The key itself is never in a code, in text or on the screen.
- **Works once.** The phone that opens it stores a claim, looks whether another phone did too, and deletes the offer
  before it uses the key. It gets no key when that fails, when the offer is older than five minutes by the cloud's
  clock, or when it is not alone. The header is never touched, so a password changed at that moment stays changed.
- **Broken off:** a phone remembers, while Balsm is open, which claims it stored for a code, so after a lost connection it
  goes on with the same code. Any other claim still stops it. When the offer went just as the connection broke, it says
  that a new code is needed. A phone on which Balsm was closed meanwhile needs a new code too.
- **A code the cloud lists late** is refused as wrong. The camera tries it again after five seconds; another code at once.
- **Needs the phone's own lock**, asked by the system each time. A phone without a screen lock shows no code.
- **Never kept or logged.** It is in the memory of the open sheet only, not in the app's state, settings or telemetry.
- **Not in pictures.** Android refuses screenshots and recordings and leaves the app switcher blank. iOS cannot refuse
  a screenshot: Balsm covers itself in the app switcher, and a screenshot or a recording ends the code at once.
- **Ends early** when the sheet is closed or Balsm is left: the offer is deleted at once. When that fails (offline, or
  the phone kills Balsm), the five minutes end it for Balsm, and the first sync after them, on any phone, deletes it.
  The sheet says so when it failed after a screenshot. A tool that is not Balsm could open it until then, with the code
  and the cloud account.
- **After a leak** (code **and** cloud account) nothing else helps than "Start sync again with a new key": the key that
  was read stays the key of this copy.
- **Typing instead:** the same code as 16 letters and digits in groups of four, shown only on request and read out one
  character at a time. The keyboard is told not to learn it.
- **Reading a QR** uses `mobile_scanner` and showing one `qr_flutter`, both in the app already.

| Threat | What it meets |
|---|---|
| Somebody photographs the code over the patient's shoulder | It opens nothing without the patient's Apple or Google account. In Balsm it opens nothing once it was used or is five minutes old |
| Somebody picks up the unlocked phone | The system's lock is asked for first |
| A picture of the code is found later | The offer it belongs to is gone from the cloud: deleted when the code was used or its sheet closed, else by the first sync after five minutes |
| Somebody can read the cloud account | 80 random bits behind Argon2id cannot be guessed. With a photo of the code **and** the offer, read while it was there, they can open the key, as with a stolen password. "Start sync again with a new key" stops them reading anything new |
| Two phones scan the same code | At most one gets the key. At the very same moment neither does, and a new code is made |
| A false code is shown to the patient | It opens only a copy in the patient's own cloud, so it fails |
| Another app, or the clipboard | The code is not copied, shared or a link that another app can open |
| Malware that controls either phone | Not covered: it already reads what Balsm shows |

#### Two phones change the header at once

A changed password or owner's tag is a new header made of the former one. When another phone does the same at that
moment, each looks again after writing and stores what both changed, so neither is lost. Where both changed the
password, the one stored last counts.

An earlier build kept the offer in the header. Each phone looks at each header once; the first one that finds such an
offer stores the header again without it, the same way.

### CloudKit

- New custom zone `BalsmSync` with one record type `SyncObject`: `tag` (string), `data` (bytes, for small objects) and
  `asset` (for large ones). The backup's zone and record type are untouched.
- Changes are fetched with the zone's change token. An expired token means a full re-read, which is safe because
  merging is repeatable. No query indexes are needed.
- The time in iCloud is learned by saving one record with a random value in a second zone, `BalsmSyncClock`: in the
  first zone it would show up as a change, and would make the zone again after the patient deleted it.
- Upload-and-replace is one atomic operation. Apple documents 1 MB per record without assets, and `limitExceeded` when
  a batch is too large; we stay at 700 KB per record and split batches on that error.
- The account is the user record's id, which is of this container only. It is compared before every run and every
  deletion, and an answer that arrives after the account changed is thrown away.
- When iOS wants the Apple Account password again, a call may never answer. So each has a limit without progress and
  one in all (minutes for large files), after which it is cancelled; Dart has a second limit, for a plugin that says
  nothing. An answer that comes later is thrown away; an upload that did arrive is recognised by its name.
- iCloud tells its time only by storing a record. When it is full, the last known difference to the phone's clock is
  used to read and to remove, and nothing is concluded from how long something was missing.
- `SyncObject` **must be deployed to Production** in the CloudKit Console before any TestFlight or store build.
- Silent push through a zone subscription is written, behind a switch of its own, `own_cloud_sync_push`, which is off.
  It needs the Push Notifications capability, new provisioning profiles and the `remote-notification` background mode;
  the app has none today. The message says only that the zone changed. Without it an open Balsm looks every two minutes.

### Google Drive

- Same scope as backup (`drive.appdata`); no new consent screen. Files sit in the hidden app folder under `sync/`. The
  backup store lists by its own `backup/` prefix, so the two do not see each other's files.
- Changes come from `changes.list` with `spaces=appDataFolder`. Drive has no push without a server of ours, and we are
  not adding one, so phones check when opened.
- Verified in Google's own API description (discovery document, revision 20261215): `changes.list`,
  `changes.getStartPageToken` and `files.list/create/get/delete/generateIds` accept `drive.appdata`; a removed file is
  reported by its id only; page tokens do not expire; ids can be asked for in advance, so a repeated upload cannot make
  two files. How quickly a listing shows a new file is not stated there, so nothing relies on it: beside the change
  list, every phone lists the whole copy again once an hour.
- A new store class: the backup's looks each file up by name on every write, which costs a listing each time. Sync
  remembers file ids.
- **A limit on growth.** Google's published quota is 1,000,000 units a minute for the whole project and 325,000 per
  user, with `changes.list` at 100 units. That is about 10,000 checks a minute for **all** Balsm users together, so
  checks are at most every two minutes while Balsm is open, spread randomly, with back-off. The figures come from
  Google's documentation through search results (the pages cannot be opened from this environment); the numbers for our
  own project must be read in the Google Cloud console. Google also describes billing above an allowance; check it
  before a wide rollout.

## 6. Accounts, profiles and consent

| Case | What happens |
|---|---|
| Online account, two phones | Recognised by the owner tag already used by backup; still asks before joining |
| Device-only account | Joins only by the person confirming and opening it with the key or password. Same clouds as an online account |
| Device-only account goes online | The set stays and its owner tag is updated |
| Merging into an existing account | Sync pauses; choices are shown again before anything is sent. Then everything is compared, because neither account's sync knew the other's data |
| Sign-out | Sync stops. Data on the phone is handled as today. The cloud copy stays. The key stays in the phone's keychain, tied to that account |
| "Remove this account from this phone" | Sync ends on this phone first. The cloud copy stays unless the patient also chooses to delete it |
| Account deletion | The synced copy is deleted from every cloud this phone can reach, through the same port as backup. What cannot be reached stays owed and is retried, and the screen says what is left. If deletion is cancelled, sync stays off until turned on again |
| The synced copy has vanished (deleted elsewhere or in Google's settings) | Never recreated silently. "The synced copy is gone. Start again?" Said only by a phone that has found the copy before; one that joined and has not found it yet says "Not synced yet", because a listing can lag |
| "Same person?" for a family member | The two are joined like two phones' data: what only one has is kept, blanks remove nothing, and what this phone changed since keeps its own time |
| Another Google account or Apple Account is in use | Each copy remembers the account it is in, by an opaque id from the provider. Another one is a state of its own: nothing is sent, read or deleted, and a deletion that is still owed waits for the right account |
| A child becomes an adult | Sending for them pauses and their agreement is asked for; nothing is deleted. **Open: decision 12 in the plan** |
| Someone else's data in the same cloud | Each account has its own set. Another account's set is never opened, merged or deleted. Shown only as "Another Balsm account syncs here" |
| Closing a family profile | A change to its card: closed on every phone, data kept, still synced until turned off |
| Removing a profile | The app has no such action today, only closing. If one is added, it removes the profile's data from the cloud and must say it also goes from the other phones |

**Managed family profiles.** A caregiver's choices send family members' data to the caregiver's own cloud. For
children that is the guardian's decision. For adults the app records consent today under the words "Their data stays on
your phone and isn't sent anywhere", which would be untrue. So an adult's profile is **not** included by "All profiles"
until the caregiver confirms, once per adult, that the person agrees to syncing. Someone linked through family links
with their own account is never synced.

## 7. With backup and restore

Backup is unchanged: whole phone, every profile, one cloud. Sync may use the same cloud, another one, or both.

| Case | Rule |
|---|---|
| Restore an old backup ("Replace") while syncing | For kinds that sync, **the cloud's newer state wins**, including deletions: the old copy fills in everything else. The restored phone gets a new phone id and re-reads everything. The confirmation says so |
| Undoing a mistake with an old backup | For a synced kind, turn sync off for it first; the confirmation offers this |
| "Add what's missing" | Items deleted while syncing are left out and counted ("4 deleted items were not brought back"), so the phones keep agreeing. For kinds that do not sync, it works as today, and what came back counts as added again if the kind syncs later |
| Restore on a second phone, then sync | Allowed: ids match, so the two copies merge |
| Backup on two phones that sync | Each phone has its own backup. A phone that joins is not offered a restore of the first phone's backup, because that takes the backup over |
| Backup or restore during a sync run | Separate lock for sync; a restore waits for both locks |
| Sync's tables inside a backup | Included, with no keys. A restore resets phone id and cursors before anything is sent |

`kMergeSkippedTables` gains sync's tables. The database file changes when sync keeps its records, and backup uses the
file's date to decide whether to run, so sync writes nothing when nothing changed.

## 8. When it runs

- On opening or returning to Balsm; about 30 seconds after a change; on leaving the app (with the extra time backup
  already asks iOS for); on reconnecting; "Sync now"; and as part of the existing daily background task.
- Mobile data follows the existing "use mobile data" choice. When it is off and there is no Wi-Fi, the state says
  "Waiting for Wi-Fi". Turning sync on asks this once. "Sync now" always runs; everything else
  follows the choice.
- iOS runs nothing after a force-quit, and Android may delay background work. No promise is made about background speed.
- Not on low battery in the background. Retries back off.

**Two app versions.** Items carry a format version. An older app keeps fields and item types it does not know and
passes them on unchanged. If a change cannot be handled that way, the older app stops with "Update Balsm to keep
syncing" and writes nothing. Data on the phone is never affected.

## 9. Honest states

Kept per cloud, kind and profile. "Synced" is shown only when a full read **and** write finished and nothing is
waiting.

| State | English |
|---|---|
| Off | This device only |
| Chosen, never finished | Not synced yet |
| Running | Syncing… (n of m files) |
| Done | Synced 5 min ago |
| Read and written, but an item could not be stored here | Synced. Some of it couldn't be saved here. The item is set aside and tried again; it never holds up the others |
| Items done, files not sent | Synced. Files still uploading |
| Items done, files not received | Synced. Some files are not on this phone yet |
| Offline | Waiting for the internet · last synced … |
| Mobile data not allowed | Waiting for Wi-Fi · last synced … |
| Signed out of the cloud | Signed out of iCloud. Not syncing |
| Another cloud account is in use | Another iCloud account is in use. Not syncing |
| Someone has to agree first | Waiting for their agreement. When nothing of theirs syncs yet: "will sync once X agrees" |
| Cloud full | iCloud is full. Not syncing. What is there is still read, and what is turned off is removed |
| iCloud does not answer | iCloud isn't answering. Not syncing · last synced … |
| The copy is not in this account, and nobody knows which it was in | The synced copy isn't in this iCloud |
| Failed | Couldn't sync. Trying again · last synced … |
| Needs the password | Enter your password to sync |
| Other phone is newer | Update Balsm to keep syncing |
| Paused by the deletion guard | Paused. Check deleted items |
| Being removed | Waiting to be removed from Google Drive |
| Turned off on another phone | Turned off on your other phone |
| Copy gone | The synced copy is gone |

Beside a record's own file: "Still uploading", "not on this phone yet", "arrived damaged", or "too large to sync", which
says where it stays. A file that is not here is never drawn as an empty page, and there is nothing to open.

A row covering several profiles or clouds shows the state that most needs attention, and names it. The state is in
words, never only an icon or a colour. A cloud that cannot sync says so wherever it is shown, and is never called
connected there. Storage pills on other screens use the active profile's real state.

## 10. The design: where the app will differ, and why

| Design | App | Why |
|---|---|---|
| "Your backup always has every profile", but with "Add new profiles automatically" off, new profiles "stay on this phone only" | The switch is about **sync only**. Off: "Profiles you add later are backed up, but not synced until you choose." With backup off, "Profiles you add later stay on this phone until you choose" | Both sentences cannot be true. A backup that leaves out a child added last week is the worse failure |
| Sync editor: the backup "includes this kind for the profiles you choose" | "includes every profile and all its data" | Same contradiction |
| "Any profile you add later joins the backup … and follows All profiles" | "Any profile you add later follows All profiles" | It is in the backup either way |
| Turning a kind off: "It stays on this device" | Adds "and your other phones" when there are any | It affects them |
| Disconnect deletes the copy | Asks first when another phone uses it | Section 5 |
| One tick moves a kind from one cloud to the other | The former cloud keeps it until the new one has everything, and says so | Nothing may be lost on the way |
| iCloud shown on every phone | Greyed on Android: "Only on iPhone" | There is no iCloud there |
| Balsm Cloud can be connected | Grey, "Coming soon" | Decided |
| A kind that cannot sync (appointments) | Says why, with the kind's name, and that nothing is wrong with the patient's cloud | "Can't sync yet" read like a fault of their iCloud or Drive |
| "Delete it" on an old copy found after a reinstall | Only after a copy was joined, or what is in this one was looked at | It may be the only good copy |
| Appointments can sync | Row kept: "Nothing to sync yet" | No screen writes appointments |
| "This changes X for A and B. Their choices … will become the same", always | Said once a cloud is ticked: which kind, which cloud, for whom, and what stays. Nothing that was not ticked changes | With two clouds, saving would have turned on both |
| "Connect" on a cloud | Sets up sync, where the design's texts are about sync. The backup has its own row, "Back up to …" | One word cannot mean both |
| Sample delays and "Done" | Real progress and real results | Rule: no fake control |

Everything else in `StorageSyncBody`, `KindLocList`, `CategorySyncBody` and `BkProfilesSheet` is matched as drawn.

## 11. Flag, upgrade path, tests

**Flag.** `own_cloud_sync`, off by default, and only effective with `cloud_backup` on and not on the web. The existing
`sync` and `sync_*` flags mean Balsm Cloud and stay unused. The kinds that can sync are a list in code. With the flag turned off later: nothing syncs, nothing is deleted, and "Delete the synced copy" stays reachable.

**Upgrade.** Only new tables and triggers, created after the existing column patches (`_ensurePainSitePk` rebuilds a
table and would drop its triggers). Nothing is tracked until sync is turned on. Existing items get a starting version
(section 4, "What counts as changed now"). `schemaVersion` handling follows `CODING_STANDARDS.md` §16, with a test
that upgrades from the previous version. An older app opening the newer database ignores the new tables.

**Tests.**

- *Merge rules:* every row of the section 4 table, plus random edits in random order giving the same result on all
  phones, from the same item and from different starting versions.
- *Random runs:* three phones with medicines and doses, a family member linked and added, kind changes and restores.
  They must end the same **and** still hold what only one phone knew: phones can agree on having lost something.
- *Two-phone simulation:* two or three real databases with an in-memory cloud and controlled clocks: offline edits,
  joining, relaying through a third phone, wrong clocks, different choices, off and on again, a phone away for a year.
- *Failure injection:* a stop after every single cloud call; cloud full; signed out half-way; late listings; two
  phones writing one bucket; expired change token; damaged objects; a cloud that vanished.
- *Deletion:* after a delete or a turn-off, decrypt everything left in the fake cloud and prove the item is not there.
- *Secrecy:* names, tags and record fields contain no id, kind, name or date; logs and telemetry contain none.
- *Guards:* sign-out, remove account, go online, merge, and every kind of restore send no deletions.
- *Screens:* the four accessibility guidelines, roles and states, empty and full, large text, English and Arabic.
- *Versions:* an older format passes newer fields through unchanged.

**Needs the user, on real devices and accounts:**

- Two iPhones on one Apple Account; one with iCloud Keychain off.
- Two Android phones, and an iPhone with an Android phone, on one Google account.
- Apple: deploy `SyncObject` to Production. Only for silent push: the push capability and new profiles.
- The code for another phone: the lock, the blank app switcher and the screenshots, on a real iPhone and Android phone.
- Google: check the project's quota and billing page. No new scope.
- Test accounts only, with invented data.

## 12. Privacy texts that would become untrue

In English and Arabic. Texts marked † are already inaccurate once cloud backup is on.

| Text | Where |
|---|---|
| † "Your health data stays on your device." / "Your health records stay locked on your device." | first consent (`pv_intro_body`, `pv_collect_body`) |
| † "Your health profile, medications, and dose history stay on this device." | disclosure module |
| † "Their data stays on your phone and isn't sent anywhere." | adult family consent (`consent_stays`) |
| † "Your family's data stays on this phone." | family picker (`stays_local`) |
| † "Your health data stays on this device." | going online (`go_done_help`; `go_help` says "Your data") |
| † "Your details stay on this device." / "What you add stays on your device." | profile set-up, care team (`pf_secure`, `care_add_note`, `care_add_help`) |
| † "We save care-team records to your Balsm account" | contact import (`care_import_note`): wrong already, nothing is saved there |
| "It'll be removed from this device" and similar | deleting prescriptions, records, vaccinations, growth, contacts: must add "and your other phones and your cloud" when synced |
| "Deleting your account erases your data from our system and from this device." | `pv_deletion_body`: add the synced copy |
| "one place at a time", "a cloud is on or off for everything, not per category" | `where_body` (backup only), `store_whole_journal` |
| "Saved locally. Will sync when you reconnect." | `saved_local`: true only for a kind that syncs |
| "your data stays on your phone" | the share text (`eco_share_text`) |

Also: the website's privacy policy, App Store privacy labels, the Play Data safety form, and the "PHI stays on the
device" paragraphs in `docs/architecture.md` and `CLAUDE.md`. The disclosure is versioned; changing its meaning should
raise the version so people accept it again. The open legal question from the backup spec (Egypt's PDPL and encrypted
data in a foreign cloud) applies here too, and more strongly, because sync covers other people's profiles.

Turning sync on records its own consent with a date; agreeing to backup is not agreement to sync.

## 13. Left out on purpose

- Sharing with another person, live collaboration, web and desktop.
- Choosing per phone what to receive.
- Automatic duplicate removal.
- History of synced data (that is backup).
- Syncing app settings and medicine reminders.
- Any server of ours in the path.

## 14. Known risks

1. **Wrong merge of a medicine.** Mitigated by moving the plan as one block, asking, and shipping medicines last.
2. **A bug that deletes on every phone.** Mitigated by the deletion guard, guarded wipe paths, and advising backup.
3. **A stale phone and a repeated dose.** Mitigated by the warning; it cannot be removed without instant sync.
4. **Shared Drive quota** as users grow (section 5).
5. **A provider hiding or replaying old objects.** A phone never goes back on what it already knows, but a brand-new
   phone cannot detect it. Accepted.
