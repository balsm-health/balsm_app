// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;

String get _languageCode => 'en';
String get _localeName => 'en';

class Messages implements i69n.I69nMessageBundle {
  const Messages();
  AccountMessages get account => AccountMessages(this);
  HandleMessages get handle => HandleMessages(this);
  String get backupTitle => "Storage & cloud";
  String get backupNow => "Back up now";
  String get confirmIdentityTitle => "Confirm your identity";
  String get confirmIdentityBody =>
      "Changing your country requires confirming your identity. You will be asked to sign in again.";
  String get privacyDisclosureTitle => "Privacy notice";
  String privacyDisclosureBody(String authority) =>
      "Your data is now overseen by $authority. Read the new privacy terms.";
  String get iUnderstand => "I understand";
  String get loadError => "Couldn't load your account. Try again.";
  String get noAccount => "No account.";
  String get selected => "Selected";
  String get countryWarning => "To change country, sign in again.";
  String get languageIntro => "Choose your preferred language.";
  String get handleFormatHint => "Use 3 to 30 English letters, numbers or _ only.";
  String get handleCheckFailed => "Couldn't check this handle. Try again.";
  String get claimTitle => "Claim your handle";
  String get claimIntro => "Pick a unique @handle. People can find you with it.";
  String get suggestions => "Suggestions";
  String get claimAction => "Claim handle";
  String get sectionAccount => "Account";
  String get sectionBackup => "Backup";
  String get sectionPrivacy => "Privacy";
  String get sectionEmergency => "Emergency";
  String get rowHandle => "Handle";
  String get notSet => "Not set";
  String get rowSessions => "Devices";
  String get rowDeleteAccount => "Delete Account";
  String get rowEmergencyCard => "Emergency Card";
  String get notAvailableYet => "Not available yet.";
  String get backupUnavailable => "Cloud backup isn't available right now.";
  String backupKept(String target) => "Your backup in $target is kept";
  String get backupRestore => "Restore";
  String get targetIcloud => "iCloud";
  String get targetDrive => "Google Drive";
  String get statusNever => "No backup yet";
  String get statusSyncing => "Backing up…";
  String statusProgress(String done, String total) => "Backing up $done of $total files";
  String statusSynced(String when) => "Last backup $when";
  String statusStale(String when) => "Last backup $when. It's been over a week, so back up now.";
  String get statusOffline => "Offline. Will back up when you're connected.";
  String get statusError => "The last backup didn't finish. It will try again.";
  String get statusNotAnswering =>
      "iCloud isn’t answering. This device may want the password of your Apple Account: open its Settings.";
  String statusSignedOut(String target) => "This device is signed out of $target.";
  String statusQuotaFull(String target) => "Your $target storage is full. Free up space, then back up again.";
  String get statusOwnedElsewhere => "This backup was made by another device, or before Balsm was reinstalled here.";
  String get statusNeedsPassword => "Add a password to start backing up.";
  String statusLowSpace(String size) => "Free up $size on this device to back up.";
  String get statusPaused => "Backup paused.";
  String get agoNow => "just now";
  String agoMinutes(String n) => "${n}m ago";
  String agoHours(String n) => "${n}h ago";
  String agoDays(String n) => "${n}d ago";
  String get backUpSeparately => "Back up from this device instead";
  String get backupNotRun => "The backup didn't run.";
  String get cellularTitle => "Back up over mobile data";
  String get passwordAdd => "Add a password";
  String get passwordChange => "Change password";
  String get passwordRemove => "Remove password";
  String get passwordSaved => "Password saved";
  String get passwordRemoved => "Password removed";
  String get passwordSheetTitle => "Choose a backup password";
  String get passwordRequiredBody => "Your backup is locked with it, and you'll need it to restore on a new device.";
  String get passwordOptionalBody =>
      "Optional. Your backup is already locked with your device’s key. A password adds a second lock, and opens the backup on any device.";
  String get passwordField => "Password";
  String get passwordConfirmField => "Type it again";
  String get passwordSave => "Save and continue";
  String get passwordSkip => "Not now";
  String get passwordCancel => "Cancel";
  String get bannerAdd => "Add password";
  String get deleteBackup => "Delete backup";
  String get deleteBackupDone => "Backup deleted";
  String deleteBackupFailed(String target) => "The backup wasn't deleted. It may still be in $target.";
  String get stopTitle => "Turn off backup?";
  String get stopConfirm => "Turn off backup";
  String get cancel => "Cancel";
  String get backingUp => "Backing up…";
  String get backupComplete => "Backup complete";
  String get firstPasswordFailed => "We couldn't save your backup password, so backup is still off. Try again.";
  String get backupFailed => "The backup didn't finish.";
  String get replaceTitle => "Replace your backup?";
  String replaceBody(String date) => "Your backup from $date will be replaced. Restore it instead?";
  String get replaceBodyNoDate => "Your backup will be replaced. Restore it instead?";
  String get replaceConfirm => "Replace";
  String erasedOld(String target) =>
      "The old backup in $target was deleted, because an account you removed still had to be erased from it.";
  String get switchFailed => "The backup wasn't moved. It stays where it was.";
  String get connectDrive => "Connect Google Drive";
  String get driveNotConnected => "Google Drive wasn't connected. Nothing was changed.";
  String get restoreFromDrive => "Restore from Google Drive";
  String get restoreTitle => "Restore from a backup";
  String get finishRestore => "Finish restore";
  String get finishRestoreSub => "A restore on this device didn't finish";
  String get consentDeclinedNote =>
      "Back up your journal to your own cloud, end-to-end encrypted, so a new device can restore it.";
  String get localeTag => "en";
  String sizeGb(String n) => "$n GB";
  String sizeMb(String n) => "$n MB";
  String todayAt(String time) => "Today, $time";
  String get secCloudBackup => "Cloud backup";
  String get secWhen => "When to back up";
  String get secRestore => "Restore";
  String get secStop => "Stop or delete";
  String get stOffTitle => "Backup is off";
  String get stOffBody => "Your data is only on this device.";
  String get turnOn => "Turn on backup";
  String stRunningPct(String pct) => "Backing up… $pct%";
  String stRunningFiles(String done, String total) => "$done of $total files. You can keep using Balsm meanwhile.";
  String get stRunningBody => "You can keep using Balsm meanwhile.";
  String get stOkTitle => "Your backup is up to date";
  String stOkBody(String when, String target) => "Last backup: $when to $target";
  String stOkBodySize(String when, String target, String size) => "Last backup: $when to $target · $size";
  String stNeverBody(String target) => "Back up now to make your first copy in $target.";
  String stStaleTitleFew(String n) => "No backup for $n days";
  String stStaleTitleMany(String n) => "No backup for $n days";
  String get wifiOnlyTitle => "Waiting for Wi-Fi";
  String get wifiOnlyBody => "Your next backup starts when you're on Wi-Fi. You can allow backups over mobile data.";
  String get mobileAskTitle => "Use mobile data?";
  String get mobileAskBody => "You're not on Wi-Fi. Backing up now uses mobile data, and charges may apply.";
  String get mobileAskOnce => "Use it this time";
  String get mobileAskAlways => "Always allow mobile data";
  String get mobileAskWait => "Wait for Wi-Fi";
  String get stOfflineTitle => "Waiting for the internet";
  String get stOfflineBody => "Your next backup starts when you're back online. Nothing on this device is lost.";
  String get stErrorTitle => "The last backup didn't finish";
  String get stErrorBody => "It will try again on its own. Nothing on this device is lost.";
  String stDriveTitle(String target) => "You're signed out of $target";
  String stFullTitle(String target) => "Your $target is full";
  String stFullIcloudBody(String target) =>
      "There's no room for the backup in $target. Free up some space in Settings, then try again.";
  String stFullDriveBody(String need, String free) => "The backup needs $need and only $free is free.";
  String stFullBody(String target) => "There's no room for the backup in $target. Free up some space, then try again.";
  String get tryAgain => "Try again";
  String get stLowTitle => "Your device is almost full";
  String stLowBody(String size) =>
      "Balsm needs about $size free to prepare the backup. Free up some space, then try again.";
  String get stLowBodyUnknown =>
      "Balsm needs more free space to prepare the backup. Free up some space, then try again.";
  String get seeSpace => "See what's using space";
  String get stNeedPwTitle => "Add a backup password";
  String stNeedPwBody(String target) =>
      "Backing up to $target needs a password. Nothing is uploaded until you add one.";
  String get stPausedTitle => "Backup paused";
  String stPausedBody(String target) =>
      "Backups are paused so your copy in $target isn't replaced. You can restore it to this device, or back up this device instead.";
  String get stPausedReplace => "Back up this device instead";
  String get stOtherTitle => "There's already another backup here";
  String stOtherBodyNamed(String device, String target) =>
      "It was made on “$device”: another device, or this one before Balsm was reinstalled. This device isn't backing up to $target, so one backup doesn't overwrite the other.";
  String stOtherBody(String target) =>
      "It was made by another device, or by this one before Balsm was reinstalled. This device isn't backing up to $target, so one backup doesn't overwrite the other.";
  String get privacyTitle => "Only you can open it";
  String get privacyKeychain =>
      "It’s locked before it leaves your device, with a key only your own Apple devices hold. Not Apple, not Google, not Balsm can read it.";
  String get privacyPassword =>
      "It's locked with your password before it leaves your device. Not Apple, not Google, not Balsm can read it.";
  String cellularSub(String wifi) => "When off, we only back up on $wifi. Mobile data may cost money.";
  String get passwordAddSub => "Optional. A second lock that opens the backup on any device.";
  String passwordAddRequiredSub(String target) => "Needed to back up to $target";
  String get passwordChangeSub => "The backup is locked with the new one right away";
  String get passwordRemoveSub => "Stays locked with your device’s key";
  String get pwRequiredAndroid => "A password is always needed on Android.";
  String get restoreSub => "Asks before changing anything on this device";
  String get stopRowSub => "You choose: keep the last backup or delete it";
  String deleteRowSub(String target) => "From $target. What's on this device stays.";
  String get stopKeep => "Keep backing up";
  String get deleteTitle => "Delete your backup?";
  String deleteLineCloud(String target) => "We delete it from $target for good and stop backing up.";
  String get deleteLinePhone => "Everything on this device stays as it is.";
  String get deleteAck => "I understand this can't be undone";
  String moveTitle(String target) => "Move to $target?";
  String moveLineFresh(String target) => "We make a fresh, full backup in $target.";
  String moveLineDeleteOld(String old) =>
      "Once it's done, we delete the old one from $old. You won't have two backups at once.";
  String get moveConfirm => "Move backup";
  String get rmPwTitle => "Remove the backup password?";
  String get rmPwBody =>
      "Your backup stays locked with a key only your own Apple devices hold. On a new Apple device, you open it with Face ID, Touch ID or your passcode. On Android, only a recovery key opens it.";
  String get rmPwKeep => "Keep it";
  String get pwWhatTitle => "What's a backup password?";
  String get pwWhatBodyIos =>
      "Your backup is locked before it leaves this device. You can add a backup password, which opens it on any device. If you forget it, we can't get it back for you.";
  String get pwWhatBodyAndroid =>
      "You'll choose a password that locks your backup before it leaves this device, and opens it on a new one. If you forget it, we can't get it back for you.";
  String get pwChangeTitle => "New backup password";
  String get pwChangeBody =>
      "Your backup will be locked with the new one from now on. The old password won't open it any more.";
  String pwRuleLength(String min) => "At least $min characters";
  String get pwRuleMatch => "Both match";
  String get pwWarnTitle => "We can't get it back for you";
  String get pwWarnBody =>
      "Balsm never sees this password. If you forget it, the backup can't be opened. Keep it in a password manager or somewhere safe.";
  String get pwSavedAck => "I've saved my password somewhere safe";
  String get pwSaveNew => "Save new password";
  String get targetBalsmCloud => "Balsm Cloud";
  String get secClouds => "Your clouds";
  String get cloudsHint => "Tap a cloud to see its backup and space, or to disconnect it.";
  String get cloudBadge => "Backup";
  String get cloudRowBackup => "Backup";
  String get cloudSyncsOne => "Syncs 1 category";
  String cloudSyncsMany(String n) => "Syncs $n categories";
  String get cloudConnected => "Connected";
  String get cloudAppleAccount => "The Apple account on this device";
  String get cloudNotConnected => "Not connected";
  String get cloudSignedOut => "Signed out";
  String get cloudBalsmSoon => "Backup coming soon";
  String get cloudBalsmSoonSync => "Backup coming soon · sync available";
  String get pwShow => "Show password";
  String get pwHide => "Hide password";
  String get comingSoon => "Coming soon";
  String get cloudConnect => "Connect";
  String get cloudDisconnect => "Disconnect";
  String get cloudTurnOff => "Turn off";
  String get secBackupHere => "Backup here";
  String get secBackup => "Backup";
  String bothClouds(String a, String b) => "$a and $b";
  String get alsoHere => "Also back up here";
  String alsoHereSub(String target) => "A second backup here, as well as $target. Uses space in both.";
  String get secStopHere => "Stop";
  String get stopHere => "Stop backing up here";
  String stopHereSub(String target) => "Your backup stays in $target. This second copy is deleted.";
  String stopHereTitle(String target) => "Stop backing up to $target?";
  String stopHereLineDelete(String target) => "The copy in $target is deleted.";
  String stopHereLineMain(String target) => "Your backup in $target carries on.";
  String stopHereLineNoMain(String target) => "There is no finished backup in $target yet, so this is your only one.";
  String stopHereFailed(String target) =>
      "The copy in $target wasn't deleted, so nothing was changed. Check your connection and try again.";
  String get secondOtherTitle => "An older copy is here";
  String secondOtherBody(String target) =>
      "Another device made the backup in $target. Your main backup is not affected.";
  String get secondReplace => "Replace it with this device's";
  String secondReplaceTitle(String target) => "Replace the copy in $target?";
  String get secondReplaceLine => "The copy the other device made is deleted, with its history.";
  String get secondReplaceWarn => "If you still use that device, its backup there stops.";
  String disconnectLineSecond(String second, String target) =>
      "Your backup carries on in $second only. The last copy stays in $target, but gets no newer.";
  String get keysOwed =>
      "Done for your backup. One copy in the cloud still opens with the old password or recovery key. Balsm updates it as soon as it can.";
  String get moveHere => "Move your backup here";
  String moveHereSub(String target) => "Only here, instead of $target.";
  String backUpTo(String target) => "Back up to $target";
  String get backUpToSub => "A locked copy of everything on this device";
  String get balsmSoonNote => "Backing up to Balsm Cloud is coming soon, locked the same way.";
  String disconnectTitle(String target) => "Disconnect $target?";
  String disconnectLineBackup(String target) =>
      "Backup stops. Your last backup stays in $target, and you can still restore it or delete it later.";
  String disconnectLineNothing(String target) => "Backup stops. Nothing from this device was backed up to $target.";
  String get disconnectLineSync => "Anything syncing to this cloud stops syncing.";
  String stStaleBody(String target, String date, String wifi) =>
      "Your last backup to $target was on $date. Balsm couldn't back up on its own; back up now while you're on $wifi.";
  String stDriveBody(String target) =>
      "Balsm can't reach your backup in $target. Sign in again to keep backing up. Nothing on this device is lost.";
  String get signInGoogle => "Sign in to Google";
  String get stIcloudOutTitle => "This device is signed out of iCloud";
  String get stIcloudOutBody =>
      "Balsm can't reach your backup until you sign in to your Apple account in Settings. Nothing on this device is lost.";
  String get stIcloudOutNeverBody =>
      "Nothing is backed up yet. Sign in to your Apple account in Settings, then try again.";
  String get outIcloudBody =>
      "Nothing was backed up, and backup stays off. Sign in to your Apple account in Settings, then try again.";
  String get outIcloudStill => "Still signed out of iCloud.";
  String get outIcloudUnchanged => "This device is signed out of iCloud. Nothing was changed.";
  String get outDriveTitle => "Google Drive isn't connected";
  String get outDriveBody =>
      "Nothing was backed up, and backup stays off. To use Google Drive, allow Balsm when Google asks.";
  String get outDriveStill => "Google Drive still isn't connected.";
  String outUse(String target) => "Use $target instead";
  String get outLater => "You can turn backup on any time in Profile › Storage & cloud.";
  String get takeTitle => "Back up from this device?";
  String takeBody(String target) =>
      "This device starts its own backup in $target. The other device's backup stays as it is, and that device keeps backing up to it.";
  String get takeNote => "If that device has anything that isn't here, restore it here first so nothing is lost.";
  String get takeRestoreFirst => "Restore its backup first";
  String get takeConfirm => "Back up from this device";
  String get incrLine => "After the first backup, only new and changed files upload, so backups are quick and light.";
  String get secYourBackup => "Your backup";
  String get whatsInTitle => "What's in your backup";
  String get whatsInSub => "Your whole journal and files. Not this device's own settings.";
  String get whatsInYes => "Backed up";
  String get whatsInNo => "Not backed up";
  String get whatsInProfiles => "Every profile on this device: yours and your family's";
  String get whatsInMeds => "Medicines, their times and dose history";
  String get whatsInRecords => "Records, lab tests, scans, reports and prescriptions";
  String get whatsInFiles => "Every file and photo you've attached";
  String get whatsInAppPreferences => "App preferences, such as language and appearance";
  String get whatsInPhoneSettings => "Settings tied to this device, such as notification permissions";
  String get whatsInMaps => "Offline maps: never backed up; download them again after a restore";
  String get whatsInDeleted =>
      "When you delete a profile or an account, it's removed from the backup too, at the next backup.";
  String get gotIt => "Got it";
  String get turnOffBody => "We won't back up anything new. What should happen to the backup that's there now?";
  String get turnOffChoice => "The existing backup";
  String turnOffKeep(String target) => "Keep it in $target";
  String turnOffKeepSub(String date) => "The copy from $date stays, and you can still restore from it.";
  String get turnOffKeepSubNoDate => "Your last backup stays, and you can still restore from it.";
  String get turnOffDelete => "Delete it";
  String turnOffDeleteSub(String target) => "It's removed from $target, with all its earlier copies.";
  String get turnOffNote =>
      "Everything on this device stays as it is. Anything you add from now on will only be on this device.";
  String get turnOffKeepConfirm => "Turn off and keep the backup";
  String get turnOffDeleteConfirm => "Turn off and delete the backup";
  String get deleteLineNothing => "If this device is lost after that, there will be nothing to restore.";
  String get close => "Close";
  String get healthOkTitle => "Your backup can be restored";
  String healthOkOn(String date) => "Last checked restorable on $date";
  String get healthOkNow => "Last checked restorable: just now";
  String get healthCheckingTitle => "Checking your backup…";
  String get healthCheckingBody => "Opening a test copy in the background. Nothing changes.";
  String get healthBadTitle => "The last check found a problem";
  String healthBadBody(String date) =>
      "On $date part of the backup didn't open. Back up now to make a fresh, complete copy.";
  String get healthNeverTitle => "Not checked yet";
  String get healthNeverBody => "About once a week we open a test copy to make sure your backup can be restored.";
  String get healthCheckNow => "Check now";
  String get healthCouldNotCheck => "Couldn't check right now. Try again later.";
  String get healthNothingYet => "Nothing to check yet: this device hasn't made a backup here.";
  String get healthNothingPaused =>
      "Nothing to check while backups are paused. Restore your copy, or back up this device first.";
  String get healthNothingOther =>
      "Nothing to check here: this backup was made by another device, or before Balsm was reinstalled.";
  String get historyTitle => "Backup history";
  String get historyRowSub => "A copy for each of the last 7 days, and weekly before that";
  String historyNote(String target) =>
      "In $target we keep a copy for each of the last 7 days, and one a week for the 4 weeks before. Your files are stored once and shared by every copy, so older copies take little extra space.";
  String get historyDays => "Last 7 days";
  String get historyWeekly => "Weekly";
  String get historyLatest => "Latest";
  String get historyEarlier => "An earlier copy";
  String historyFrom(String size, String device) => "$size · from $device";
  String get historyBeforeRestore => "Saved before a restore";
  String get historyFooter => "Older copies are removed on their own";
  String get historyEmpty => "No copies yet. They show here after your first backup.";
  String get historyError => "Couldn't load your backup history. Check your connection and try again.";
  String get historyFailed => "Couldn't load your backup history. Try again.";
  String historyRestoreTitle(String date) => "Restore the copy from $date?";
  String get historyRestoreBody =>
      "This device may have newer changes than this copy. Next you choose: add only what's missing, or replace what's on the device.";
  String get historyRestoreNote => "Nothing changes until you choose.";
  String get historyContinue => "Continue";
  String get freqTitle => "Automatic backup";
  String get freqDaily => "Daily";
  String get freqWeekly => "Weekly";
  String get freqMonthly => "Monthly";
  String get freqManual => "Only when I tap Back up now";
  String freqNote(String wifi) =>
      "Automatic backups run in the background, on $wifi unless you allow mobile data. Back up now works any time.";
  String get recoveryKeyTitle => "Recovery key";
  String recoveryKeySaved(String date) => "You saved it on $date. You can make a new one.";
  String get recoveryKeyRemove => "Remove recovery key";
  String get recoveryKeyRemoveSub => "Only your password or the synced key will open the backup";
  String get recoveryKeyRemoveTitle => "Remove the recovery key?";
  String get recoveryKeyRemoveBody =>
      "The key you saved stops working. After that, the backup opens only with your backup password, or with the backup key if it syncs to your new device.";
  String get recoveryKeyRemoveConfirm => "Remove the key";
  String get recoveryKeyRemoveKeep => "Keep it";
  String get recoveryKeyRemoved => "Recovery key removed";
  String get rkHeadline => "Your recovery key";
  String get rkBody =>
      "This key opens your backup on a new device if the backup's own key isn't there. Keep it away from this device: in a password manager, or written down somewhere safe.";
  String get rkCopy => "Copy";
  String get rkCopied => "Copied";
  String get rkWarn =>
      "Balsm doesn't keep a copy. If both this key and your password are lost, the backup can't be opened.";
  String get rkAck => "I've saved the key somewhere safe, off this device";
  String get rkDone => "Done";
  String get rkInsteadAndroid => "Turn on a screen lock instead";
  String get rkInsteadIos => "Turn on iCloud Keychain instead";
  String get rkKeychainTitle => "Turn on iCloud Keychain";
  String get rkKeychainHowTo =>
      "On this device, open Settings › your name › iCloud › Passwords & Keychain and turn it on. Your backup’s key is then kept there, and you may not need this recovery key.";
  String get rkScreenLockTitle => "Turn on a screen lock";
  String get rkScreenLockHowTo =>
      "On this device, open Settings › Security › Screen lock and choose a PIN, pattern or password. The names may differ on your device.";
  String get rkError => "Couldn't make a recovery key. Check your connection and try again.";
  String get keyCardTitle => "Your backup needs a lock";
  String get keyCardIos =>
      "iCloud Keychain is off, so your backup’s key isn’t kept. Turn it on, or choose a backup password.";
  String get useAnotherAccount => "Use another account";
  String get passwordRequiredBodyIos =>
      "iCloud Keychain is off, so your backup is locked with this password instead. You’ll need it to restore on a new device.";
  String get passwordAddKeySub => "Needed until your device’s key can be kept safely";
  String get pwRequiredIos =>
      "The password is needed because iCloud Keychain is off. Turn it on and it becomes optional.";
  String get rmPwCurrent => "Enter your current password to confirm";
  String get rmPwWrong => "That password isn’t right. Try again.";
  String get secLock => "How it’s locked";
  String get phoneKeyTitle => "Your device’s key";
  String get phoneKeyOnAndroid =>
      "With your Google account, protected by your screen lock. On a new device, you open the backup with your screen lock.";
  String get phoneKeyOnIos =>
      "In your iCloud Keychain. On a new Apple device, you open the backup with Face ID, Touch ID or your passcode.";
  String get phoneKeyOffAndroid => "Can’t be kept safely: this device has no screen lock.";
  String get phoneKeyOffIos => "Can’t be kept: iCloud Keychain is off.";
  String get phoneKeyOn => "On";
  String get phoneKeyOff => "Off";
  String get recoveryKeyOptional => "Optional. For moving between iPhone and Android.";
  String get keyCardTurnOn => "Turn on iCloud Keychain";
  String get keyCardPassword => "Choose a backup password";
  String get keychainHowTo =>
      "In Settings › your name › iCloud › Passwords & Keychain. We’ll check again when you’re back.";
  String get protectTitle => "Locked with your device’s key";
  String get protectBody =>
      "Before your backup leaves this device, we lock it with a key kept in your iCloud Keychain. No password to remember.";
  String get protectNewPhone => "On a new device";
  String get protectStepAccount => "Sign in to the same Apple account";
  String get protectStepUnlock => "Open it with Face ID, Touch ID or your passcode";
  String get protectAddPassword => "Add a password too";
  String get protectRecoveryTitle => "Moving between iPhone and Android?";
  String get protectRecoverySub => "Save a recovery key. Your device’s key doesn’t move between them.";
  String get protectTurnOn => "Turn on backup";
  String get noSyncTitle => "Turn on iCloud Keychain to skip the password";
  String get noSyncBody =>
      "We lock your backup with a key kept in iCloud Keychain, and it’s off right now. Without it, we need a backup password.";
  String get noSyncNote => "In Settings › your name › iCloud › Passwords & Keychain. We’ll bring you back here after.";
  String get noSyncUsePassword => "Use a backup password instead";
  String get moveLinePassword => "A backup password is needed. We’ll ask for one next.";
  String get stepBack => "Back";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'account':
        return account;
      case 'handle':
        return handle;
      case 'backupTitle':
        return backupTitle;
      case 'backupNow':
        return backupNow;
      case 'confirmIdentityTitle':
        return confirmIdentityTitle;
      case 'confirmIdentityBody':
        return confirmIdentityBody;
      case 'privacyDisclosureTitle':
        return privacyDisclosureTitle;
      case 'privacyDisclosureBody':
        return privacyDisclosureBody;
      case 'iUnderstand':
        return iUnderstand;
      case 'loadError':
        return loadError;
      case 'noAccount':
        return noAccount;
      case 'selected':
        return selected;
      case 'countryWarning':
        return countryWarning;
      case 'languageIntro':
        return languageIntro;
      case 'handleFormatHint':
        return handleFormatHint;
      case 'handleCheckFailed':
        return handleCheckFailed;
      case 'claimTitle':
        return claimTitle;
      case 'claimIntro':
        return claimIntro;
      case 'suggestions':
        return suggestions;
      case 'claimAction':
        return claimAction;
      case 'sectionAccount':
        return sectionAccount;
      case 'sectionBackup':
        return sectionBackup;
      case 'sectionPrivacy':
        return sectionPrivacy;
      case 'sectionEmergency':
        return sectionEmergency;
      case 'rowHandle':
        return rowHandle;
      case 'notSet':
        return notSet;
      case 'rowSessions':
        return rowSessions;
      case 'rowDeleteAccount':
        return rowDeleteAccount;
      case 'rowEmergencyCard':
        return rowEmergencyCard;
      case 'notAvailableYet':
        return notAvailableYet;
      case 'backupUnavailable':
        return backupUnavailable;
      case 'backupKept':
        return backupKept;
      case 'backupRestore':
        return backupRestore;
      case 'targetIcloud':
        return targetIcloud;
      case 'targetDrive':
        return targetDrive;
      case 'statusNever':
        return statusNever;
      case 'statusSyncing':
        return statusSyncing;
      case 'statusProgress':
        return statusProgress;
      case 'statusSynced':
        return statusSynced;
      case 'statusStale':
        return statusStale;
      case 'statusOffline':
        return statusOffline;
      case 'statusError':
        return statusError;
      case 'statusNotAnswering':
        return statusNotAnswering;
      case 'statusSignedOut':
        return statusSignedOut;
      case 'statusQuotaFull':
        return statusQuotaFull;
      case 'statusOwnedElsewhere':
        return statusOwnedElsewhere;
      case 'statusNeedsPassword':
        return statusNeedsPassword;
      case 'statusLowSpace':
        return statusLowSpace;
      case 'statusPaused':
        return statusPaused;
      case 'agoNow':
        return agoNow;
      case 'agoMinutes':
        return agoMinutes;
      case 'agoHours':
        return agoHours;
      case 'agoDays':
        return agoDays;
      case 'backUpSeparately':
        return backUpSeparately;
      case 'backupNotRun':
        return backupNotRun;
      case 'cellularTitle':
        return cellularTitle;
      case 'passwordAdd':
        return passwordAdd;
      case 'passwordChange':
        return passwordChange;
      case 'passwordRemove':
        return passwordRemove;
      case 'passwordSaved':
        return passwordSaved;
      case 'passwordRemoved':
        return passwordRemoved;
      case 'passwordSheetTitle':
        return passwordSheetTitle;
      case 'passwordRequiredBody':
        return passwordRequiredBody;
      case 'passwordOptionalBody':
        return passwordOptionalBody;
      case 'passwordField':
        return passwordField;
      case 'passwordConfirmField':
        return passwordConfirmField;
      case 'passwordSave':
        return passwordSave;
      case 'passwordSkip':
        return passwordSkip;
      case 'passwordCancel':
        return passwordCancel;
      case 'bannerAdd':
        return bannerAdd;
      case 'deleteBackup':
        return deleteBackup;
      case 'deleteBackupDone':
        return deleteBackupDone;
      case 'deleteBackupFailed':
        return deleteBackupFailed;
      case 'stopTitle':
        return stopTitle;
      case 'stopConfirm':
        return stopConfirm;
      case 'cancel':
        return cancel;
      case 'backingUp':
        return backingUp;
      case 'backupComplete':
        return backupComplete;
      case 'firstPasswordFailed':
        return firstPasswordFailed;
      case 'backupFailed':
        return backupFailed;
      case 'replaceTitle':
        return replaceTitle;
      case 'replaceBody':
        return replaceBody;
      case 'replaceBodyNoDate':
        return replaceBodyNoDate;
      case 'replaceConfirm':
        return replaceConfirm;
      case 'erasedOld':
        return erasedOld;
      case 'switchFailed':
        return switchFailed;
      case 'connectDrive':
        return connectDrive;
      case 'driveNotConnected':
        return driveNotConnected;
      case 'restoreFromDrive':
        return restoreFromDrive;
      case 'restoreTitle':
        return restoreTitle;
      case 'finishRestore':
        return finishRestore;
      case 'finishRestoreSub':
        return finishRestoreSub;
      case 'consentDeclinedNote':
        return consentDeclinedNote;
      case 'localeTag':
        return localeTag;
      case 'sizeGb':
        return sizeGb;
      case 'sizeMb':
        return sizeMb;
      case 'todayAt':
        return todayAt;
      case 'secCloudBackup':
        return secCloudBackup;
      case 'secWhen':
        return secWhen;
      case 'secRestore':
        return secRestore;
      case 'secStop':
        return secStop;
      case 'stOffTitle':
        return stOffTitle;
      case 'stOffBody':
        return stOffBody;
      case 'turnOn':
        return turnOn;
      case 'stRunningPct':
        return stRunningPct;
      case 'stRunningFiles':
        return stRunningFiles;
      case 'stRunningBody':
        return stRunningBody;
      case 'stOkTitle':
        return stOkTitle;
      case 'stOkBody':
        return stOkBody;
      case 'stOkBodySize':
        return stOkBodySize;
      case 'stNeverBody':
        return stNeverBody;
      case 'stStaleTitleFew':
        return stStaleTitleFew;
      case 'stStaleTitleMany':
        return stStaleTitleMany;
      case 'wifiOnlyTitle':
        return wifiOnlyTitle;
      case 'wifiOnlyBody':
        return wifiOnlyBody;
      case 'mobileAskTitle':
        return mobileAskTitle;
      case 'mobileAskBody':
        return mobileAskBody;
      case 'mobileAskOnce':
        return mobileAskOnce;
      case 'mobileAskAlways':
        return mobileAskAlways;
      case 'mobileAskWait':
        return mobileAskWait;
      case 'stOfflineTitle':
        return stOfflineTitle;
      case 'stOfflineBody':
        return stOfflineBody;
      case 'stErrorTitle':
        return stErrorTitle;
      case 'stErrorBody':
        return stErrorBody;
      case 'stDriveTitle':
        return stDriveTitle;
      case 'stFullTitle':
        return stFullTitle;
      case 'stFullIcloudBody':
        return stFullIcloudBody;
      case 'stFullDriveBody':
        return stFullDriveBody;
      case 'stFullBody':
        return stFullBody;
      case 'tryAgain':
        return tryAgain;
      case 'stLowTitle':
        return stLowTitle;
      case 'stLowBody':
        return stLowBody;
      case 'stLowBodyUnknown':
        return stLowBodyUnknown;
      case 'seeSpace':
        return seeSpace;
      case 'stNeedPwTitle':
        return stNeedPwTitle;
      case 'stNeedPwBody':
        return stNeedPwBody;
      case 'stPausedTitle':
        return stPausedTitle;
      case 'stPausedBody':
        return stPausedBody;
      case 'stPausedReplace':
        return stPausedReplace;
      case 'stOtherTitle':
        return stOtherTitle;
      case 'stOtherBodyNamed':
        return stOtherBodyNamed;
      case 'stOtherBody':
        return stOtherBody;
      case 'privacyTitle':
        return privacyTitle;
      case 'privacyKeychain':
        return privacyKeychain;
      case 'privacyPassword':
        return privacyPassword;
      case 'cellularSub':
        return cellularSub;
      case 'passwordAddSub':
        return passwordAddSub;
      case 'passwordAddRequiredSub':
        return passwordAddRequiredSub;
      case 'passwordChangeSub':
        return passwordChangeSub;
      case 'passwordRemoveSub':
        return passwordRemoveSub;
      case 'pwRequiredAndroid':
        return pwRequiredAndroid;
      case 'restoreSub':
        return restoreSub;
      case 'stopRowSub':
        return stopRowSub;
      case 'deleteRowSub':
        return deleteRowSub;
      case 'stopKeep':
        return stopKeep;
      case 'deleteTitle':
        return deleteTitle;
      case 'deleteLineCloud':
        return deleteLineCloud;
      case 'deleteLinePhone':
        return deleteLinePhone;
      case 'deleteAck':
        return deleteAck;
      case 'moveTitle':
        return moveTitle;
      case 'moveLineFresh':
        return moveLineFresh;
      case 'moveLineDeleteOld':
        return moveLineDeleteOld;
      case 'moveConfirm':
        return moveConfirm;
      case 'rmPwTitle':
        return rmPwTitle;
      case 'rmPwBody':
        return rmPwBody;
      case 'rmPwKeep':
        return rmPwKeep;
      case 'pwWhatTitle':
        return pwWhatTitle;
      case 'pwWhatBodyIos':
        return pwWhatBodyIos;
      case 'pwWhatBodyAndroid':
        return pwWhatBodyAndroid;
      case 'pwChangeTitle':
        return pwChangeTitle;
      case 'pwChangeBody':
        return pwChangeBody;
      case 'pwRuleLength':
        return pwRuleLength;
      case 'pwRuleMatch':
        return pwRuleMatch;
      case 'pwWarnTitle':
        return pwWarnTitle;
      case 'pwWarnBody':
        return pwWarnBody;
      case 'pwSavedAck':
        return pwSavedAck;
      case 'pwSaveNew':
        return pwSaveNew;
      case 'targetBalsmCloud':
        return targetBalsmCloud;
      case 'secClouds':
        return secClouds;
      case 'cloudsHint':
        return cloudsHint;
      case 'cloudBadge':
        return cloudBadge;
      case 'cloudRowBackup':
        return cloudRowBackup;
      case 'cloudSyncsOne':
        return cloudSyncsOne;
      case 'cloudSyncsMany':
        return cloudSyncsMany;
      case 'cloudConnected':
        return cloudConnected;
      case 'cloudAppleAccount':
        return cloudAppleAccount;
      case 'cloudNotConnected':
        return cloudNotConnected;
      case 'cloudSignedOut':
        return cloudSignedOut;
      case 'cloudBalsmSoon':
        return cloudBalsmSoon;
      case 'cloudBalsmSoonSync':
        return cloudBalsmSoonSync;
      case 'pwShow':
        return pwShow;
      case 'pwHide':
        return pwHide;
      case 'comingSoon':
        return comingSoon;
      case 'cloudConnect':
        return cloudConnect;
      case 'cloudDisconnect':
        return cloudDisconnect;
      case 'cloudTurnOff':
        return cloudTurnOff;
      case 'secBackupHere':
        return secBackupHere;
      case 'secBackup':
        return secBackup;
      case 'bothClouds':
        return bothClouds;
      case 'alsoHere':
        return alsoHere;
      case 'alsoHereSub':
        return alsoHereSub;
      case 'secStopHere':
        return secStopHere;
      case 'stopHere':
        return stopHere;
      case 'stopHereSub':
        return stopHereSub;
      case 'stopHereTitle':
        return stopHereTitle;
      case 'stopHereLineDelete':
        return stopHereLineDelete;
      case 'stopHereLineMain':
        return stopHereLineMain;
      case 'stopHereLineNoMain':
        return stopHereLineNoMain;
      case 'stopHereFailed':
        return stopHereFailed;
      case 'secondOtherTitle':
        return secondOtherTitle;
      case 'secondOtherBody':
        return secondOtherBody;
      case 'secondReplace':
        return secondReplace;
      case 'secondReplaceTitle':
        return secondReplaceTitle;
      case 'secondReplaceLine':
        return secondReplaceLine;
      case 'secondReplaceWarn':
        return secondReplaceWarn;
      case 'disconnectLineSecond':
        return disconnectLineSecond;
      case 'keysOwed':
        return keysOwed;
      case 'moveHere':
        return moveHere;
      case 'moveHereSub':
        return moveHereSub;
      case 'backUpTo':
        return backUpTo;
      case 'backUpToSub':
        return backUpToSub;
      case 'balsmSoonNote':
        return balsmSoonNote;
      case 'disconnectTitle':
        return disconnectTitle;
      case 'disconnectLineBackup':
        return disconnectLineBackup;
      case 'disconnectLineNothing':
        return disconnectLineNothing;
      case 'disconnectLineSync':
        return disconnectLineSync;
      case 'stStaleBody':
        return stStaleBody;
      case 'stDriveBody':
        return stDriveBody;
      case 'signInGoogle':
        return signInGoogle;
      case 'stIcloudOutTitle':
        return stIcloudOutTitle;
      case 'stIcloudOutBody':
        return stIcloudOutBody;
      case 'stIcloudOutNeverBody':
        return stIcloudOutNeverBody;
      case 'outIcloudBody':
        return outIcloudBody;
      case 'outIcloudStill':
        return outIcloudStill;
      case 'outIcloudUnchanged':
        return outIcloudUnchanged;
      case 'outDriveTitle':
        return outDriveTitle;
      case 'outDriveBody':
        return outDriveBody;
      case 'outDriveStill':
        return outDriveStill;
      case 'outUse':
        return outUse;
      case 'outLater':
        return outLater;
      case 'takeTitle':
        return takeTitle;
      case 'takeBody':
        return takeBody;
      case 'takeNote':
        return takeNote;
      case 'takeRestoreFirst':
        return takeRestoreFirst;
      case 'takeConfirm':
        return takeConfirm;
      case 'incrLine':
        return incrLine;
      case 'secYourBackup':
        return secYourBackup;
      case 'whatsInTitle':
        return whatsInTitle;
      case 'whatsInSub':
        return whatsInSub;
      case 'whatsInYes':
        return whatsInYes;
      case 'whatsInNo':
        return whatsInNo;
      case 'whatsInProfiles':
        return whatsInProfiles;
      case 'whatsInMeds':
        return whatsInMeds;
      case 'whatsInRecords':
        return whatsInRecords;
      case 'whatsInFiles':
        return whatsInFiles;
      case 'whatsInAppPreferences':
        return whatsInAppPreferences;
      case 'whatsInPhoneSettings':
        return whatsInPhoneSettings;
      case 'whatsInMaps':
        return whatsInMaps;
      case 'whatsInDeleted':
        return whatsInDeleted;
      case 'gotIt':
        return gotIt;
      case 'turnOffBody':
        return turnOffBody;
      case 'turnOffChoice':
        return turnOffChoice;
      case 'turnOffKeep':
        return turnOffKeep;
      case 'turnOffKeepSub':
        return turnOffKeepSub;
      case 'turnOffKeepSubNoDate':
        return turnOffKeepSubNoDate;
      case 'turnOffDelete':
        return turnOffDelete;
      case 'turnOffDeleteSub':
        return turnOffDeleteSub;
      case 'turnOffNote':
        return turnOffNote;
      case 'turnOffKeepConfirm':
        return turnOffKeepConfirm;
      case 'turnOffDeleteConfirm':
        return turnOffDeleteConfirm;
      case 'deleteLineNothing':
        return deleteLineNothing;
      case 'close':
        return close;
      case 'healthOkTitle':
        return healthOkTitle;
      case 'healthOkOn':
        return healthOkOn;
      case 'healthOkNow':
        return healthOkNow;
      case 'healthCheckingTitle':
        return healthCheckingTitle;
      case 'healthCheckingBody':
        return healthCheckingBody;
      case 'healthBadTitle':
        return healthBadTitle;
      case 'healthBadBody':
        return healthBadBody;
      case 'healthNeverTitle':
        return healthNeverTitle;
      case 'healthNeverBody':
        return healthNeverBody;
      case 'healthCheckNow':
        return healthCheckNow;
      case 'healthCouldNotCheck':
        return healthCouldNotCheck;
      case 'healthNothingYet':
        return healthNothingYet;
      case 'healthNothingPaused':
        return healthNothingPaused;
      case 'healthNothingOther':
        return healthNothingOther;
      case 'historyTitle':
        return historyTitle;
      case 'historyRowSub':
        return historyRowSub;
      case 'historyNote':
        return historyNote;
      case 'historyDays':
        return historyDays;
      case 'historyWeekly':
        return historyWeekly;
      case 'historyLatest':
        return historyLatest;
      case 'historyEarlier':
        return historyEarlier;
      case 'historyFrom':
        return historyFrom;
      case 'historyBeforeRestore':
        return historyBeforeRestore;
      case 'historyFooter':
        return historyFooter;
      case 'historyEmpty':
        return historyEmpty;
      case 'historyError':
        return historyError;
      case 'historyFailed':
        return historyFailed;
      case 'historyRestoreTitle':
        return historyRestoreTitle;
      case 'historyRestoreBody':
        return historyRestoreBody;
      case 'historyRestoreNote':
        return historyRestoreNote;
      case 'historyContinue':
        return historyContinue;
      case 'freqTitle':
        return freqTitle;
      case 'freqDaily':
        return freqDaily;
      case 'freqWeekly':
        return freqWeekly;
      case 'freqMonthly':
        return freqMonthly;
      case 'freqManual':
        return freqManual;
      case 'freqNote':
        return freqNote;
      case 'recoveryKeyTitle':
        return recoveryKeyTitle;
      case 'recoveryKeySaved':
        return recoveryKeySaved;
      case 'recoveryKeyRemove':
        return recoveryKeyRemove;
      case 'recoveryKeyRemoveSub':
        return recoveryKeyRemoveSub;
      case 'recoveryKeyRemoveTitle':
        return recoveryKeyRemoveTitle;
      case 'recoveryKeyRemoveBody':
        return recoveryKeyRemoveBody;
      case 'recoveryKeyRemoveConfirm':
        return recoveryKeyRemoveConfirm;
      case 'recoveryKeyRemoveKeep':
        return recoveryKeyRemoveKeep;
      case 'recoveryKeyRemoved':
        return recoveryKeyRemoved;
      case 'rkHeadline':
        return rkHeadline;
      case 'rkBody':
        return rkBody;
      case 'rkCopy':
        return rkCopy;
      case 'rkCopied':
        return rkCopied;
      case 'rkWarn':
        return rkWarn;
      case 'rkAck':
        return rkAck;
      case 'rkDone':
        return rkDone;
      case 'rkInsteadAndroid':
        return rkInsteadAndroid;
      case 'rkInsteadIos':
        return rkInsteadIos;
      case 'rkKeychainTitle':
        return rkKeychainTitle;
      case 'rkKeychainHowTo':
        return rkKeychainHowTo;
      case 'rkScreenLockTitle':
        return rkScreenLockTitle;
      case 'rkScreenLockHowTo':
        return rkScreenLockHowTo;
      case 'rkError':
        return rkError;
      case 'keyCardTitle':
        return keyCardTitle;
      case 'keyCardIos':
        return keyCardIos;
      case 'useAnotherAccount':
        return useAnotherAccount;
      case 'passwordRequiredBodyIos':
        return passwordRequiredBodyIos;
      case 'passwordAddKeySub':
        return passwordAddKeySub;
      case 'pwRequiredIos':
        return pwRequiredIos;
      case 'rmPwCurrent':
        return rmPwCurrent;
      case 'rmPwWrong':
        return rmPwWrong;
      case 'secLock':
        return secLock;
      case 'phoneKeyTitle':
        return phoneKeyTitle;
      case 'phoneKeyOnAndroid':
        return phoneKeyOnAndroid;
      case 'phoneKeyOnIos':
        return phoneKeyOnIos;
      case 'phoneKeyOffAndroid':
        return phoneKeyOffAndroid;
      case 'phoneKeyOffIos':
        return phoneKeyOffIos;
      case 'phoneKeyOn':
        return phoneKeyOn;
      case 'phoneKeyOff':
        return phoneKeyOff;
      case 'recoveryKeyOptional':
        return recoveryKeyOptional;
      case 'keyCardTurnOn':
        return keyCardTurnOn;
      case 'keyCardPassword':
        return keyCardPassword;
      case 'keychainHowTo':
        return keychainHowTo;
      case 'protectTitle':
        return protectTitle;
      case 'protectBody':
        return protectBody;
      case 'protectNewPhone':
        return protectNewPhone;
      case 'protectStepAccount':
        return protectStepAccount;
      case 'protectStepUnlock':
        return protectStepUnlock;
      case 'protectAddPassword':
        return protectAddPassword;
      case 'protectRecoveryTitle':
        return protectRecoveryTitle;
      case 'protectRecoverySub':
        return protectRecoverySub;
      case 'protectTurnOn':
        return protectTurnOn;
      case 'noSyncTitle':
        return noSyncTitle;
      case 'noSyncBody':
        return noSyncBody;
      case 'noSyncNote':
        return noSyncNote;
      case 'noSyncUsePassword':
        return noSyncUsePassword;
      case 'moveLinePassword':
        return moveLinePassword;
      case 'stepBack':
        return stepBack;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class AccountMessages implements i69n.I69nMessageBundle {
  final Messages _parent;
  const AccountMessages(this._parent);
  String get settings => "Settings";
  String get country => "Country";
  String get language => "Language";
  String get offline => "No internet. Connect first.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'settings':
        return settings;
      case 'country':
        return country;
      case 'language':
        return language;
      case 'offline':
        return offline;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class HandleMessages implements i69n.I69nMessageBundle {
  final Messages _parent;
  const HandleMessages(this._parent);
  String get title => "Choose your handle";
  String get available => "Available";
  String get taken => "Not available. Try another.";
  String get placeholder => "e.g. layla_hassan";
  String get invalid => "Use 3 to 30 English letters, numbers or _ only.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'available':
        return available;
      case 'taken':
        return taken;
      case 'placeholder':
        return placeholder;
      case 'invalid':
        return invalid;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}
