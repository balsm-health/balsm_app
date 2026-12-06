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
  String get backupTitle => "Storage & sync";
  String get backupNow => "Back up now";
  String get confirmIdentityTitle => "Confirm your identity";
  String get confirmIdentityBody =>
      "Changing your country requires confirming your identity. You will be asked to re-authenticate.";
  String get privacyDisclosureTitle => "Privacy disclosure";
  String privacyDisclosureBody(String authority) =>
      "Your data is now governed under $authority. Please review the updated privacy terms.";
  String get iUnderstand => "I understand";
  String get loadError => "Could not load account.";
  String get noAccount => "No account.";
  String get countryWarning => "Changing country requires confirming identity.";
  String get languageIntro => "Choose your preferred language.";
  String get handleFormatHint => "3-30 characters: a-z, 0-9, _ or .";
  String get handleCheckFailed => "Could not check availability";
  String get claimTitle => "Claim your handle";
  String get claimIntro =>
      "Pick a unique @handle. People can find you with it.";
  String get suggestions => "Suggestions";
  String get claimAction => "Claim handle";
  String get sectionAccount => "Account";
  String get sectionBackup => "Backup";
  String get sectionPrivacy => "Privacy";
  String get sectionEmergency => "Emergency";
  String get rowHandle => "Handle";
  String get notSet => "Not set";
  String get rowSessions => "Sessions";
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
  String statusProgress(String done, String total) =>
      "Backing up $done of $total files";
  String statusSynced(String when) => "Last backup $when";
  String statusStale(String when) =>
      "Last backup $when. It's been over a week, so back up now.";
  String get statusOffline => "Offline. Will back up when you're connected.";
  String get statusError => "The last backup didn't finish. It will try again.";
  String statusQuotaFull(String target) =>
      "Your $target storage is full. Free up space, then back up again.";
  String get statusOwnedElsewhere => "This backup is in use by another phone.";
  String get statusNeedsPassword => "Add a password to start backing up.";
  String statusLowSpace(String size) =>
      "Free up $size on this phone to back up.";
  String get statusPaused => "Backup paused.";
  String get agoNow => "just now";
  String agoMinutes(String n) => "${n}m ago";
  String agoHours(String n) => "${n}h ago";
  String agoDays(String n) => "${n}d ago";
  String get backUpSeparately => "Back up this phone separately";
  String get backupNotRun => "The backup didn't run.";
  String get cellularTitle => "Back up over mobile data";
  String get passwordAdd => "Add a password";
  String get passwordChange => "Change password";
  String get passwordRemove => "Remove password";
  String get passwordSaved => "Password saved";
  String get passwordRemoved => "Password removed";
  String get passwordSheetTitle => "Choose a backup password";
  String get passwordRequiredBody =>
      "Your backup is locked with it, and you'll need it to restore on a new phone.";
  String get passwordOptionalBody =>
      "Optional with iCloud: your backup is already protected by your own Apple devices. A password adds a second lock.";
  String get passwordField => "Password";
  String get passwordConfirmField => "Type it again";
  String get passwordSave => "Save and continue";
  String get passwordSkip => "Continue without a password";
  String get passwordCancel => "Cancel";
  String get bannerPassword =>
      "Add a password so you can restore even if you lose access to your iCloud Keychain.";
  String get bannerAdd => "Add password";
  String get bannerDismiss => "Dismiss";
  String get deleteBackup => "Delete backup";
  String deleteBackupTitle(String target) => "Delete the backup in $target?";
  String get deleteBackupConfirm => "Delete";
  String get deleteBackupDone => "Backup deleted";
  String get stopTitle => "Stop backing up?";
  String stopBody(String target) =>
      "We won't back up anything new. Your last backup stays in $target, and you can still restore from it.";
  String stopDeleteBody(String target) =>
      "Delete the copy in $target too? Your data stays on this phone.";
  String get stopConfirm => "Stop backing up";
  String get keep => "Keep";
  String get cancel => "Cancel";
  String get backingUp => "Backing up…";
  String get backupComplete => "Backup complete";
  String get backupFailed => "The backup didn't finish.";
  String get replaceTitle => "Replace your backup?";
  String replaceBody(String date) =>
      "Your backup from $date will be replaced. Restore it instead?";
  String get replaceConfirm => "Replace";
  String erasedOld(String target) =>
      "The old backup in $target was deleted, because an account you removed still had to be erased from it.";
  String get switchFailed => "The backup wasn't moved. It stays where it was.";
  String get connectDrive => "Connect Google Drive";
  String get driveNotConnected =>
      "Google Drive wasn't connected. Nothing was changed.";
  String get restoreFromDrive => "Restore from Google Drive";
  String get restoreTitle => "Restore from a backup";
  String get finishRestore => "Finish restore";
  String get finishRestoreSub => "A restore on this phone didn't finish";
  String get consentDeclinedNote =>
      "Back up your journal to your own cloud, end-to-end encrypted, so a new phone can restore it.";
  String get localeTag => "en";
  String sizeGb(String n) => "$n GB";
  String sizeMb(String n) => "$n MB";
  String todayAt(String time) => "Today, $time";
  String get secCloudBackup => "Cloud backup";
  String get secWhen => "When to back up";
  String get secPassword => "Backup password";
  String get secRestore => "Restore";
  String get secStop => "Stop or delete";
  String get stOffTitle => "Backup is off";
  String get stOffBody => "Your data is only on this phone.";
  String get turnOn => "Turn on backup";
  String stRunningPct(String pct) => "Backing up… $pct%";
  String stRunningFiles(String done, String total) =>
      "$done of $total files. You can keep using Balsm meanwhile.";
  String get stRunningBody => "You can keep using Balsm meanwhile.";
  String get stOkTitle => "Your backup is up to date";
  String stOkBody(String when, String target) =>
      "Last backup: $when to $target";
  String stOkBodySize(String when, String target, String size) =>
      "Last backup: $when to $target · $size";
  String stNeverBody(String target) =>
      "Back up now to make your first copy in $target.";
  String stStaleTitleFew(String n) => "Your last backup was $n days ago";
  String stStaleTitleMany(String n) => "Your last backup was $n days ago";
  String stStaleBody(String wifi) =>
      "Balsm couldn't back up on its own. Open the app on $wifi, or back up now.";
  String get stOfflineTitle => "Waiting for the internet";
  String get stOfflineBody =>
      "Your next backup starts when you're back online. Nothing on this phone is lost.";
  String get stErrorTitle => "The last backup didn't finish";
  String get stErrorBody =>
      "It will try again on its own. Nothing on this phone is lost.";
  String stDriveTitle(String target) => "Balsm can't reach your $target";
  String get stDriveBody =>
      "Connect it again to keep backing up. Nothing on this phone is lost.";
  String stFullTitle(String target) => "Your $target is full";
  String stFullIcloudBody(String target) =>
      "There's no room for the backup in $target. Free up some space in iPhone Settings, then try again.";
  String stFullDriveBody(String need, String free) =>
      "The backup needs $need and only $free is free.";
  String stFullBody(String target) =>
      "There's no room for the backup in $target. Free up some space, then try again.";
  String get tryAgain => "Try again";
  String get stLowTitle => "Your phone is almost full";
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
      "Backups are paused so your copy in $target isn't replaced. You can restore it to this phone.";
  String get stOtherTitle => "Another phone is using this backup";
  String stOtherBodyNamed(String device, String target) =>
      "“$device” started backing up to the same $target. This phone stopped, so one backup doesn't overwrite the other.";
  String stOtherBody(String target) =>
      "Another phone started backing up to the same $target. This phone stopped, so one backup doesn't overwrite the other.";
  String get privacyTitle => "Only you can open it";
  String get privacyKeychain =>
      "It's locked with a key that only your own Apple devices hold. Not Apple, not Google, not Balsm can read it.";
  String get privacyPassword =>
      "It's locked with your password before it leaves your phone. Not Apple, not Google, not Balsm can read it.";
  String cellularSub(String wifi) =>
      "When off, we only back up on $wifi. Mobile data may cost money.";
  String get passwordAddSub => "A second lock on top of iCloud's protection";
  String passwordAddRequiredSub(String target) =>
      "Needed to back up to $target";
  String get passwordChangeSub =>
      "The backup is locked with the new one right away";
  String get passwordRemoveSub => "Stays protected by your own Apple devices";
  String get pwRequiredAndroid => "A password is always needed on Android.";
  String get pwRequiredDrive =>
      "A password is needed when backing up to Google Drive.";
  String get restoreSub => "Asks before changing anything on this phone";
  String get stopRowSub => "Your last backup stays in your account";
  String deleteRowSub(String target) =>
      "From $target. What's on this phone stays.";
  String get stopNote =>
      "Anything you add from now on will only be on this phone.";
  String get stopKeep => "Keep backing up";
  String get deleteTitle => "Delete your backup?";
  String deleteLineCloud(String target) =>
      "We delete it from $target for good.";
  String get deleteLinePhone => "Everything on this phone stays as it is.";
  String get deleteLineStaysOn =>
      "Backup stays on, so the next backup makes a fresh copy. To stop that too, choose Stop backing up.";
  String get deleteAck => "I understand this can't be undone";
  String moveTitle(String target) => "Move to $target?";
  String moveLineFresh(String target) =>
      "We make a fresh, full backup in $target.";
  String moveLineDeleteOld(String old) =>
      "Once it's done, we delete the old one from $old. You won't have two backups at once.";
  String moveLinePassword(String target) =>
      "$target needs a backup password. We'll ask for one next.";
  String get moveConfirm => "Move backup";
  String get moveKeepOld => "Move and keep the old copy";
  String get rmPwTitle => "Remove the backup password?";
  String get rmPwBody =>
      "Your backup stays locked with a key only your own Apple devices hold, and you won't need a password to restore on an iPhone signed in to your Apple account.";
  String get rmPwKeep => "Keep it";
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
  String get cloudsHint =>
      "Tap a cloud to see its backup, space and what syncs there, or to disconnect it.";
  String get cloudBadge => "Backup";
  String get cloudRowBackup => "Backup";
  String get cloudSyncsOne => "Syncs 1 category";
  String cloudSyncsMany(String n) => "Syncs $n categories";
  String get cloudConnected => "Connected";
  String get cloudNotConnected => "Not connected";
  String get cloudBalsmSoon => "Backup coming soon";
  String get cloudBalsmSoonSync => "Backup coming soon · sync available";
  String get pwShow => "Show password";
  String get pwHide => "Hide password";
  String get comingSoon => "Coming soon";
  String get cloudConnect => "Connect";
  String get cloudDisconnect => "Disconnect";
  String get secBackupHere => "Backup here";
  String get secBackup => "Backup";
  String get moveHere => "Move your backup here";
  String moveHereSub(String target) =>
      "It's in $target now. One place at a time.";
  String backUpTo(String target) => "Back up to $target";
  String get backUpToSub => "A locked copy of everything on this phone";
  String get balsmSoonNote =>
      "Backing up to Balsm Cloud is coming soon, locked the same way.";
  String get secSyncingHere => "Syncing here";
  String get syncingRow => "Syncing";
  String get syncingNone =>
      "Nothing syncs here yet. See “What syncs, and where” in Storage & sync.";
  String disconnectTitle(String target) => "Disconnect $target?";
  String disconnectLineBackup(String target) =>
      "Backup stops. Your last backup stays in $target, and you can still restore it or delete it later.";
  String get disconnectLineSync =>
      "Anything syncing to this cloud stops syncing.";
  String get close => "Close";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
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
      case 'bannerPassword':
        return bannerPassword;
      case 'bannerAdd':
        return bannerAdd;
      case 'bannerDismiss':
        return bannerDismiss;
      case 'deleteBackup':
        return deleteBackup;
      case 'deleteBackupTitle':
        return deleteBackupTitle;
      case 'deleteBackupConfirm':
        return deleteBackupConfirm;
      case 'deleteBackupDone':
        return deleteBackupDone;
      case 'stopTitle':
        return stopTitle;
      case 'stopBody':
        return stopBody;
      case 'stopDeleteBody':
        return stopDeleteBody;
      case 'stopConfirm':
        return stopConfirm;
      case 'keep':
        return keep;
      case 'cancel':
        return cancel;
      case 'backingUp':
        return backingUp;
      case 'backupComplete':
        return backupComplete;
      case 'backupFailed':
        return backupFailed;
      case 'replaceTitle':
        return replaceTitle;
      case 'replaceBody':
        return replaceBody;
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
      case 'secPassword':
        return secPassword;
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
      case 'stStaleBody':
        return stStaleBody;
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
      case 'stDriveBody':
        return stDriveBody;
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
      case 'pwRequiredDrive':
        return pwRequiredDrive;
      case 'restoreSub':
        return restoreSub;
      case 'stopRowSub':
        return stopRowSub;
      case 'deleteRowSub':
        return deleteRowSub;
      case 'stopNote':
        return stopNote;
      case 'stopKeep':
        return stopKeep;
      case 'deleteTitle':
        return deleteTitle;
      case 'deleteLineCloud':
        return deleteLineCloud;
      case 'deleteLinePhone':
        return deleteLinePhone;
      case 'deleteLineStaysOn':
        return deleteLineStaysOn;
      case 'deleteAck':
        return deleteAck;
      case 'moveTitle':
        return moveTitle;
      case 'moveLineFresh':
        return moveLineFresh;
      case 'moveLineDeleteOld':
        return moveLineDeleteOld;
      case 'moveLinePassword':
        return moveLinePassword;
      case 'moveConfirm':
        return moveConfirm;
      case 'moveKeepOld':
        return moveKeepOld;
      case 'rmPwTitle':
        return rmPwTitle;
      case 'rmPwBody':
        return rmPwBody;
      case 'rmPwKeep':
        return rmPwKeep;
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
      case 'cloudNotConnected':
        return cloudNotConnected;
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
      case 'secBackupHere':
        return secBackupHere;
      case 'secBackup':
        return secBackup;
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
      case 'secSyncingHere':
        return secSyncingHere;
      case 'syncingRow':
        return syncingRow;
      case 'syncingNone':
        return syncingNone;
      case 'disconnectTitle':
        return disconnectTitle;
      case 'disconnectLineBackup':
        return disconnectLineBackup;
      case 'disconnectLineSync':
        return disconnectLineSync;
      case 'close':
        return close;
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
  String get offline => "You're offline. This needs a connection.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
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
  String get taken => "Already taken";
  String get invalid => "Invalid handle";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'available':
        return available;
      case 'taken':
        return taken;
      case 'invalid':
        return invalid;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}
