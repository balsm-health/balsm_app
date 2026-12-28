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
| 4 | A: do the same for Conditions, allergies and emergency card | The same | |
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
| 16 | A: "Sync all", from Profiles and data and from Storage & cloud | Names the four kinds it applies to, and says the others can't sync yet | |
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
| 53 | A: add a photo to a check-in. Sync both. Open the day on both | A: "This photo stays on this phone for now". B: "It is on the phone it was added on", no broken picture | |
| 54 | B: edit that check-in's reading | The form says a photo added here replaces the other. Saving without one keeps it: A still shows it | |
| 55 | A: log weight and height for the child in Growth, and a measurement in a pregnancy. Sync both | On B for the same person, on the same day. Not on anybody else | |
| 56 | B: set another time zone in the phone's settings and open the day's list | The same moments, in B's local time. No value changed | |
| 57 | Both offline. A: delete a check-in with a photo. B: change its mood. Online, sync A, B, A | It is on both, whole, with "Changed on two phones". B still shows its photo | |
| 58 | A: open a provider's form and leave it open. B: change their phone number; sync both. A: change the clinic, save, sync both | Both changes on both phones | |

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
| 43 | 30 to 32 with the TestFlight build, with one item over 700 KB when phase 5 is there | The same | |
| 45 | C: change the Apple Account's password on another device, so that iOS asks for it ("Apple Account Verification"). Leave the question open, open Balsm, Sync now | Within a minute "iCloud isn't answering. Not syncing", with what to do. A restore does not say that it is busy. Enter the password: it syncs | |
| 46 | C: with iCloud full, change something on D while D still has room, or free some and fill it again. C: Sync now | "iCloud is full", and D's change still arrives on C. Turning a kind off frees its space | |
| 44 | VoiceOver on the set-up sheet and on the row of iCloud, in English and Arabic | "Turn on without a password" says why it waits; the row says that it will be removed, and when | |

Write down for each phone: model, version, and how long steps 3 and 7 took. Report anything that is not as expected with
its number.
