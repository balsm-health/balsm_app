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
  String get backupTitle => "Backup & sync";
  String get backupStatus => "Status";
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
  String get backupExplainer =>
      "Your data is end-to-end encrypted on this phone before it goes to your own iCloud or Google Drive. Balsm can never read it.";
  String get backupSwitch => "Back up to the cloud";
  String get backupOffNote =>
      "Backup is off. Your data stays on this phone only.";
  String get backupUnavailable => "Cloud backup isn't available right now.";
  String backupKept(String target) => "Your backup in $target is kept";
  String get backupRestore => "Restore";
  String get targetIcloud => "iCloud";
  String get targetDrive => "Google Drive";
  String get backupTargetRow => "Backed up to";
  String get statusOff => "Off";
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
  String get cellularTitle => "Use mobile data";
  String get cellularSub => "Off: automatic backups wait for Wi-Fi.";
  String get passwordRow => "Backup password";
  String get passwordNotSet => "Not set";
  String get passwordIsSet => "Set";
  String get passwordAdd => "Add a password";
  String get passwordChange => "Change password";
  String get passwordRemove => "Remove password";
  String get passwordSaved => "Password saved";
  String get passwordRemoved => "Password removed";
  String get passwordSheetTitle => "Backup password";
  String get passwordRequiredBody =>
      "Choose a password to protect your backup. You'll need it to restore on a new phone, and Balsm can't reset it.";
  String get passwordOptionalBody =>
      "Add a password so you can restore even if you lose access to your iCloud Keychain. Balsm can't reset it.";
  String get passwordField => "Password";
  String get passwordConfirmField => "Confirm password";
  String passwordTooShort(String min) => "Use at least $min characters.";
  String get passwordMismatch => "The passwords don't match.";
  String get passwordSave => "Save password";
  String get passwordSkip => "Skip";
  String get passwordCancel => "Cancel";
  String get bannerPassword =>
      "Add a password so you can restore even if you lose access to your iCloud Keychain.";
  String get bannerAdd => "Add password";
  String get bannerDismiss => "Dismiss";
  String get deleteBackup => "Delete backup";
  String deleteBackupTitle(String target) => "Delete the backup in $target?";
  String get deleteBackupBody =>
      "Your data stays on this phone. This can't be undone.";
  String get deleteBackupConfirm => "Delete";
  String get deleteBackupDone => "Backup deleted";
  String get stopTitle => "Stop backing up?";
  String stopBody(String target) =>
      "New changes will no longer be backed up to $target. Your data stays on this phone.";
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
  String get switchDeleteBody =>
      "Your data is copied to the new place first. You can keep the old copy or delete it.";
  String erasedOld(String target) =>
      "The old backup in $target was deleted, because an account you removed still had to be erased from it.";
  String get switchFailed => "The backup wasn't moved. It stays where it was.";
  String get connectDrive => "Connect Google Drive";
  String get driveNotConnected => "Google Drive wasn't connected. Nothing was changed.";
  String get restoreFromDrive => "Restore from Google Drive";
  String get restoreTitle => "Restore from backup";
  String get finishRestore => "Finish restore";
  String get finishRestoreSub => "A restore on this phone didn't finish";
  String get consentDeclinedNote =>
      "Back up your journal to your own cloud, end-to-end encrypted, so a new phone can restore it.";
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
      case 'backupStatus':
        return backupStatus;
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
      case 'backupExplainer':
        return backupExplainer;
      case 'backupSwitch':
        return backupSwitch;
      case 'backupOffNote':
        return backupOffNote;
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
      case 'backupTargetRow':
        return backupTargetRow;
      case 'statusOff':
        return statusOff;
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
      case 'cellularSub':
        return cellularSub;
      case 'passwordRow':
        return passwordRow;
      case 'passwordNotSet':
        return passwordNotSet;
      case 'passwordIsSet':
        return passwordIsSet;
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
      case 'passwordTooShort':
        return passwordTooShort;
      case 'passwordMismatch':
        return passwordMismatch;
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
      case 'deleteBackupBody':
        return deleteBackupBody;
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
      case 'switchDeleteBody':
        return switchDeleteBody;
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
