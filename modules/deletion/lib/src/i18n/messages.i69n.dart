// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;

String get _languageCode => 'en';
String get _localeName => 'en';

String _plural(int count,
        {String? zero,
        String? one,
        String? two,
        String? few,
        String? many,
        String? other}) =>
    i69n.plural(count, _languageCode,
        zero: zero, one: one, two: two, few: few, many: many, other: other);

class Messages implements i69n.I69nMessageBundle {
  const Messages();
  String get title => "Delete account";
  String get confirm => "Confirm deletion";
  String get cancelled => "Deletion cancelled";
  String get publicTitle => "Delete your account";
  String get verifyHeading => "Verify it is you";
  String get verifyBody =>
      "We send a one-time code so nobody else can delete your account.";
  String get verifyContinue => "Continue";
  String get sendCode => "Send me a code";
  String get sendCodeAgain => "Send a new code";
  String get otpLabel => "One-time code";
  String get publicCancelTitle => "Cancel account deletion";
  String get publicCancelAction => "Cancel deletion";
  String get dataHeading => "What happens to your data";
  String get dataIntro =>
      "Deleting your account is permanent. Here is exactly what is kept, removed, and wiped.";
  String get columnRetained => "Retained";
  String get columnDeleted => "Deleted";
  String get columnWiped => "Wiped";
  String get itemDisclosureRecord => "Disclosure record";
  String get itemDeletionLog => "Deletion log";
  String get itemAccount => "Account";
  String get itemHandle => "Handle";
  String get itemSessions => "Sessions";
  String get itemCareTeamCloud => "Care team (cloud copy)";
  String get itemPhiDevice => "All PHI on device";
  String get itemCareTeam => "Care team";
  String get itemPhiServer => "All PHI on server (after grace)";
  String get requestDeletion => "Request account deletion";
  String get safeBody => "Your account is safe. Nothing was deleted.";
  String get returnHome => "Return to home";
  String get scheduledTitle => "Deletion scheduled";
  String get areYouSure => "Are you sure?";
  String get scheduledBody =>
      "You can still cancel until the grace period ends.";
  String get confirmBody =>
      "This schedules your account for permanent deletion. You can cancel any time before the grace period ends.";
  String get confirmAction => "Yes, delete my account";
  String get checkEmailTitle =>
      "Check your email to confirm deleting your account";
  String get checkEmailBody =>
      "We sent a link to your email. Your account is scheduled for deletion only after you open it and confirm. The link works once and expires in 24 hours.";
  String get deleteNowAction => "Delete now (dev)";
  String get deleteNowTitle => "Delete this account now?";
  String get deleteNowBody =>
      "Dev builds only. The account and everything on Balsm's servers is erased right away, with no grace period and no way to undo it.";
  String get deleteNowConfirm => "Delete now";
  String get deleteNowUnavailable =>
      "This server doesn't allow immediate deletion";
  String get scheduledFor => "Deletion scheduled for";
  String get graceEnded => "Grace period has ended";
  String remainingDays(int days, int hours) =>
      "${_plural(days, one: '1 day', other: '$days days')}, ${_plural(hours, one: '1 hour', other: '$hours hours')} remaining";
  String remainingTime(int hours, int minutes, int seconds) =>
      "${hours}h ${minutes}m ${seconds}s remaining";
  String get welcomeBack => "Welcome back";
  String scheduledOn(String date) =>
      "Your account is scheduled for deletion on $date.";
  String get changedMind =>
      "Changed your mind? You can cancel the deletion and keep your account.";
  String get soon => "soon";
  String get publicConfirmBody =>
      "This permanently schedules your account for deletion. You can cancel during the grace period.";
  String deletedOn(String date) =>
      "Your account will be permanently deleted on $date.";
  String get reauthTitle => "Confirm it's you";
  String get reauthBody =>
      "For your security, sign in again before deleting your account.";
  String get reauthPasswordLabel => "Password";
  String get reauthShowPassword => "Show password";
  String get reauthHidePassword => "Hide password";
  String get reauthContinue => "Continue";
  String get reauthOr => "or";
  String get reauthApple => "Continue with Apple";
  String get reauthGoogle => "Continue with Google";
  String get reauthSocialFailed => "Couldn't confirm your sign-in. Try again.";
  String get reauthFailed =>
      "That didn't match your account. Check your password, or continue with the account you signed up with.";
  String get reauthRequired => "Sign in again to confirm it's you.";
  String get tooManyAttempts =>
      "Too many attempts. Wait a few minutes and try again.";
  String checkEmailSentTo(String email) =>
      "We sent a link to $email. Your account is scheduled for deletion only after you open it and confirm. The link works once and expires in 24 hours.";
  String get resendEmail => "Resend email";
  String resendIn(String time) => "Resend in $time";
  String get resendSent =>
      "We sent a new link. The previous one no longer works.";
  String get resendLimited =>
      "You've asked for several emails. Try again later.";
  String get cancelRequest => "Cancel request";
  String get viewRequest => "View deletion request";
  String get linkConfirmTitle => "Confirm account deletion";
  String get linkConfirmBody =>
      "Confirming starts the grace period. Your account is deleted when it ends, unless you cancel before then.";
  String get linkConfirmedTitle => "Deletion confirmed";
  String get linkExpired =>
      "This link has expired or was already used. Request deletion again from the app.";
  String get linkFailed =>
      "We couldn't confirm here. You can finish in your browser.";
  String get openInBrowser => "Open in browser";
  String get genericError => "Something went wrong. Try again.";
  String get offlineError =>
      "You're offline. Check your connection and try again.";
  String get linkCancelTitle => "Keep your account?";
  String get linkCancelBody =>
      "This cancels the deletion request, and nothing will be deleted. If you didn't ask to delete your account, change your password.";
  String get keepAccount => "Keep my account";
  String get reauthEmailCode => "Email me a code";
  String reauthCodeSentTo(String email) =>
      "We sent a 6-digit code to $email. It works for 10 minutes.";
  String get reauthCodeSent =>
      "We sent a 6-digit code to your email. It works for 10 minutes.";
  String get reauthCodeLabel => "6-digit code";
  String get reauthResendCode => "Resend code";
  String reauthResendCodeIn(String time) => "Resend code in $time";
  String get reauthNoEmail =>
      "There's no email address on this account to send a code to.";
  String get reauthUnavailable =>
      "This device can't confirm your sign-in. Try on the device you use to sign in.";
  String get scheduledDateUnknown =>
      "Your account will be deleted when the grace period ends.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'confirm':
        return confirm;
      case 'cancelled':
        return cancelled;
      case 'publicTitle':
        return publicTitle;
      case 'verifyHeading':
        return verifyHeading;
      case 'verifyBody':
        return verifyBody;
      case 'verifyContinue':
        return verifyContinue;
      case 'sendCode':
        return sendCode;
      case 'sendCodeAgain':
        return sendCodeAgain;
      case 'otpLabel':
        return otpLabel;
      case 'publicCancelTitle':
        return publicCancelTitle;
      case 'publicCancelAction':
        return publicCancelAction;
      case 'dataHeading':
        return dataHeading;
      case 'dataIntro':
        return dataIntro;
      case 'columnRetained':
        return columnRetained;
      case 'columnDeleted':
        return columnDeleted;
      case 'columnWiped':
        return columnWiped;
      case 'itemDisclosureRecord':
        return itemDisclosureRecord;
      case 'itemDeletionLog':
        return itemDeletionLog;
      case 'itemAccount':
        return itemAccount;
      case 'itemHandle':
        return itemHandle;
      case 'itemSessions':
        return itemSessions;
      case 'itemCareTeamCloud':
        return itemCareTeamCloud;
      case 'itemPhiDevice':
        return itemPhiDevice;
      case 'itemCareTeam':
        return itemCareTeam;
      case 'itemPhiServer':
        return itemPhiServer;
      case 'requestDeletion':
        return requestDeletion;
      case 'safeBody':
        return safeBody;
      case 'returnHome':
        return returnHome;
      case 'scheduledTitle':
        return scheduledTitle;
      case 'areYouSure':
        return areYouSure;
      case 'scheduledBody':
        return scheduledBody;
      case 'confirmBody':
        return confirmBody;
      case 'confirmAction':
        return confirmAction;
      case 'checkEmailTitle':
        return checkEmailTitle;
      case 'checkEmailBody':
        return checkEmailBody;
      case 'deleteNowAction':
        return deleteNowAction;
      case 'deleteNowTitle':
        return deleteNowTitle;
      case 'deleteNowBody':
        return deleteNowBody;
      case 'deleteNowConfirm':
        return deleteNowConfirm;
      case 'deleteNowUnavailable':
        return deleteNowUnavailable;
      case 'scheduledFor':
        return scheduledFor;
      case 'graceEnded':
        return graceEnded;
      case 'remainingDays':
        return remainingDays;
      case 'remainingTime':
        return remainingTime;
      case 'welcomeBack':
        return welcomeBack;
      case 'scheduledOn':
        return scheduledOn;
      case 'changedMind':
        return changedMind;
      case 'soon':
        return soon;
      case 'publicConfirmBody':
        return publicConfirmBody;
      case 'deletedOn':
        return deletedOn;
      case 'reauthTitle':
        return reauthTitle;
      case 'reauthBody':
        return reauthBody;
      case 'reauthPasswordLabel':
        return reauthPasswordLabel;
      case 'reauthShowPassword':
        return reauthShowPassword;
      case 'reauthHidePassword':
        return reauthHidePassword;
      case 'reauthContinue':
        return reauthContinue;
      case 'reauthOr':
        return reauthOr;
      case 'reauthApple':
        return reauthApple;
      case 'reauthGoogle':
        return reauthGoogle;
      case 'reauthSocialFailed':
        return reauthSocialFailed;
      case 'reauthFailed':
        return reauthFailed;
      case 'reauthRequired':
        return reauthRequired;
      case 'tooManyAttempts':
        return tooManyAttempts;
      case 'checkEmailSentTo':
        return checkEmailSentTo;
      case 'resendEmail':
        return resendEmail;
      case 'resendIn':
        return resendIn;
      case 'resendSent':
        return resendSent;
      case 'resendLimited':
        return resendLimited;
      case 'cancelRequest':
        return cancelRequest;
      case 'viewRequest':
        return viewRequest;
      case 'linkConfirmTitle':
        return linkConfirmTitle;
      case 'linkConfirmBody':
        return linkConfirmBody;
      case 'linkConfirmedTitle':
        return linkConfirmedTitle;
      case 'linkExpired':
        return linkExpired;
      case 'linkFailed':
        return linkFailed;
      case 'openInBrowser':
        return openInBrowser;
      case 'genericError':
        return genericError;
      case 'offlineError':
        return offlineError;
      case 'linkCancelTitle':
        return linkCancelTitle;
      case 'linkCancelBody':
        return linkCancelBody;
      case 'keepAccount':
        return keepAccount;
      case 'reauthEmailCode':
        return reauthEmailCode;
      case 'reauthCodeSentTo':
        return reauthCodeSentTo;
      case 'reauthCodeSent':
        return reauthCodeSent;
      case 'reauthCodeLabel':
        return reauthCodeLabel;
      case 'reauthResendCode':
        return reauthResendCode;
      case 'reauthResendCodeIn':
        return reauthResendCodeIn;
      case 'reauthNoEmail':
        return reauthNoEmail;
      case 'reauthUnavailable':
        return reauthUnavailable;
      case 'scheduledDateUnknown':
        return scheduledDateUnknown;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}
