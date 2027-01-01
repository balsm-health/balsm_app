# Own-cloud sync: test sheet for two phones

Use a **test** Google account and invented data only. Do not add screenshots or logs to git.

**You need:** phones A and B with the same build, `cloud_backup` and `own_cloud_sync` on (Dev Config → App feature
flags), both on Wi-Fi, both signed in to the test Google account and the same Balsm test account.

Sync looks by itself every two minutes while Balsm is open. To avoid waiting: Storage & cloud → Google Drive → **Sync
now**, first on the phone that changed something, then on the other.

| # | Do | Expect | OK |
|---|---|---|---|
| 1 | A: add two invented care providers and one allergy | They are there | |
| 2 | A: Storage & cloud → Profiles and data → Care team → Connect Google Drive. Agree and choose or enter the password | "Turn on sync" waits until you agree. Google asks for access once | |
| 3 | A: tick Google Drive, Save & sync | Progress, then "Synced just now" | |
| 4 | A: do the same for Medical profile | The same | |
| 5 | B: the same Connect | "You already sync here". It asks for the password | |
| 6 | B: enter a wrong password, then the right one | "That password isn't right", then what will come and go | |
| 7 | B: Join | The two providers and the allergy appear without restarting | |
| 8 | B: change a provider's phone number. Sync both | A shows the new number | |
| 9 | Both in flight mode. A: change the provider's clinic. B: change their address. Both online, sync A, B, A | Both changes on both phones | |
| 10 | Both offline. A: delete the allergy. B: change its severity. Online, sync A, B, A | It is kept, with "Changed on two phones". Answer on one; the question goes on the other | |
| 11 | A: delete a provider | The warning names your other phones and Google Drive. It goes from B | |
| 12 | A: add a child. Sync both | The child is on B | |
| 13 | A: add an adult | Says the adult is not synced until you say they agree. Say so; they appear on B | |
| 14 | A: pick the child's chip → Care team → untick → Save | "Own choice" on the child, B stops too, both keep their data | |
| 15 | A: pick You and the child | "Mixed" on Care team; nothing to save until a cloud is ticked, then it says what will change. "Use the same as all profiles" ends it | |
| 16 | A: Profiles and data, "Select", two kinds, "Change location", another cloud, save. Then "Sync all" from Storage & cloud | It says what will happen before saving and what was done after; only the two kinds changed. "All records" leaves the home cloud alone | |
| 17 | A: turn mobile data off for sync, leave Wi-Fi, change something | "Waiting for Wi-Fi". It syncs back on Wi-Fi | |
| 18 | A: with many items, turn on again and tap Stop; close Balsm; open it; Carry on | It goes on. Nothing is missing or doubled | |
| 19 | B: Disconnect → Stop on this phone | A goes on syncing. B keeps its data | |
| 20 | B: change something, then join again | The change made while stopped reaches A | |
| 21 | A: Google Account → Drive → Manage apps → Balsm → delete hidden app data (this also deletes the backup) | After a while "The synced copy is gone", never recreated by itself | |
| 22 | A: Start again with a new password; B: join | Both the same again | |
| 23 | A: restore an old backup, "Add what's missing" | Says how many deleted items were not brought back | |
| 24 | A: Disconnect → Delete the copy for all my phones | B says the copy is gone. Both keep their data | |
| 25 | Repeat 1 to 8 with an iPhone as B, with Google Drive | The same. On A, iCloud is grey: "Only on iPhone" | |
| 26 | A: sign out of the Google account on the phone and use another one; Sync now | "Signed in to another Google Drive account. Not syncing", in red, in the editor and in Storage & cloud. Nothing appears in the other account. Choose the first one again: it syncs | |
| 27 | A: during set-up tap Stop, edit an allergy, go offline, kill Balsm, open it, go online | The edit reaches B, or both versions are asked about. It is never lost silently | |
| 28 | A: tick a cloud, then use Back, and the X | "Save your change?" both times | |
| 29 | TalkBack and VoiceOver on Profiles and data, in English and Arabic | Every chip, tick and switch says what it is and its state | |

## Vitals and check-ins

On phones A and B after row 7, with invented values.

| # | Do | Expect | OK |
|---|---|---|---|
| 47 | A: tick Google Drive for Vitals and readings, and for Check-ins and symptoms. Log blood pressure, blood sugar after a meal, weight 71.25, temperature, oxygen, pulse, and a full check-in. Sync both | B shows each with the same value, unit, day and time, on Home, in Trends and in the day's list | |
| 48 | A: untick Check-ins. Do a full check-in with a mood and a blood pressure. Sync both | B shows the blood pressure alone, with no mood and no error | |
| 49 | A: tick Check-ins again. Sync both | The mood appears in the same entry on B, not in a second one | |
| 50 | Both offline: log a pulse on each at the same minute. Online, sync A, B, A | Both readings on both phones, each once | |
| 51 | B: delete one reading | The warning names your other phones and Google Drive. It goes from A; the mood of the same check-in stays | |
| 52 | Both offline: change the same reading to two values. Online, sync A, B, A | "Changed on two phones" with both values, units and the time of the reading. One answer ends it on both | |
| 53 | A: add a photo to a check-in. Sync both. Open the day on both | B shows the photo. Until it is there B says "It is not on this phone yet", never a broken picture | |
| 54 | B, offline before the photo came: edit that check-in's reading | The form says a photo added here replaces the other. Saving without one keeps it: A still shows it | |
| 55 | A: log weight and height for the child in Growth, and a measurement in a pregnancy. Sync both | On B for the same person, on the same day. Not on anybody else | |
| 56 | B: set another time zone in the phone's settings and open the day's list | The same moments, in B's local time. No value changed | |
| 57 | Both offline. A: delete a check-in with a photo. B: change its mood. Online, sync A, B, A | It is on both, whole, with "Changed on two phones". B still shows its photo | |
| 58 | A: open a provider's form and leave it open. B: change their phone number; sync both. A: change the clinic, save, sync both | Both changes on both phones | |

### Files

Use invented pages only, never a real result.

| # | Do | Expect | OK |
|---|---|---|---|
| 59 | A: add a lab test with a PDF, a scan with a photo, and a prescription with a photo. Open the editor of each kind before turning it on | "Files that sync from this phone: …", with a size that is about right. Pick one person: only theirs count | |
| 60 | Turn all three on. Sync A, then B | B opens each of them. The PDF opens as a PDF, under its own name | |
| 61 | A: add a PDF of about 20 MB on Wi-Fi, and turn Wi-Fi off half way, mobile data not allowed | "Synced. Files still uploading"; the record says "Still uploading". On Wi-Fi again it goes on and does not start over (Drive) | |
| 62 | As 61, but kill Balsm half way | The same after opening it again | |
| 63 | B: receive that PDF, and kill Balsm half way | "This file is not on this phone yet", no empty page. After the next sync it opens | |
| 64 | A: add a file over 25 MB | "Too large to sync (over 25 MB)", and it stays on A. B says that it stays on the phone it was added on | |
| 65 | A: delete the scan. Sync both | The question names the other phones and the cloud. It is gone on B, and the space in the cloud is given back | |
| 66 | A: change the lab test's type to Report, with Reports off | It leaves B and the cloud, with its file, and stays on A | |
| 67 | A: attach the same picture to two care-team people. Delete it from one. Sync both | The other still has it on both phones | |
| 68 | With the cloud almost full, add a file that does not fit | "Google Drive is full", nothing is lost, and what is there is still read | |
| 69 | TalkBack and VoiceOver on a record whose file is uploading, and on one whose file is not here, in English and Arabic | The state is read, with the file's name on the record; "View document" is dimmed where there is nothing to open | |
| 70 | 60 to 63 between two iPhones on iCloud | The same, but a file that broke off starts again | |
| 71 | B: join, and turn Wi-Fi off before the files came. Then "Start again with a new key" | It says how many files are only in Google Drive, and asks | |
| 72 | A, mobile data not allowed, Wi-Fi off: "Sync now" | "Use mobile data?". "Wait for Wi-Fi" sends nothing | |
| 73 | Three phones. B: change a scan to a report; sync C; B: delete it. A, offline since before: change its title. Sync all twice | The same on all three | |
| 74 | Add a PDF of just under 25 MB on the oldest phone there is | No freeze while it is sent and received | |

## Medicines and doses

On phones A and B after row 7, with invented medicines. Balsm sends no notifications about doses: the to-take list is
what is checked.

| # | Do | Expect | OK |
|---|---|---|---|
| 75 | A: tick Google Drive for Medicines and doses. Add "Inventol", 5 mg, 08:00 and 20:00. Sync both | The same medicine and doses on B | |
| 76 | A: mark 08:00 taken. Sync both | Taken on B, with the same time in its sheet | |
| 77 | Both offline: mark 20:00 taken on each, some minutes apart. Online, sync A, B, A | Taken once on both, "Logged as taken more than once" with both times, two entries in Dose history | |
| 78 | Next dose, both offline. A: taken. B: skip. Online, sync A, B, A | Taken on both, "Recorded differently" with both. One answer in the sheet ends it on both | |
| 79 | B: tap a taken dose, then "Undo, it's not logged". Sync both | Open again on both. Dose history keeps the entry, "No longer counts" | |
| 80 | Both offline. A: 10 mg at 09:00. B: 2 mg every 6 hours. Online, sync A, B, A | "Changed on two phones" on the medicines screen of both, each plan in full. Never 10 mg every 6 hours. One answer ends it on both | |
| 81 | Both offline. A: change the time to 09:00. B: mark 08:00 taken. Online, sync A, B, A | On both: 08:00 taken with the old amount, "Logged outside its dose times", and 09:00 open, naming the dose taken at 08:00 | |
| 82 | Medicines open on B. A: stop the medicine. Sync A, then B | It leaves B's list without closing the screen, and the check-in does not ask about it | |
| 83 | B offline for two hours. Open Medicines, a dose, and the check-in | "Last synced 2 hours ago…" in each. A dose can still be logged. "Sync now" ends it | |
| 84 | B: another time zone, then a change of the clock's hour. Open Medicines | Each dose once, at the same time on the clock. No dose of A's is open again | |
| 85 | Leave Medicines open over midnight, then come back to Balsm | The doses of the new day | |
| 86 | TalkBack and VoiceOver on rows 77, 78, 80 and 83, in English and Arabic | Each dose and each plan is one stop that says all of it; the warning comes before the doses | |

## A code for another phone

A syncs with Google Drive; B is signed in to the same Google and Balsm accounts and does not sync. Repeat 87 to 95 with
an iPhone as A, and with two iPhones on iCloud.

| # | Do | Expect | OK |
|---|---|---|---|
| 87 | A: Storage & cloud → Google Drive → Add another phone → Show the code | The phone's own lock is asked for (Face ID, fingerprint, PIN), then a QR code and until when it works | |
| 88 | The same, but cancel the lock | No code, and it says why | |
| 89 | A phone without a screen lock | No code. It says to set a lock or use the password | |
| 90 | B: Connect Google Drive → Scan a code from your other phone, and scan it | What will come and go, without a password. Join: the data appears | |
| 91 | B: disconnect on this phone, connect again and scan the **same** code, still shown on A | "That code doesn't work" | |
| 92 | A: show a code, wait five minutes | It is gone: "The 5 minutes are over" | |
| 93 | A: show a code and open the app switcher; then come back | Balsm is blank there. Back in Balsm the code is gone | |
| 94 | A: show a code and take a screenshot; then the same while the screen is recorded | Android: refused or black. iPhone: the code is gone at once, and it says why | |
| 95 | A: "Can't scan? Show a code to type". B: type it, in small letters and without spaces | It opens the copy | |
| 96 | B: refuse the camera | It says how to allow it, and typing still works | |
| 97 | A: show a code while a large file is being sent | "Making the code…", then the code. The sync goes on afterwards | |
| 98 | TalkBack and VoiceOver on both phones, in English and Arabic | The lock, the code and the end of it are spoken; the typed code is read one character at a time | |
| 99 | A: show a code, switch to airplane mode, take a screenshot (iPhone) | The code goes; it says that it could not be stopped and until when it works. Online again: "Make a new code" stops the old one | |
| 100 | B: airplane mode, scan a good code; then online again, and scan it once more | "No internet connection", then it opens the copy | |
| 101 | B: scan a code at the moment A changes the password | Afterwards only the new password opens the copy | |
| 102 | A and B, both offline: the same medicine twice in the list. Keep one on A and the other on B, then sync both | One of them stays in the list on both phones, and both ask which is right | |
| 102a | A and B, both offline: the same medicine twice in the list. Keep the first on A and delete the first on B, then sync both | Neither is in the list, and both phones ask "Is this medicine stopped?". One answer ends it on both | |
| 102b | B: scan a good code and switch to airplane mode at once; online again, scan the same code | It opens the copy, or says that a new code is needed; never that another phone used it | |
| 103 | Log doses, some corrected on the other phone. Turn `own_cloud_sync` off (test build) | No taken dose is shown as not taken: today's list, the week, the sheet, Dose history, the check-in | |

## iCloud: two iPhones

**You need:** iPhones C and D with the same build, both flags on, both signed in to one **test** Apple Account and the
same Balsm test account, on Wi-Fi. For 40 to 42 also phone A with the test Google account, which C uses too. Row 43
needs a TestFlight build after `SyncObject` was deployed to Production.

| # | Do | Expect | OK |
|---|---|---|---|
| 30 | C: Care team → Connect iCloud. Agree, choose a password, tick iCloud, Save & sync | No question from Apple. "Apple and Balsm can't read it". Then "Synced just now" | |
| 31 | D, iCloud Keychain on: the same Connect | "You already sync here", without a password when Keychain brought the key, otherwise with it. Both are right | |
| 32 | D: Join. Change a provider on D, sync both | C shows it | |
| 33 | iCloud Keychain off on both. C: delete the copy, turn on again **without** a password. D: Connect | D says that the data has no password and what brings the key. "Try again" works; it is never opened by itself | |
| 34 | C: Storage & cloud → iCloud → Choose a new password. D: Try again | D asks for the password, and it opens | |
| 35 | C: sign out of iCloud in Settings, open Balsm, Sync now | "Signed out of iCloud. Not syncing", with where to look. Nothing is lost. Sign in again: it syncs | |
| 36 | C: sign in to another Apple Account, Sync now | "Signed in to another iCloud account". Nothing appears there. Back to the first: it syncs | |
| 37 | C: Settings → your name → iCloud → Manage storage → Balsm → delete | "The synced copy is gone" within some minutes, never made again by itself. This also deletes an iCloud backup | |
| 38 | C: Start again. D: join | Both the same again | |
| 39 | C: with 500 or more invented items, turn a kind on, and put C in flight mode half way; online again | It goes on. Nothing is missing or doubled | |
| 40 | C: Connect Google Drive as well and tick both clouds. A: change a provider. C: Sync now. D: Sync now | D has A's change, through C. After two more syncs without changes nothing is sent any more | |
| 41 | C: only Google Drive ticked for Care team. Tick iCloud, untick Drive, Save | "Will be removed once it is all in iCloud", then it is gone from Drive. C and D have everything; A says it was turned off on the other phone and keeps its data | |
| 42 | As 41, but kill Balsm right after Save, or go offline. Open it again, online | The move is finished by itself. At no time is the data in neither cloud | |
| 43 | 30 to 32 with the TestFlight build, with a scan of over 700 KB | The same | |
| 45 | C: change the Apple Account's password on another device, so that iOS asks for it ("Apple Account Verification"). Leave the question open, open Balsm, Sync now | Within a minute "iCloud isn't answering. Not syncing", with what to do. A restore does not say that it is busy. Enter the password: it syncs | |
| 46 | C: with iCloud full, change something on D while D still has room, or free some and fill it again. C: Sync now | "iCloud is full", and D's change still arrives on C. Turning a kind off frees its space | |
| 44 | VoiceOver on the set-up sheet and on the row of iCloud, in English and Arabic | "Turn on without a password" says why it waits; the row says that it will be removed, and when | |

Write down for each phone: model, version, and how long steps 3 and 7 took. Report anything that is not as expected with
its number.
