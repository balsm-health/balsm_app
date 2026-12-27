# Own-cloud sync: test sheet for two phones

Use a **test** Google account and invented data only. Do not add screenshots or logs to git.

**You need:** phones A and B with the same build, `cloud_backup` and `own_cloud_sync` on (Dev Config → App feature
flags), both on Wi-Fi, both signed in to the test Google account and the same Balsm test account.

Sync looks by itself every two minutes while Balsm is open. To avoid waiting: Storage & sync → Google Drive → **Sync
now**, first on the phone that changed something, then on the other.

| # | Do | Expect | OK |
|---|---|---|---|
| 1 | A: add two invented care providers and one allergy | They are there | |
| 2 | A: Storage & sync → Profiles and data → Care team → Connect Google Drive. Agree and choose or enter the password | "Turn on sync" waits until you agree. Google asks for access once | |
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
| 15 | A: pick You and the child | "Mixed" on Care team. "Use the same as all profiles" ends it | |
| 16 | A: "Sync all", from Profiles and data and from Storage & cloud | Names the two kinds it applies to, and says the others can't sync yet | |
| 17 | A: turn mobile data off for sync, leave Wi-Fi, change something | "Waiting for Wi-Fi". It syncs back on Wi-Fi | |
| 18 | A: with many items, turn on again and tap Stop; close Balsm; open it; Carry on | It goes on. Nothing is missing or doubled | |
| 19 | B: Disconnect → Stop on this phone | A goes on syncing. B keeps its data | |
| 20 | B: change something, then join again | The change made while stopped reaches A | |
| 21 | A: Google Account → Drive → Manage apps → Balsm → delete hidden app data (this also deletes the backup) | After a while "The synced copy is gone", never recreated by itself | |
| 22 | A: Start again with a new password; B: join | Both the same again | |
| 23 | A: restore an old backup, "Add what's missing" | Says how many deleted items were not brought back | |
| 24 | A: Disconnect → Delete the copy for all my phones | B says the copy is gone. Both keep their data | |
| 25 | Repeat 1 to 8 with an iPhone as B | The same; iCloud says "Sync to iCloud is coming later" | |
| 26 | A: sign out of the Google account on the phone and use another one; Sync now | "Another Google Drive account is in use". Nothing appears in the other account. Choose the first one again: it syncs | |
| 27 | A: during set-up tap Stop, edit an allergy, go offline, kill Balsm, open it, go online | The edit reaches B, or both versions are asked about. It is never lost silently | |
| 28 | A: tick a cloud, then use Back, and the X | "Save your change?" both times | |
| 29 | TalkBack and VoiceOver on Profiles and data, in English and Arabic | Every chip, tick and switch says what it is and its state | |

Write down for each phone: model, version, and how long steps 3 and 7 took. Report anything that is not as expected with
its number.
