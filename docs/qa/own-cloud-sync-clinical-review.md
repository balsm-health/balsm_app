# Medicines and doses across two phones: for a clinical reviewer

**Nobody has approved this yet.** It lists every rule and every text about medicines and doses that sync between a
patient's own phones brings, so that a clinician can say yes, no, or "say it like this". Sync is switched off for
patients until that is done: where it was never on, the medicines screens work as they did before.
All medicines here are invented.

## What to know first

- Balsm sends **no notifications** about doses. The list of today's doses in the app is the only reminder.
  No text promises one any more; the sheet of a dose says "Balsm doesn’t ring" beside "Snooze".
- Balsm keeps **no count of tablets left** and gives no refill reminder.
- Balsm never judges a dose. It checks no amounts, interactions or maximum doses, with or without sync.
- Two phones are never the same at every moment. One that is offline, or was not opened, does not know what was logged
  on the other. A warning can say so; it cannot prevent it.
- When a rule was unclear we took the choice that makes a **repeated dose** less likely, and asked the patient.

## Rules

### When the plan differs

| # | Rule | Example | Why | Approved? |
|---|---|---|---|---|
| 1 | Name, amount, times, days, first and last day, and "controlled" move as one block. Two phones' plans are never mixed | A: "Inventol 10 mg at 09:00". B: "Inventol 2 mg every 6 hours". Never "10 mg every 6 hours" | A mix is a plan nobody prescribed | ☐ |
| 2 | Changed on both phones: the newer plan is used on both **until the patient chooses**. Both are shown in full, and each of its doses says so | The list shows the doses of B's plan, with "Two versions. Choose the right one above." | The list cannot be empty meanwhile. **Question:** is it right to go on with the newer one, or should its doses wait for the answer? | ☐ |
| 3 | Stopped on one phone and changed on the other: it is **kept**, and the patient is asked, with the plan that would be kept. Stopped on both: nothing to ask | A stops Inventol; B, offline, changes its amount. It stays in the list with the question | A medicine that disappears is noticed less than one too many. **Question:** is that the safer side for a medicine a doctor stopped? | ☐ |
| 4 | Stopped on one phone only: gone from the list and the check-in of the other after it syncs. Its history stays | | | ☐ |
| 5 | Added on both phones: both stay, as two medicines. Balsm points out two of the same name and offers to keep one; the others are stopped and keep their history. A dose taken of one is named on the open doses of the other | Two rows "Inventol"; "Inventol, 10 mg was logged as taken today: 08:02" | Guessing that they are the same is worse. **Question:** two strengths of one medicine are pointed out too. Is that right? | ☐ |
| 5a | Each phone kept another of the two before they synced: neither is lost. One of them, the same on both phones, stays in the list, and the patient is asked again with both plans. Deleting the one in the list brings the other back. Of two equal plans the same one is always kept, without a question | A keeps "5 mg", B keeps "10 mg": "5 mg" stays, and both phones ask | Each answer stopped the other one, so the medicine was gone. **Question:** is it right that one of the two runs until the answer? | ☐ |
| 5b | One phone kept one of the two; the other, before it synced, deleted just that one: neither is in the list, and both phones ask whether that is right, with both plans. The patient says that all are stopped, or puts one back. A medicine that is deleted after the answer had arrived asks nothing | A keeps "5 mg", which stops "10 mg"; B deletes "5 mg". Both phones: "Is this medicine stopped?" | Each stop was meant for a double, so the medicine was gone without a word. **Question:** until the answer none of them runs, so no dose is listed. Is that right, or should one run as in 5a? | ☐ |
| 6 | Notes of a medicine are apart from its plan. Changed on one phone, and the plan on the other: both are kept, and nothing is asked. Notes changed on both phones are asked about, and when the plan was too, each plan is shown with the note of the same phone and one answer takes both | "10 mg" with "one tablet", or "5 mg" with "two tablets" | A note often says how many tablets the amount is. **Question:** should one phone's note beside the other phone's new plan be asked about as well? | ☐ |
| 6a | An edit form was open while the medicine changed (on the other phone, or here): only what the patient touched is saved. If the plan changed under it, both plans are shown and the patient chooses; if it was stopped or deleted, Balsm asks before it starts again | A's form is open; B lowers 5 mg to 2 mg; A saves without a change: it stays 2 mg | Saving the whole form undid the other phone's change | ☐ |

### When the blood type differs

| # | Rule | Example | Why | Approved? |
|---|---|---|---|---|
| 6b | Two phones hold different blood types when they first sync, or both changed it: **the patient is asked**, and until then each phone keeps showing its own. Neither is sent to the other as the right one. A phone where it was never filled in takes the other's without a question. A phone added before the answer shows none | A: "A+". B: "O-". Both ask "Blood type:" with both answers | The newer one is not more likely to be right, and a wrong one is dangerous. **Question:** should the profile show no blood type at all until the answer? | ☐ |
| 6c | Weight and height that differ are not asked about: the newer is used | | They change, and the newer is more likely right | ☐ |

### When entries for one dose differ

"Did not know" means that the phone had not synced the other entry when its own was made.

| # | Rule | Example | Why | Approved? |
|---|---|---|---|---|
| 7 | **Taken** on both: one dose, both times shown | 08:02 and 08:20: "Taken", "Logged as taken more than once: 08:02, 08:20" | Most often one dose logged twice, but it may be a real double dose. **Question:** should it advise anything? Now it only shows both times | ☐ |
| 8 | **Taken** on one; skipped, missed or snoozed on the other, neither knowing: counts as taken, and the patient is asked | "Recorded differently: Taken 08:02, Skipped 08:05" | A taken dose that reads as open may be taken again | ☐ |
| 9 | Snoozed on one and skipped on the other, neither knowing: counts as snoozed, and the patient is asked | | A snoozed dose is still waiting; it can still be answered | ☐ |
| 10 | An entry made **after seeing** the other one counts instead of it, whatever it says | Taken on A, synced; on B the patient undoes it and marks "Skip": skipped | The patient corrected it | ☐ |
| 11 | "Undo" opens the dose again. When it was logged on both phones, "It was one dose" keeps the earliest entry; "Undo both" asks first, because the dose is then due again | 08:02 and 08:20: "It was one dose" keeps 08:02 | An undo must not make a taken dose due without a word. **Question:** is the earliest time the right one to keep? | ☐ |
| 11a | An answer that matches an entry keeps that entry and its time, and takes back only the others | "Taken 08:02, Skipped 08:05", answered "Taken" at 11:45: taken at 08:02 | The time of the answer is not the time of the dose | ☐ |
| 11b | Entries that disagree: "Taken" and "Skip" can always be chosen | Snoozed on A, skipped on B | | ☐ |
| 12 | A taken dose has no "Skip" or "Snooze", only "Undo" | | One wrong tap cannot turn a taken dose into an open one | ☐ |
| 13 | Nothing is ever deleted from the dose history. Undone and replaced entries stay and say "No longer counts" | | | ☐ |

With sync switched off, a tap on a logged dose opens "Edit" and doses logged in the check-in are not in today's list, as
before. What counts for a dose does **not** change with the switch: rules 7 to 11a hold for what two phones stored while
sync was on, because sync may be switched off later and a taken dose must not read as open. A dose from before sync has
one entry, which counts as it always did.

### When a dose and the plan do not fit

| # | Rule | Example | Why | Approved? |
|---|---|---|---|---|
| 14 | A dose keeps the name and amount of the plan it was logged for | 5 mg taken at 08:00; the plan is now 10 mg: the dose still says 5 mg. A medicine renamed since says "Now called …" | | ☐ |
| 15 | The plan's time changed meanwhile: the dose taken at the old time is a row of its own, and the new time is still open. The open one names it | "08:00 Taken, 5 mg, Logged outside its dose times" and "09:00 …, Also logged as taken today: 08:00" | Balsm cannot know whether the 09:00 dose is the same one. **Question:** is naming it enough? | ☐ |
| 16 | The daily check-in logs a medicine at the time of the check-in, not at a planned time. It is shown as in rule 15 and closes no planned dose | Check-in at 10:17: "10:17 Taken" and "08:00 …, Also logged as taken today: 10:17" | As above | ☐ |
| 16a | A dose is never "Missed" while the same medicine, or one of the same name, was logged as taken today without a planned time | "08:00 … Check: logged at 10:17" in place of "Missed" | "Missed" invites a second dose | ☐ |
| 16b | The check-in shows a medicine that was logged as taken today as done, with the time. "Another dose?" has to be tapped before one more can be logged. A dose belongs to the check-in's own date | "Logged as taken at 08:02", and "Recorded differently: Taken 08:02, Skipped 08:05" where the entries disagree | The check-in made extra doses | ☐ |
| 17 | The share of doses taken in the last seven days counts planned times by **today's** plan. A dose outside them is not counted | | It may be too low after a change of plan | ☐ |

### Time

| # | Rule | Example | Approved? |
|---|---|---|---|
| 18 | A dose is at a time on the patient's clock. In another time zone 08:00 is 08:00 there, and is the same dose | A phone that travels does not ask twice for 08:00, and does not move the dose to keep the hours between | ☐ |
| 19 | "Every 8 hours" counts from the first time on the clock too | On the day the clock changes, one gap is an hour longer or shorter | ☐ |
| 20 | A time the clock skips or repeats that day is listed once | Egypt, the night the clock goes forward | ☐ |
| 21 | Medicines sync and the phone has not synced for **over one hour**: a warning above the doses, in the sheet of a dose and in the check-in. It never stops anyone from logging | **Question:** is an hour right for medicines taken several times a day? | ☐ |

## A question that is not built

The check-in asks once per **medicine**, not once per **planned dose**. For a medicine with two doses a day, "Taken" at
10:17 does not say whether the 08:00 or the 20:00 dose is meant, so it closes neither, and the patient is told to check.
Asking "08:00 dose: taken or skipped?" for each planned time would close the right one, but it makes the check-in longer,
asks about doses that are not due yet, and invites answers from memory. That is a decision for the product and for a
clinician. Until then rules 16 to 16b hold.

"Snooze 15 min" sounds like an alarm and is none. What it does was left as it is, and the sheet now says that Balsm does
not ring. Another word, or a real reminder, is a decision too.

## Known limits

- Dose times that fall in the hour a clock change skips can differ by an hour between phones in different time zones.
- Doses logged today for a medicine that was stopped today are in its history, not in today's list.
- The warning trusts the phone's clock. A clock set back hides it.
- An answer given on one phone reaches the other when both have synced.

## Texts

### In the list and on a dose

| English | Arabic | OK? |
|---|---|---|
| Logged as taken more than once: 08:02, 08:20 | مسجلة كمأخوذة أكثر من مرة: 08:02، 08:20 | ☐ |
| Recorded differently: Taken 08:02, Skipped 08:05 | مسجلة بشكل مختلف: مأخوذ 08:02، تم التخطّي 08:05 | ☐ |
| This dose was recorded differently, maybe on two phones. What happened? | سُجلت هذه الجرعة بشكل مختلف، ربما على هاتفين. ماذا حدث؟ | ☐ |
| Logged outside its dose times | مسجلة خارج مواعيدها | ☐ |
| Also logged as taken today: 10:17 | مسجل كمأخوذ اليوم أيضًا: 10:17 | ☐ |
| Check: logged at 10:17 (in place of "Missed") | يلزم التحقق: مسجل الساعة 10:17 | ☐ |
| Inventol, 10 mg was logged as taken today: 08:02 | Inventol، 10 mg مسجل كمأخوذ اليوم: 08:02 | ☐ |
| Now called Inventol Plus | اسمه الآن: Inventol Plus | ☐ |
| It was one dose | كانت جرعة واحدة | ☐ |
| Undo both · Undo both entries? · This dose will read as not taken, and will be due again. | التراجع عن الاثنتين · التراجع عن التسجيلين؟ · ستظهر هذه الجرعة غير مأخوذة، ويحين موعدها من جديد. | ☐ |
| Undo all · Undo all entries? (more than two) | التراجع عن الكل · التراجع عن كل التسجيلات؟ | ☐ |
| Balsm doesn’t ring. It won’t remind you of this dose. | لا يصدر بلسم تنبيهًا، ولن يذكّرك بهذه الجرعة. | ☐ |
| In the check-in: Logged as taken at 08:02 · Another dose? | مسجل كمأخوذ الساعة 08:02 · جرعة أخرى؟ | ☐ |
| Taken, logged at 08:02 | مأخوذ، سُجل الساعة 08:02 | ☐ |
| Taken · Snooze 15 min · Skip | مأخوذ · تأجيل 15 دقيقة · تخطّي | ☐ |
| Undo, it’s not logged | تراجع، الجرعة غير مسجلة | ☐ |
| No longer logged (spoken after an undo) | لم تعد مسجلة | ☐ |
| Dose history | سجل الجرعات | ☐ |
| In the history: Undone · Correction · No longer counts · Logged at 08:02 | تم التراجع · تصحيح · لم يعد محسوبًا · سُجل الساعة 08:02 | ☐ |

### The warning

| English | Arabic | OK? |
|---|---|---|
| Last synced 3 hours ago | آخر مزامنة (the time in words) | ☐ |
| Not synced on this phone yet | لم تتم المزامنة على هذا الهاتف بعد | ☐ |
| Doses logged on your other phone may be missing. | ربما تنقص جرعات سُجلت على هاتفك الآخر. | ☐ |
| Sync now | مزامنة الآن | ☐ |

### Two plans

"Changed on two phones" (تغيّر على هاتفين), then:

| English | Arabic | OK? |
|---|---|---|
| Inventol is not the same on your phones. Which one is right? | «Inventol» ليس نفسه على هواتفك. أيهما الصحيح؟ | ☐ |
| What differs: amount, times | المختلف: الكمية، المواعيد | ☐ |
| (the other parts) name, dates, controlled medicine, nothing Balsm can show | الاسم، التواريخ، دواء خاضع للرقابة، لا شيء يمكن عرضه | ☐ |
| Two versions. Choose the right one above. | له نسختان. يلزم اختيار الصحيحة أعلاه. | ☐ |
| Two versions of this medicine. Choose the right one on the Medicines screen. | لهذا الدواء نسختان. يلزم اختيار الصحيحة في شاشة الأدوية. | ☐ |
| Deleted on one phone. Keep it or delete it above. · … on the Medicines screen. | حُذف من هاتف. يلزم اختيار الاحتفاظ به أو حذفه أعلاه. · … في شاشة الأدوية. | ☐ |
| The same medicine twice? · Keep only this one · Keep them all | الدواء نفسه مرتان؟ · الاحتفاظ بهذا فقط · الاحتفاظ بها كلها | ☐ |
| Inventol is in your list more than once, perhaps typed in on two phones. If you keep one, the others are stopped. Their doses stay in the history. | «Inventol» في قائمتك أكثر من مرة، ربما أُدخل على هاتفين. عند الاحتفاظ بواحد يتوقف الباقي، وتبقى جرعاته في السجل. | ☐ |
| You kept a different Inventol on each phone. Which one is right? Until you choose, the first one stays in your list. | على كل هاتف احتُفظ بـ«Inventol» مختلف. أيهما الصحيح؟ يبقى الأول في قائمتك حتى الاختيار. | ☐ |
| Is this medicine stopped? · Yes, they are all stopped · No, put this one back in my list | هل هذا الدواء متوقف؟ · نعم، كلها متوقفة · لا، إعادة هذا إلى قائمتي | ☐ |
| Inventol was in your list more than once, and your phones stopped different ones. Now none of them is in your list. Is that right? | كان «Inventol» في قائمتك أكثر من مرة، وأوقف كل هاتف واحدًا مختلفًا. لا يوجد أي منها في قائمتك الآن. هل هذا صحيح؟ | ☐ |
| (spoken after the answer) Inventol stays stopped · Inventol is in your list again | يبقى «Inventol» متوقفًا · عاد «Inventol» إلى قائمتك | ☐ |
| Inventol was deleted on one phone and changed on another. Balsm kept it. | «Inventol» حُذف من هاتف وتغيّر على هاتف آخر. احتفظ به بلسم. | ☐ |

Each plan is one button that says all of it, always in this order:

| English | Arabic | OK? |
|---|---|---|
| Inventol · 5 mg (or "No amount") | Inventol · 5 mg ("بلا كمية") | ☐ |
| Every day at 08:00, 20:00 | كل يوم الساعة 08:00، 20:00 | ☐ |
| Monday, Thursday at 09:00 | الاثنين، الخميس الساعة 09:00 | ☐ |
| Once, at 20:00 | مرة واحدة، الساعة 20:00 | ☐ |
| Every 8 hours from 06:00 | كل 8 ساعات بدءًا من 06:00 | ☐ |
| Every 3 days at 08:00 | كل 3 أيام الساعة 08:00 | ☐ |
| First day: May 3, 2026 | أول يوم: (the date) | ☐ |
| Last day: May 10, 2026 · Stopped. Last day: May 10, 2026 · No end date · Until the pack is empty | آخر يوم: … · متوقف. آخر يوم: … · بلا تاريخ انتهاء · حتى انتهاء العلبة | ☐ |
| Controlled medicine | دواء خاضع للرقابة | ☐ |

A schedule written by a newer version of Balsm is shown as it was stored, never guessed.

## Decision

| | |
|---|---|
| Reviewer, and their role | |
| Date | |
| Approved as it is / with changes / not approved | |
| Changes asked for | |
