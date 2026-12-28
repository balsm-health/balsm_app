# Medicines and doses across two phones: for a clinical reviewer

**Nobody has approved this yet.** It lists every rule and every text about medicines and doses that sync between a
patient's own phones brings, so that a clinician can say yes, no, or "say it like this". Sync is switched off for
patients until that is done. All medicines here are invented.

## What to know first

- Balsm sends **no notifications** about doses. The list of today's doses in the app is the only reminder.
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
| 3 | Stopped on one phone and changed on the other: it is **kept**, and the patient is asked | A stops Inventol; B, offline, changes its amount. It stays in the list with the question | A medicine that disappears is noticed less than one too many. **Question:** is that the safer side for a medicine a doctor stopped? | ☐ |
| 4 | Stopped on one phone only: gone from the list and the check-in of the other after it syncs. Its history stays | | | ☐ |
| 5 | Added on both phones: both stay, as two medicines | Two rows "Inventol" | Guessing that they are the same is worse. **Question:** should Balsm point out two with one name? | ☐ |
| 6 | Notes of a medicine are apart from its plan: changed on one phone, and the plan on the other, both are kept | | | ☐ |

### When entries for one dose differ

"Did not know" means that the phone had not synced the other entry when its own was made.

| # | Rule | Example | Why | Approved? |
|---|---|---|---|---|
| 7 | **Taken** on both: one dose, both times shown | 08:02 and 08:20: "Taken", "Logged as taken more than once: 08:02, 08:20" | Most often one dose logged twice, but it may be a real double dose. **Question:** should it advise anything? Now it only shows both times | ☐ |
| 8 | **Taken** on one; skipped, missed or snoozed on the other, neither knowing: counts as taken, and the patient is asked | "Recorded differently: Taken 08:02, Skipped 08:05" | A taken dose that reads as open may be taken again | ☐ |
| 9 | Snoozed on one and skipped on the other, neither knowing: counts as snoozed, and the patient is asked | | A snoozed dose is still waiting; it can still be answered | ☐ |
| 10 | An entry made **after seeing** the other one counts instead of it, whatever it says | Taken on A, synced; on B the patient undoes it and marks "Skip": skipped | The patient corrected it | ☐ |
| 11 | "Undo" opens the dose again. If the other phone logged it as well without knowing, that entry still counts | | A real entry is never undone by an answer to another one | ☐ |
| 12 | A taken dose has no "Skip" or "Snooze", only "Undo" | | One wrong tap cannot turn a taken dose into an open one | ☐ |
| 13 | Nothing is ever deleted from the dose history. Undone and replaced entries stay and say "No longer counts" | | | ☐ |

Rules 7 to 13 hold on one phone without sync too. Before, the entry that was logged last always won.

### When a dose and the plan do not fit

| # | Rule | Example | Why | Approved? |
|---|---|---|---|---|
| 14 | A dose keeps the name and amount of the plan it was logged for | 5 mg taken at 08:00; the plan is now 10 mg: the dose still says 5 mg | | ☐ |
| 15 | The plan's time changed meanwhile: the dose taken at the old time is a row of its own, and the new time is still open. The open one names it | "08:00 Taken, 5 mg, Logged outside its dose times" and "09:00 …, Also logged as taken today: 08:00" | Balsm cannot know whether the 09:00 dose is the same one. **Question:** is naming it enough? | ☐ |
| 16 | The daily check-in logs a medicine at the time of the check-in, not at a planned time. It is shown as in rule 15 and closes no planned dose | Check-in at 10:17: "10:17 Taken" and "08:00 …, Also logged as taken today: 10:17" | As above | ☐ |
| 17 | The share of doses taken in the last seven days counts planned times by **today's** plan. A dose outside them is not counted | | It may be too low after a change of plan | ☐ |

### Time

| # | Rule | Example | Approved? |
|---|---|---|---|
| 18 | A dose is at a time on the patient's clock. In another time zone 08:00 is 08:00 there, and is the same dose | A phone that travels does not ask twice for 08:00, and does not move the dose to keep the hours between | ☐ |
| 19 | "Every 8 hours" counts from the first time on the clock too | On the day the clock changes, one gap is an hour longer or shorter | ☐ |
| 20 | A time the clock skips or repeats that day is listed once | Egypt, the night the clock goes forward | ☐ |
| 21 | Medicines sync and the phone has not synced for **over one hour**: a warning above the doses, in the sheet of a dose and in the check-in. It never stops anyone from logging | **Question:** is an hour right for medicines taken several times a day? | ☐ |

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
