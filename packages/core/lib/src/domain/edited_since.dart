/// What to store of one field of a form: [now] where the patient changed it [since] the form opened, and else what
/// is [stored]. Another phone's change may have arrived meanwhile, and saving something else must not undo it.
T editedSince<T>(T now, {required T since, required T stored}) => now == since ? stored : now;
