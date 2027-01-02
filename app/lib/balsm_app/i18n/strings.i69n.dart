// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;
import 'package:core/core.dart';

String get _languageCode => 'en';
String get _localeName => 'en';

String _plural(int count, {String? zero, String? one, String? two, String? few, String? many, String? other}) =>
    i69n.plural(count, _languageCode, zero: zero, one: one, two: two, few: few, many: many, other: other);

class Strings implements i69n.I69nMessageBundle {
  const Strings();
  AuthStrings get auth => AuthStrings(this);
  LinkStrings get link => LinkStrings(this);
  BootStrings get boot => BootStrings(this);
  CareStrings get care => CareStrings(this);
  CheckinStrings get checkin => CheckinStrings(this);
  CommonStrings get common => CommonStrings(this);
  EmergencyStrings get emergency => EmergencyStrings(this);
  HomeStrings get home => HomeStrings(this);
  MedsStrings get meds => MedsStrings(this);
  NavStrings get nav => NavStrings(this);
  OnboardingStrings get onboarding => OnboardingStrings(this);
  WalkthroughStrings get walkthrough => WalkthroughStrings(this);
  PrivacyStrings get privacy => PrivacyStrings(this);
  ProfileStrings get profile => ProfileStrings(this);
  EcosystemStrings get ecosystem => EcosystemStrings(this);
  FeedbackStrings get feedback => FeedbackStrings(this);
  RecordsStrings get records => RecordsStrings(this);
  SettingsStrings get settings => SettingsStrings(this);
  StorageStrings get storage => StorageStrings(this);
  RestoreStrings get restore => RestoreStrings(this);
  MapPacksStrings get map_packs => MapPacksStrings(this);
  OfflineStrings get offline => OfflineStrings(this);
  UpdateStrings get update => UpdateStrings(this);
  WebStrings get web => WebStrings(this);
  VaccStrings get vacc => VaccStrings(this);
  GrowthStrings get growth => GrowthStrings(this);
  PregnancyStrings get pregnancy => PregnancyStrings(this);
  FamilyStrings get family => FamilyStrings(this);
  AttributionStrings get attribution => AttributionStrings(this);
  MaintenanceStrings get maintenance => MaintenanceStrings(this);
  OwnSyncStrings get own_sync => OwnSyncStrings(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'auth':
        return auth;
      case 'link':
        return link;
      case 'boot':
        return boot;
      case 'care':
        return care;
      case 'checkin':
        return checkin;
      case 'common':
        return common;
      case 'emergency':
        return emergency;
      case 'home':
        return home;
      case 'meds':
        return meds;
      case 'nav':
        return nav;
      case 'onboarding':
        return onboarding;
      case 'walkthrough':
        return walkthrough;
      case 'privacy':
        return privacy;
      case 'profile':
        return profile;
      case 'ecosystem':
        return ecosystem;
      case 'feedback':
        return feedback;
      case 'records':
        return records;
      case 'settings':
        return settings;
      case 'storage':
        return storage;
      case 'restore':
        return restore;
      case 'map_packs':
        return map_packs;
      case 'offline':
        return offline;
      case 'update':
        return update;
      case 'web':
        return web;
      case 'vacc':
        return vacc;
      case 'growth':
        return growth;
      case 'pregnancy':
        return pregnancy;
      case 'family':
        return family;
      case 'attribution':
        return attribution;
      case 'maintenance':
        return maintenance;
      case 'own_sync':
        return own_sync;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class AuthStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const AuthStrings(this._parent);
  String get un_label => "Handle";
  String get un_ph => "e.g. layla_hassan";
  String get un_avail => "Available";
  String un_taken(Gender gender) => "Not available. Try another.";
  String get un_checking => "Checking…";
  String un_invalid(Gender gender) => "Use 3 to 30 English letters, numbers or _ only.";
  String un_required(Gender gender) => "Choose a handle to continue.";
  String get ph_terms_pre => "By continuing you agree to Balsm's";
  String get ph_terms_link => "terms";
  String get ph_terms_and => "and";
  String get ph_priv_link => "privacy policy";
  String get legal_terms_t => "Terms of use";
  String get legal_priv_t => "Privacy policy";
  String get legal_updated => "Version";
  String get otp_resend => "Resend code";
  String get link_used_or_expired => "This link was already used or has expired. Ask for a new code.";
  String get link_switch_title => "Sign in with this link?";
  String get link_switch_body => "You'll be signed out of your current account first.";
  String get link_device_only =>
      "This account is on this device only. To use your email, open Profile, then “Go online”.";
  String get otp_in => "Resend in";
  String get verify => "Verify";
  String get pw_label => "Password";
  String get pw_ph => "Enter your password";
  String get forgot_pw => "Forgot password?";
  String get pw_signin => "Sign in";
  String get pw_signing_in => "Signing in…";
  String get otp_verifying => "Verifying…";
  String get pw_invalid_creds => "Email or password isn't right. Check them and try again.";
  String get pw_min_hint => "At least 8 characters";
  String get a11y_need_email => "Enter a valid email address to continue.";
  String a11y_need_password(String n) => "The password needs at least $n characters.";
  String get mode_online => "Online";
  String get mode_device => "Device only";
  String get device_title => "Account on this device";
  String get device_help =>
      "No internet or code needed. Your data stays on this device only. You can go online later in Settings.";
  String get device_help_backup =>
      "No internet or code needed. Your data stays on this device, and in your own cloud if you choose. You can go online later in Settings.";
  String get device_pw_label => "Password to lock the app";
  String get device_warning =>
      "Your email isn't confirmed yet. You can't reset your password until you go online. If you lose this device first, you lose your data.";
  String get device_create => "Create account on device";
  String get device_create_failed => "Couldn't create the account on this device. Try again.";
  String get signup_title => "Create an account";
  String get signup_help => "Enter your email and choose a password. We'll send a 6-digit code to confirm your email.";
  String get signup_send => "Send code";
  String get signin_title => "Sign in";
  String get signin_help => "Enter your email and password.";
  String get have_account => "Have an account?";
  String get new_here => "New to Balsm?";
  String get create_account => "Create an account";
  String get otp_confirm_title => "Confirm your email";
  String get otp_sent_to => "Enter the 6-digit code we sent to";
  String get otp_your_email => "your email";
  String get otp_existing_note => "If this email already has an account, you'll be signed in to it.";
  String get signup_email_registered => "This email already has an account. Sign in instead.";
  String get fp_title => "Reset your password";
  String get fp_help => "Enter your email — we'll send a code to reset your password.";
  String get fp_send => "Send code";
  String get fp_code_label => "Reset code";
  String get fp_new_pw => "New password";
  String get fp_reset => "Reset password";
  String get fp_sent_help => "We sent a reset code to";
  String get fp_done => "Done";
  String get fp_success => "Password updated. Sign in with your new password.";
  String get social_failed => "Couldn't sign in. Please try again.";
  String get social_unavailable => "This sign-in isn't available now. Use your email instead.";
  String auth_locked_retry(String secs) => "Account temporarily locked. Try again in ${secs}s.";
  String get unlock_title => "Unlock Balsm";
  String get unlock_help => "Enter the password you set on this device.";
  String get unlock_wrong => "Wrong password.";
  String unlock_locked(String secs) => "Too many attempts. Try again in ${secs}s.";
  String get unlock_btn => "Unlock";
  String get unlock_failed => "Couldn't unlock right now. Try again.";
  String get remove_device_account => "Remove this account from this device";
  String get remove_device_confirm_title => "Remove this account and its data?";
  String get remove_device_confirm_body =>
      "This account only exists on this phone. Everything in it will be deleted and can't be recovered.";
  String get remove_device_confirm_btn => "Remove";
  String get unlock_forgot => "Forgot password? Start over";
  String get unlock_forgot_confirm_body =>
      "Without the password, the data on this phone can't be opened. Starting over deletes it permanently.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'un_label':
        return un_label;
      case 'un_ph':
        return un_ph;
      case 'un_avail':
        return un_avail;
      case 'un_taken':
        return un_taken;
      case 'un_checking':
        return un_checking;
      case 'un_invalid':
        return un_invalid;
      case 'un_required':
        return un_required;
      case 'ph_terms_pre':
        return ph_terms_pre;
      case 'ph_terms_link':
        return ph_terms_link;
      case 'ph_terms_and':
        return ph_terms_and;
      case 'ph_priv_link':
        return ph_priv_link;
      case 'legal_terms_t':
        return legal_terms_t;
      case 'legal_priv_t':
        return legal_priv_t;
      case 'legal_updated':
        return legal_updated;
      case 'otp_resend':
        return otp_resend;
      case 'link_used_or_expired':
        return link_used_or_expired;
      case 'link_switch_title':
        return link_switch_title;
      case 'link_switch_body':
        return link_switch_body;
      case 'link_device_only':
        return link_device_only;
      case 'otp_in':
        return otp_in;
      case 'verify':
        return verify;
      case 'pw_label':
        return pw_label;
      case 'pw_ph':
        return pw_ph;
      case 'forgot_pw':
        return forgot_pw;
      case 'pw_signin':
        return pw_signin;
      case 'pw_signing_in':
        return pw_signing_in;
      case 'otp_verifying':
        return otp_verifying;
      case 'pw_invalid_creds':
        return pw_invalid_creds;
      case 'pw_min_hint':
        return pw_min_hint;
      case 'a11y_need_email':
        return a11y_need_email;
      case 'a11y_need_password':
        return a11y_need_password;
      case 'mode_online':
        return mode_online;
      case 'mode_device':
        return mode_device;
      case 'device_title':
        return device_title;
      case 'device_help':
        return device_help;
      case 'device_help_backup':
        return device_help_backup;
      case 'device_pw_label':
        return device_pw_label;
      case 'device_warning':
        return device_warning;
      case 'device_create':
        return device_create;
      case 'device_create_failed':
        return device_create_failed;
      case 'signup_title':
        return signup_title;
      case 'signup_help':
        return signup_help;
      case 'signup_send':
        return signup_send;
      case 'signin_title':
        return signin_title;
      case 'signin_help':
        return signin_help;
      case 'have_account':
        return have_account;
      case 'new_here':
        return new_here;
      case 'create_account':
        return create_account;
      case 'otp_confirm_title':
        return otp_confirm_title;
      case 'otp_sent_to':
        return otp_sent_to;
      case 'otp_your_email':
        return otp_your_email;
      case 'otp_existing_note':
        return otp_existing_note;
      case 'signup_email_registered':
        return signup_email_registered;
      case 'fp_title':
        return fp_title;
      case 'fp_help':
        return fp_help;
      case 'fp_send':
        return fp_send;
      case 'fp_code_label':
        return fp_code_label;
      case 'fp_new_pw':
        return fp_new_pw;
      case 'fp_reset':
        return fp_reset;
      case 'fp_sent_help':
        return fp_sent_help;
      case 'fp_done':
        return fp_done;
      case 'fp_success':
        return fp_success;
      case 'social_failed':
        return social_failed;
      case 'social_unavailable':
        return social_unavailable;
      case 'auth_locked_retry':
        return auth_locked_retry;
      case 'unlock_title':
        return unlock_title;
      case 'unlock_help':
        return unlock_help;
      case 'unlock_wrong':
        return unlock_wrong;
      case 'unlock_locked':
        return unlock_locked;
      case 'unlock_btn':
        return unlock_btn;
      case 'unlock_failed':
        return unlock_failed;
      case 'remove_device_account':
        return remove_device_account;
      case 'remove_device_confirm_title':
        return remove_device_confirm_title;
      case 'remove_device_confirm_body':
        return remove_device_confirm_body;
      case 'remove_device_confirm_btn':
        return remove_device_confirm_btn;
      case 'unlock_forgot':
        return unlock_forgot;
      case 'unlock_forgot_confirm_body':
        return unlock_forgot_confirm_body;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class LinkStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const LinkStrings(this._parent);
  String get found_title => "You already have a Balsm account";
  String found_body(String p) =>
      "This email is already used by a Balsm account. Link $p to it to reach your journal, or create a separate account.";
  String since(String monthYear) => "Balsm account since $monthYear";
  String signs_in_with(String methods) => "Signs in today with: $methods";
  String get m_email_password => "email and password";
  String get m_email => "email";
  String get m_sep => ", ";
  String a11y_account(String email) => "Account $email";
  String get choice_group => "What would you like to do?";
  String get choice_link_title => "Link to this account";
  String choice_link_desc(String p) => "Sign in with $p from now on. Your journal stays just as it is.";
  String get recommended => "Recommended";
  String get choice_sep_title => "Create a separate account";
  String choice_sep_desc(String p) =>
      "A new, empty account that signs in with $p only. Your current account isn't changed.";
  String get note_sep => "Nothing changes until you confirm on the next step.";
  String get sending => "Sending the code…";
  String get use_other_google => "Use another Google account";
  String get verify_title => "Check your email";
  String verify_body(String email) => "Enter the 6-digit code we sent to $email. It expires in 10 minutes.";
  String verify_body_hidden(String email) =>
      "If $email has a Balsm account, we sent it a 6-digit code. It expires in 10 minutes.";
  String get a11y_check_email => "Check your email for the 6-digit code.";
  String verify_btn(String p) => "Verify and link $p";
  String get checking => "Checking…";
  String get a11y_need_code => "Enter all 6 digits of the code.";
  String wrong_code(int n) => "That code isn't right. ${_plural(n, one: '1 try left.', other: '$n tries left.')}";
  String get wrong_code_last => "That code isn't right. 1 try left before linking pauses for a while.";
  String get wrong_code_plain => "That code isn't right. Check it and try again.";
  String resend_in(String time) => "Didn't get it? Check spam. Resend in $time";
  String get resend => "Resend code";
  String get resent => "We sent a new code.";
  String get network_inline => "Couldn't connect. Check your internet and try again.";
  String linked_title(String p) => "$p is linked";
  String linked_body(String p) => "You can now sign in to Balsm with $p too. Your journal is just as you left it.";
  String get a11y_done => "Done";
  String get row_email_password => "Email and password";
  String get row_email => "Email";
  String found_body_other(String email) =>
      "This email already has a Balsm account. It signs in with another Google account ($email). Use this Google account instead, or create a separate account.";
  String get found_body_other_plain =>
      "This email already has a Balsm account. It signs in with another Google account. Use this Google account instead, or create a separate account.";
  String m_google_as(String email) => "Google: $email";
  String get choice_replace_title => "Use this Google account instead";
  String choice_replace_desc(String email) => "It replaces $email for signing in. Your journal stays just as it is.";
  String get choice_replace_desc_plain =>
      "It replaces the other Google account for signing in. Your journal stays just as it is.";
  String get why_unverified =>
      "This isn't a Gmail or Google Workspace address. So Google can't confirm who owns it. We send it a code before linking. Nothing changes until you confirm.";
  String get why_apple =>
      "To protect your health records, we send a code to this email before adding a new way to sign in. Nothing changes until you confirm.";
  String get why_other =>
      "Because this changes how you sign in, we send a code to your Balsm email first. Nothing changes until you confirm.";
  String get replaced_title => "Your Google sign-in changed";
  String get row_old_google => "Google · no longer signs you in";
  String get removed_badge => "Removed";
  String a11y_method_removed(String method) => "$method, removed";
  String get resent_maybe => "If the email has an account, we sent a new code.";
  String get use_other_email => "Use a different email";
  String get new_create => "I'm new: create an account";
  String get dialog_title => "Signed in to your existing Balsm account";
  String dialog_linked(String p) => "$p is now linked.";
  String dialog_body(String p, String email) =>
      "You can sign in with $p or with your email. We emailed $email about this.";
  String dialog_body_plain(String p) => "You can sign in with $p or with your email. We emailed you about this.";
  String get ways_heading => "Ways to sign in";
  String get new_badge => "New";
  String a11y_method_new(String method) => "$method, new";
  String get linked_note =>
      "We emailed you to say this happened. If it wasn't you, unlink it from Profile › Account details › Connected accounts.";
  String get continue_to => "Continue to Balsm";
  String get sep_title => "Create a separate account?";
  String get sep_intro => "Before we start, here's what that means:";
  String get sep_empty => "It starts empty: no profiles, records, medicines or files.";
  String sep_signin(String p) => "It signs in with $p only. Your current account stays the same.";
  String get sep_apart => "Accounts stay apart. Nothing moves between them.";
  String sep_mail(String email) => "Emails for both accounts go to $email.";
  String get sep_ack => "I understand the new account starts empty";
  String get sep_blocked => "First confirm that you understand the new account starts empty.";
  String get sep_create => "Create empty account";
  String get creating => "Creating the account…";
  String get sep_link_instead => "Link to my current account";
  String p_inuse_title(String p) => "That $p account is in use";
  String get p_inuse_body => "It already signs in to another Balsm account, so it can't be linked here too.";
  String get p_locked_title => "Linking is paused for now";
  String get p_locked_body =>
      "Too many wrong codes. We paused linking for 15 minutes to keep your account safe. Meanwhile, you can sign in with email and password.";
  String p_locked_timer(String time) => "Try linking again in $time";
  String get signin_email_pw => "Sign in with email and password";
  String get p_expired_title => "Linking stopped";
  String p_expired_body(String p) =>
      "For your safety, linking stops after 10 minutes. Sign in with $p again to start over.";
  String p_expired_a(String p) => "Sign in with $p again";
  String get p_network_title => "Couldn't connect";
  String get p_network_body => "Check your internet and try again. We haven't sent a code yet.";
  String get try_again => "Try again";
  String get nothing_changed => "Nothing was linked and nothing in your account changed.";
  String get ask_title => "Have you used Balsm before?";
  String get ask_body =>
      "You chose Hide My Email, so Apple gave us a private address. That means we can't tell if you already have a Balsm account.";
  String get ask_group => "Do you have an account?";
  String get ask_new_title => "I'm new to Balsm";
  String get ask_new_desc => "We create a new account that signs in with Apple.";
  String get ask_have_title => "I already have a Balsm account";
  String get ask_have_desc => "Link Apple to it to reach your journal. Your email stays hidden.";
  String get ask_blocked => "Choose an answer to continue.";
  String get email_title => "Which email does your Balsm account use?";
  String get email_body =>
      "If it has a Balsm account, we send it a code to check it's you. Your private Apple address stays hidden from everyone else.";
  String get email_label => "Email address";
  String get email_invalid => "That doesn't look like an email address. Check it and try again.";
  String get send_code => "Send code";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'found_title':
        return found_title;
      case 'found_body':
        return found_body;
      case 'since':
        return since;
      case 'signs_in_with':
        return signs_in_with;
      case 'm_email_password':
        return m_email_password;
      case 'm_email':
        return m_email;
      case 'm_sep':
        return m_sep;
      case 'a11y_account':
        return a11y_account;
      case 'choice_group':
        return choice_group;
      case 'choice_link_title':
        return choice_link_title;
      case 'choice_link_desc':
        return choice_link_desc;
      case 'recommended':
        return recommended;
      case 'choice_sep_title':
        return choice_sep_title;
      case 'choice_sep_desc':
        return choice_sep_desc;
      case 'note_sep':
        return note_sep;
      case 'sending':
        return sending;
      case 'use_other_google':
        return use_other_google;
      case 'verify_title':
        return verify_title;
      case 'verify_body':
        return verify_body;
      case 'verify_body_hidden':
        return verify_body_hidden;
      case 'a11y_check_email':
        return a11y_check_email;
      case 'verify_btn':
        return verify_btn;
      case 'checking':
        return checking;
      case 'a11y_need_code':
        return a11y_need_code;
      case 'wrong_code':
        return wrong_code;
      case 'wrong_code_last':
        return wrong_code_last;
      case 'wrong_code_plain':
        return wrong_code_plain;
      case 'resend_in':
        return resend_in;
      case 'resend':
        return resend;
      case 'resent':
        return resent;
      case 'network_inline':
        return network_inline;
      case 'linked_title':
        return linked_title;
      case 'linked_body':
        return linked_body;
      case 'a11y_done':
        return a11y_done;
      case 'row_email_password':
        return row_email_password;
      case 'row_email':
        return row_email;
      case 'found_body_other':
        return found_body_other;
      case 'found_body_other_plain':
        return found_body_other_plain;
      case 'm_google_as':
        return m_google_as;
      case 'choice_replace_title':
        return choice_replace_title;
      case 'choice_replace_desc':
        return choice_replace_desc;
      case 'choice_replace_desc_plain':
        return choice_replace_desc_plain;
      case 'why_unverified':
        return why_unverified;
      case 'why_apple':
        return why_apple;
      case 'why_other':
        return why_other;
      case 'replaced_title':
        return replaced_title;
      case 'row_old_google':
        return row_old_google;
      case 'removed_badge':
        return removed_badge;
      case 'a11y_method_removed':
        return a11y_method_removed;
      case 'resent_maybe':
        return resent_maybe;
      case 'use_other_email':
        return use_other_email;
      case 'new_create':
        return new_create;
      case 'dialog_title':
        return dialog_title;
      case 'dialog_linked':
        return dialog_linked;
      case 'dialog_body':
        return dialog_body;
      case 'dialog_body_plain':
        return dialog_body_plain;
      case 'ways_heading':
        return ways_heading;
      case 'new_badge':
        return new_badge;
      case 'a11y_method_new':
        return a11y_method_new;
      case 'linked_note':
        return linked_note;
      case 'continue_to':
        return continue_to;
      case 'sep_title':
        return sep_title;
      case 'sep_intro':
        return sep_intro;
      case 'sep_empty':
        return sep_empty;
      case 'sep_signin':
        return sep_signin;
      case 'sep_apart':
        return sep_apart;
      case 'sep_mail':
        return sep_mail;
      case 'sep_ack':
        return sep_ack;
      case 'sep_blocked':
        return sep_blocked;
      case 'sep_create':
        return sep_create;
      case 'creating':
        return creating;
      case 'sep_link_instead':
        return sep_link_instead;
      case 'p_inuse_title':
        return p_inuse_title;
      case 'p_inuse_body':
        return p_inuse_body;
      case 'p_locked_title':
        return p_locked_title;
      case 'p_locked_body':
        return p_locked_body;
      case 'p_locked_timer':
        return p_locked_timer;
      case 'signin_email_pw':
        return signin_email_pw;
      case 'p_expired_title':
        return p_expired_title;
      case 'p_expired_body':
        return p_expired_body;
      case 'p_expired_a':
        return p_expired_a;
      case 'p_network_title':
        return p_network_title;
      case 'p_network_body':
        return p_network_body;
      case 'try_again':
        return try_again;
      case 'nothing_changed':
        return nothing_changed;
      case 'ask_title':
        return ask_title;
      case 'ask_body':
        return ask_body;
      case 'ask_group':
        return ask_group;
      case 'ask_new_title':
        return ask_new_title;
      case 'ask_new_desc':
        return ask_new_desc;
      case 'ask_have_title':
        return ask_have_title;
      case 'ask_have_desc':
        return ask_have_desc;
      case 'ask_blocked':
        return ask_blocked;
      case 'email_title':
        return email_title;
      case 'email_body':
        return email_body;
      case 'email_label':
        return email_label;
      case 'email_invalid':
        return email_invalid;
      case 'send_code':
        return send_code;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class BootStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const BootStrings(this._parent);
  String get boot_preparing => "Preparing your health record";
  String get lost_t => "Your earlier data can't be opened";
  String lost_b(String app) =>
      "This version of $app can't open the data saved on this phone. Nothing was deleted. Your account is fine. You can sign in again and start a new health record.";
  String get lost_start => "Start fresh";
  String get lost_confirm_t => "Start fresh?";
  String lost_confirm_b(String app) =>
      "$app will open empty on this phone. Your old data is not deleted, but it can't be opened.";
  String get lost_confirm_yes => "Yes, start fresh";
  String get lost_cancel => "Cancel";
  String get lost_unavailable => "Your health record on this phone can't be opened. Close the app and open it again.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'boot_preparing':
        return boot_preparing;
      case 'lost_t':
        return lost_t;
      case 'lost_b':
        return lost_b;
      case 'lost_start':
        return lost_start;
      case 'lost_confirm_t':
        return lost_confirm_t;
      case 'lost_confirm_b':
        return lost_confirm_b;
      case 'lost_confirm_yes':
        return lost_confirm_yes;
      case 'lost_cancel':
        return lost_cancel;
      case 'lost_unavailable':
        return lost_unavailable;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class CareStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const CareStrings(this._parent);
  String get loc_off => "Location is turned off on this phone.";
  String get loc_denied => "Balsm needs permission to use your location.";
  String loc_unavailable(Gender gender) => "Couldn’t find your location. Try again outdoors.";
  String get loc_settings => "Settings";
  String get to_home => "Back to home";
  String get care_intro => "The people and places caring for you — doctors, nurses, pharmacies, caregivers and more.";
  String get care_find => "Find care nearby";
  String get map_nearby => "Nearby care";
  String get map_search_ph => "Search clinics, pharmacies…";
  String get map_all => "All";
  String get map_type_a11y => "Place type";
  String get map_download_a11y => "Download offline map";
  String get map_credits_a11y => "Map credits";
  String get map_distance => "away";
  String map_a11y_place(String name, String type) => "$name, $type";
  String map_a11y_place_far(String name, String type, String distance) => "$name, $type, $distance away";
  String get map_call => "Call";
  String get map_directions => "Directions";
  String get map_list => "List";
  String get map_map => "Map";
  String get map_no_results => "No places found";
  String get map_no_res_h => "Try a different search or filter.";
  String get map_search_area => "Search this area";
  String get map_zoomed_out => "Zoom in to see places";
  String get map_zoomed_out_h => "We search the area you see on the map.";
  String map_n_types(String n) => "$n types";
  String get map_clear => "Clear search";
  String get care_empty => "No care team yet";
  String care_add_help(Gender gender) =>
      "Add the doctors, pharmacies and caregivers you deal with. Everything you add stays on this device.";
  String care_add_help_backup(Gender gender) =>
      "Add the doctors, pharmacies and caregivers you deal with. Everything you add stays on this device, and in your own cloud if you turn on backup.";
  String get care_search_ph => "Search name, specialty or clinic";
  String get care_all => "All";
  String get care_no_match => "No matches";
  String care_no_match_h(Gender gender) => "Try another name, or add them yourself.";
  String get care_import => "From contacts";
  String get care_import_title => "Review contacts";
  String care_import_note(Gender gender) =>
      "Check each contact's type, then add them. We save care-team records to your Balsm account, so you keep them if you lose this phone.";
  String care_import_note_backup(Gender gender) =>
      "Check each contact's type, then add them. They stay on your device, and in your own cloud if you turn on backup.";
  String get care_import_pick => "Choose from contacts";
  String get care_import_more => "Choose more contacts";
  String get care_import_empty => "No contacts chosen yet.";
  String care_import_empty_h(Gender gender) =>
      "Open your phone's contacts to pick the people and places caring for you.";
  String get care_import_search => "Search contacts";
  String care_import_count(String n) => "Contacts · $n";
  String get care_import_select_all => "Select all";
  String get care_import_clear => "Clear";
  String get care_import_no_match => "No matching contacts.";
  String get care_import_on_team => "On your team";
  String care_import_fab(Gender gender) => "Add from contacts";
  String care_import_banner(String n, Gender gender) =>
      "$n added to your care team. Tap edit to add specialty and address.";
  String care_import_manual(Gender gender) => "Not in your contacts? Add manually";
  String care_import_none(Gender gender) => "Select contacts";
  String get care_import_unavailable => "Your contacts are not available here. Type the details yourself.";
  String care_import_cta(String n) => "Add $n to care team";
  String care_add(Gender gender) => "Add to care team";
  String get care_call => "Call";
  String get care_remove => "Remove";
  String get care_t_doctor => "Doctor";
  String get care_t_nurse => "Nurse";
  String get care_t_carer => "Caregiver";
  String get care_t_pharmacy => "Pharmacy";
  String get care_t_lab => "Lab";
  String get care_t_physio => "Physiotherapist";
  String get care_t_clinic => "Clinic";
  String get care_t_other => "Other";
  String get care_add_title => "Add a provider";
  String get care_add_note => "Only the name is needed. What you add stays on your device.";
  String get care_add_note_backup =>
      "Only the name is needed. What you add stays on your device, and in your own cloud if you turn on backup.";
  String get care_f_type => "Type";
  String get care_f_name => "Name";
  String get care_ph_name_person => "Dr. Sara Kamal";
  String get care_ph_name_place => "El Ezaby Pharmacy";
  String get care_f_specialty => "Specialty";
  String get care_f_services => "Services";
  String get care_ph_specialty => "Internal medicine";
  String get care_ph_services => "Delivery, blood pressure checks";
  String get care_s_contact => "Contact";
  String get care_f_phone => "Phone";
  String get care_f_phone2 => "Second number (optional)";
  String get care_ph_phone2 => "Clinic landline";
  String get care_f_email => "Email";
  String get care_s_clinic => "Clinic";
  String get care_s_location => "Location";
  String get care_f_clinic => "Clinic or hospital";
  String get care_f_branch => "Branch or group";
  String get care_ph_clinic => "Balsm Medical Centre";
  String get care_f_address => "Address";
  String get care_ph_address => "12 Street 9, Maadi, Cairo";
  String get care_f_notes => "Notes";
  String get care_ph_notes => "Opening hours, who sent you…";
  String get care_save => "Save";
  String get care_saved => "Added to your care team";
  String get care_removed => "Removed from your care team";
  String care_save_failed(Gender gender) => "Couldn't save. Try again.";
  String get care_edit_title => "Edit details";
  String get care_save_changes => "Save changes";
  String get care_edit => "Edit";
  String get care_f_map => "Map link (optional)";
  String get care_ph_map => "https://maps.app.goo.gl/…";
  String get care_map_help => "In your maps app: Share → Copy link.";
  String get care_map_bad => "That doesn’t look like a link. Copy it from Google Maps or Apple Maps.";
  String get care_paste => "Paste";
  String get care_directions => "Directions";
  String get care_delete => "Remove from care team";
  String care_delete_q(String name) => "Remove $name from your care team?";
  String get care_delete_h => "This deletes their details and files from your device.";
  String get care_keep => "Keep";
  String get care_attach_file => "Attach file";
  String get care_manage_files => "Manage files";
  String get care_files_done => "Done";
  String get care_files_head => "Business card & files";
  String get care_attach => "Attach";
  String get care_attach_empty => "Attach a business card or photo";
  String get care_attach_empty_h => "Photos, video or PDF";
  String care_link_opens(Gender gender) => "Open link at";
  String get care_link_remove => "Remove link to";
  String get care_attach_add => "Add";
  String map_found_count(int n) => "${_plural(n, one: '1 place nearby', other: '$n places nearby')}";
  String get type_hospital => "Hospitals";
  String get type_clinic => "Clinics";
  String get type_dentist => "Dentists";
  String get type_pharmacy => "Pharmacies";
  String get type_lab => "Labs";
  String get type_scan => "Scan centers";
  String get type_store => "Med. supplies";
  String get type_store_a11y => "Medical supply stores";
  String map_a11y_cluster(int n) => "${_plural(n, one: '1 place here', other: '$n places here')}";
  String get map_a11y_zoom => "zoom in";
  String map_a11y_pin(String type) => "Map pin: $type";
  String get map_a11y_canvas => "Map of nearby care. The list shows the same places by name.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'loc_off':
        return loc_off;
      case 'loc_denied':
        return loc_denied;
      case 'loc_unavailable':
        return loc_unavailable;
      case 'loc_settings':
        return loc_settings;
      case 'to_home':
        return to_home;
      case 'care_intro':
        return care_intro;
      case 'care_find':
        return care_find;
      case 'map_nearby':
        return map_nearby;
      case 'map_search_ph':
        return map_search_ph;
      case 'map_all':
        return map_all;
      case 'map_type_a11y':
        return map_type_a11y;
      case 'map_download_a11y':
        return map_download_a11y;
      case 'map_credits_a11y':
        return map_credits_a11y;
      case 'map_distance':
        return map_distance;
      case 'map_a11y_place':
        return map_a11y_place;
      case 'map_a11y_place_far':
        return map_a11y_place_far;
      case 'map_call':
        return map_call;
      case 'map_directions':
        return map_directions;
      case 'map_list':
        return map_list;
      case 'map_map':
        return map_map;
      case 'map_no_results':
        return map_no_results;
      case 'map_no_res_h':
        return map_no_res_h;
      case 'map_search_area':
        return map_search_area;
      case 'map_zoomed_out':
        return map_zoomed_out;
      case 'map_zoomed_out_h':
        return map_zoomed_out_h;
      case 'map_n_types':
        return map_n_types;
      case 'map_clear':
        return map_clear;
      case 'care_empty':
        return care_empty;
      case 'care_add_help':
        return care_add_help;
      case 'care_add_help_backup':
        return care_add_help_backup;
      case 'care_search_ph':
        return care_search_ph;
      case 'care_all':
        return care_all;
      case 'care_no_match':
        return care_no_match;
      case 'care_no_match_h':
        return care_no_match_h;
      case 'care_import':
        return care_import;
      case 'care_import_title':
        return care_import_title;
      case 'care_import_note':
        return care_import_note;
      case 'care_import_note_backup':
        return care_import_note_backup;
      case 'care_import_pick':
        return care_import_pick;
      case 'care_import_more':
        return care_import_more;
      case 'care_import_empty':
        return care_import_empty;
      case 'care_import_empty_h':
        return care_import_empty_h;
      case 'care_import_search':
        return care_import_search;
      case 'care_import_count':
        return care_import_count;
      case 'care_import_select_all':
        return care_import_select_all;
      case 'care_import_clear':
        return care_import_clear;
      case 'care_import_no_match':
        return care_import_no_match;
      case 'care_import_on_team':
        return care_import_on_team;
      case 'care_import_fab':
        return care_import_fab;
      case 'care_import_banner':
        return care_import_banner;
      case 'care_import_manual':
        return care_import_manual;
      case 'care_import_none':
        return care_import_none;
      case 'care_import_unavailable':
        return care_import_unavailable;
      case 'care_import_cta':
        return care_import_cta;
      case 'care_add':
        return care_add;
      case 'care_call':
        return care_call;
      case 'care_remove':
        return care_remove;
      case 'care_t_doctor':
        return care_t_doctor;
      case 'care_t_nurse':
        return care_t_nurse;
      case 'care_t_carer':
        return care_t_carer;
      case 'care_t_pharmacy':
        return care_t_pharmacy;
      case 'care_t_lab':
        return care_t_lab;
      case 'care_t_physio':
        return care_t_physio;
      case 'care_t_clinic':
        return care_t_clinic;
      case 'care_t_other':
        return care_t_other;
      case 'care_add_title':
        return care_add_title;
      case 'care_add_note':
        return care_add_note;
      case 'care_add_note_backup':
        return care_add_note_backup;
      case 'care_f_type':
        return care_f_type;
      case 'care_f_name':
        return care_f_name;
      case 'care_ph_name_person':
        return care_ph_name_person;
      case 'care_ph_name_place':
        return care_ph_name_place;
      case 'care_f_specialty':
        return care_f_specialty;
      case 'care_f_services':
        return care_f_services;
      case 'care_ph_specialty':
        return care_ph_specialty;
      case 'care_ph_services':
        return care_ph_services;
      case 'care_s_contact':
        return care_s_contact;
      case 'care_f_phone':
        return care_f_phone;
      case 'care_f_phone2':
        return care_f_phone2;
      case 'care_ph_phone2':
        return care_ph_phone2;
      case 'care_f_email':
        return care_f_email;
      case 'care_s_clinic':
        return care_s_clinic;
      case 'care_s_location':
        return care_s_location;
      case 'care_f_clinic':
        return care_f_clinic;
      case 'care_f_branch':
        return care_f_branch;
      case 'care_ph_clinic':
        return care_ph_clinic;
      case 'care_f_address':
        return care_f_address;
      case 'care_ph_address':
        return care_ph_address;
      case 'care_f_notes':
        return care_f_notes;
      case 'care_ph_notes':
        return care_ph_notes;
      case 'care_save':
        return care_save;
      case 'care_saved':
        return care_saved;
      case 'care_removed':
        return care_removed;
      case 'care_save_failed':
        return care_save_failed;
      case 'care_edit_title':
        return care_edit_title;
      case 'care_save_changes':
        return care_save_changes;
      case 'care_edit':
        return care_edit;
      case 'care_f_map':
        return care_f_map;
      case 'care_ph_map':
        return care_ph_map;
      case 'care_map_help':
        return care_map_help;
      case 'care_map_bad':
        return care_map_bad;
      case 'care_paste':
        return care_paste;
      case 'care_directions':
        return care_directions;
      case 'care_delete':
        return care_delete;
      case 'care_delete_q':
        return care_delete_q;
      case 'care_delete_h':
        return care_delete_h;
      case 'care_keep':
        return care_keep;
      case 'care_attach_file':
        return care_attach_file;
      case 'care_manage_files':
        return care_manage_files;
      case 'care_files_done':
        return care_files_done;
      case 'care_files_head':
        return care_files_head;
      case 'care_attach':
        return care_attach;
      case 'care_attach_empty':
        return care_attach_empty;
      case 'care_attach_empty_h':
        return care_attach_empty_h;
      case 'care_link_opens':
        return care_link_opens;
      case 'care_link_remove':
        return care_link_remove;
      case 'care_attach_add':
        return care_attach_add;
      case 'map_found_count':
        return map_found_count;
      case 'type_hospital':
        return type_hospital;
      case 'type_clinic':
        return type_clinic;
      case 'type_dentist':
        return type_dentist;
      case 'type_pharmacy':
        return type_pharmacy;
      case 'type_lab':
        return type_lab;
      case 'type_scan':
        return type_scan;
      case 'type_store':
        return type_store;
      case 'type_store_a11y':
        return type_store_a11y;
      case 'map_a11y_cluster':
        return map_a11y_cluster;
      case 'map_a11y_zoom':
        return map_a11y_zoom;
      case 'map_a11y_pin':
        return map_a11y_pin;
      case 'map_a11y_canvas':
        return map_a11y_canvas;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class CheckinStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const CheckinStrings(this._parent);
  String get latest => "Latest readings";
  String get unit_bp => "mmHg";
  String get unit_glu => "mg/dL";
  String get unit_kg => "kg";
  String get bp_normal => "In range";
  String get bp_high => "A little high";
  String q_mood_h(Gender gender) => "Pick the face that fits best.";
  String mood_1(Gender gender) => "Awful";
  String mood_2(Gender gender) => "Low";
  String mood_3(Gender gender) => "Okay";
  String mood_4(Gender gender) => "Good";
  String mood_5(Gender gender) => "Great";
  String get q_bp_t => "What's your blood pressure?";
  String q_bp_h(Gender gender) => "Tap a number, then use the keypad.";
  String get sys => "Systolic";
  String get dia => "Diastolic";
  String get q_glu_t => "And your blood sugar?";
  String q_glu_h(Gender gender) => "Enter the reading from your glucometer.";
  String get glu_fast => "Fasting";
  String get glu_meal => "After a meal";
  String get glu_random => "Random";
  String q_med_t(Gender gender) => "Did you take your medicines?";
  String q_med_h(Gender gender) => "Tap each one you've taken today.";
  String get q_sym_t => "Any pain or symptoms?";
  String get pain_0 => "No pain";
  String get pain_mild => "Mild";
  String get pain_mod => "Moderate";
  String get pain_sev => "Severe";
  String get pain_worst => "Worst";
  String get note_lbl => "Anything else? (optional)";
  String note_ph(Gender gender) => "Add a note for your doctor…";
  String get s_none => "Nothing";
  String get view_trends => "View trends";
  String get trends => "Trends";
  String get range_w => "Week";
  String get range_m => "Month";
  String get range_3m => "3 months";
  String get trend_all_metrics => "All";
  String trend_n_metrics(String n) => "$n chosen";
  String get avg => "avg";
  String get no_checkins => "No check-ins yet";
  String get no_readings => "No readings in this range";
  String get symptoms => "Symptoms";
  String symptoms_n(String n) => "Symptoms: $n";
  String get ql_title => "Let's check in";
  String get ql_search => "Search";
  String ql_logging_for(Gender gender) => "Logging for ";
  String ql_self_hint(Gender gender) => "To log for yourself, switch to your profile at the top of Home.";
  String get ql_no_results => "No matches";
  String get ql_vitals => "Vitals";
  String get ql_wellbeing => "Wellbeing";
  String ql_add_document(Gender gender) => "Add a document";
  String get full_checkin => "Full check-in";
  String get ql_full_sub => "Mood · BP · sugar · meds";
  String get a11y_ql_full_sub => "Mood, blood pressure, sugar and medicines";
  String quick_log_or(Gender gender) => "or log just one";
  String get ql_save => "Save";
  String get ql_saved => "Saved";
  String ql_save_hint(Gender gender) => "Fill in the missing details to save.";
  String continue_blocked(Gender gender) => "Complete this step to continue.";
  String err_sys(int min, int max, Gender gender) => "Systolic (top number): enter $min to $max.";
  String err_dia(int min, int max, Gender gender) => "Diastolic (bottom number): enter $min to $max.";
  String get err_bp_order => "Systolic (top number) must be bigger than diastolic (bottom number).";
  String err_glucose(int min, int max, Gender gender) => "Sugar level: enter $min to $max.";
  String err_weight(String min, String max, Gender gender) => "Weight: enter $min to $max kg.";
  String err_spo2(int min, int max, Gender gender) => "Oxygen level: enter $min to $max.";
  String err_pulse(int min, int max, Gender gender) => "Heart rate: enter $min to $max.";
  String get ql_discard_title => "Discard this entry?";
  String get ql_discard_body => "What you entered won’t be saved.";
  String get ql_discard => "Discard";
  String get ql_keep_editing => "Keep editing";
  String ql_edit_title(String what) => "Edit · $what";
  String get ql_delete_entry => "Delete this entry";
  String get body_location => "Where does it hurt?";
  String get body_view_front => "Front";
  String get body_view_back => "Back";
  String body_tap(Gender gender) => "Tap where it hurts";
  String get body_layer => "Layer";
  String body_layer_locked(Gender gender) => "Clear all to change the layer";
  String body_remove(String label) => "Remove $label";
  String get body_clear_all => "Clear all";
  String get body_map_a11y => "Body diagram. Choose areas from the list.";
  String get body_marked => "Marked areas";
  String get rec_delete => "Delete record";
  String rec_del_body_one(String day, String time) =>
      "This record from $day, $time will be deleted. This can’t be undone.";
  String rec_del_body_n(String day) => "These records from $day will be deleted. This can’t be undone.";
  String rec_count(int n) => "${_plural(n, one: '1 record', other: '$n records')}";
  String get rec_select_title => "Select records";
  String get day_empty => "No records on this day.";
  String get list_sep => ", ";
  String get list_mid => " · ";
  String pain_n(String n) => "$n/10";
  String pain_n_where(String n, String where) => "$n/10 · $where";
  String labeled_where(String label, String where) => "$label · $where";
  String reading_unit(String n, String unit) => "$n $unit";
  String reading_unit_ctx(String n, String unit, String ctx) => "$n $unit · $ctx";
  String bp_pair(String sys, String dia) => "$sys/$dia";
  String get cond_icd10_hint => "ICD-10 (optional)";
  String get cond_onset_hint => "Year it started";
  String get q_vitals_t => "Your vitals";
  String q_vitals_h(Gender gender) => "Enter any readings you took today — all optional.";
  String get unit_spo2 => "%";
  String get unit_bpm => "bpm";
  String get pulse_count => "Count with me";
  String pulse_how(Gender gender) =>
      "Put two fingers on your wrist or the side of your neck. Tap the circle with each beat. The 15-second count starts on your first tap.";
  String get pulse_keep => "Keep tapping with every beat.";
  String get pulse_beat => "Beat";
  String pulse_left(String n) => "${n}s left";
  String pulse_start(Gender gender) => "Tap to start";
  String get pulse_type => "Type the number instead";
  String get sym_headache => "Headache";
  String get sym_dizzy => "Dizziness";
  String get sym_fatigue => "Fatigue";
  String get sym_blurred_vision => "Blurred vision";
  String get sym_swelling => "Swelling";
  String get sym_chest_tightness => "Chest tightness";
  String get sym_nausea => "Nausea";
  String get sym_thirst => "Excess thirst";
  String q_mood_t(Gender gender) => "How are you feeling today?";
  String q_sym_h(Gender gender) => "Slide to your pain level, then tap anything you feel.";
  String m_q_mood_t(String name) => "How is $name feeling today?";
  String m_q_mood_h(Gender gender, String name) => "Pick the face that fits $name best.";
  String m_q_bp_t(String name) => "What's $name's blood pressure?";
  String m_q_glu_t(String name) => "And $name's blood sugar?";
  String m_q_glu_h(Gender gender) => "Enter the reading from the glucometer.";
  String m_q_med_t(String name) => "Did $name take their medicines?";
  String m_q_med_h(Gender gender, String name) => "Tap each one $name has taken today.";
  String m_q_sym_t(String name) => "Does $name have any pain or symptoms?";
  String m_q_sym_h(Gender gender, String name) => "Slide to $name's pain level, then tap anything they feel.";
  String m_q_vitals_t(String name) => "$name's vitals";
  String m_saved_t(String name) => "Check-in saved for $name";
  String get sd_color => "Color";
  String get sd_quantity => "Quantity";
  String get sd_ml => "ml";
  String get sd_blood => "Blood";
  String get sd_u_pale => "Pale";
  String get sd_u_yellow => "Yellow";
  String get sd_u_dark => "Dark";
  String get sd_u_red => "Red/pink";
  String get sd_u_brown => "Brown";
  String get sym_tingling => "Tingling or numbness";
  String get sym_itching => "Itching";
  String get sym_vomiting => "Vomiting";
  String get sym_urine => "Urine";
  String get sym_stool => "Stool";
  String get st_mood => "Mood";
  String get st_bp => "BP";
  String get st_glucose => "Sugar";
  String get st_heart_rate => "Pulse";
  String get st_temperature => "Temp";
  String get st_weight => "Weight";
  String get st_spo2 => "Oxygen";
  String get st_pain => "Pain";
  String get st_symptoms => "Symptoms";
  String get st_meds => "Meds";
  String a11y_step(String n, String total, String name) => "Step $n of $total: $name";
  String get a11y_empty_field => "Empty";
  String get a11y_no_reading => "No reading yet";
  String get a11y_pain_level => "Pain level";
  String a11y_pain_value(String n, String band) => "$n out of 10, $band";
  String a11y_bp_value(String sys, String dia) => "$sys over $dia";
  String get a11y_range_w => "last 7 days";
  String get a11y_range_m => "last 30 days";
  String get a11y_range_3m => "last 3 months";
  String a11y_trend(String metric, String range, String from, String to) => "$metric, $range: from $from to $to";
  String a11y_trend_one(String metric, String range, String value) => "$metric, $range: one reading, $value";
  String a11y_metrics_shown(String which) => "Showing: $which";
  String get a11y_qty_less => "Decrease quantity";
  String get a11y_qty_more => "Increase quantity";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'latest':
        return latest;
      case 'unit_bp':
        return unit_bp;
      case 'unit_glu':
        return unit_glu;
      case 'unit_kg':
        return unit_kg;
      case 'bp_normal':
        return bp_normal;
      case 'bp_high':
        return bp_high;
      case 'q_mood_h':
        return q_mood_h;
      case 'mood_1':
        return mood_1;
      case 'mood_2':
        return mood_2;
      case 'mood_3':
        return mood_3;
      case 'mood_4':
        return mood_4;
      case 'mood_5':
        return mood_5;
      case 'q_bp_t':
        return q_bp_t;
      case 'q_bp_h':
        return q_bp_h;
      case 'sys':
        return sys;
      case 'dia':
        return dia;
      case 'q_glu_t':
        return q_glu_t;
      case 'q_glu_h':
        return q_glu_h;
      case 'glu_fast':
        return glu_fast;
      case 'glu_meal':
        return glu_meal;
      case 'glu_random':
        return glu_random;
      case 'q_med_t':
        return q_med_t;
      case 'q_med_h':
        return q_med_h;
      case 'q_sym_t':
        return q_sym_t;
      case 'pain_0':
        return pain_0;
      case 'pain_mild':
        return pain_mild;
      case 'pain_mod':
        return pain_mod;
      case 'pain_sev':
        return pain_sev;
      case 'pain_worst':
        return pain_worst;
      case 'note_lbl':
        return note_lbl;
      case 'note_ph':
        return note_ph;
      case 's_none':
        return s_none;
      case 'view_trends':
        return view_trends;
      case 'trends':
        return trends;
      case 'range_w':
        return range_w;
      case 'range_m':
        return range_m;
      case 'range_3m':
        return range_3m;
      case 'trend_all_metrics':
        return trend_all_metrics;
      case 'trend_n_metrics':
        return trend_n_metrics;
      case 'avg':
        return avg;
      case 'no_checkins':
        return no_checkins;
      case 'no_readings':
        return no_readings;
      case 'symptoms':
        return symptoms;
      case 'symptoms_n':
        return symptoms_n;
      case 'ql_title':
        return ql_title;
      case 'ql_search':
        return ql_search;
      case 'ql_logging_for':
        return ql_logging_for;
      case 'ql_self_hint':
        return ql_self_hint;
      case 'ql_no_results':
        return ql_no_results;
      case 'ql_vitals':
        return ql_vitals;
      case 'ql_wellbeing':
        return ql_wellbeing;
      case 'ql_add_document':
        return ql_add_document;
      case 'full_checkin':
        return full_checkin;
      case 'ql_full_sub':
        return ql_full_sub;
      case 'a11y_ql_full_sub':
        return a11y_ql_full_sub;
      case 'quick_log_or':
        return quick_log_or;
      case 'ql_save':
        return ql_save;
      case 'ql_saved':
        return ql_saved;
      case 'ql_save_hint':
        return ql_save_hint;
      case 'continue_blocked':
        return continue_blocked;
      case 'err_sys':
        return err_sys;
      case 'err_dia':
        return err_dia;
      case 'err_bp_order':
        return err_bp_order;
      case 'err_glucose':
        return err_glucose;
      case 'err_weight':
        return err_weight;
      case 'err_spo2':
        return err_spo2;
      case 'err_pulse':
        return err_pulse;
      case 'ql_discard_title':
        return ql_discard_title;
      case 'ql_discard_body':
        return ql_discard_body;
      case 'ql_discard':
        return ql_discard;
      case 'ql_keep_editing':
        return ql_keep_editing;
      case 'ql_edit_title':
        return ql_edit_title;
      case 'ql_delete_entry':
        return ql_delete_entry;
      case 'body_location':
        return body_location;
      case 'body_view_front':
        return body_view_front;
      case 'body_view_back':
        return body_view_back;
      case 'body_tap':
        return body_tap;
      case 'body_layer':
        return body_layer;
      case 'body_layer_locked':
        return body_layer_locked;
      case 'body_remove':
        return body_remove;
      case 'body_clear_all':
        return body_clear_all;
      case 'body_map_a11y':
        return body_map_a11y;
      case 'body_marked':
        return body_marked;
      case 'rec_delete':
        return rec_delete;
      case 'rec_del_body_one':
        return rec_del_body_one;
      case 'rec_del_body_n':
        return rec_del_body_n;
      case 'rec_count':
        return rec_count;
      case 'rec_select_title':
        return rec_select_title;
      case 'day_empty':
        return day_empty;
      case 'list_sep':
        return list_sep;
      case 'list_mid':
        return list_mid;
      case 'pain_n':
        return pain_n;
      case 'pain_n_where':
        return pain_n_where;
      case 'labeled_where':
        return labeled_where;
      case 'reading_unit':
        return reading_unit;
      case 'reading_unit_ctx':
        return reading_unit_ctx;
      case 'bp_pair':
        return bp_pair;
      case 'cond_icd10_hint':
        return cond_icd10_hint;
      case 'cond_onset_hint':
        return cond_onset_hint;
      case 'q_vitals_t':
        return q_vitals_t;
      case 'q_vitals_h':
        return q_vitals_h;
      case 'unit_spo2':
        return unit_spo2;
      case 'unit_bpm':
        return unit_bpm;
      case 'pulse_count':
        return pulse_count;
      case 'pulse_how':
        return pulse_how;
      case 'pulse_keep':
        return pulse_keep;
      case 'pulse_beat':
        return pulse_beat;
      case 'pulse_left':
        return pulse_left;
      case 'pulse_start':
        return pulse_start;
      case 'pulse_type':
        return pulse_type;
      case 'sym_headache':
        return sym_headache;
      case 'sym_dizzy':
        return sym_dizzy;
      case 'sym_fatigue':
        return sym_fatigue;
      case 'sym_blurred_vision':
        return sym_blurred_vision;
      case 'sym_swelling':
        return sym_swelling;
      case 'sym_chest_tightness':
        return sym_chest_tightness;
      case 'sym_nausea':
        return sym_nausea;
      case 'sym_thirst':
        return sym_thirst;
      case 'q_mood_t':
        return q_mood_t;
      case 'q_sym_h':
        return q_sym_h;
      case 'm_q_mood_t':
        return m_q_mood_t;
      case 'm_q_mood_h':
        return m_q_mood_h;
      case 'm_q_bp_t':
        return m_q_bp_t;
      case 'm_q_glu_t':
        return m_q_glu_t;
      case 'm_q_glu_h':
        return m_q_glu_h;
      case 'm_q_med_t':
        return m_q_med_t;
      case 'm_q_med_h':
        return m_q_med_h;
      case 'm_q_sym_t':
        return m_q_sym_t;
      case 'm_q_sym_h':
        return m_q_sym_h;
      case 'm_q_vitals_t':
        return m_q_vitals_t;
      case 'm_saved_t':
        return m_saved_t;
      case 'sd_color':
        return sd_color;
      case 'sd_quantity':
        return sd_quantity;
      case 'sd_ml':
        return sd_ml;
      case 'sd_blood':
        return sd_blood;
      case 'sd_u_pale':
        return sd_u_pale;
      case 'sd_u_yellow':
        return sd_u_yellow;
      case 'sd_u_dark':
        return sd_u_dark;
      case 'sd_u_red':
        return sd_u_red;
      case 'sd_u_brown':
        return sd_u_brown;
      case 'sym_tingling':
        return sym_tingling;
      case 'sym_itching':
        return sym_itching;
      case 'sym_vomiting':
        return sym_vomiting;
      case 'sym_urine':
        return sym_urine;
      case 'sym_stool':
        return sym_stool;
      case 'st_mood':
        return st_mood;
      case 'st_bp':
        return st_bp;
      case 'st_glucose':
        return st_glucose;
      case 'st_heart_rate':
        return st_heart_rate;
      case 'st_temperature':
        return st_temperature;
      case 'st_weight':
        return st_weight;
      case 'st_spo2':
        return st_spo2;
      case 'st_pain':
        return st_pain;
      case 'st_symptoms':
        return st_symptoms;
      case 'st_meds':
        return st_meds;
      case 'a11y_step':
        return a11y_step;
      case 'a11y_empty_field':
        return a11y_empty_field;
      case 'a11y_no_reading':
        return a11y_no_reading;
      case 'a11y_pain_level':
        return a11y_pain_level;
      case 'a11y_pain_value':
        return a11y_pain_value;
      case 'a11y_bp_value':
        return a11y_bp_value;
      case 'a11y_range_w':
        return a11y_range_w;
      case 'a11y_range_m':
        return a11y_range_m;
      case 'a11y_range_3m':
        return a11y_range_3m;
      case 'a11y_trend':
        return a11y_trend;
      case 'a11y_trend_one':
        return a11y_trend_one;
      case 'a11y_metrics_shown':
        return a11y_metrics_shown;
      case 'a11y_qty_less':
        return a11y_qty_less;
      case 'a11y_qty_more':
        return a11y_qty_more;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class CommonStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const CommonStrings(this._parent);
  String get continue_ => "Continue";
  String get today_lbl => "Today's check-in";
  String get done_lbl => "All done for today";
  String get done_q => "Check-in complete";
  String get recent => "Recent reports";
  String get see_all => "See all";
  String get step_of => "of";
  String get back => "Back";
  String get exit_t => "Exit Balsm?";
  String get exit_b => "The app will close.";
  String get exit_cta => "Exit";
  String get finish => "Finish check-in";
  String get saved_t => "Check-in saved";
  String get saved_local => "Saved locally. Will sync when you reconnect.";
  String get saved_local_backup => "Saved on this device.";
  String get profile => "Profile";
  String get your_accounts => "Your accounts";
  String get pages => "pages";
  String get a11y_show_pw => "Show password";
  String get a11y_hide_pw => "Hide password";
  String get a11y_code_field => "Verification code";
  String a11y_code_progress(String n) => "$n of 6 digits entered";
  String ph_country(Gender gender) => "Select country";
  String get ph_country_search => "Search name or code";
  String get ph_no_match => "No matches";
  String ph_country_of(String dial) => "Country code, currently $dial";
  String get deleted_meanwhile =>
      "This was deleted while you were editing it, maybe on another phone. Your change was not saved.";
  String get a11y_close => "Close";
  String get a11y_back => "Back";
  String get a11y_next => "Next";
  String get a11y_delete => "Delete";
  String del_options(String label) => "$label options";
  String get del_select => "Select";
  String get del_select_items => "Select items";
  String get del_select_done => "Done selecting";
  String del_selected(int n) => "$n selected";
  String get del_select_all => "Select all";
  String get del_clear_all => "Clear all";
  String get del => "Delete";
  String del_n(String what) => "Delete $what";
  String del_title(String what) => "Delete $what?";
  String del_done(String what) => "$what deleted";
  String get a11y_add => "Add";
  String a11y_named(String name, String value) => "$name, $value";
  String get a11y_not_set => "Not set";
  String get a11y_locate => "Find my location";
  String get a11y_qr => "QR code";
  String get a11y_edit => "Edit";
  String get a11y_decimal => "Decimal point";
  String get a11y_delete_digit => "Delete digit";
  String get cancel => "Cancel";
  String get acc_active => "Active account";
  String get acc_not_signed_in => "Not signed in";
  String get loading => "Loading";
  String get today => "Today";
  String get date => "Date";
  String get time => "Time";
  String get details => "Details";
  String select_date(Gender gender) => "Select a date";
  String get roadmap => "Coming soon";
  String get member_name => "Name";
  String get member_name_ph => "Family member's name";
  String get relation => "Relation";
  String select_relation(Gender gender) => "Select a relation";
  String fam_scan_qr(Gender gender) => "Scan their QR code";
  String get fam_scan_qr_sub => "Link an existing Balsm account in seconds.";
  String get fam_manual => "Enter details manually";
  String get fam_manual_sub => "For someone who doesn't have an account yet.";
  String get fam_scan_title => "Scan QR code";
  String get fam_confirm_title => "Confirm member";
  String get fam_point_camera => "Point the camera at their Balsm QR code";
  String get fam_code_found => "Code recognised";
  String get fam_code_hint => "They can find their code in Profile → My QR code.";
  String get fam_manual_instead => "Enter details manually instead";
  String get fam_scan_instead => "Scan a QR code instead";
  String get fam_scan_other => "Scan a different code";
  String get fam_approval_note => "They approve the request once in their Balsm app. No health data shows until then.";
  String get fam_send_request => "Send link request";
  String get fam_pending => "Awaiting approval";
  String get fam_cancel_request => "Cancel";
  String get fam_link_requests => "Link requests";
  String get fam_decline => "Decline";
  String get fam_approve => "Approve";
  String get fam_self_add => "You can't add yourself — this is your own code";
  String get fam_self_add_manual => "That's your own name — family members are other people";
  String get fam_scan_invalid => "That isn't a Balsm profile code";
  String fam_scan_a11y_start(Gender gender) =>
      "Point the camera at the QR code. The phone vibrates when the code is read.";
  String fam_scan_a11y_hint(Gender gender) =>
      "No code read yet. Move the phone slowly away from the code and hold it steady.";
  String fam_scan_failed(Gender gender) => "Couldn't read this code — try again";
  String get perm_camera_denied => "Balsm needs permission to use the camera.";
  String get perm_photos_denied => "Balsm needs permission to use your photos.";
  String get perm_settings => "Settings";
  String get rel_default => "Family member";
  String get member_dob => "Date of birth";
  String get member_dob_ph => "DD / MM / YYYY";
  String get yrs => "yrs";
  String get add_member_cta => "Add member";
  String get rel_spouse => "Spouse";
  String get rel_son => "Son";
  String get rel_daughter => "Daughter";
  String get rel_father => "Father";
  String get rel_mother => "Mother";
  String get rel_sibling => "Sibling";
  String get rel_grandparent => "Grandparent";
  String get rel_other => "Other";
  String get offline_banner => "You're offline — showing saved data";
  String get beta_banner => "Beta";
  String get offline_stale_places => "These places may be out of date";
  String get offline_write => "You're offline. This needs a connection.";
  String get offline_badge => "Offline";
  String a11y_remove(String what) => "Remove $what";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'continue_':
        return continue_;
      case 'today_lbl':
        return today_lbl;
      case 'done_lbl':
        return done_lbl;
      case 'done_q':
        return done_q;
      case 'recent':
        return recent;
      case 'see_all':
        return see_all;
      case 'step_of':
        return step_of;
      case 'back':
        return back;
      case 'exit_t':
        return exit_t;
      case 'exit_b':
        return exit_b;
      case 'exit_cta':
        return exit_cta;
      case 'finish':
        return finish;
      case 'saved_t':
        return saved_t;
      case 'saved_local':
        return saved_local;
      case 'saved_local_backup':
        return saved_local_backup;
      case 'profile':
        return profile;
      case 'your_accounts':
        return your_accounts;
      case 'pages':
        return pages;
      case 'a11y_show_pw':
        return a11y_show_pw;
      case 'a11y_hide_pw':
        return a11y_hide_pw;
      case 'a11y_code_field':
        return a11y_code_field;
      case 'a11y_code_progress':
        return a11y_code_progress;
      case 'ph_country':
        return ph_country;
      case 'ph_country_search':
        return ph_country_search;
      case 'ph_no_match':
        return ph_no_match;
      case 'ph_country_of':
        return ph_country_of;
      case 'deleted_meanwhile':
        return deleted_meanwhile;
      case 'a11y_close':
        return a11y_close;
      case 'a11y_back':
        return a11y_back;
      case 'a11y_next':
        return a11y_next;
      case 'a11y_delete':
        return a11y_delete;
      case 'del_options':
        return del_options;
      case 'del_select':
        return del_select;
      case 'del_select_items':
        return del_select_items;
      case 'del_select_done':
        return del_select_done;
      case 'del_selected':
        return del_selected;
      case 'del_select_all':
        return del_select_all;
      case 'del_clear_all':
        return del_clear_all;
      case 'del':
        return del;
      case 'del_n':
        return del_n;
      case 'del_title':
        return del_title;
      case 'del_done':
        return del_done;
      case 'a11y_add':
        return a11y_add;
      case 'a11y_named':
        return a11y_named;
      case 'a11y_not_set':
        return a11y_not_set;
      case 'a11y_locate':
        return a11y_locate;
      case 'a11y_qr':
        return a11y_qr;
      case 'a11y_edit':
        return a11y_edit;
      case 'a11y_decimal':
        return a11y_decimal;
      case 'a11y_delete_digit':
        return a11y_delete_digit;
      case 'cancel':
        return cancel;
      case 'acc_active':
        return acc_active;
      case 'acc_not_signed_in':
        return acc_not_signed_in;
      case 'loading':
        return loading;
      case 'today':
        return today;
      case 'date':
        return date;
      case 'time':
        return time;
      case 'details':
        return details;
      case 'select_date':
        return select_date;
      case 'roadmap':
        return roadmap;
      case 'member_name':
        return member_name;
      case 'member_name_ph':
        return member_name_ph;
      case 'relation':
        return relation;
      case 'select_relation':
        return select_relation;
      case 'fam_scan_qr':
        return fam_scan_qr;
      case 'fam_scan_qr_sub':
        return fam_scan_qr_sub;
      case 'fam_manual':
        return fam_manual;
      case 'fam_manual_sub':
        return fam_manual_sub;
      case 'fam_scan_title':
        return fam_scan_title;
      case 'fam_confirm_title':
        return fam_confirm_title;
      case 'fam_point_camera':
        return fam_point_camera;
      case 'fam_code_found':
        return fam_code_found;
      case 'fam_code_hint':
        return fam_code_hint;
      case 'fam_manual_instead':
        return fam_manual_instead;
      case 'fam_scan_instead':
        return fam_scan_instead;
      case 'fam_scan_other':
        return fam_scan_other;
      case 'fam_approval_note':
        return fam_approval_note;
      case 'fam_send_request':
        return fam_send_request;
      case 'fam_pending':
        return fam_pending;
      case 'fam_cancel_request':
        return fam_cancel_request;
      case 'fam_link_requests':
        return fam_link_requests;
      case 'fam_decline':
        return fam_decline;
      case 'fam_approve':
        return fam_approve;
      case 'fam_self_add':
        return fam_self_add;
      case 'fam_self_add_manual':
        return fam_self_add_manual;
      case 'fam_scan_invalid':
        return fam_scan_invalid;
      case 'fam_scan_a11y_start':
        return fam_scan_a11y_start;
      case 'fam_scan_a11y_hint':
        return fam_scan_a11y_hint;
      case 'fam_scan_failed':
        return fam_scan_failed;
      case 'perm_camera_denied':
        return perm_camera_denied;
      case 'perm_photos_denied':
        return perm_photos_denied;
      case 'perm_settings':
        return perm_settings;
      case 'rel_default':
        return rel_default;
      case 'member_dob':
        return member_dob;
      case 'member_dob_ph':
        return member_dob_ph;
      case 'yrs':
        return yrs;
      case 'add_member_cta':
        return add_member_cta;
      case 'rel_spouse':
        return rel_spouse;
      case 'rel_son':
        return rel_son;
      case 'rel_daughter':
        return rel_daughter;
      case 'rel_father':
        return rel_father;
      case 'rel_mother':
        return rel_mother;
      case 'rel_sibling':
        return rel_sibling;
      case 'rel_grandparent':
        return rel_grandparent;
      case 'rel_other':
        return rel_other;
      case 'offline_banner':
        return offline_banner;
      case 'beta_banner':
        return beta_banner;
      case 'offline_stale_places':
        return offline_stale_places;
      case 'offline_write':
        return offline_write;
      case 'offline_badge':
        return offline_badge;
      case 'a11y_remove':
        return a11y_remove;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class EmergencyStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const EmergencyStrings(this._parent);
  String get em_label => "Email address";
  String get em_ph => "you@example.com";
  String em_intro(String country, Gender gender) => "Emergency numbers for $country. Tap a number to call.";
  String get em_national => "Emergency number";
  String em_none(String country, Gender gender) =>
      "No emergency number for $country yet. Call your local emergency services.";
  String em_tap_call(Gender gender) => "Tap to call";
  String get em_ambulance => "Ambulance";
  String get em_police => "Police";
  String get em_fire => "Fire & rescue";
  String get em_tourist => "Tourist police";
  String get emergency => "Emergency";
  String get em_adopt_title => "Use this password from now on?";
  String get em_adopt_help => "You signed in with a code. Save the password you typed to use it next time.";
  String get em_adopt_yes => "Save this password";
  String get em_adopt_no => "Keep my current one";
  String get em_adopt_failed => "Couldn't save the password. You can set one in Settings.";
  String get em_pw_set_failed => "Your account is ready, but the password wasn't saved. Set one in Settings.";
  String get eqr_title => "Emergency QR";
  String eqr_help_empty(Gender gender) =>
      "This QR is your Balsm ID. Use it for emergencies and bookings. A family member can scan it to add you. Add your blood type, allergies or an emergency contact to show them on the card.";
  String eqr_help_active(Gender gender) =>
      "Show this code to emergency staff. It stops working by itself after a while.";
  String get eqr_help_signin => "Sign in to share your emergency health card.";
  String eqr_help_create(Gender gender) =>
      "Make a private QR code with your emergency details. Staff scan it to see them.";
  String get eqr_expired => "Expired";
  String eqr_expires_in(String t) => "Expires in $t";
  String get eqr_copy => "Copy";
  String get eqr_share => "Share";
  String get eqr_save => "Save";
  String get eqr_save_failed => "Couldn't save to your photos.";
  String get eqr_save_denied => "Balsm needs permission to save to your photos.";
  String get eqr_saved_toast => "Saved to Photos";
  String get eqr_link_copied => "Link copied";
  String get eqr_revoke => "Delete code";
  String get eqr_revoked_toast => "QR deleted";
  String get eqr_rotate => "Replace code";
  String eqr_rotate_confirm(Gender gender) =>
      "Replace this QR? Printed or shared copies will stop working immediately.";
  String get eqr_rotate_yes => "Replace";
  String get eqr_rotated_toast => "New QR ready";
  String eqr_rotate_failed(Gender gender) => "Couldn't make a new QR code. Check your internet and try again.";
  String get eqr_scan_history => "Scan history";
  String get eqr_scans_empty => "No scans yet";
  String get eqr_scan_client_web => "Web browser";
  String get eqr_scan_client_app => "Balsm app";
  String get eqr_scan_client_unknown => "Unknown device";
  String get eqr_generate => "Create QR";
  String get eqr_generate_new => "Create new code";
  String get eqr_signin_required => "Sign in required";
  String get eqr_no_data => "No health data yet";
  String get a11y_qr => "Emergency QR code.";
  String a11y_qr_expires(String t) => "Emergency QR code. Stops working in $t.";
  String get a11y_qr_expired => "Emergency QR code. Expired.";
  String get a11y_qr_hint => "Double tap to read details aloud.";
  String a11y_days(int n) => "${_plural(n, one: '1 day', other: '$n days')}";
  String a11y_hours(int n) => "${_plural(n, one: '1 hour', other: '$n hours')}";
  String a11y_minutes(int n) => "${_plural(n, one: '1 minute', other: '$n minutes')}";
  String a11y_seconds(int n) => "${_plural(n, one: '1 second', other: '$n seconds')}";
  String a11y_blood(String type) => "Blood type $type.";
  String get a11y_blood_unknown => "Blood type not recorded.";
  String a11y_blood_pos(String group) => "$group positive";
  String a11y_blood_neg(String group) => "$group negative";
  String a11y_allergies(String list) => "Allergies: $list.";
  String get a11y_no_allergies => "No known allergies.";
  String a11y_conditions(String list) => "Chronic conditions: $list.";
  String get a11y_no_conditions => "No chronic conditions.";
  String a11y_contact(String name, String phone) => "Emergency contact: $name, $phone.";
  String get a11y_no_contact => "No emergency contact.";
  String a11y_number(String service, String number) => "$service, $number";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'em_label':
        return em_label;
      case 'em_ph':
        return em_ph;
      case 'em_intro':
        return em_intro;
      case 'em_national':
        return em_national;
      case 'em_none':
        return em_none;
      case 'em_tap_call':
        return em_tap_call;
      case 'em_ambulance':
        return em_ambulance;
      case 'em_police':
        return em_police;
      case 'em_fire':
        return em_fire;
      case 'em_tourist':
        return em_tourist;
      case 'emergency':
        return emergency;
      case 'em_adopt_title':
        return em_adopt_title;
      case 'em_adopt_help':
        return em_adopt_help;
      case 'em_adopt_yes':
        return em_adopt_yes;
      case 'em_adopt_no':
        return em_adopt_no;
      case 'em_adopt_failed':
        return em_adopt_failed;
      case 'em_pw_set_failed':
        return em_pw_set_failed;
      case 'eqr_title':
        return eqr_title;
      case 'eqr_help_empty':
        return eqr_help_empty;
      case 'eqr_help_active':
        return eqr_help_active;
      case 'eqr_help_signin':
        return eqr_help_signin;
      case 'eqr_help_create':
        return eqr_help_create;
      case 'eqr_expired':
        return eqr_expired;
      case 'eqr_expires_in':
        return eqr_expires_in;
      case 'eqr_copy':
        return eqr_copy;
      case 'eqr_share':
        return eqr_share;
      case 'eqr_save':
        return eqr_save;
      case 'eqr_save_failed':
        return eqr_save_failed;
      case 'eqr_save_denied':
        return eqr_save_denied;
      case 'eqr_saved_toast':
        return eqr_saved_toast;
      case 'eqr_link_copied':
        return eqr_link_copied;
      case 'eqr_revoke':
        return eqr_revoke;
      case 'eqr_revoked_toast':
        return eqr_revoked_toast;
      case 'eqr_rotate':
        return eqr_rotate;
      case 'eqr_rotate_confirm':
        return eqr_rotate_confirm;
      case 'eqr_rotate_yes':
        return eqr_rotate_yes;
      case 'eqr_rotated_toast':
        return eqr_rotated_toast;
      case 'eqr_rotate_failed':
        return eqr_rotate_failed;
      case 'eqr_scan_history':
        return eqr_scan_history;
      case 'eqr_scans_empty':
        return eqr_scans_empty;
      case 'eqr_scan_client_web':
        return eqr_scan_client_web;
      case 'eqr_scan_client_app':
        return eqr_scan_client_app;
      case 'eqr_scan_client_unknown':
        return eqr_scan_client_unknown;
      case 'eqr_generate':
        return eqr_generate;
      case 'eqr_generate_new':
        return eqr_generate_new;
      case 'eqr_signin_required':
        return eqr_signin_required;
      case 'eqr_no_data':
        return eqr_no_data;
      case 'a11y_qr':
        return a11y_qr;
      case 'a11y_qr_expires':
        return a11y_qr_expires;
      case 'a11y_qr_expired':
        return a11y_qr_expired;
      case 'a11y_qr_hint':
        return a11y_qr_hint;
      case 'a11y_days':
        return a11y_days;
      case 'a11y_hours':
        return a11y_hours;
      case 'a11y_minutes':
        return a11y_minutes;
      case 'a11y_seconds':
        return a11y_seconds;
      case 'a11y_blood':
        return a11y_blood;
      case 'a11y_blood_unknown':
        return a11y_blood_unknown;
      case 'a11y_blood_pos':
        return a11y_blood_pos;
      case 'a11y_blood_neg':
        return a11y_blood_neg;
      case 'a11y_allergies':
        return a11y_allergies;
      case 'a11y_no_allergies':
        return a11y_no_allergies;
      case 'a11y_conditions':
        return a11y_conditions;
      case 'a11y_no_conditions':
        return a11y_no_conditions;
      case 'a11y_contact':
        return a11y_contact;
      case 'a11y_no_contact':
        return a11y_no_contact;
      case 'a11y_number':
        return a11y_number;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class HomeStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const HomeStrings(this._parent);
  String get nudge_handle => "Claim your handle";
  String nudge_handle_sub(Gender gender) => "Get set up";
  String nudge_ec(Gender gender) => "Add emergency card";
  String nudge_ec_sub(Gender gender) => "Be prepared";
  String nudge_med(Gender gender) => "Add a medication";
  String get nudge_med_sub => "Stay on track";
  String get greet_morning => "Good morning";
  String get greet_afternoon => "Good afternoon";
  String get greet_evening => "Good evening";
  String get a11y_accounts => "Your accounts";
  String get a11y_self_avatar => "Your account";
  String get hero_time => "About 2 minutes";
  String get streak => "day streak";
  String streak_help(Gender gender, int checked) => "Checked in ${checked} of the last 7 days";
  String get on_track => "Doing well";
  String get away_banner => "You're away from home";
  String hero_q(Gender gender) => "How are you feeling today?";
  String hero_cta(Gender gender) => "Start check-in";
  String get hero_disclaimer => "Your own self-report — not a clinical measurement";
  String get sc_records => "Records";
  String sc_providers_n(int n) => "${_plural(n, one: 'provider', other: 'providers')}";
  String sc_places_n(int n) => "${_plural(n, one: 'place nearby', other: 'places nearby')}";
  String sc_documents_n(int n) => "${_plural(n, one: 'document', other: 'documents')}";
  String viewing_member(String name) => "$name is selected";
  String member_ci_q(String name) => "How is $name today?";
  String member_ci_note(Gender gender, String name) => "Log a reading or symptom for them";
  String member_ci_note_child(Gender gender) => "Log a temperature, weight or any symptom";
  String member_ci_cta(Gender gender, String name) => "Log for $name";
  String member_ci_done(String name) => "Logged for $name today";
  String member_recent_empty(String name) => "Nothing logged for $name yet.";
  String get m_height => "Height";
  String get unit_cm => "cm";
  String get sc_blood => "blood type";
  String sc_allergies(int n) => "${_plural(n, one: '1 allergy', other: '$n allergies')}";
  String get sc_conditions => "conditions";
  String get sc_meds => "medicines";
  String get sc_measures => "measures";
  String get sc_entries => "entries";
  String get sc_recorded => "recorded";
  String sc_next(String date) => "next $date";
  String get sc_full_profile => "Full profile";
  String viewing_own_data(Gender gender) => "Their record isn't on this device yet — you're still seeing your own.";
  String get viewing_switch_back => "Switch back";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'nudge_handle':
        return nudge_handle;
      case 'nudge_handle_sub':
        return nudge_handle_sub;
      case 'nudge_ec':
        return nudge_ec;
      case 'nudge_ec_sub':
        return nudge_ec_sub;
      case 'nudge_med':
        return nudge_med;
      case 'nudge_med_sub':
        return nudge_med_sub;
      case 'greet_morning':
        return greet_morning;
      case 'greet_afternoon':
        return greet_afternoon;
      case 'greet_evening':
        return greet_evening;
      case 'a11y_accounts':
        return a11y_accounts;
      case 'a11y_self_avatar':
        return a11y_self_avatar;
      case 'hero_time':
        return hero_time;
      case 'streak':
        return streak;
      case 'streak_help':
        return streak_help;
      case 'on_track':
        return on_track;
      case 'away_banner':
        return away_banner;
      case 'hero_q':
        return hero_q;
      case 'hero_cta':
        return hero_cta;
      case 'hero_disclaimer':
        return hero_disclaimer;
      case 'sc_records':
        return sc_records;
      case 'sc_providers_n':
        return sc_providers_n;
      case 'sc_places_n':
        return sc_places_n;
      case 'sc_documents_n':
        return sc_documents_n;
      case 'viewing_member':
        return viewing_member;
      case 'member_ci_q':
        return member_ci_q;
      case 'member_ci_note':
        return member_ci_note;
      case 'member_ci_note_child':
        return member_ci_note_child;
      case 'member_ci_cta':
        return member_ci_cta;
      case 'member_ci_done':
        return member_ci_done;
      case 'member_recent_empty':
        return member_recent_empty;
      case 'm_height':
        return m_height;
      case 'unit_cm':
        return unit_cm;
      case 'sc_blood':
        return sc_blood;
      case 'sc_allergies':
        return sc_allergies;
      case 'sc_conditions':
        return sc_conditions;
      case 'sc_meds':
        return sc_meds;
      case 'sc_measures':
        return sc_measures;
      case 'sc_entries':
        return sc_entries;
      case 'sc_recorded':
        return sc_recorded;
      case 'sc_next':
        return sc_next;
      case 'sc_full_profile':
        return sc_full_profile;
      case 'viewing_own_data':
        return viewing_own_data;
      case 'viewing_switch_back':
        return viewing_switch_back;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class MedsStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const MedsStrings(this._parent);
  String get meds_today => "Today's medications";
  String get taken => "Taken";
  String get due => "Due";
  String get take => "Take";
  String get skip_q => "I didn't measure this today";
  String get skipped => "Skipped";
  String get mark_skip => "Didn't take";
  String get meds_taken => "taken";
  String get medications => "Medications";
  String get morning => "Morning";
  String get evening => "Evening";
  String get sec_pm => "Afternoon";
  String get adherence => "Doses taken";
  String get regimen => "Your daily medicines";
  String get last_7d => "Last 7 days";
  String get rx_manage => "Manage your prescriptions";
  String get rx_empty => "No prescriptions yet";
  String rx_empty_h(Gender gender) => "Add a prescription to keep them all in one place.";
  String get rx_active => "Active";
  String get rx_expired => "Expired";
  String get rx_valid_until => "Valid until";
  String get rx_issued => "Issued";
  String get rx_show => "Show to pharmacist";
  String get rx_scan => "Scan to dispense";
  String get rx_add => "Add prescription";
  String get rx_name => "Name";
  String get rx_name_ph => "e.g. Dr. Sara's prescription";
  String get rx_doctor_name => "Doctor's name";
  String get rx_doctor_name_ph => "Optional";
  String get rx_date => "Date issued";
  String get rx_expiry => "Expiration";
  String get rx_added => "Prescription added";
  String get rx_upload => "Attach a file";
  String get rx_manual => "Type it";
  String rx_or_paste_url(Gender gender) => "or paste a link";
  String get rx_url_ph => "https://…";
  String get rx_a11y_need_content => "Add a photo, a link or a medication name to save.";
  String get rx_med_name_ph => "Medication name";
  String get rx_med_dose_ph => "Dose (e.g. 500 mg)";
  String get rx_med_desc_ph => "Notes (optional)";
  String get rx_frequency => "How often";
  String get freq_once => "One time";
  String get freq_per_day => "Times per day";
  String get freq_every_x => "Every X";
  String get freq_other => "Other";
  String get freq_every => "Every";
  String get unit_hours => "hours";
  String get unit_days => "days";
  String freq_other_ph(Gender gender) => "Describe how often";
  String freq_n_per_day(String n) => "$n a day";
  String get rx_duration => "Duration";
  String get unit_weeks => "weeks";
  String get unit_months => "months";
  String get dur_until_empty => "Until the pack is empty";
  String get dur_ongoing => "Ongoing";
  String get dur_other => "Other";
  String dur_other_ph(Gender gender) => "Describe duration";
  String get rx_add_med => "Add another medication";
  String get rx_self_added => "Added by you";
  String med_count(int n) => "${_plural(n, one: '1 medication', other: '$n medications')}";
  String get med_del_body_one => "It’ll be removed from your daily schedule. This can’t be undone.";
  String get med_del_body_n => "They’ll be removed from your daily schedule. This can’t be undone.";
  String rx_count(int n) => "${_plural(n, one: '1 prescription', other: '$n prescriptions')}";
  String get rx_del_body_one => "It’ll be removed from this device. This can’t be undone.";
  String get rx_del_body_n => "They’ll be removed from this device. This can’t be undone.";
  String get rx_self_note => "Added by you — not verified by a pharmacy.";
  String get rx_my_prescriptions => "My prescriptions";
  String get rx_take_photo => "Take photo";
  String get rx_from_gallery => "Photos";
  String get rx_from_files => "Choose file";
  String get rx_prescribed_by => "Prescribed by";
  String get rx_default_title => "Prescription";
  String get dose_skipped => "Skipped";
  String get dose_snoozed => "Snoozed";
  String get dose_missed => "Missed";
  String get med_scheduled => "Scheduled";
  String get med_snooze15 => "Snooze 15 min";
  String get med_skip => "Skip";
  String get med_add_title => "Add medication";
  String get med_add_btn => "Add medication";
  String get med_a11y_need_name => "Enter the medication name to save.";
  String get med_self_note =>
      "For medicines without a prescription, like pain relief or vitamins. Saved as added by you.";
  String get med_when => "When do you take it?";
  String get med_dose_times => "Dose times";
  String get med_first_dose => "First dose";
  String get med_added => "Medication added";
  String get dur_period => "For a set period";
  String get meds_signin_help => "Sign in to view your medications.";
  String meds_empty_help(Gender gender) => "No medications yet. Add one to get started.";
  String get meds_none_today => "Nothing scheduled today.";
  String regimen_of(String name) => "$name's daily medicines";
  String member_meds_empty(String name) => "No medicines for $name yet";
  String member_meds_empty_h(Gender gender, String name) =>
      "Add their medicines and times to see each day’s doses here, even without internet.";
  String get med_edit_title => "Edit medication";
  String get med_save_changes => "Save changes";
  String get med_changes_saved => "Changes saved";
  String med_edit_hint(Gender gender) => "Tap a medicine to edit it.";
  String get controlled => "Controlled medicine";
  String med_dose_hint(Gender gender) => "Tap a dose to log it or to edit the medicine.";
  String dose_count(int n) => "${_plural(n, one: '1 dose', other: '$n doses')}";
  String adherence_a11y(int taken, String doses) => "Taken $taken of $doses in the last 7 days";
  String get adherence_none => "No doses were scheduled in the last 7 days";
  String get med_changed_t => "This medicine has changed";
  String med_changed_b(String name) =>
      "$name was changed while you were editing it, maybe on another phone. Which one is right?";
  String get med_stopped_t => "This medicine was stopped";
  String med_stopped_b(String name) =>
      "$name was stopped or deleted while you were editing it, maybe on another phone. What is right?";
  String get med_leave_stopped => "Leave it stopped";
  String get med_still_taken => "It’s still taken, like this:";
  String get med_as_stored => "Saved now";
  String get med_as_typed => "What you entered";
  String dose_twice(String times) => "Logged as taken more than once: $times";
  String dose_differs(String entries) => "Recorded differently: $entries";
  String get dose_differs_q => "This dose was recorded differently, maybe on two phones. What happened?";
  String get dose_off_plan => "Logged outside its dose times";
  String dose_also(String times) => "Also logged as taken today: $times";
  String dose_logged_at(String what, String time) => "$what, logged at $time";
  String dose_check(String times) => "Check: logged at $times";
  String dose_same(String what, String times) => "$what was logged as taken today: $times";
  String dose_done(String times) => "Logged as taken at $times";
  String get dose_another => "Another dose?";
  String dose_now_called(String name) => "Now called $name";
  String get dose_one => "It was one dose";
  String get dose_undo_both => "Undo both";
  String get dose_undo_both_t => "Undo both entries?";
  String get dose_undo_all => "Undo all";
  String get dose_undo_all_t => "Undo all entries?";
  String get dose_undo_both_b => "This dose will read as not taken, and will be due again.";
  String get dose_no_ring => "Balsm doesn’t ring. It won’t remind you of this dose.";
  String get dose_undo => "Undo, it’s not logged";
  String get dose_undone => "No longer logged";
  String get dose_history => "Dose history";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'meds_today':
        return meds_today;
      case 'taken':
        return taken;
      case 'due':
        return due;
      case 'take':
        return take;
      case 'skip_q':
        return skip_q;
      case 'skipped':
        return skipped;
      case 'mark_skip':
        return mark_skip;
      case 'meds_taken':
        return meds_taken;
      case 'medications':
        return medications;
      case 'morning':
        return morning;
      case 'evening':
        return evening;
      case 'sec_pm':
        return sec_pm;
      case 'adherence':
        return adherence;
      case 'regimen':
        return regimen;
      case 'last_7d':
        return last_7d;
      case 'rx_manage':
        return rx_manage;
      case 'rx_empty':
        return rx_empty;
      case 'rx_empty_h':
        return rx_empty_h;
      case 'rx_active':
        return rx_active;
      case 'rx_expired':
        return rx_expired;
      case 'rx_valid_until':
        return rx_valid_until;
      case 'rx_issued':
        return rx_issued;
      case 'rx_show':
        return rx_show;
      case 'rx_scan':
        return rx_scan;
      case 'rx_add':
        return rx_add;
      case 'rx_name':
        return rx_name;
      case 'rx_name_ph':
        return rx_name_ph;
      case 'rx_doctor_name':
        return rx_doctor_name;
      case 'rx_doctor_name_ph':
        return rx_doctor_name_ph;
      case 'rx_date':
        return rx_date;
      case 'rx_expiry':
        return rx_expiry;
      case 'rx_added':
        return rx_added;
      case 'rx_upload':
        return rx_upload;
      case 'rx_manual':
        return rx_manual;
      case 'rx_or_paste_url':
        return rx_or_paste_url;
      case 'rx_url_ph':
        return rx_url_ph;
      case 'rx_a11y_need_content':
        return rx_a11y_need_content;
      case 'rx_med_name_ph':
        return rx_med_name_ph;
      case 'rx_med_dose_ph':
        return rx_med_dose_ph;
      case 'rx_med_desc_ph':
        return rx_med_desc_ph;
      case 'rx_frequency':
        return rx_frequency;
      case 'freq_once':
        return freq_once;
      case 'freq_per_day':
        return freq_per_day;
      case 'freq_every_x':
        return freq_every_x;
      case 'freq_other':
        return freq_other;
      case 'freq_every':
        return freq_every;
      case 'unit_hours':
        return unit_hours;
      case 'unit_days':
        return unit_days;
      case 'freq_other_ph':
        return freq_other_ph;
      case 'freq_n_per_day':
        return freq_n_per_day;
      case 'rx_duration':
        return rx_duration;
      case 'unit_weeks':
        return unit_weeks;
      case 'unit_months':
        return unit_months;
      case 'dur_until_empty':
        return dur_until_empty;
      case 'dur_ongoing':
        return dur_ongoing;
      case 'dur_other':
        return dur_other;
      case 'dur_other_ph':
        return dur_other_ph;
      case 'rx_add_med':
        return rx_add_med;
      case 'rx_self_added':
        return rx_self_added;
      case 'med_count':
        return med_count;
      case 'med_del_body_one':
        return med_del_body_one;
      case 'med_del_body_n':
        return med_del_body_n;
      case 'rx_count':
        return rx_count;
      case 'rx_del_body_one':
        return rx_del_body_one;
      case 'rx_del_body_n':
        return rx_del_body_n;
      case 'rx_self_note':
        return rx_self_note;
      case 'rx_my_prescriptions':
        return rx_my_prescriptions;
      case 'rx_take_photo':
        return rx_take_photo;
      case 'rx_from_gallery':
        return rx_from_gallery;
      case 'rx_from_files':
        return rx_from_files;
      case 'rx_prescribed_by':
        return rx_prescribed_by;
      case 'rx_default_title':
        return rx_default_title;
      case 'dose_skipped':
        return dose_skipped;
      case 'dose_snoozed':
        return dose_snoozed;
      case 'dose_missed':
        return dose_missed;
      case 'med_scheduled':
        return med_scheduled;
      case 'med_snooze15':
        return med_snooze15;
      case 'med_skip':
        return med_skip;
      case 'med_add_title':
        return med_add_title;
      case 'med_add_btn':
        return med_add_btn;
      case 'med_a11y_need_name':
        return med_a11y_need_name;
      case 'med_self_note':
        return med_self_note;
      case 'med_when':
        return med_when;
      case 'med_dose_times':
        return med_dose_times;
      case 'med_first_dose':
        return med_first_dose;
      case 'med_added':
        return med_added;
      case 'dur_period':
        return dur_period;
      case 'meds_signin_help':
        return meds_signin_help;
      case 'meds_empty_help':
        return meds_empty_help;
      case 'meds_none_today':
        return meds_none_today;
      case 'regimen_of':
        return regimen_of;
      case 'member_meds_empty':
        return member_meds_empty;
      case 'member_meds_empty_h':
        return member_meds_empty_h;
      case 'med_edit_title':
        return med_edit_title;
      case 'med_save_changes':
        return med_save_changes;
      case 'med_changes_saved':
        return med_changes_saved;
      case 'med_edit_hint':
        return med_edit_hint;
      case 'controlled':
        return controlled;
      case 'med_dose_hint':
        return med_dose_hint;
      case 'dose_count':
        return dose_count;
      case 'adherence_a11y':
        return adherence_a11y;
      case 'adherence_none':
        return adherence_none;
      case 'med_changed_t':
        return med_changed_t;
      case 'med_changed_b':
        return med_changed_b;
      case 'med_stopped_t':
        return med_stopped_t;
      case 'med_stopped_b':
        return med_stopped_b;
      case 'med_leave_stopped':
        return med_leave_stopped;
      case 'med_still_taken':
        return med_still_taken;
      case 'med_as_stored':
        return med_as_stored;
      case 'med_as_typed':
        return med_as_typed;
      case 'dose_twice':
        return dose_twice;
      case 'dose_differs':
        return dose_differs;
      case 'dose_differs_q':
        return dose_differs_q;
      case 'dose_off_plan':
        return dose_off_plan;
      case 'dose_also':
        return dose_also;
      case 'dose_logged_at':
        return dose_logged_at;
      case 'dose_check':
        return dose_check;
      case 'dose_same':
        return dose_same;
      case 'dose_done':
        return dose_done;
      case 'dose_another':
        return dose_another;
      case 'dose_now_called':
        return dose_now_called;
      case 'dose_one':
        return dose_one;
      case 'dose_undo_both':
        return dose_undo_both;
      case 'dose_undo_both_t':
        return dose_undo_both_t;
      case 'dose_undo_all':
        return dose_undo_all;
      case 'dose_undo_all_t':
        return dose_undo_all_t;
      case 'dose_undo_both_b':
        return dose_undo_both_b;
      case 'dose_no_ring':
        return dose_no_ring;
      case 'dose_undo':
        return dose_undo;
      case 'dose_undone':
        return dose_undone;
      case 'dose_history':
        return dose_history;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class NavStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const NavStrings(this._parent);
  String get tab_home => "Home";
  String get tab_map => "Nearby";
  String get tab_meds => "Meds";
  String get tab_profile => "Profile";
  String get menu_actions => "Actions";
  String get menu_go => "Go";
  String get menu_checkin => "New check-in";
  String get menu_quicklog => "Quick log";
  String get menu_emergency => "Emergency";
  String get menu_screenshot => "Save screenshot…";
  String get menu_logs => "Logs";
  String get menu_devconfig => "Dev config";
  String get menu_prescriptions => "Prescriptions";
  String get menu_records => "Health records";
  String get menu_trends => "Trends";
  String get gov_status => "Service status";
  String get gov_delete => "Delete account";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'tab_home':
        return tab_home;
      case 'tab_map':
        return tab_map;
      case 'tab_meds':
        return tab_meds;
      case 'tab_profile':
        return tab_profile;
      case 'menu_actions':
        return menu_actions;
      case 'menu_go':
        return menu_go;
      case 'menu_checkin':
        return menu_checkin;
      case 'menu_quicklog':
        return menu_quicklog;
      case 'menu_emergency':
        return menu_emergency;
      case 'menu_screenshot':
        return menu_screenshot;
      case 'menu_logs':
        return menu_logs;
      case 'menu_devconfig':
        return menu_devconfig;
      case 'menu_prescriptions':
        return menu_prescriptions;
      case 'menu_records':
        return menu_records;
      case 'menu_trends':
        return menu_trends;
      case 'gov_status':
        return gov_status;
      case 'gov_delete':
        return gov_delete;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class OnboardingStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const OnboardingStrings(this._parent);
  String get w_title => "Your health, kept close.";
  String get w_sub =>
      "Daily check-ins, medicine schedules, and trends — saved on your phone, synced when you're ready.";
  String get w_create => "Create an account";
  String get w_device => "Use on this device only";
  String get w_signin => "Sign in";
  String get w_or_email => "or with email";
  String get w_apple => "Continue with Apple";
  String get w_google => "Continue with Google";
  String get lang_to_en => "Switch to English";
  String get lang_to_ar => "Switch to Arabic";
  String get pf_title => "Tell us about you";
  String get pf_help => "This helps your care team read your reports correctly.";
  String get pf_fname => "First name";
  String get pf_lname => "Last name";
  String get pf_fname_ph => "e.g. Layla";
  String get pf_lname_ph => "e.g. Hassan";
  String get pf_dob => "Date of birth";
  String get pf_dob_ph => "Tap to choose a date";
  String pf_name_bad(Gender gender) => "Use letters only. Spaces, - and ' are fine.";
  String pf_name_long(Gender gender) => "Use up to 50 letters.";
  String get pf_gender => "Gender";
  String get pf_female => "Female";
  String get pf_male => "Male";
  String get pf_create => "Create my profile";
  String get pf_creating => "Creating your account…";
  String get pf_secure => "Your details stay on this device.";
  String get pf_secure_backup => "Your details stay on this device, and in your own cloud if you turn on backup.";
  String get dob_title => "Date of birth";
  String get dob_confirm => "Confirm";
  String get age_gate_body =>
      "Balsm is currently available for ages 18 and older. We're working on a version for younger users with parental consent.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'w_title':
        return w_title;
      case 'w_sub':
        return w_sub;
      case 'w_create':
        return w_create;
      case 'w_device':
        return w_device;
      case 'w_signin':
        return w_signin;
      case 'w_or_email':
        return w_or_email;
      case 'w_apple':
        return w_apple;
      case 'w_google':
        return w_google;
      case 'lang_to_en':
        return lang_to_en;
      case 'lang_to_ar':
        return lang_to_ar;
      case 'pf_title':
        return pf_title;
      case 'pf_help':
        return pf_help;
      case 'pf_fname':
        return pf_fname;
      case 'pf_lname':
        return pf_lname;
      case 'pf_fname_ph':
        return pf_fname_ph;
      case 'pf_lname_ph':
        return pf_lname_ph;
      case 'pf_dob':
        return pf_dob;
      case 'pf_dob_ph':
        return pf_dob_ph;
      case 'pf_name_bad':
        return pf_name_bad;
      case 'pf_name_long':
        return pf_name_long;
      case 'pf_gender':
        return pf_gender;
      case 'pf_female':
        return pf_female;
      case 'pf_male':
        return pf_male;
      case 'pf_create':
        return pf_create;
      case 'pf_creating':
        return pf_creating;
      case 'pf_secure':
        return pf_secure;
      case 'pf_secure_backup':
        return pf_secure_backup;
      case 'dob_title':
        return dob_title;
      case 'dob_confirm':
        return dob_confirm;
      case 'age_gate_body':
        return age_gate_body;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class WalkthroughStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const WalkthroughStrings(this._parent);
  String get wt_eyebrow_1 => "Open · Arab · Trusted";
  String get wt_title_1 => "Healthcare that finally belongs to us.";
  String get wt_body_1 =>
      "Balsm is the first and largest open-source health platform built in Egypt and the Arab world — Arabic-first, and owned by the people who use it.";
  String get wt_eyebrow_2 => "A day with Balsm";
  String get wt_title_2 => "From this morning's reading to tonight's pharmacy visit.";
  String get wt_body_2 =>
      "One record, one daily check-in, one map of care nearby. Try them below, just as they look in the app.";
  String get wt_eyebrow_3 => "Yours, always";
  String get wt_title_3 => "Your data stays yours.";
  String get wt_body_3 =>
      "It's saved on your phone and works without internet. You choose what to share, and with whom.";
  String get wt_skip => "Skip";
  String get wt_next => "Next";
  String get wt_start => "Get started";
  String get wt_demo_record => "Record";
  String get wt_demo_checkin => "Check-in";
  String get wt_demo_nearby => "Nearby";
  String get wt_demo_rec1_t => "Blood test (CBC)";
  String get wt_demo_rec1_d => "2 days ago";
  String get wt_demo_rec2_t => "Cardiology referral";
  String get wt_demo_rec2_d => "2 weeks ago";
  String get wt_demo_mood_low => "Low";
  String get wt_demo_mood_okay => "Okay";
  String get wt_demo_mood_good => "Good";
  String get wt_demo_mood_great => "Great";
  String get wt_demo_pin1 => "Zahran Pharmacy";
  String get wt_demo_pin2 => "Nour Clinic";
  String get wt_demo_pin3 => "City Lab";
  String get wt_analytics_note =>
      "We also collect anonymous usage data to improve Balsm — never your health records. You can turn it off any time in Profile → Privacy & data.";
  String a11y_step(int n, int total) => "Step $n of $total";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'wt_eyebrow_1':
        return wt_eyebrow_1;
      case 'wt_title_1':
        return wt_title_1;
      case 'wt_body_1':
        return wt_body_1;
      case 'wt_eyebrow_2':
        return wt_eyebrow_2;
      case 'wt_title_2':
        return wt_title_2;
      case 'wt_body_2':
        return wt_body_2;
      case 'wt_eyebrow_3':
        return wt_eyebrow_3;
      case 'wt_title_3':
        return wt_title_3;
      case 'wt_body_3':
        return wt_body_3;
      case 'wt_skip':
        return wt_skip;
      case 'wt_next':
        return wt_next;
      case 'wt_start':
        return wt_start;
      case 'wt_demo_record':
        return wt_demo_record;
      case 'wt_demo_checkin':
        return wt_demo_checkin;
      case 'wt_demo_nearby':
        return wt_demo_nearby;
      case 'wt_demo_rec1_t':
        return wt_demo_rec1_t;
      case 'wt_demo_rec1_d':
        return wt_demo_rec1_d;
      case 'wt_demo_rec2_t':
        return wt_demo_rec2_t;
      case 'wt_demo_rec2_d':
        return wt_demo_rec2_d;
      case 'wt_demo_mood_low':
        return wt_demo_mood_low;
      case 'wt_demo_mood_okay':
        return wt_demo_mood_okay;
      case 'wt_demo_mood_good':
        return wt_demo_mood_good;
      case 'wt_demo_mood_great':
        return wt_demo_mood_great;
      case 'wt_demo_pin1':
        return wt_demo_pin1;
      case 'wt_demo_pin2':
        return wt_demo_pin2;
      case 'wt_demo_pin3':
        return wt_demo_pin3;
      case 'wt_analytics_note':
        return wt_analytics_note;
      case 'a11y_step':
        return a11y_step;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class PrivacyStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const PrivacyStrings(this._parent);
  String get pv_sharing => "Data sharing";
  String get pv_share_team => "Share reports with care team";
  String get pv_share_team_h => "Your doctors can see your daily readings";
  String get pv_analytics => "Anonymous usage data";
  String get pv_analytics_h => "Help us improve the app";
  String get pv_replay => "Share screen recordings";
  String get pv_replay_h =>
      "Only when Balsm support asks you to. It records the app screen, with all text and images hidden. It stops by itself after 7 days.";
  String get pv_replay_on_h => "Recording now, with all text and images hidden. Turns itself off after 7 days.";
  String pv_replay_restart_h(Gender gender) => "Restart Balsm to start recording. Turns itself off after 7 days.";
  String get pv_replay_code => "Support code";
  String pv_replay_code_h(Gender gender) => "Send this code to Balsm support so they can find your recording.";
  String get pv_replay_code_copy => "Copy support code";
  String get pv_replay_code_copied => "Support code copied";
  String get pv_research => "Research contributions";
  String get pv_research_h => "De-identified data for medical studies";
  String pv_signin_disconnect_title(String provider) => "Disconnect $provider?";
  String pv_signin_disconnect_body(String provider) =>
      "You won't be able to sign in with $provider anymore. You can connect it again later.";
  String pv_signin_connect_a11y(String provider) => "Connect $provider";
  String pv_signin_disconnect_a11y(String provider) => "Disconnect $provider";
  String pv_signin_busy(String provider) => "Updating $provider…";
  String get pv_signin_last => "Your only way to sign in. Connect another method before disconnecting it.";
  String get pv_signin_load_failed => "Couldn't load your sign-in methods. Tap to try again.";
  String get pv_signin_email_password => "Email & password";
  String get pv_signin_add => "Add";
  String get pv_signin_add_a11y => "Add email and password";
  String get pv_email_add_title => "Add email & password";
  String get pv_email_add_help =>
      "Sign in with an email and password too. We'll send a code to confirm the email is yours.";
  String get pv_email_add_send => "Send code";
  String get pv_email_add_code_help => "Enter the 6-digit code we sent to";
  String get pv_email_add_next => "Continue";
  String get pv_email_add_resend => "Send a new code";
  String get pv_email_add_change => "Change email";
  String get pv_email_add_pw_help => "Choose a password to sign in with";
  String get pv_email_add_pw_label => "Password";
  String get pv_email_add_save => "Add email & password";
  String get pv_email_add_failed => "Couldn't add your email. Please try again.";
  String get pv_signin_set_pw => "Set password";
  String get pv_signin_set_pw_a11y => "Set a password for email sign-in";
  String get pv_set_pw_title => "Set a password";
  String get pv_set_pw_help => "Your account already uses this email. Choose a password to sign in with it too.";
  String get pv_set_pw_confirm_label => "Confirm password";
  String get pv_set_pw_mismatch => "The passwords don't match";
  String get pv_set_pw_save => "Set password";
  String get pv_set_pw_done => "Password set. You can now sign in with your email.";
  String get pv_set_pw_failed => "Couldn't set your password. Please try again.";
  String get pv_set_pw_no_email =>
      "This account has no email sign-in yet. Close this, then open Connected accounts again.";
  String get pv_set_pw_signed_out => "You were signed out. Sign in again, then set your password.";
  String get pv_security => "Security";
  String get pv_bio => "App lock";
  String pv_bio_h(Gender gender) => "Unlock with your face or fingerprint";
  String get pv_pin => "Require PIN on open";
  String get pv_pin_h => "Extra protection";
  String get pv_yourdata => "Your data";
  String get pv_export => "Export my data";
  String get pv_export_h => "PDF or spreadsheet";
  String get pv_download => "Download health records";
  String get pv_download_h => "All labs and scans";
  String get pv_connected => "Connected apps";
  String get pv_connected_h => "Choose which other apps can access your data";
  String get pv_danger => "Danger zone";
  String get pv_delete => "Delete my account";
  String get pv_delete_h => "Permanently erase all your data";
  String get pv_encrypted => "Your data is locked and protected";
  String get pv_title => "Your privacy & data";
  String get pv_collect => "What we collect";
  String get pv_protect => "How we protect it";
  String get pv_rights => "Your rights";
  String get pv_authority => "Privacy authority";
  String get pv_sharing2 => "Sharing";
  String get pv_deletion => "Deletion";
  String get pv_saving => "Saving…";
  String get pv_agree => "I agree & continue";
  String get pv_intro_body =>
      "Before you continue, please review how we handle your data. Your health data stays on your device.";
  String get pv_notice_collect_backup =>
      "Your health profile, medications and dose history are kept on this device, and in your own iCloud or Google Drive if you choose. That copy is encrypted: Balsm, Apple and Google can’t read it. Balsm's cloud stores only your account identity, never your medical data.";
  String get pv_intro_body_backup =>
      "Before you continue, please review how we handle your data. Your health data stays on your device, unless you choose to back it up to your own cloud. Then it is encrypted first.";
  String get pv_collect_body =>
      "Only basic account details: email, country and language. Your health records stay locked on your device.";
  String get pv_collect_body_backup =>
      "Only basic account details: email, country and language. Your health records are kept on your device. If you turn on backup, an encrypted copy goes to your own iCloud or Google Drive. Balsm, Apple and Google can’t read it.";
  String get pv_protect_body => "Locked on your device. Sent safely. Seen only by people who need it.";
  String get pv_rights_body => "Access, correct, or delete your data at any time from account settings.";
  String pv_authority_body(String authority) =>
      "The authority in charge of data protection in your country: $authority.";
  String get pv_sharing_body => "We never sell your data. Sharing needs your clear yes, unless the law requires it.";
  String get pv_deletion_body => "Deleting your account erases your data from our system and from this device.";
  String get pv_scroll_hint => "Scroll down to continue";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'pv_sharing':
        return pv_sharing;
      case 'pv_share_team':
        return pv_share_team;
      case 'pv_share_team_h':
        return pv_share_team_h;
      case 'pv_analytics':
        return pv_analytics;
      case 'pv_analytics_h':
        return pv_analytics_h;
      case 'pv_replay':
        return pv_replay;
      case 'pv_replay_h':
        return pv_replay_h;
      case 'pv_replay_on_h':
        return pv_replay_on_h;
      case 'pv_replay_restart_h':
        return pv_replay_restart_h;
      case 'pv_replay_code':
        return pv_replay_code;
      case 'pv_replay_code_h':
        return pv_replay_code_h;
      case 'pv_replay_code_copy':
        return pv_replay_code_copy;
      case 'pv_replay_code_copied':
        return pv_replay_code_copied;
      case 'pv_research':
        return pv_research;
      case 'pv_research_h':
        return pv_research_h;
      case 'pv_signin_disconnect_title':
        return pv_signin_disconnect_title;
      case 'pv_signin_disconnect_body':
        return pv_signin_disconnect_body;
      case 'pv_signin_connect_a11y':
        return pv_signin_connect_a11y;
      case 'pv_signin_disconnect_a11y':
        return pv_signin_disconnect_a11y;
      case 'pv_signin_busy':
        return pv_signin_busy;
      case 'pv_signin_last':
        return pv_signin_last;
      case 'pv_signin_load_failed':
        return pv_signin_load_failed;
      case 'pv_signin_email_password':
        return pv_signin_email_password;
      case 'pv_signin_add':
        return pv_signin_add;
      case 'pv_signin_add_a11y':
        return pv_signin_add_a11y;
      case 'pv_email_add_title':
        return pv_email_add_title;
      case 'pv_email_add_help':
        return pv_email_add_help;
      case 'pv_email_add_send':
        return pv_email_add_send;
      case 'pv_email_add_code_help':
        return pv_email_add_code_help;
      case 'pv_email_add_next':
        return pv_email_add_next;
      case 'pv_email_add_resend':
        return pv_email_add_resend;
      case 'pv_email_add_change':
        return pv_email_add_change;
      case 'pv_email_add_pw_help':
        return pv_email_add_pw_help;
      case 'pv_email_add_pw_label':
        return pv_email_add_pw_label;
      case 'pv_email_add_save':
        return pv_email_add_save;
      case 'pv_email_add_failed':
        return pv_email_add_failed;
      case 'pv_signin_set_pw':
        return pv_signin_set_pw;
      case 'pv_signin_set_pw_a11y':
        return pv_signin_set_pw_a11y;
      case 'pv_set_pw_title':
        return pv_set_pw_title;
      case 'pv_set_pw_help':
        return pv_set_pw_help;
      case 'pv_set_pw_confirm_label':
        return pv_set_pw_confirm_label;
      case 'pv_set_pw_mismatch':
        return pv_set_pw_mismatch;
      case 'pv_set_pw_save':
        return pv_set_pw_save;
      case 'pv_set_pw_done':
        return pv_set_pw_done;
      case 'pv_set_pw_failed':
        return pv_set_pw_failed;
      case 'pv_set_pw_no_email':
        return pv_set_pw_no_email;
      case 'pv_set_pw_signed_out':
        return pv_set_pw_signed_out;
      case 'pv_security':
        return pv_security;
      case 'pv_bio':
        return pv_bio;
      case 'pv_bio_h':
        return pv_bio_h;
      case 'pv_pin':
        return pv_pin;
      case 'pv_pin_h':
        return pv_pin_h;
      case 'pv_yourdata':
        return pv_yourdata;
      case 'pv_export':
        return pv_export;
      case 'pv_export_h':
        return pv_export_h;
      case 'pv_download':
        return pv_download;
      case 'pv_download_h':
        return pv_download_h;
      case 'pv_connected':
        return pv_connected;
      case 'pv_connected_h':
        return pv_connected_h;
      case 'pv_danger':
        return pv_danger;
      case 'pv_delete':
        return pv_delete;
      case 'pv_delete_h':
        return pv_delete_h;
      case 'pv_encrypted':
        return pv_encrypted;
      case 'pv_title':
        return pv_title;
      case 'pv_collect':
        return pv_collect;
      case 'pv_protect':
        return pv_protect;
      case 'pv_rights':
        return pv_rights;
      case 'pv_authority':
        return pv_authority;
      case 'pv_sharing2':
        return pv_sharing2;
      case 'pv_deletion':
        return pv_deletion;
      case 'pv_saving':
        return pv_saving;
      case 'pv_agree':
        return pv_agree;
      case 'pv_intro_body':
        return pv_intro_body;
      case 'pv_notice_collect_backup':
        return pv_notice_collect_backup;
      case 'pv_intro_body_backup':
        return pv_intro_body_backup;
      case 'pv_collect_body':
        return pv_collect_body;
      case 'pv_collect_body_backup':
        return pv_collect_body_backup;
      case 'pv_protect_body':
        return pv_protect_body;
      case 'pv_rights_body':
        return pv_rights_body;
      case 'pv_authority_body':
        return pv_authority_body;
      case 'pv_sharing_body':
        return pv_sharing_body;
      case 'pv_deletion_body':
        return pv_deletion_body;
      case 'pv_scroll_hint':
        return pv_scroll_hint;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class ProfileStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const ProfileStrings(this._parent);
  String get m_bp => "Blood pressure";
  String get m_glucose => "Blood sugar";
  String get m_mood => "Mood";
  String get m_pain => "Pain";
  String get m_weight => "Weight";
  String get m_o2 => "Oxygen";
  String get m_pulse => "Pulse";
  String pc_title(Gender gender) => "Complete your profile";
  String pc_missing(String fields) => "Missing: $fields";
  String get pc_f_name => "name";
  String get pc_f_dob => "date of birth";
  String get pc_f_gender => "gender";
  String get pc_f_blood => "blood type";
  String get p_personal => "Account details";
  String get pd_account => "Account";
  String get pd_handle_hint => "Your unique handle on Balsm";
  String get pd_share_qr => "Emergency QR";
  String get pd_nationality => "Nationality";
  String get pd_blood => "Blood type";
  String get pd_weight => "Weight";
  String get pd_height => "Height";
  String get pd_phone => "Mobile number";
  String get pd_nid => "National ID";
  String get pd_emergency => "Emergency contact";
  String get pd_em_name => "Name";
  String get pd_em_rel => "Relationship";
  String get pd_em_phone => "Phone";
  String get pd_save => "Save changes";
  String get pd_saved => "Saved";
  String get pd_saving => "Saving…";
  String pd_number_invalid(Gender gender) => "Enter a valid number";
  String get hc_title => "Change your username?";
  String get hc_body => "Your old link stops working right away. Doctors or family who have it will need the new one.";
  String get hc_from => "From";
  String get hc_to => "To";
  String get hc_confirm => "Change username";
  String get hc_cancel => "Keep current username";
  String get conn_accounts => "Connected accounts";
  String get conn_apple => "Apple ID";
  String get conn_google => "Google account";
  String get conn_primary => "Connected";
  String get conn_remove => "Remove";
  String get conn_connect => "Connect";
  String get p_cond => "Medical profile";
  String get p_care => "Care team";
  String get p_lang => "Language";
  String get p_privacy => "Privacy & data";
  String get p_help => "Help & support";
  String get acct_load_failed => "Couldn't load your account.";
  String get acct_retry => "Retry";
  String get p_signout => "Sign out";
  String get p_emergency => "Emergency";
  String get pd_kg => "kg";
  String get pd_cm => "cm";
  String get pd_conditions => "Chronic conditions";
  String get pd_allergies => "Allergies";
  String get pd_measurements => "Measurements";
  String pd_add_cond(Gender gender) => "Add a condition…";
  String pd_add_alg(Gender gender) => "Add an allergy…";
  String get bmi_label => "BMI";
  String get bmi_under => "Underweight";
  String get bmi_normal => "Healthy";
  String get bmi_over => "Overweight";
  String get bmi_obese => "Obese";
  String get p_country => "Country";
  String get pd_primary => "Primary";
  String get pd_basic_info => "Basic info";
  String get pd_contact_section => "Contact";
  String get pd_add_contact => "Add contact";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'm_bp':
        return m_bp;
      case 'm_glucose':
        return m_glucose;
      case 'm_mood':
        return m_mood;
      case 'm_pain':
        return m_pain;
      case 'm_weight':
        return m_weight;
      case 'm_o2':
        return m_o2;
      case 'm_pulse':
        return m_pulse;
      case 'pc_title':
        return pc_title;
      case 'pc_missing':
        return pc_missing;
      case 'pc_f_name':
        return pc_f_name;
      case 'pc_f_dob':
        return pc_f_dob;
      case 'pc_f_gender':
        return pc_f_gender;
      case 'pc_f_blood':
        return pc_f_blood;
      case 'p_personal':
        return p_personal;
      case 'pd_account':
        return pd_account;
      case 'pd_handle_hint':
        return pd_handle_hint;
      case 'pd_share_qr':
        return pd_share_qr;
      case 'pd_nationality':
        return pd_nationality;
      case 'pd_blood':
        return pd_blood;
      case 'pd_weight':
        return pd_weight;
      case 'pd_height':
        return pd_height;
      case 'pd_phone':
        return pd_phone;
      case 'pd_nid':
        return pd_nid;
      case 'pd_emergency':
        return pd_emergency;
      case 'pd_em_name':
        return pd_em_name;
      case 'pd_em_rel':
        return pd_em_rel;
      case 'pd_em_phone':
        return pd_em_phone;
      case 'pd_save':
        return pd_save;
      case 'pd_saved':
        return pd_saved;
      case 'pd_saving':
        return pd_saving;
      case 'pd_number_invalid':
        return pd_number_invalid;
      case 'hc_title':
        return hc_title;
      case 'hc_body':
        return hc_body;
      case 'hc_from':
        return hc_from;
      case 'hc_to':
        return hc_to;
      case 'hc_confirm':
        return hc_confirm;
      case 'hc_cancel':
        return hc_cancel;
      case 'conn_accounts':
        return conn_accounts;
      case 'conn_apple':
        return conn_apple;
      case 'conn_google':
        return conn_google;
      case 'conn_primary':
        return conn_primary;
      case 'conn_remove':
        return conn_remove;
      case 'conn_connect':
        return conn_connect;
      case 'p_cond':
        return p_cond;
      case 'p_care':
        return p_care;
      case 'p_lang':
        return p_lang;
      case 'p_privacy':
        return p_privacy;
      case 'p_help':
        return p_help;
      case 'acct_load_failed':
        return acct_load_failed;
      case 'acct_retry':
        return acct_retry;
      case 'p_signout':
        return p_signout;
      case 'p_emergency':
        return p_emergency;
      case 'pd_kg':
        return pd_kg;
      case 'pd_cm':
        return pd_cm;
      case 'pd_conditions':
        return pd_conditions;
      case 'pd_allergies':
        return pd_allergies;
      case 'pd_measurements':
        return pd_measurements;
      case 'pd_add_cond':
        return pd_add_cond;
      case 'pd_add_alg':
        return pd_add_alg;
      case 'bmi_label':
        return bmi_label;
      case 'bmi_under':
        return bmi_under;
      case 'bmi_normal':
        return bmi_normal;
      case 'bmi_over':
        return bmi_over;
      case 'bmi_obese':
        return bmi_obese;
      case 'p_country':
        return p_country;
      case 'pd_primary':
        return pd_primary;
      case 'pd_basic_info':
        return pd_basic_info;
      case 'pd_contact_section':
        return pd_contact_section;
      case 'pd_add_contact':
        return pd_add_contact;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class EcosystemStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const EcosystemStrings(this._parent);
  String get eco_row => "About Balsm & community";
  String get eco_title => "About Balsm";
  String get eco_hero => "Balsm is bigger than this app";
  String get eco_sub =>
      "A community-owned health system for the Arab world. Anyone can check how it works. Your data stays yours.";
  String get eco_p1h => "This app — for you";
  String get eco_p1b => "Your records, medications and appointments, whole and in your language.";
  String get eco_p2h => "Balsm Pro — for pharmacies & clinics";
  String get eco_p2b => "Prescriptions, stock and visits in one open system. Works without internet. Coming later.";
  String get eco_help_t => "Help Balsm grow";
  String get eco_help_sub => "Balsm belongs to the people who use it. Every one of these makes it stronger.";
  String get eco_tagline => "Open · Arab · Trusted";
  String eco_a1h(Gender gender) => "Tell someone you trust";
  String get eco_a1b => "Balsm spreads through family and neighbours, one recommendation at a time.";
  String eco_a2h(Gender gender) => "Share your feedback";
  String get eco_a2b => "Rate the app and tell us what to fix. The team reads every note.";
  String get eco_a3h => "Ask your pharmacy or clinic";
  String get eco_a3b =>
      "Pharmacies and clinics join when patients ask. Mention Balsm at your next visit. It is free for them.";
  String get eco_a4h => "Contribute to the project";
  String get eco_a4b => "Developers, translators, doctors — the code and our plans are open to everyone.";
  String get eco_share_text =>
      "I use Balsm to track my health — free, open, and your data stays on your phone. Get it here:";
  String get eco_share_text_backup =>
      "I use Balsm to track my health: free and open. My data stays on my device, and in my own cloud if I choose. Get it here:";
  String get eco_link_copied => "Link copied";
  String get eco_follow_t => "Follow Balsm";
  String get eco_follow_sub => "Project news, the open code, and ways to support it.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'eco_row':
        return eco_row;
      case 'eco_title':
        return eco_title;
      case 'eco_hero':
        return eco_hero;
      case 'eco_sub':
        return eco_sub;
      case 'eco_p1h':
        return eco_p1h;
      case 'eco_p1b':
        return eco_p1b;
      case 'eco_p2h':
        return eco_p2h;
      case 'eco_p2b':
        return eco_p2b;
      case 'eco_help_t':
        return eco_help_t;
      case 'eco_help_sub':
        return eco_help_sub;
      case 'eco_tagline':
        return eco_tagline;
      case 'eco_a1h':
        return eco_a1h;
      case 'eco_a1b':
        return eco_a1b;
      case 'eco_a2h':
        return eco_a2h;
      case 'eco_a2b':
        return eco_a2b;
      case 'eco_a3h':
        return eco_a3h;
      case 'eco_a3b':
        return eco_a3b;
      case 'eco_a4h':
        return eco_a4h;
      case 'eco_a4b':
        return eco_a4b;
      case 'eco_share_text':
        return eco_share_text;
      case 'eco_share_text_backup':
        return eco_share_text_backup;
      case 'eco_link_copied':
        return eco_link_copied;
      case 'eco_follow_t':
        return eco_follow_t;
      case 'eco_follow_sub':
        return eco_follow_sub;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class FeedbackStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const FeedbackStrings(this._parent);
  String get fb_row => "Rate & feedback";
  String get fb_title => "How is Balsm doing?";
  String fb_rate_q(Gender gender) => "Tap a flower to rate";
  String get fb_r1 => "Needs work";
  String get fb_r2 => "Could be better";
  String get fb_r3 => "Okay";
  String get fb_r4 => "Good";
  String get fb_r5 => "Excellent";
  String get fb_last => "Last shared";
  String get fb_about => "What is it about?";
  String get fb_note_lbl => "Tell us more";
  String get fb_optional => "optional";
  String get fb_ph => "What worked well? What didn't?";
  String get fb_privacy =>
      "Sent to the Balsm team, not an app store. Please don't include health details — your health data stays on your device.";
  String get fb_privacy_backup =>
      "Sent to the Balsm team, not an app store. Please don't include health details. Balsm can't read your health data.";
  String fb_failed(Gender gender) => "Couldn't send your feedback. Please try again.";
  String get fb_send => "Send feedback";
  String get fb_thanks => "Received. Thank you.";
  String get fb_thanks_sub => "The Balsm team reads every note. Yours helps Balsm work better for everyone.";
  String get fb_done => "Done";
  String get fb_t_general => "General";
  String get fb_t_ease => "Ease of use";
  String get fb_t_records => "Records";
  String get fb_t_meds => "Medications";
  String get fb_t_arabic => "Arabic & language";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'fb_row':
        return fb_row;
      case 'fb_title':
        return fb_title;
      case 'fb_rate_q':
        return fb_rate_q;
      case 'fb_r1':
        return fb_r1;
      case 'fb_r2':
        return fb_r2;
      case 'fb_r3':
        return fb_r3;
      case 'fb_r4':
        return fb_r4;
      case 'fb_r5':
        return fb_r5;
      case 'fb_last':
        return fb_last;
      case 'fb_about':
        return fb_about;
      case 'fb_note_lbl':
        return fb_note_lbl;
      case 'fb_optional':
        return fb_optional;
      case 'fb_ph':
        return fb_ph;
      case 'fb_privacy':
        return fb_privacy;
      case 'fb_privacy_backup':
        return fb_privacy_backup;
      case 'fb_failed':
        return fb_failed;
      case 'fb_send':
        return fb_send;
      case 'fb_thanks':
        return fb_thanks;
      case 'fb_thanks_sub':
        return fb_thanks_sub;
      case 'fb_done':
        return fb_done;
      case 'fb_t_general':
        return fb_t_general;
      case 'fb_t_ease':
        return fb_t_ease;
      case 'fb_t_records':
        return fb_t_records;
      case 'fb_t_meds':
        return fb_t_meds;
      case 'fb_t_arabic':
        return fb_t_arabic;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class RecordsStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const RecordsStrings(this._parent);
  String get reports => "Past reports";
  String get rec_search_ph => "Search records, tags, results…";
  String get rec_tags => "Tags";
  String rec_tags_ph(Gender gender) => "Type a tag, then tap Done";
  String get rec_no_results => "No matching records";
  String get rec_no_results_h => "No records match";
  String get rec_no_results_h2 => "Nothing in this category yet.";
  String get rec_clear_filters => "Clear filters";
  String get prescriptions => "Prescriptions";
  String get records => "Health records";
  String get all_records => "All";
  String get rec_lab => "Lab tests";
  String get rec_scan => "Scans";
  String get rec_report => "Reports";
  String get rec_lab_one => "Lab test";
  String get rec_scan_one => "Scan";
  String get rec_report_one => "Report";
  String get rec_self => "You uploaded";
  String get rec_empty => "No records yet";
  String get rec_source => "Source";
  String get rec_view => "View document";
  String get rec_kind_image => "Image";
  String get rec_preview => "Document preview";
  String get rec_preview_failed => "Couldn't open this file.";
  String get rec_share => "Share with doctor";
  String rec_empty_h(Gender gender) => "Add a lab test, scan, or report to keep your whole history in one place.";
  String get rec_pick_type => "What are you adding?";
  String get rec_title => "Title";
  String get rec_title_ph => "e.g. HbA1c blood test";
  String get rec_attach => "Attach file or photo";
  String get rec_attach_h => "PDF, photo of a paper report, or a scan image.";
  String get rec_take_photo => "Take a photo";
  String get rec_from_files => "Choose a file";
  String get rec_added => "Record added";
  String get rec_added_h => "Stored on your device. Yours by design.";
  String get tag_diabetes => "Diabetes";
  String get tag_cholesterol => "Cholesterol";
  String get tag_kidney => "Kidney";
  String get tag_thyroid => "Thyroid";
  String get tag_chest => "Chest";
  String get tag_abdomen => "Abdomen";
  String get tag_bone => "Bone";
  String get tag_follow_up => "Follow-up";
  String get tag_cardiology => "Cardiology";
  String get tag_surgery => "Surgery";
  String get tag_referral => "Referral";
  String get att_add => "Add file";
  String get att_source_title => "Add a file";
  String get att_src_files => "Files";
  String get att_src_files_h => "A PDF or image saved on this device";
  String get att_src_gallery => "Photos";
  String att_src_gallery_h(Gender gender) => "Pick from your photo library";
  String get att_src_paste => "Paste";
  String get att_src_paste_h => "An image or link you copied";
  String get att_src_url => "Link";
  String att_src_url_h(Gender gender) => "Type or paste a link";
  String get att_url_title => "Add a link";
  String get att_url_hint => "https://…";
  String get att_url_bad => "Type a link that starts with https://";
  String get att_url_note => "Balsm saves only the link and downloads nothing. It opens in your browser.";
  String att_n_files(int n) => "${_plural(n, one: '1 file', other: '$n files')}";
  String get att_a11y_photo => "Photo attachment";
  String get att_a11y_pdf => "PDF attachment";
  String att_a11y_of(String n, String total) => "$n of $total";
  String get att_a11y_remove => "Remove attachment";
  String get att_a11y_prev => "Previous file";
  String get att_a11y_next => "Next file";
  String att_a11y_from(String title) => "from $title";
  String att_a11y_from_on(String title, String date) => "from $title, $date";
  String att_a11y_on(String date) => "dated $date";
  String rec_n_selected(String n) => "$n selected";
  String rec_delete_n_title(String n) => "Delete $n records?";
  String get rec_delete_n_body => "The records and their files are removed from this device. This cannot be undone.";
  String get rec_delete_confirm => "Delete";
  String get rec_delete_1_title => "Delete this record?";
  String rec_edit_title(String type) => "Edit · $type";
  String get rec_changes_saved => "Changes saved";
  String get rec_save_changes => "Save changes";
  String rec_save_failed(Gender gender) => "Couldn't save. Try again.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'reports':
        return reports;
      case 'rec_search_ph':
        return rec_search_ph;
      case 'rec_tags':
        return rec_tags;
      case 'rec_tags_ph':
        return rec_tags_ph;
      case 'rec_no_results':
        return rec_no_results;
      case 'rec_no_results_h':
        return rec_no_results_h;
      case 'rec_no_results_h2':
        return rec_no_results_h2;
      case 'rec_clear_filters':
        return rec_clear_filters;
      case 'prescriptions':
        return prescriptions;
      case 'records':
        return records;
      case 'all_records':
        return all_records;
      case 'rec_lab':
        return rec_lab;
      case 'rec_scan':
        return rec_scan;
      case 'rec_report':
        return rec_report;
      case 'rec_lab_one':
        return rec_lab_one;
      case 'rec_scan_one':
        return rec_scan_one;
      case 'rec_report_one':
        return rec_report_one;
      case 'rec_self':
        return rec_self;
      case 'rec_empty':
        return rec_empty;
      case 'rec_source':
        return rec_source;
      case 'rec_view':
        return rec_view;
      case 'rec_kind_image':
        return rec_kind_image;
      case 'rec_preview':
        return rec_preview;
      case 'rec_preview_failed':
        return rec_preview_failed;
      case 'rec_share':
        return rec_share;
      case 'rec_empty_h':
        return rec_empty_h;
      case 'rec_pick_type':
        return rec_pick_type;
      case 'rec_title':
        return rec_title;
      case 'rec_title_ph':
        return rec_title_ph;
      case 'rec_attach':
        return rec_attach;
      case 'rec_attach_h':
        return rec_attach_h;
      case 'rec_take_photo':
        return rec_take_photo;
      case 'rec_from_files':
        return rec_from_files;
      case 'rec_added':
        return rec_added;
      case 'rec_added_h':
        return rec_added_h;
      case 'tag_diabetes':
        return tag_diabetes;
      case 'tag_cholesterol':
        return tag_cholesterol;
      case 'tag_kidney':
        return tag_kidney;
      case 'tag_thyroid':
        return tag_thyroid;
      case 'tag_chest':
        return tag_chest;
      case 'tag_abdomen':
        return tag_abdomen;
      case 'tag_bone':
        return tag_bone;
      case 'tag_follow_up':
        return tag_follow_up;
      case 'tag_cardiology':
        return tag_cardiology;
      case 'tag_surgery':
        return tag_surgery;
      case 'tag_referral':
        return tag_referral;
      case 'att_add':
        return att_add;
      case 'att_source_title':
        return att_source_title;
      case 'att_src_files':
        return att_src_files;
      case 'att_src_files_h':
        return att_src_files_h;
      case 'att_src_gallery':
        return att_src_gallery;
      case 'att_src_gallery_h':
        return att_src_gallery_h;
      case 'att_src_paste':
        return att_src_paste;
      case 'att_src_paste_h':
        return att_src_paste_h;
      case 'att_src_url':
        return att_src_url;
      case 'att_src_url_h':
        return att_src_url_h;
      case 'att_url_title':
        return att_url_title;
      case 'att_url_hint':
        return att_url_hint;
      case 'att_url_bad':
        return att_url_bad;
      case 'att_url_note':
        return att_url_note;
      case 'att_n_files':
        return att_n_files;
      case 'att_a11y_photo':
        return att_a11y_photo;
      case 'att_a11y_pdf':
        return att_a11y_pdf;
      case 'att_a11y_of':
        return att_a11y_of;
      case 'att_a11y_remove':
        return att_a11y_remove;
      case 'att_a11y_prev':
        return att_a11y_prev;
      case 'att_a11y_next':
        return att_a11y_next;
      case 'att_a11y_from':
        return att_a11y_from;
      case 'att_a11y_from_on':
        return att_a11y_from_on;
      case 'att_a11y_on':
        return att_a11y_on;
      case 'rec_n_selected':
        return rec_n_selected;
      case 'rec_delete_n_title':
        return rec_delete_n_title;
      case 'rec_delete_n_body':
        return rec_delete_n_body;
      case 'rec_delete_confirm':
        return rec_delete_confirm;
      case 'rec_delete_1_title':
        return rec_delete_1_title;
      case 'rec_edit_title':
        return rec_edit_title;
      case 'rec_changes_saved':
        return rec_changes_saved;
      case 'rec_save_changes':
        return rec_save_changes;
      case 'rec_save_failed':
        return rec_save_failed;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class SettingsStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const SettingsStrings(this._parent);
  String get trust_private => "Private by default";
  String get trust_offline => "Works offline";
  String get trust_device => "Yours, always";
  String get add_photo => "Add a photo";
  String get add_member => "Add family member";
  String choose_lang(Gender gender) => "Choose language";
  String get choose_country => "Where are you now?";
  String get travel_help => "Set your location so Balsm shows local emergency numbers and care info while you travel.";
  String get lang_full => "Full support";
  String get lang_beta => "Beta";
  String get home_country => "Home";
  String get add_record => "Add record";
  String get na_not_available => "Not available yet";
  String get na_notify_me => "Notify me when available";
  String get na_status_support => "Service status & support";
  String get cal_months => "January|February|March|April|May|June|July|August|September|October|November|December";
  String get cal_months_short => "JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC";
  String get cal_weekdays => "Su|Mo|Tu|We|Th|Fr|Sa";
  String get cal_months_abbr => "Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'trust_private':
        return trust_private;
      case 'trust_offline':
        return trust_offline;
      case 'trust_device':
        return trust_device;
      case 'add_photo':
        return add_photo;
      case 'add_member':
        return add_member;
      case 'choose_lang':
        return choose_lang;
      case 'choose_country':
        return choose_country;
      case 'travel_help':
        return travel_help;
      case 'lang_full':
        return lang_full;
      case 'lang_beta':
        return lang_beta;
      case 'home_country':
        return home_country;
      case 'add_record':
        return add_record;
      case 'na_not_available':
        return na_not_available;
      case 'na_notify_me':
        return na_notify_me;
      case 'na_status_support':
        return na_status_support;
      case 'cal_months':
        return cal_months;
      case 'cal_months_short':
        return cal_months_short;
      case 'cal_weekdays':
        return cal_weekdays;
      case 'cal_months_abbr':
        return cal_months_abbr;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class StorageStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const StorageStrings(this._parent);
  String get store_delete_rec => "Delete record";
  String get store_delete_rec_h =>
      "This permanently deletes the record and its attachment from this device. It cannot be undone.";
  String get store_deleted_rec => "Record deleted";
  String get store_manage => "Manage storage";
  String get storage => "Storage & cloud";
  String get cat_records => "Medical records";
  String get cat_labs => "Lab tests";
  String get cat_scans => "Scans and X-rays";
  String get cat_reports => "Reports and visit notes";
  String get cat_rx => "Prescriptions";
  String get cat_meds => "Medicines and doses";
  String get cat_vitals => "Vitals and readings";
  String get cat_checkins => "Check-ins and symptoms";
  String get cat_home => "Home cloud";
  String get cat_medical => "Medical profile";
  String get cat_care => "Care team";
  String get cat_appts => "Appointments";
  String get store_all_data => "All your data";
  String get store_all_applies => "Applies to every category";
  String get store_all_data_back => "All data";
  String get store_intro => "Your journal stays on this device.";
  String get store_accounts => "Cloud accounts";
  String get store_your_data => "Your data";
  String get store_this_device_sub => "Always kept here. Works offline.";
  String get store_this_device => "This device";
  String get store_backed_here => "Backed up here with all your data";
  String get store_pending_here => "Goes here in the next backup, with all your data";
  String get store_stopped_here => "Backup has stopped here";
  String store_backed_when(String when) => "Last backup: $when";
  String get store_stored_in => "Stored in";
  String get store_connect => "Connect";
  String get store_disconnect => "Disconnect";
  String get store_not_connected => "Not connected";
  String get store_device => "Device";
  String get store_device_only_sum => "This device only";
  String store_device_plus(String target) => "Device + $target";
  String store_device_backup_in(String target) => "Device · backup in $target";
  String store_device_plus_n(int n) => "Device + ${_plural(n, one: '1 cloud', other: '$n clouds')}";
  String store_places(int n) => "${_plural(n, one: '1 place', other: '$n places')}";
  String get store_where => "Where it’s stored";
  String get store_loc_label => "Stored on";
  String get store_encrypted_note => "Before anything leaves this device, it is locked. You choose where it goes.";
  String get usage_lab => "Lab tests";
  String get usage_scans => "Scans";
  String get usage_reports => "Reports";
  String get usage_rx => "Prescriptions";
  String get usage_care => "Care team files";
  String get usage_checkin => "Check-in photos";
  String get usage_health => "Health data";
  String get usage_other => "Other";
  String usage_kb(String n) => "$n KB";
  String usage_mb(String n) => "$n MB";
  String usage_gb(String n) => "$n GB";
  String usage_tb(String n) => "$n TB";
  String get store_whole_journal =>
      "Backup copies your whole journal as one encrypted file, so a cloud is on or off for everything, not per category.";
  String get store_local => "On this device";
  String get store_icloud => "iCloud";
  String get store_gdrive => "Google Drive";
  String get store_balsm_cloud => "Balsm Cloud";
  String get store_local_only => "Local only";
  String get store_backed => "Backed up";
  String get store_choose_help =>
      "Only local storage is available right now. iCloud, Google Drive, and Balsm Cloud are all coming later.";
  String get store_coming_soon => "Coming soon";
  String get store_available_soon => "Available soon";
  String get store_care_cloud_on => "On — your care team is kept in Balsm Cloud too";
  String get store_care_cloud_off => "Off — your care team stays on this device";
  String get store_care_cloud_note =>
      "Your care team is saved in Balsm Cloud. You keep it if you lose your device. If you turn this off, new changes stay on this device. Data already in the cloud stays.";
  String store_connecting(String target) => "Connecting to $target…";
  String get store_migrating => "Migrating";
  String get store_synced_done => "All saved";
  String get store_sync_now => "just now";
  String get store_backup_intro =>
      "Your journal is backed up as one end-to-end encrypted copy in your own cloud. Balsm can never read it.";
  String get store_connecting_sub => "Backup will start automatically.";
  String get store_restore => "Restore";
  String store_kept(String target) => "Your backup in $target is kept";
  String get store_settings_row => "Backup settings";
  String get store_care_cloud_title => "Care team in Balsm Cloud";
  String get ov_phone => "Space on this device";
  String get ov_by_profile => "Show by profile";
  String get ov_profile_note => "Files only. Health data is kept together for all profiles.";
  String get ov_used_by_balsm => "used by Balsm";
  String ov_in(String cloud) => "In $cloud";
  String get ov_backup_caption => "Balsm backup";
  String ov_backup_note(String date) =>
      "Last backup: $date. Packed and locked, so a little smaller than on the device.";
  String get ov_backup_note_nodate => "Packed and locked, so a little smaller than on the device.";
  String get ov_icloud_note =>
      "iCloud manages its own space. To see how much is left, open Settings › your name › iCloud.";
  String ov_quota_of(String cloud, String used, String total) => "$cloud space: $used of $total used";
  String ov_quota_used(String cloud, String used) => "$cloud space: $used used";
  String ov_legend_backup(String size) => "Balsm backup · $size";
  String get ov_legend_other => "Other files in Drive";
  String ov_legend_free(String size) => "Free · $size";
  String get ov_from_google => "Space numbers come straight from Google.";
  String get sync_what => "What’s backed up";
  String get pd_title => "Profiles and data";
  String get pd_intro => "Your backup has every profile and all its data.";
  String get pd_intro_next => "The next backup will have every profile and all its data.";
  String get pd_save_location => "Save location";
  String get pd_done => "Done";
  String pd_row_backed(int n) => "${_plural(n, one: 'Your profile is backed up', other: 'All $n profiles backed up')}";
  String pd_row_next(int n) =>
      "${_plural(n, one: 'Your profile goes in the next backup', other: 'All $n profiles go in the next backup')}";
  String pd_row_device(int n) =>
      "${_plural(n, one: 'Your profile is only on this device', other: 'All $n profiles are only on this device')}";
  String get loc_backed => "Backed up";
  String get loc_pending => "In the next backup";
  String get loc_phone => "Only on this device";
  String loc_a11y(String state) => "Where this is kept: $state";
  String get loc_off_sub => "Backup is off. If this device is lost, this goes with it.";
  String get loc_paused_sub =>
      "Backups are paused, so nothing here is being backed up. If this device is lost, this goes with it.";
  String get loc_other_sub =>
      "The backup there was made by another device, or before Balsm was reinstalled here, so nothing here is being backed up. If this device is lost, this goes with it.";
  String loc_signedout_sub(String cloud) =>
      "Signed out of $cloud, so nothing here is being backed up. If this device is lost, this goes with it.";
  String loc_signedout_kept_sub(String cloud, String when) =>
      "Signed out of $cloud, so nothing new is being backed up. Your last backup ($when) stays in your account.";
  String get loc_care_sub => "Your care team syncs here too, so it survives a lost device.";
  String get loc_settings => "Backup settings";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'store_delete_rec':
        return store_delete_rec;
      case 'store_delete_rec_h':
        return store_delete_rec_h;
      case 'store_deleted_rec':
        return store_deleted_rec;
      case 'store_manage':
        return store_manage;
      case 'storage':
        return storage;
      case 'cat_records':
        return cat_records;
      case 'cat_labs':
        return cat_labs;
      case 'cat_scans':
        return cat_scans;
      case 'cat_reports':
        return cat_reports;
      case 'cat_rx':
        return cat_rx;
      case 'cat_meds':
        return cat_meds;
      case 'cat_vitals':
        return cat_vitals;
      case 'cat_checkins':
        return cat_checkins;
      case 'cat_home':
        return cat_home;
      case 'cat_medical':
        return cat_medical;
      case 'cat_care':
        return cat_care;
      case 'cat_appts':
        return cat_appts;
      case 'store_all_data':
        return store_all_data;
      case 'store_all_applies':
        return store_all_applies;
      case 'store_all_data_back':
        return store_all_data_back;
      case 'store_intro':
        return store_intro;
      case 'store_accounts':
        return store_accounts;
      case 'store_your_data':
        return store_your_data;
      case 'store_this_device_sub':
        return store_this_device_sub;
      case 'store_this_device':
        return store_this_device;
      case 'store_backed_here':
        return store_backed_here;
      case 'store_pending_here':
        return store_pending_here;
      case 'store_stopped_here':
        return store_stopped_here;
      case 'store_backed_when':
        return store_backed_when;
      case 'store_stored_in':
        return store_stored_in;
      case 'store_connect':
        return store_connect;
      case 'store_disconnect':
        return store_disconnect;
      case 'store_not_connected':
        return store_not_connected;
      case 'store_device':
        return store_device;
      case 'store_device_only_sum':
        return store_device_only_sum;
      case 'store_device_plus':
        return store_device_plus;
      case 'store_device_backup_in':
        return store_device_backup_in;
      case 'store_device_plus_n':
        return store_device_plus_n;
      case 'store_places':
        return store_places;
      case 'store_where':
        return store_where;
      case 'store_loc_label':
        return store_loc_label;
      case 'store_encrypted_note':
        return store_encrypted_note;
      case 'usage_lab':
        return usage_lab;
      case 'usage_scans':
        return usage_scans;
      case 'usage_reports':
        return usage_reports;
      case 'usage_rx':
        return usage_rx;
      case 'usage_care':
        return usage_care;
      case 'usage_checkin':
        return usage_checkin;
      case 'usage_health':
        return usage_health;
      case 'usage_other':
        return usage_other;
      case 'usage_kb':
        return usage_kb;
      case 'usage_mb':
        return usage_mb;
      case 'usage_gb':
        return usage_gb;
      case 'usage_tb':
        return usage_tb;
      case 'store_whole_journal':
        return store_whole_journal;
      case 'store_local':
        return store_local;
      case 'store_icloud':
        return store_icloud;
      case 'store_gdrive':
        return store_gdrive;
      case 'store_balsm_cloud':
        return store_balsm_cloud;
      case 'store_local_only':
        return store_local_only;
      case 'store_backed':
        return store_backed;
      case 'store_choose_help':
        return store_choose_help;
      case 'store_coming_soon':
        return store_coming_soon;
      case 'store_available_soon':
        return store_available_soon;
      case 'store_care_cloud_on':
        return store_care_cloud_on;
      case 'store_care_cloud_off':
        return store_care_cloud_off;
      case 'store_care_cloud_note':
        return store_care_cloud_note;
      case 'store_connecting':
        return store_connecting;
      case 'store_migrating':
        return store_migrating;
      case 'store_synced_done':
        return store_synced_done;
      case 'store_sync_now':
        return store_sync_now;
      case 'store_backup_intro':
        return store_backup_intro;
      case 'store_connecting_sub':
        return store_connecting_sub;
      case 'store_restore':
        return store_restore;
      case 'store_kept':
        return store_kept;
      case 'store_settings_row':
        return store_settings_row;
      case 'store_care_cloud_title':
        return store_care_cloud_title;
      case 'ov_phone':
        return ov_phone;
      case 'ov_by_profile':
        return ov_by_profile;
      case 'ov_profile_note':
        return ov_profile_note;
      case 'ov_used_by_balsm':
        return ov_used_by_balsm;
      case 'ov_in':
        return ov_in;
      case 'ov_backup_caption':
        return ov_backup_caption;
      case 'ov_backup_note':
        return ov_backup_note;
      case 'ov_backup_note_nodate':
        return ov_backup_note_nodate;
      case 'ov_icloud_note':
        return ov_icloud_note;
      case 'ov_quota_of':
        return ov_quota_of;
      case 'ov_quota_used':
        return ov_quota_used;
      case 'ov_legend_backup':
        return ov_legend_backup;
      case 'ov_legend_other':
        return ov_legend_other;
      case 'ov_legend_free':
        return ov_legend_free;
      case 'ov_from_google':
        return ov_from_google;
      case 'sync_what':
        return sync_what;
      case 'pd_title':
        return pd_title;
      case 'pd_intro':
        return pd_intro;
      case 'pd_intro_next':
        return pd_intro_next;
      case 'pd_save_location':
        return pd_save_location;
      case 'pd_done':
        return pd_done;
      case 'pd_row_backed':
        return pd_row_backed;
      case 'pd_row_next':
        return pd_row_next;
      case 'pd_row_device':
        return pd_row_device;
      case 'loc_backed':
        return loc_backed;
      case 'loc_pending':
        return loc_pending;
      case 'loc_phone':
        return loc_phone;
      case 'loc_a11y':
        return loc_a11y;
      case 'loc_off_sub':
        return loc_off_sub;
      case 'loc_paused_sub':
        return loc_paused_sub;
      case 'loc_other_sub':
        return loc_other_sub;
      case 'loc_signedout_sub':
        return loc_signedout_sub;
      case 'loc_signedout_kept_sub':
        return loc_signedout_kept_sub;
      case 'loc_care_sub':
        return loc_care_sub;
      case 'loc_settings':
        return loc_settings;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class RestoreStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const RestoreStrings(this._parent);
  String get consent_body =>
      "Balsm keeps everything on this device only. If the device is lost or replaced, your records go with it, unless you have a backup.";
  String get consent_accept => "Turn on backup";
  String get consent_decline => "Not now";
  String get entry_restore => "Restore from backup";
  String get entry_finish => "Finish restoring";
  String get title => "Restore from backup";
  String get from_drive => "Restore from Google Drive";
  String get choose => "We found more than one backup. Choose the one to bring back.";
  String get pw_title => "Enter your backup password";
  String get pw_body => "It’s the one you chose when you turned on backup, not your account password.";
  String get pw_label => "Backup password";
  String get pw_wrong => "That password isn't right. Try again.";
  String get go_on => "Continue";
  String get unrecoverable_title => "This backup can't be opened";
  String get unrecoverable_body =>
      "Its key isn't in this device's keychain and it has no password, so nobody can open it, not even Balsm.";
  String get start_fresh => "Start fresh";
  String get newer_title => "Update Balsm first";
  String get newer_body =>
      "This backup was made by a newer version of Balsm. Update the app, then come back to restore it. Nothing will be lost.";
  String space(String size) => "Free up $size on this device, then try again. Nothing on this device was lost.";
  String get busy => "A backup is running — try again in a minute";
  String get blocked_title => "Restore can't continue — please contact support";
  String get blocked_body =>
      "An earlier restore didn't finish, and the data it set aside is kept safe on this device. Our support team can help you continue.";
  String get failed => "The restore didn't finish. Nothing on this device was lost. Try again.";
  String get try_again => "Try again";
  String get stage_manifest => "Opening the backup…";
  String get stage_database => "Restoring your journal…";
  String get stage_files => "Restoring your files…";
  String get done_title => "Everything’s back";
  String get signin_title => "One last step: sign back in";
  String signin_body(String email) =>
      "This backup belongs to $email. Sign in the same way you did before, so your data stays linked to you and backup can start again.";
  String get signin => "Sign in";
  String get cant_signin => "I can't sign in";
  String get keep_title => "Keep your restored data?";
  String get keep_body => "Keep it here as a device-only account, or discard it.";
  String get keep_device => "Keep on this device only";
  String get discard => "Discard";
  String get lock_title => "Lock Balsm on this device";
  String get lock_body =>
      "Your journal is back. The app lock doesn’t come over from your old device, so choose a password to lock it here.";
  String get email_label => "Email";
  String get pw_new => "Password";
  String pw_short(String n) => "At least $n characters";
  String get lock_failed => "Couldn't set up the account on this device. Try again.";
  String get mm_title => "This backup belongs to someone else";
  String get mm_body =>
      "Nothing has been restored yet. Choose what fits, so no one’s records end up in someone else’s profile.";
  String get mm_body_restored =>
      "Nothing has been added to your account yet. Choose what fits, so no one’s records end up in someone else’s profile.";
  String get mm_owner => "Backup owner";
  String get mm_me => "Signed in";
  String get mm_group => "What would you like to do?";
  String mm_signin(String name) => "Sign in as $name";
  String get mm_signin_body => "The usual choice: the data goes back to its owner’s own account.";
  String mm_family(String name) => "Add $name as a family profile here";
  String get mm_family_body => "Only if you look after their care. Their records stay separate, under their name.";
  String get mm_cancel => "Don’t restore";
  String get mm_cancel_body => "The backup stays in the cloud, untouched.";
  String get mm_cancel_body_restored => "It’s removed from this device. The backup stays in the cloud, untouched.";
  String mm_family_warn(String name) =>
      "You’ll be able to see and manage $name’s records. Nothing is added to your own profile, and nothing is merged.";
  String family_done_title(String name) => "$name is now a separate profile";
  String get family_done_body => "Their records are in a profile of their own. Nothing was added to yours.";
  String get family_done_note => "Switch to it from the “Viewing” bar on Home.";
  String get settle_failed => "Couldn't move your restored data. Try again.";
  String get guard_body =>
      "Its records and files will be deleted from this device. You have a backup, but changes made since it aren’t in it.";
  String get guard_remove => "Remove without backing up";
  String get consent_title => "Keep a safe copy of your health records";
  String get consent_p1_t => "Everything, in one place";
  String get consent_p1_b => "Your records, lab tests, scans and prescriptions, with every file you’ve attached.";
  String get consent_p2_t => "Only you can open it";
  String get consent_p2_b => "Not even Apple, Google or Balsm can read it.";
  String get consent_p3_t => "New device? It all comes back";
  String get consent_p3_b => "Sign in and restore your backup in minutes.";
  String get consent_foot => "You can turn it off or delete the backup any time.";
  String get consent_pw_failed =>
      "We couldn't save your backup password, so backup is still off. Try again from Profile › Storage & cloud.";
  String get where_title => "Where should your backup go?";
  String get where_body => "It goes into your own account.";
  String get where_label => "Where to back up";
  String get where_icloud => "In your own Apple account.";
  String get where_drive => "In your own Google account.";
  String get where_balsm => "Coming soon: a copy on Balsm’s servers, locked the same way.";
  String get where_android =>
      "On Android, backups go to Google Drive. Keep your backup password: you need it to restore after you reinstall Balsm on this device. Only a new device set up from your Google backup can skip it.";
  String get offer_title => "Welcome back";
  String get offer_fresh => "Start fresh without it";
  String get offer_restore => "Restore";
  String get offer_note =>
      "If you start fresh, the backup stays in your account and you can restore it later from Profile › Storage & cloud.";
  String get card_title => "Your backup";
  String card_from(String device) => "From $device";
  String get card_locked => "Password-locked";
  String get card_this_phone => "This device";
  String get search_title => "Looking for your backup…";
  String search_in(String target) => "In $target";
  String get pw_hint =>
      "Try the passwords you usually use, and check capital letters. You can keep trying; nothing is lost.";
  String get unlock => "Unlock backup";
  String get forgot => "Forgot the password?";
  String get wrongpw_title => "That password doesn’t open this backup";
  String wrongpw_body(String n) =>
      "You’ve tried $n times. You can keep trying, or start fresh and the backup stays in your account untouched.";
  String get wrongpw_forgot_body =>
      "Balsm never sees it, so it can’t be reset. You can keep trying, or start fresh and the backup stays in your account untouched.";
  String get progress_title => "Bringing your data back…";
  String get progress_body =>
      "Keep Balsm open and your device connected. If anything interrupts, we’ll pick up where we left off.";
  String get progress_records => "Records and health data";
  String get progress_files => "Lab tests, scans and other files";
  String get stop => "Stop";
  String get stop_title => "Stop restoring?";
  String get stop_body =>
      "Restoring can’t stop halfway: your data is being put in place, and it finishes on its own. If anything interrupts, we’ll pick up where we left off.";
  String get stop_note => "We never delete anything without asking you.";
  String get stop_keep => "Keep restoring";
  String done_body(String date) => "We restored your backup from $date.";
  String get none_title => "No backup found";
  String none_body(String target) => "We searched $target and found no Balsm backup. It may be in another account.";
  String get none_note => "“No backup found” means we looked and there really isn’t one here.";
  String get search_other => "Search another account";
  String get nosearch_title => "We couldn’t look for your backup";
  String get nosearch_body =>
      "We couldn’t reach your cloud, so we can’t tell yet whether you have a backup. Check your connection and try again before starting fresh.";
  String get nosearch_note => "This is different from “no backup found”: we weren’t able to look at all.";
  String get fresh_anyway => "Start fresh anyway";
  String get later => "Later";
  String get update_app => "Update Balsm";
  String get damaged_title => "This backup can’t be opened";
  String get damaged_body =>
      "Part of it doesn’t seem to have saved completely. Nothing on this device was changed. If you still have your old device, back up from it again, then try.";
  String get contact_support => "Contact support";
  String get space_title => "Not enough space on this device";
  String get resume_title => "Your restore isn’t finished";
  String get resume_body => "What came back so far is safe. Let’s bring back the rest.";
  String get signin_note => "If you sign in with a different account, we’ll ask before putting the data there.";
  String get guard_title => "Before you remove this account from this device";
  String get guard_backup_first => "Back up now, then remove";
  String get guard_backing_up => "Backing up…";
  String guard_stays(String target) => "The backup stays in $target after removing, and can be restored later.";
  String get guard_backup_failed => "The backup didn’t finish, so nothing was removed. Try again.";
  String get guard_pause_failed => "We couldn't pause your backups, so nothing was removed. Try again.";
  String get forgot_title => "Forgot your Balsm password?";
  String get forgot_body =>
      "To protect your data, Balsm has to be erased from this device to reset it. But you have a backup: restore it right after, and you’ll lose nothing up to your last backup.";
  String get forgot_restore => "Erase Balsm, then restore from backup";
  String get forgot_erase => "Erase Balsm on this device and start fresh";
  String get setup_restore_link => "Restore from a backup";
  String get pick_title => "Where is your backup?";
  String get pick_body =>
      "Google Drive asks only for access to Balsm's backup in your Drive. You don't need a Balsm account.";
  String get pick_icloud => "Your Apple account on this device";
  String get pick_drive => "Your Google account";
  String get detect_card_title => "We found a Balsm backup";
  String detect_card_from(String device, String date) => "from $device, $date";
  String get detect_card_restore => "Restore my journal";
  String get detect_card_note => "We’ll show whose it is once it’s unlocked, before anything is written.";
  String get setup_drive_link => "Backup in Google Drive?";
  String get drive_ask_title => "You may have a Balsm backup in Google Drive";
  String get drive_ask_body =>
      "To check, Google will ask once for your OK to let Balsm open its own backup folder. Balsm can’t see your other files in Drive.";
  String get drive_ask_look => "Look in Google Drive";
  String get skip_now => "Skip for now";
  String found_many(int n) => "We found $n Balsm backups";
  String get found_in_icloud =>
      "In your iCloud. Restore it to bring your journal back to this device. We’ll show whose it is once it’s unlocked.";
  String get found_in_drive =>
      "In Google Drive. Restore it to bring your journal back to this device. We’ll show whose it is once it’s unlocked.";
  String get found_newest => "Newest";
  String get found_skip_note =>
      "Skipping doesn’t delete anything. The backup stays where it is, and you can restore it later from Profile › Storage & cloud.";
  String get declined_title => "Balsm couldn’t look in Google Drive";
  String get declined_body =>
      "Without your OK, we can’t check there. Nothing is lost: if you have a backup, it stays in Google Drive.";
  String get declined_note =>
      "You can try again later from “Restore from a backup” on the Account on this device screen.";
  String get continue_without => "Continue without restoring";
  String get offline_title => "You’re offline";
  String get offline_body => "We couldn’t check for a backup. Connect and try again, or continue without restoring.";
  String unreached_title(String target) => "We couldn’t reach $target";
  String unreached_body(String target) => "$target didn’t answer just now. Try again, or continue without restoring.";
  String get check_note => "This doesn’t mean there’s no backup. We just couldn’t look.";
  String get unlocking_title => "Unlocking your backup…";
  String get unlocking_icloud => "Using your device’s key from iCloud Keychain.";
  String get unlocking_google => "Using your device’s key from your Google account.";
  String whose_title(String name) => "Restore $name’s journal?";
  String get whose_body =>
      "This journal was kept on a device without a Balsm account. Check it’s yours before restoring it.";
  String get whose_on_phone => "On a device only";
  String get whose_note => "There’s nothing in Balsm on this device yet, so nothing will be replaced.";
  String get whose_restore => "Restore this journal";
  String get whose_fresh => "Start fresh instead";
  String get choose_another => "Choose another backup";
  String get owned_title => "This backup belongs to a Balsm account";
  String get owned_body =>
      "It was made by an account that signs in to Balsm. To keep that person’s records safe, it can only be restored after signing in to that account.";
  String get owned_account => "Balsm account";
  String get owned_note => "Nothing was restored and nothing changed on this device.";
  String get owned_signin => "Sign in to that account";
  String get lock_from => "From the backup · on this device only";
  String get lock_pw_label => "Password to lock the app";
  String get lock_note => "This isn’t your backup password. It only locks the app on this device.";
  String get lock_open => "Open Balsm";
  String get card_title_other => "Backup";
  String get si_title_one => "Restore your backup?";
  String get si_title_many => "Choose a backup to restore";
  String si_body_one(String email) => "We found a backup for $email. Restore it to bring back your journal and files.";
  String get si_body_one_plain =>
      "We found a backup for your account. Restore it to bring back your journal and files.";
  String get si_body_many => "We found more than one backup for your account. The newest is selected.";
  String get si_hidden_others =>
      "There’s another backup in the same cloud that belongs to someone else’s account, so it isn’t shown here.";
  String get si_drive_link => "Backup in Google Drive? Look there";
  String get si_drive_title => "Your backup may be in Google Drive";
  String get si_declined_note => "You can look later from Profile › Storage & cloud › Restore from a backup.";
  String get si_slow => "This is taking longer than usual.";
  String get si_continue_waiting => "Continue without waiting";
  String get si_keep_looking => "We’ll keep looking and tell you on Home if we find one.";
  String get si_offline_body =>
      "We couldn’t check for a backup. Connect and try again, or continue: we’ll check once you’re back online and tell you if we find one.";
  String si_unreached_body(String target) =>
      "$target didn’t answer just now. Try again, or continue and we’ll keep trying in the background.";
  String get later_title => "We found your backup";
  String later_body(String device, String date) => "From $device, $date. Restore it to bring your journal back.";
  String later_body_date(String date) => "From $date. Restore it to bring your journal back.";
  String get not_now => "Not now";
  String get list_title => "Restore from a backup";
  String list_yours(String target) => "Your backups in $target";
  String get list_others => "Other backups in the same cloud";
  String get list_other_title => "Another account’s backup";
  String list_other_body(String what) => "$what. Opens only as a separate profile, never mixed into yours.";
  String get list_elsewhere => "Somewhere else";
  String get list_look_drive => "Look in Google Drive";
  String get list_look_drive_body => "For backups made on a device that used Google Drive";
  String get list_drive_none => "No backups in Google Drive";
  String get list_drive_none_body => "We looked in your Google Drive";
  String get list_safe => "Restoring never removes anything without asking";
  String get onto_title => "This device already has your journal";
  String get onto_body => "Choose how to restore the backup. Nothing changes until you choose.";
  String get onto_replace => "Replace this device’s journal";
  String onto_replace_body(String date) =>
      "The backup from $date takes the place of what’s on this device. Anything added after that is removed.";
  String onto_ack(String date) => "I understand anything added after $date will be removed from this device";
  String sep_title(String name) => "This is $name’s backup";
  String get sep_body =>
      "It belongs to another Balsm account. You can add it as a separate family profile, kept apart from your own journal. It’s never mixed into yours.";
  String get sep_tag => "Separate profile";
  String get sep_add => "Add as a separate profile";
  String get slow_note => "Your connection is slow. Wi-Fi will speed it up. Keep Balsm open and it carries on.";
  String get paused_title => "Waiting for the internet…";
  String get paused_body =>
      "The restore paused because the connection dropped. It carries on by itself when you’re back online. Nothing on this device is lost.";
  String get try_now => "Try now";
  String get stop_later => "Stop and finish later";
  String get stop_paused_body => "Nothing on this device is lost. You can finish later from Profile › Storage & cloud.";
  String done_list(String date) => "We restored your backup from $date. Here’s what came back:";
  String get done_list_plain => "Here’s what came back:";
  String done_profiles(int n, int family) =>
      "${_plural(family, zero: 'Your profile', one: '2 profiles: you and 1 family member', other: '$n profiles: you and $family family members')}";
  String done_records(int n) => "${_plural(n, one: '1 record', other: '$n records')}";
  String done_files(int n) => "${_plural(n, one: '1 attached file', other: '$n attached files')}";
  String done_meds(int n) =>
      "${_plural(n, one: '1 medicine with its dose history', other: '$n medicines with their dose history')}";
  String get done_rest => "Getting the rest ready";
  String done_backup_on(String target) => "Backup carries on to $target";
  String get done_backup_on_body => "From this device, from now on";
  String get launch_title => "Let’s finish restoring your backup";
  String get launch_body =>
      "Last time, the restore stopped before it finished. Everything that came back is safe on this device.";
  String get launch_continue => "Continue restoring";
  String get onto_how => "How to restore";
  String get onto_add => "Add what’s missing (recommended)";
  String get onto_add_body => "Keeps everything on this device and brings back anything only the backup has.";
  String get onto_saved_note =>
      "Before replacing, we save a copy of this device as it is now to your backup history, so you can undo.";
  String get onto_unsaved_note =>
      "Backup is off on this device, so no copy of it is saved first. Replacing can’t be undone.";
  String get saving_first => "Saving a copy of this device first…";
  String get saving_first_body => "So you can undo the replace from your backup history.";
  String get save_failed_title => "We couldn’t save this device first";
  String get save_failed_body => "Without that copy, replacing can’t be undone. Try again, or replace without a copy.";
  String get replace_without_copy => "Replace without a copy";
  String get forgotpw_title => "Forgot your backup password?";
  String get forgotpw_body => "Balsm never sees this password, so we can’t reset it or open the backup for you.";
  String get use_key => "Use your recovery key";
  String get use_key_sub => "If you saved one when you turned on backup";
  String get try_pw => "Try the password again";
  String get try_pw_sub => "There’s no limit, and nothing is lost";
  String forgotpw_note_key(String target) =>
      "Without the password or the recovery key, nobody can open this backup, not even Balsm. It stays in $target until you delete it.";
  String forgotpw_note(String target) =>
      "Without the password, nobody can open this backup, not even Balsm. It stays in $target until you delete it.";
  String get fresh_note =>
      "Starting fresh doesn’t delete the old backup. We’ll ask before a new backup ever takes its place.";
  String get key_title => "Enter your recovery key";
  String get key_body =>
      "Your old device’s key didn’t reach this one, for example after moving between iPhone and Android. Enter the 24-character recovery key you saved.";
  String get key_label => "Recovery key";
  String get key_hint => "Dashes, spaces and lower case don’t matter.";
  String get key_unlock => "Unlock backup";
  String get key_wrong => "That key doesn’t open this backup. Check each group.";
  String get version_gone => "That copy is no longer in the backup";
  String get version_missing => "We couldn’t find this device’s backup. Try again in a moment.";
  String get launch_note => "“Later” keeps what’s back. We’ll remind you on Home.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'consent_body':
        return consent_body;
      case 'consent_accept':
        return consent_accept;
      case 'consent_decline':
        return consent_decline;
      case 'entry_restore':
        return entry_restore;
      case 'entry_finish':
        return entry_finish;
      case 'title':
        return title;
      case 'from_drive':
        return from_drive;
      case 'choose':
        return choose;
      case 'pw_title':
        return pw_title;
      case 'pw_body':
        return pw_body;
      case 'pw_label':
        return pw_label;
      case 'pw_wrong':
        return pw_wrong;
      case 'go_on':
        return go_on;
      case 'unrecoverable_title':
        return unrecoverable_title;
      case 'unrecoverable_body':
        return unrecoverable_body;
      case 'start_fresh':
        return start_fresh;
      case 'newer_title':
        return newer_title;
      case 'newer_body':
        return newer_body;
      case 'space':
        return space;
      case 'busy':
        return busy;
      case 'blocked_title':
        return blocked_title;
      case 'blocked_body':
        return blocked_body;
      case 'failed':
        return failed;
      case 'try_again':
        return try_again;
      case 'stage_manifest':
        return stage_manifest;
      case 'stage_database':
        return stage_database;
      case 'stage_files':
        return stage_files;
      case 'done_title':
        return done_title;
      case 'signin_title':
        return signin_title;
      case 'signin_body':
        return signin_body;
      case 'signin':
        return signin;
      case 'cant_signin':
        return cant_signin;
      case 'keep_title':
        return keep_title;
      case 'keep_body':
        return keep_body;
      case 'keep_device':
        return keep_device;
      case 'discard':
        return discard;
      case 'lock_title':
        return lock_title;
      case 'lock_body':
        return lock_body;
      case 'email_label':
        return email_label;
      case 'pw_new':
        return pw_new;
      case 'pw_short':
        return pw_short;
      case 'lock_failed':
        return lock_failed;
      case 'mm_title':
        return mm_title;
      case 'mm_body':
        return mm_body;
      case 'mm_body_restored':
        return mm_body_restored;
      case 'mm_owner':
        return mm_owner;
      case 'mm_me':
        return mm_me;
      case 'mm_group':
        return mm_group;
      case 'mm_signin':
        return mm_signin;
      case 'mm_signin_body':
        return mm_signin_body;
      case 'mm_family':
        return mm_family;
      case 'mm_family_body':
        return mm_family_body;
      case 'mm_cancel':
        return mm_cancel;
      case 'mm_cancel_body':
        return mm_cancel_body;
      case 'mm_cancel_body_restored':
        return mm_cancel_body_restored;
      case 'mm_family_warn':
        return mm_family_warn;
      case 'family_done_title':
        return family_done_title;
      case 'family_done_body':
        return family_done_body;
      case 'family_done_note':
        return family_done_note;
      case 'settle_failed':
        return settle_failed;
      case 'guard_body':
        return guard_body;
      case 'guard_remove':
        return guard_remove;
      case 'consent_title':
        return consent_title;
      case 'consent_p1_t':
        return consent_p1_t;
      case 'consent_p1_b':
        return consent_p1_b;
      case 'consent_p2_t':
        return consent_p2_t;
      case 'consent_p2_b':
        return consent_p2_b;
      case 'consent_p3_t':
        return consent_p3_t;
      case 'consent_p3_b':
        return consent_p3_b;
      case 'consent_foot':
        return consent_foot;
      case 'consent_pw_failed':
        return consent_pw_failed;
      case 'where_title':
        return where_title;
      case 'where_body':
        return where_body;
      case 'where_label':
        return where_label;
      case 'where_icloud':
        return where_icloud;
      case 'where_drive':
        return where_drive;
      case 'where_balsm':
        return where_balsm;
      case 'where_android':
        return where_android;
      case 'offer_title':
        return offer_title;
      case 'offer_fresh':
        return offer_fresh;
      case 'offer_restore':
        return offer_restore;
      case 'offer_note':
        return offer_note;
      case 'card_title':
        return card_title;
      case 'card_from':
        return card_from;
      case 'card_locked':
        return card_locked;
      case 'card_this_phone':
        return card_this_phone;
      case 'search_title':
        return search_title;
      case 'search_in':
        return search_in;
      case 'pw_hint':
        return pw_hint;
      case 'unlock':
        return unlock;
      case 'forgot':
        return forgot;
      case 'wrongpw_title':
        return wrongpw_title;
      case 'wrongpw_body':
        return wrongpw_body;
      case 'wrongpw_forgot_body':
        return wrongpw_forgot_body;
      case 'progress_title':
        return progress_title;
      case 'progress_body':
        return progress_body;
      case 'progress_records':
        return progress_records;
      case 'progress_files':
        return progress_files;
      case 'stop':
        return stop;
      case 'stop_title':
        return stop_title;
      case 'stop_body':
        return stop_body;
      case 'stop_note':
        return stop_note;
      case 'stop_keep':
        return stop_keep;
      case 'done_body':
        return done_body;
      case 'none_title':
        return none_title;
      case 'none_body':
        return none_body;
      case 'none_note':
        return none_note;
      case 'search_other':
        return search_other;
      case 'nosearch_title':
        return nosearch_title;
      case 'nosearch_body':
        return nosearch_body;
      case 'nosearch_note':
        return nosearch_note;
      case 'fresh_anyway':
        return fresh_anyway;
      case 'later':
        return later;
      case 'update_app':
        return update_app;
      case 'damaged_title':
        return damaged_title;
      case 'damaged_body':
        return damaged_body;
      case 'contact_support':
        return contact_support;
      case 'space_title':
        return space_title;
      case 'resume_title':
        return resume_title;
      case 'resume_body':
        return resume_body;
      case 'signin_note':
        return signin_note;
      case 'guard_title':
        return guard_title;
      case 'guard_backup_first':
        return guard_backup_first;
      case 'guard_backing_up':
        return guard_backing_up;
      case 'guard_stays':
        return guard_stays;
      case 'guard_backup_failed':
        return guard_backup_failed;
      case 'guard_pause_failed':
        return guard_pause_failed;
      case 'forgot_title':
        return forgot_title;
      case 'forgot_body':
        return forgot_body;
      case 'forgot_restore':
        return forgot_restore;
      case 'forgot_erase':
        return forgot_erase;
      case 'setup_restore_link':
        return setup_restore_link;
      case 'pick_title':
        return pick_title;
      case 'pick_body':
        return pick_body;
      case 'pick_icloud':
        return pick_icloud;
      case 'pick_drive':
        return pick_drive;
      case 'detect_card_title':
        return detect_card_title;
      case 'detect_card_from':
        return detect_card_from;
      case 'detect_card_restore':
        return detect_card_restore;
      case 'detect_card_note':
        return detect_card_note;
      case 'setup_drive_link':
        return setup_drive_link;
      case 'drive_ask_title':
        return drive_ask_title;
      case 'drive_ask_body':
        return drive_ask_body;
      case 'drive_ask_look':
        return drive_ask_look;
      case 'skip_now':
        return skip_now;
      case 'found_many':
        return found_many;
      case 'found_in_icloud':
        return found_in_icloud;
      case 'found_in_drive':
        return found_in_drive;
      case 'found_newest':
        return found_newest;
      case 'found_skip_note':
        return found_skip_note;
      case 'declined_title':
        return declined_title;
      case 'declined_body':
        return declined_body;
      case 'declined_note':
        return declined_note;
      case 'continue_without':
        return continue_without;
      case 'offline_title':
        return offline_title;
      case 'offline_body':
        return offline_body;
      case 'unreached_title':
        return unreached_title;
      case 'unreached_body':
        return unreached_body;
      case 'check_note':
        return check_note;
      case 'unlocking_title':
        return unlocking_title;
      case 'unlocking_icloud':
        return unlocking_icloud;
      case 'unlocking_google':
        return unlocking_google;
      case 'whose_title':
        return whose_title;
      case 'whose_body':
        return whose_body;
      case 'whose_on_phone':
        return whose_on_phone;
      case 'whose_note':
        return whose_note;
      case 'whose_restore':
        return whose_restore;
      case 'whose_fresh':
        return whose_fresh;
      case 'choose_another':
        return choose_another;
      case 'owned_title':
        return owned_title;
      case 'owned_body':
        return owned_body;
      case 'owned_account':
        return owned_account;
      case 'owned_note':
        return owned_note;
      case 'owned_signin':
        return owned_signin;
      case 'lock_from':
        return lock_from;
      case 'lock_pw_label':
        return lock_pw_label;
      case 'lock_note':
        return lock_note;
      case 'lock_open':
        return lock_open;
      case 'card_title_other':
        return card_title_other;
      case 'si_title_one':
        return si_title_one;
      case 'si_title_many':
        return si_title_many;
      case 'si_body_one':
        return si_body_one;
      case 'si_body_one_plain':
        return si_body_one_plain;
      case 'si_body_many':
        return si_body_many;
      case 'si_hidden_others':
        return si_hidden_others;
      case 'si_drive_link':
        return si_drive_link;
      case 'si_drive_title':
        return si_drive_title;
      case 'si_declined_note':
        return si_declined_note;
      case 'si_slow':
        return si_slow;
      case 'si_continue_waiting':
        return si_continue_waiting;
      case 'si_keep_looking':
        return si_keep_looking;
      case 'si_offline_body':
        return si_offline_body;
      case 'si_unreached_body':
        return si_unreached_body;
      case 'later_title':
        return later_title;
      case 'later_body':
        return later_body;
      case 'later_body_date':
        return later_body_date;
      case 'not_now':
        return not_now;
      case 'list_title':
        return list_title;
      case 'list_yours':
        return list_yours;
      case 'list_others':
        return list_others;
      case 'list_other_title':
        return list_other_title;
      case 'list_other_body':
        return list_other_body;
      case 'list_elsewhere':
        return list_elsewhere;
      case 'list_look_drive':
        return list_look_drive;
      case 'list_look_drive_body':
        return list_look_drive_body;
      case 'list_drive_none':
        return list_drive_none;
      case 'list_drive_none_body':
        return list_drive_none_body;
      case 'list_safe':
        return list_safe;
      case 'onto_title':
        return onto_title;
      case 'onto_body':
        return onto_body;
      case 'onto_replace':
        return onto_replace;
      case 'onto_replace_body':
        return onto_replace_body;
      case 'onto_ack':
        return onto_ack;
      case 'sep_title':
        return sep_title;
      case 'sep_body':
        return sep_body;
      case 'sep_tag':
        return sep_tag;
      case 'sep_add':
        return sep_add;
      case 'slow_note':
        return slow_note;
      case 'paused_title':
        return paused_title;
      case 'paused_body':
        return paused_body;
      case 'try_now':
        return try_now;
      case 'stop_later':
        return stop_later;
      case 'stop_paused_body':
        return stop_paused_body;
      case 'done_list':
        return done_list;
      case 'done_list_plain':
        return done_list_plain;
      case 'done_profiles':
        return done_profiles;
      case 'done_records':
        return done_records;
      case 'done_files':
        return done_files;
      case 'done_meds':
        return done_meds;
      case 'done_rest':
        return done_rest;
      case 'done_backup_on':
        return done_backup_on;
      case 'done_backup_on_body':
        return done_backup_on_body;
      case 'launch_title':
        return launch_title;
      case 'launch_body':
        return launch_body;
      case 'launch_continue':
        return launch_continue;
      case 'onto_how':
        return onto_how;
      case 'onto_add':
        return onto_add;
      case 'onto_add_body':
        return onto_add_body;
      case 'onto_saved_note':
        return onto_saved_note;
      case 'onto_unsaved_note':
        return onto_unsaved_note;
      case 'saving_first':
        return saving_first;
      case 'saving_first_body':
        return saving_first_body;
      case 'save_failed_title':
        return save_failed_title;
      case 'save_failed_body':
        return save_failed_body;
      case 'replace_without_copy':
        return replace_without_copy;
      case 'forgotpw_title':
        return forgotpw_title;
      case 'forgotpw_body':
        return forgotpw_body;
      case 'use_key':
        return use_key;
      case 'use_key_sub':
        return use_key_sub;
      case 'try_pw':
        return try_pw;
      case 'try_pw_sub':
        return try_pw_sub;
      case 'forgotpw_note_key':
        return forgotpw_note_key;
      case 'forgotpw_note':
        return forgotpw_note;
      case 'fresh_note':
        return fresh_note;
      case 'key_title':
        return key_title;
      case 'key_body':
        return key_body;
      case 'key_label':
        return key_label;
      case 'key_hint':
        return key_hint;
      case 'key_unlock':
        return key_unlock;
      case 'key_wrong':
        return key_wrong;
      case 'version_gone':
        return version_gone;
      case 'version_missing':
        return version_missing;
      case 'launch_note':
        return launch_note;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class MapPacksStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const MapPacksStrings(this._parent);
  String get title => "Offline maps";
  String get not_downloaded => "Not downloaded";
  String get downloaded => "Downloaded";
  String get update_available => "Update available";
  String failed(Gender gender) => "Couldn't download. Try again.";
  String get download => "Download";
  String get update => "Update";
  String get retry => "Retry";
  String get delete => "Delete";
  String get cancel => "Cancel";
  String get offline_notice => "Couldn't check for updates — showing what's already downloaded.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'not_downloaded':
        return not_downloaded;
      case 'downloaded':
        return downloaded;
      case 'update_available':
        return update_available;
      case 'failed':
        return failed;
      case 'download':
        return download;
      case 'update':
        return update;
      case 'retry':
        return retry;
      case 'delete':
        return delete;
      case 'cancel':
        return cancel;
      case 'offline_notice':
        return offline_notice;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class OfflineStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const OfflineStrings(this._parent);
  String get go_title => "Go online";
  String get go_help => "We'll send a code to your email to verify it. Your data stays on this device.";
  String get go_help_backup =>
      "We'll send a code to your email to verify it. Your data stays on this device, and in your own cloud if you turn on backup.";
  String get go_send => "Send code";
  String go_code_help(Gender gender) => "Enter the 6-digit code we sent to";
  String go_verify(Gender gender) => "Verify and go online";
  String go_done_title(Gender gender) => "You're online";
  String get go_done_help =>
      "Email verified. Your account is now on Balsm and your password can be recovered. Your health data stays on this device.";
  String get go_done_help_backup =>
      "Email verified. Your account is now on Balsm and your password can be recovered. Your health data stays on this device, and in your own cloud if you turn on backup.";
  String get go_done => "Done";
  String get go_row => "Go online";
  String get go_row_sub => "Verify your email to recover your password and use sharing";
  String go_cloud_pill(Gender gender) => "Go online";
  String go_failed(Gender gender) => "Couldn't go online right now. Try again.";
  String get merge_title => "This email already has a Balsm account";
  String merge_help(Gender gender) =>
      "You're signed in to that account. Choose what to do with the data on this phone.";
  String get merge_btn => "Add this phone's data to my account";
  String get merge_note =>
      "Your account keeps its current password. The password you set on this phone is no longer used.";
  String get discard_btn => "Delete Balsm data on this phone";
  String get discard_confirm_title => "Delete Balsm data on this phone?";
  String get discard_confirm_body =>
      "Everything you added while offline on this phone will be deleted. This can't be undone.";
  String get discard_confirm_btn => "Delete";
  String merge_failed(Gender gender) => "Couldn't finish. Try again.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'go_title':
        return go_title;
      case 'go_help':
        return go_help;
      case 'go_help_backup':
        return go_help_backup;
      case 'go_send':
        return go_send;
      case 'go_code_help':
        return go_code_help;
      case 'go_verify':
        return go_verify;
      case 'go_done_title':
        return go_done_title;
      case 'go_done_help':
        return go_done_help;
      case 'go_done_help_backup':
        return go_done_help_backup;
      case 'go_done':
        return go_done;
      case 'go_row':
        return go_row;
      case 'go_row_sub':
        return go_row_sub;
      case 'go_cloud_pill':
        return go_cloud_pill;
      case 'go_failed':
        return go_failed;
      case 'merge_title':
        return merge_title;
      case 'merge_help':
        return merge_help;
      case 'merge_btn':
        return merge_btn;
      case 'merge_note':
        return merge_note;
      case 'discard_btn':
        return discard_btn;
      case 'discard_confirm_title':
        return discard_confirm_title;
      case 'discard_confirm_body':
        return discard_confirm_body;
      case 'discard_confirm_btn':
        return discard_confirm_btn;
      case 'merge_failed':
        return merge_failed;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class UpdateStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const UpdateStrings(this._parent);
  String get upd_eyebrow_new => "New version";
  String get upd_eyebrow_required => "Required update";
  String upd_available_t(String app) => "$app has an update";
  String get upd_available_b => "Your data stays on your device while you update.";
  String upd_required_t(String app) => "Update $app to continue";
  String get upd_required_b => "This version is needed to keep Balsm working securely.";
  String get upd_current => "Current";
  String get upd_new => "New";
  String get upd_whats_new => "What’s new";
  String get upd_now => "Update now";
  String get upd_skip => "Skip this version";
  String get upd_full_notes => "All changes";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'upd_eyebrow_new':
        return upd_eyebrow_new;
      case 'upd_eyebrow_required':
        return upd_eyebrow_required;
      case 'upd_available_t':
        return upd_available_t;
      case 'upd_available_b':
        return upd_available_b;
      case 'upd_required_t':
        return upd_required_t;
      case 'upd_required_b':
        return upd_required_b;
      case 'upd_current':
        return upd_current;
      case 'upd_new':
        return upd_new;
      case 'upd_whats_new':
        return upd_whats_new;
      case 'upd_now':
        return upd_now;
      case 'upd_skip':
        return upd_skip;
      case 'upd_full_notes':
        return upd_full_notes;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class WebStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const WebStrings(this._parent);
  String other_tab_t(String app) => "$app is open in another tab";
  String get other_tab_b =>
      "To keep your data safe, it can be open in one tab at a time. Close the other tab, then try again.";
  String get other_tab_retry => "Try again";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'other_tab_t':
        return other_tab_t;
      case 'other_tab_b':
        return other_tab_b;
      case 'other_tab_retry':
        return other_tab_retry;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class VaccStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const VaccStrings(this._parent);
  String get title => "Vaccinations";
  String get add => "Add vaccination";
  String get empty_t => "No vaccinations recorded yet";
  String empty_b(Gender gender) => "Copy the doses from your paper vaccination card. Set the next dose date yourself.";
  String get next_dose => "Next dose";
  String dose(int n) => "Dose $n";
  String in_days(int n) => "${_plural(n, one: 'in 1 day', other: 'in $n days')}";
  String get past_due => "Past due, not yet recorded";
  String was_due(String date) => "Was due $date";
  String get due_today => "due today";
  String days_ago(int n) => "${_plural(n, one: '1 day ago', other: '$n days ago')}";
  String get record => "Record";
  String get given => "Given";
  String get f_name => "Vaccine name";
  String get f_name_ph => "As written on the vaccination card";
  String get f_dose => "Dose number";
  String get f_date => "Date given";
  String get f_clinic => "Where it was given";
  String get f_clinic_ph => "e.g. your local health center";
  String get f_next => "Next dose due";
  String get optional => "Optional";
  String f_next_hint(Gender gender) => "Set it yourself, from the vaccination card or your doctor's advice.";
  String get f_next_clear => "Clear";
  String get save => "Save vaccination";
  String get edit_t => "Edit vaccination";
  String get save_changes => "Save changes";
  String get delete => "Delete this vaccination";
  String get delete_t => "Delete this vaccination?";
  String get delete_b => "It will be removed from the vaccination record on this phone.";
  String tile_next(String date) => "Next dose $date";
  String recorded_n(int n) => "${_plural(n, one: '1 recorded', other: '$n recorded')}";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'add':
        return add;
      case 'empty_t':
        return empty_t;
      case 'empty_b':
        return empty_b;
      case 'next_dose':
        return next_dose;
      case 'dose':
        return dose;
      case 'in_days':
        return in_days;
      case 'past_due':
        return past_due;
      case 'was_due':
        return was_due;
      case 'due_today':
        return due_today;
      case 'days_ago':
        return days_ago;
      case 'record':
        return record;
      case 'given':
        return given;
      case 'f_name':
        return f_name;
      case 'f_name_ph':
        return f_name_ph;
      case 'f_dose':
        return f_dose;
      case 'f_date':
        return f_date;
      case 'f_clinic':
        return f_clinic;
      case 'f_clinic_ph':
        return f_clinic_ph;
      case 'f_next':
        return f_next;
      case 'optional':
        return optional;
      case 'f_next_hint':
        return f_next_hint;
      case 'f_next_clear':
        return f_next_clear;
      case 'save':
        return save;
      case 'edit_t':
        return edit_t;
      case 'save_changes':
        return save_changes;
      case 'delete':
        return delete;
      case 'delete_t':
        return delete_t;
      case 'delete_b':
        return delete_b;
      case 'tile_next':
        return tile_next;
      case 'recorded_n':
        return recorded_n;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class GrowthStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const GrowthStrings(this._parent);
  String get title => "Growth";
  String get weight => "Weight (kg)";
  String get height => "Height (cm)";
  String get date => "Date";
  String get add => "Add entry";
  String get entries => "Entries";
  String get empty => "No entries yet.";
  String kg(String v) => "$v kg";
  String cm(String v) => "$v cm";
  String invalid(Gender gender) => "Check the numbers: weight 0.2–300 kg, height 20–250 cm.";
  String tile_last(String date) => "Last entry $date";
  String get tile_empty => "No entries yet";
  String get editing => "Editing entry";
  String get save_changes => "Save changes";
  String get cancel_edit => "Cancel editing";
  String tap_hint(Gender gender) => "Tap an entry to edit it.";
  String get a11y_delete => "Delete entry";
  String get delete_t => "Delete this entry?";
  String get delete_b => "It will be removed from the growth record on this phone.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'weight':
        return weight;
      case 'height':
        return height;
      case 'date':
        return date;
      case 'add':
        return add;
      case 'entries':
        return entries;
      case 'empty':
        return empty;
      case 'kg':
        return kg;
      case 'cm':
        return cm;
      case 'invalid':
        return invalid;
      case 'tile_last':
        return tile_last;
      case 'tile_empty':
        return tile_empty;
      case 'editing':
        return editing;
      case 'save_changes':
        return save_changes;
      case 'cancel_edit':
        return cancel_edit;
      case 'tap_hint':
        return tap_hint;
      case 'a11y_delete':
        return a11y_delete;
      case 'delete_t':
        return delete_t;
      case 'delete_b':
        return delete_b;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class PregnancyStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const PregnancyStrings(this._parent);
  String get title => "Pregnancy";
  String week_n(int n) => "Week $n";
  String week_lower(int n) => "week $n";
  String get week => "Week";
  String day_n(int n) => "Day $n";
  String guidance_week(int n) => "Week $n guidance";
  String get all_weeks => "All weeks";
  String get weeks_title => "Week by week";
  String get this_week => "This week";
  String get tri_1 => "First trimester";
  String get tri_2 => "Second trimester";
  String get tri_3 => "Third trimester";
  String get tri_short_1 => "First";
  String get tri_short_2 => "Second";
  String get tri_short_3 => "Third";
  String days_to_go(int n) => "${_plural(n, one: '1 day to go', other: '$n days to go')}";
  String get days_to_due => "days to your due date";
  String get due_today => "Due today";
  String days_past_due(int n) => "${_plural(n, one: '1 day past your due date', other: '$n days past your due date')}";
  String get days_past_due_label => "days past your due date";
  String get due_date => "Due date";
  String get next_visit => "Next visit";
  String get prompt_b => "If you're pregnant, add your due date and your obstetrician";
  String get hide_a11y => "Hide the pregnancy card";
  String get hide_title => "Hide the pregnancy card?";
  String get hide_sub => "This card won’t appear on Home again.";
  String get hide_note => "You can turn on pregnancy tracking any time from Profile › Pregnancy.";
  String get hide_btn => "Hide card";
  String get row_off => "Off";
  String get next_visit_t => "Next pregnancy visit";
  String get add_visit => "Add your next pregnancy visit";
  String get visit_date => "Date";
  String get visit_time => "Time";
  String get visit_time_ph => "e.g. 10:30";
  String get visit_clinic => "Clinic";
  String get visit_remove => "Remove this visit";
  String get babies => "Babies";
  String get baby => "Baby";
  String baby_lettered(String x) => "Baby $x";
  String get baby_letters => "A|B|C|D|E|F|G|H";
  String get attach => "Attach";
  String get last_measure => "Last measurement";
  String get hr => "Heart rate";
  String get bpm => "bpm";
  String get efw => "Est. weight";
  String get grams => "g";
  String born_on(String date) => "Born $date";
  String get add_baby => "Add a baby";
  String get my_records => "My pregnancy records";
  String get my_records_empty => "Your own results appear here.";
  String get card_row => "Emergency card in pregnancy mode";
  String get birth_sec => "Birth and closing";
  String get arrived_one => "My baby has arrived";
  String get arrived_multi => "A baby has arrived";
  String get end_t => "End pregnancy tracking";
  String get end_b => "This pregnancy's records stay saved with it on your phone.";
  String get end_cta => "End tracking";
  String get go_back => "Go back";
  String get options => "Options";
  String get rename => "Rename";
  String get stop_t => "Stop following this baby";
  String get stop_b => "Their records stay saved in this pregnancy, on your phone. The card will no longer show.";
  String get stop_cta => "Stop following";
  String get shared_all => "All babies";
  String get shared => "Shared";
  String get list_sep => ", ";
  String get pregnant => "Pregnant";
  String get type_2 => "Twin pregnancy";
  String get type_3 => "Triplet pregnancy";
  String get type_4 => "Quadruplet pregnancy";
  String type_n(int n) => "Multiple pregnancy ($n)";
  String card_due(String date) => "Due date $date";
  String get rh_neg => "Rh negative";
  String get rh_pos => "Rh positive";
  String get ob => "Obstetrician";
  String get card_note => "Show this card on your phone in an emergency.";
  String get start_note => "Pregnancy tracking appears on your own profile only, never on family profiles.";
  String get mode_due => "I know my due date";
  String get mode_lmp => "I know my last period";
  String get lmp => "First day of your last period";
  String get est_due => "Estimated due date";
  String get pick_date => "Choose a date";
  String get how_many => "How many babies?";
  String get fewer_babies => "One fewer baby";
  String get more_babies => "One more baby";
  String get add_later => "You can add a baby later, for example if a scan shows twins.";
  String get ob_name_ph => "Name";
  String get phone => "Phone";
  String get start_cta => "Start tracking";
  String get name_hint => "You can name this baby if you like.";
  String get sec_scan => "Scans & reports";
  String get sec_measure => "Measurements";
  String get sec_doc => "Tests & documents";
  String get nothing_yet => "Nothing yet.";
  String get as_entered => "Measurements show exactly as you entered them.";
  String get add_record => "Add a record";
  String get name_sub => "Optional. Leave it empty to use the default label.";
  String get name_ph => "Name or nickname";
  String get attach_t => "Attach a record";
  String get who => "Who is this record about?";
  String get me => "Me — my own results";
  String get all_babies => "All babies — shared report";
  String get clear_babies => "Deselect all babies";
  String get type => "Type";
  String get kind_scan => "Scan or report";
  String get kind_measure => "Measurements";
  String get kind_doc => "Test or document";
  String get one_at_a_time => "Measurements are recorded for one baby at a time.";
  String get title_l => "Title";
  String get title_ph_measure => "e.g. Today's visit";
  String get title_ph => "e.g. Week 24 scan";
  String get date => "Date";
  String get hr_field => "Heart rate (bpm)";
  String get efw_field => "Est. weight (g)";
  String get other_field => "Other measurement";
  String get other_ph => "e.g. Femur length";
  String get value => "Value";
  String get value_ph => "e.g. 44 mm";
  String get as_written => "Enter the numbers as written in the report. Balsm doesn't explain them.";
  String get file => "File";
  String get file_pick => "Take a photo or choose a file";
  String get file_local => "Saved on this phone only";
  String get file_local_backup => "Saved on this device";
  String get file_attached => "File attached";
  String birth_title(String baby) => "$baby's profile";
  String get birth_title_one => "Baby's profile";
  String get arrived_t => "Your baby has arrived";
  String get arrived_b_multi =>
      "Create each baby's profile when they're born. Pregnancy tracking stays open for the others.";
  String get arrived_b => "Create your baby's profile now and choose which records move into it.";
  String get which => "Which baby?";
  String get blood_if_known => "if known";
  String get moves => "Records that move to the child's profile";
  String get no_records => "No records for this baby.";
  String get me_stay => "Your “Me” records stay on your own profile.";
  String get create_cta => "Create profile";
  String title_of(String name) => "Pregnancy · $name";
  String records_of(String name) => "$name's pregnancy records";
  String get records_of_empty => "The mother's own results appear here.";
  String start_note_of(String name, Gender gender) =>
      "Pregnancy tracking appears on $name's profile only. You manage it from your phone.";
  String start_cta_of(Gender gender) => "Start tracking";
  String me_of(String name) => "$name — her own results";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'week_n':
        return week_n;
      case 'week_lower':
        return week_lower;
      case 'week':
        return week;
      case 'day_n':
        return day_n;
      case 'guidance_week':
        return guidance_week;
      case 'all_weeks':
        return all_weeks;
      case 'weeks_title':
        return weeks_title;
      case 'this_week':
        return this_week;
      case 'tri_1':
        return tri_1;
      case 'tri_2':
        return tri_2;
      case 'tri_3':
        return tri_3;
      case 'tri_short_1':
        return tri_short_1;
      case 'tri_short_2':
        return tri_short_2;
      case 'tri_short_3':
        return tri_short_3;
      case 'days_to_go':
        return days_to_go;
      case 'days_to_due':
        return days_to_due;
      case 'due_today':
        return due_today;
      case 'days_past_due':
        return days_past_due;
      case 'days_past_due_label':
        return days_past_due_label;
      case 'due_date':
        return due_date;
      case 'next_visit':
        return next_visit;
      case 'prompt_b':
        return prompt_b;
      case 'hide_a11y':
        return hide_a11y;
      case 'hide_title':
        return hide_title;
      case 'hide_sub':
        return hide_sub;
      case 'hide_note':
        return hide_note;
      case 'hide_btn':
        return hide_btn;
      case 'row_off':
        return row_off;
      case 'next_visit_t':
        return next_visit_t;
      case 'add_visit':
        return add_visit;
      case 'visit_date':
        return visit_date;
      case 'visit_time':
        return visit_time;
      case 'visit_time_ph':
        return visit_time_ph;
      case 'visit_clinic':
        return visit_clinic;
      case 'visit_remove':
        return visit_remove;
      case 'babies':
        return babies;
      case 'baby':
        return baby;
      case 'baby_lettered':
        return baby_lettered;
      case 'baby_letters':
        return baby_letters;
      case 'attach':
        return attach;
      case 'last_measure':
        return last_measure;
      case 'hr':
        return hr;
      case 'bpm':
        return bpm;
      case 'efw':
        return efw;
      case 'grams':
        return grams;
      case 'born_on':
        return born_on;
      case 'add_baby':
        return add_baby;
      case 'my_records':
        return my_records;
      case 'my_records_empty':
        return my_records_empty;
      case 'card_row':
        return card_row;
      case 'birth_sec':
        return birth_sec;
      case 'arrived_one':
        return arrived_one;
      case 'arrived_multi':
        return arrived_multi;
      case 'end_t':
        return end_t;
      case 'end_b':
        return end_b;
      case 'end_cta':
        return end_cta;
      case 'go_back':
        return go_back;
      case 'options':
        return options;
      case 'rename':
        return rename;
      case 'stop_t':
        return stop_t;
      case 'stop_b':
        return stop_b;
      case 'stop_cta':
        return stop_cta;
      case 'shared_all':
        return shared_all;
      case 'shared':
        return shared;
      case 'list_sep':
        return list_sep;
      case 'pregnant':
        return pregnant;
      case 'type_2':
        return type_2;
      case 'type_3':
        return type_3;
      case 'type_4':
        return type_4;
      case 'type_n':
        return type_n;
      case 'card_due':
        return card_due;
      case 'rh_neg':
        return rh_neg;
      case 'rh_pos':
        return rh_pos;
      case 'ob':
        return ob;
      case 'card_note':
        return card_note;
      case 'start_note':
        return start_note;
      case 'mode_due':
        return mode_due;
      case 'mode_lmp':
        return mode_lmp;
      case 'lmp':
        return lmp;
      case 'est_due':
        return est_due;
      case 'pick_date':
        return pick_date;
      case 'how_many':
        return how_many;
      case 'fewer_babies':
        return fewer_babies;
      case 'more_babies':
        return more_babies;
      case 'add_later':
        return add_later;
      case 'ob_name_ph':
        return ob_name_ph;
      case 'phone':
        return phone;
      case 'start_cta':
        return start_cta;
      case 'name_hint':
        return name_hint;
      case 'sec_scan':
        return sec_scan;
      case 'sec_measure':
        return sec_measure;
      case 'sec_doc':
        return sec_doc;
      case 'nothing_yet':
        return nothing_yet;
      case 'as_entered':
        return as_entered;
      case 'add_record':
        return add_record;
      case 'name_sub':
        return name_sub;
      case 'name_ph':
        return name_ph;
      case 'attach_t':
        return attach_t;
      case 'who':
        return who;
      case 'me':
        return me;
      case 'all_babies':
        return all_babies;
      case 'clear_babies':
        return clear_babies;
      case 'type':
        return type;
      case 'kind_scan':
        return kind_scan;
      case 'kind_measure':
        return kind_measure;
      case 'kind_doc':
        return kind_doc;
      case 'one_at_a_time':
        return one_at_a_time;
      case 'title_l':
        return title_l;
      case 'title_ph_measure':
        return title_ph_measure;
      case 'title_ph':
        return title_ph;
      case 'date':
        return date;
      case 'hr_field':
        return hr_field;
      case 'efw_field':
        return efw_field;
      case 'other_field':
        return other_field;
      case 'other_ph':
        return other_ph;
      case 'value':
        return value;
      case 'value_ph':
        return value_ph;
      case 'as_written':
        return as_written;
      case 'file':
        return file;
      case 'file_pick':
        return file_pick;
      case 'file_local':
        return file_local;
      case 'file_local_backup':
        return file_local_backup;
      case 'file_attached':
        return file_attached;
      case 'birth_title':
        return birth_title;
      case 'birth_title_one':
        return birth_title_one;
      case 'arrived_t':
        return arrived_t;
      case 'arrived_b_multi':
        return arrived_b_multi;
      case 'arrived_b':
        return arrived_b;
      case 'which':
        return which;
      case 'blood_if_known':
        return blood_if_known;
      case 'moves':
        return moves;
      case 'no_records':
        return no_records;
      case 'me_stay':
        return me_stay;
      case 'create_cta':
        return create_cta;
      case 'title_of':
        return title_of;
      case 'records_of':
        return records_of;
      case 'records_of_empty':
        return records_of_empty;
      case 'start_note_of':
        return start_note_of;
      case 'start_cta_of':
        return start_cta_of;
      case 'me_of':
        return me_of;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class FamilyStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const FamilyStrings(this._parent);
  String bar_viewing(Gender gender) => "Viewing";
  String get bar_your_profile => "your profile";
  String get bar_change => "Change";
  String get bar_family => "Family";
  String get bar_a11y => "Change whose profile is shown";
  String picker_title(Gender gender) => "Whose profile?";
  String picker_sub(Gender gender) => "Choose whose health information the app shows.";
  String picker_you(Gender gender) => "You · account holder";
  String picker_you_a11y(Gender gender) => "You, the account holder";
  String get manage_family => "Manage family";
  String picker_note(Gender gender) =>
      "These are your family's profiles on this phone. To switch Balsm accounts, tap your photo at the top of Home.";
  String get acc_sub => "Balsm accounts signed in on this phone. Each one has its own sign-in.";
  String get acc_signed_in => "Signed-in account";
  String acc_family_t(Gender gender) => "Looking for your children's profiles?";
  String acc_family_b(Gender gender) => "Family profiles aren't accounts. Find them in Family.";
  String get title => "Family";
  String get add_member => "Add family member";
  String intro(Gender gender) =>
      "You manage these profiles from your phone. Family members don't need an account or a sign-in.";
  String get empty_t => "No family members yet";
  String empty_b(Gender gender) => "Add your children or parents to keep an emergency card for each.";
  String get stays_local => "Your family's data stays on this phone.";
  String get stays_local_backup =>
      "Your family's data stays on this device, and in your own cloud if you turn on backup.";
  String get manual_t => "Enter details manually";
  String manual_b(Gender gender) =>
      "For your child, or someone without a Balsm account. You manage their profile from your phone.";
  String get group_family => "My family";
  String get group_neighbours => "Neighbours";
  String get new_group => "New group";
  String get new_group_ph => "e.g. Work mates";
  String get rel_son => "Son";
  String get rel_daughter => "Daughter";
  String get rel_child => "Child";
  String get rel_mother => "Mother";
  String get rel_father => "Father";
  String get rel_parent => "Parent";
  String get rel_brother => "Brother";
  String get rel_sister => "Sister";
  String get rel_sibling => "Sibling";
  String rel_spouse(Gender gender) => "Spouse";
  String get rel_wife => "Wife";
  String get rel_husband => "Husband";
  String get rel_partner => "Partner";
  String get rel_grandparent => "Grandparent";
  String get rel_relative => "Relative";
  String get rel_friend => "Friend";
  String get rel_neighbour => "Neighbour";
  String get rel_guardian => "Guardian";
  String get rel_caregiver => "Caregiver";
  String get rel_other => "Relative";
  String get pick_son => "Son";
  String get pick_daughter => "Daughter";
  String get pick_mother => "Mother";
  String get pick_father => "Father";
  String get pick_sister => "Sister";
  String get pick_brother => "Brother";
  String get pick_spouse => "Spouse";
  String get pick_neighbour => "Neighbour";
  String get pick_friend => "Friend";
  String get pick_other => "Other";
  String age_years(int n) => "${_plural(n, one: '1 year', other: '$n years')}";
  String age_months(int n) => "${_plural(n, one: '1 month', other: '$n months')}";
  String age_and(String years, String months) => "$years $months";
  String born(String date) => "born $date";
  String get tile_card => "Emergency card";
  String get no_allergies => "No allergies recorded";
  String allergies_n(int n) => "${_plural(n, one: '1 allergy', other: '$n allergies')}";
  String get tile_meds => "Medicines";
  String get no_meds => "No medicines yet";
  String meds_n(int n) => "${_plural(n, one: '1 medicine', other: '$n medicines')}";
  String get tile_records => "Records";
  String get no_records => "No records yet";
  String records_n(int n) => "${_plural(n, one: '1 record', other: '$n records')}";
  String get tile_medical => "Medical profile";
  String get no_blood => "Blood type not recorded";
  String conditions_n(int n) => "${_plural(n, one: '1 condition', other: '$n conditions')}";
  String get tile_trends => "Trends";
  String trends_n(int n) => "${_plural(n, one: '1 measure', other: '$n measures')}";
  String get trends_none => "Not enough data yet";
  String tile_preg_off(Gender gender) => "Off · start tracking";
  String medical_intro(String name) => "This shows on $name's emergency card.";
  String get medical_conditions => "Chronic conditions";
  String get medical_allergies_none => "No allergies recorded";
  String get medical_conditions_none => "No conditions recorded";
  String medical_allergy_ph(Gender gender) => "Add an allergy, e.g. Penicillin";
  String medical_condition_ph(Gender gender) => "Add a condition, e.g. Asthma";
  String get medical_add => "Add";
  String medical_remove(String item) => "Remove $item";
  String get medical_row_sub => "Blood type, allergies and chronic conditions";
  String get medical_locked => "This profile is view only, so it can't be edited here.";
  String get trends_empty_t => "No data in this period";
  String trends_empty_b(String name, Gender gender) =>
      "$name's readings and growth show here over time. Try a longer period.";
  String trends_nothing(String name) => "Nothing logged for $name yet.";
  String get member_menu => "More options";
  String get edit_details => "Edit details";
  String get edit_medical => "Medical details";
  String get close_profile => "Close profile";
  String close_confirm_t(String name) => "Close $name's profile?";
  String get close_confirm_b => "Their records stay on this phone, view only. The profile won't show in the list.";
  String closed_toast(String name) => "$name's profile is closed";
  String close_member(String name) => "Close $name's profile";
  String get edit_title => "Edit profile";
  String get save_changes => "Save changes";
  String get step_basic => "Basic details";
  String get step_1_of_2 => "Step 1 of 2 · Basic details";
  String get step_2_of_2 => "Step 2 of 2 · Consent";
  String get f_relation => "Relation";
  String get f_name => "Name";
  String f_name_ph(Gender gender) => "Name as you want it shown";
  String get f_a11y_need_name => "Enter a name.";
  String get f_a11y_name_long => "Use a shorter name.";
  String get f_a11y_need_relation => "Choose how you are related.";
  String get f_a11y_need_dob => "Enter the date of birth.";
  String get f_a11y_dob_future => "Enter today's date or earlier.";
  String get f_a11y_need_sex => "Choose the sex.";
  String get f_group => "Group";
  String get f_dob => "Date of birth";
  String get f_dob_ph => "DD / MM / YYYY";
  String get consent_next => "we'll ask for their consent next";
  String get f_sex => "Sex";
  String get sex_female => "Female";
  String get sex_male => "Male";
  String get f_blood => "Blood type";
  String get optional => "optional";
  String get blood_unsure => "Not sure";
  String get next => "Next";
  String get save => "Save";
  String consent_title(String name, Gender gender) => "Before you manage $name's profile";
  String consent_body_f(String name, Gender gender) =>
      "$name is an adult, and her health information belongs to her. Make sure she agrees that you can manage it on your phone.";
  String consent_body_m(String name, Gender gender) =>
      "$name is an adult, and his health information belongs to him. Make sure he agrees that you can manage it on your phone.";
  String get consent_stays => "Their data stays on your phone and isn't sent anywhere.";
  String get consent_stays_backup => "Their data stays on your device, and in your encrypted backup if you turn it on.";
  String consent_close(Gender gender) => "You can close the profile at any time.";
  String consent_check_f(String name) => "I have their consent to manage their health information";
  String consent_check_m(String name) => "I have their consent to manage their health information";
  String get consent_hint => "We ask this once for each adult.";
  String add_cta(String name) => "Add $name";
  String save_failed(Gender gender) => "Couldn't save. Try again.";
  String get card_brand => "Emergency card · Balsm";
  String get card_allergies => "Allergies";
  String get card_conditions => "Chronic conditions";
  String get card_none => "None recorded";
  String get card_contacts => "Emergency contacts";
  String get card_no_contacts => "No contact added yet";
  String card_note(Gender gender) =>
      "Show this card on your phone in an emergency. Only your own card has a code a paramedic can scan.";
  String get own_card_note =>
      "This card is saved on your phone, so it opens without internet. The card with a code a paramedic can scan is in Profile.";
  String get add_contact => "Add a contact";
  String get contact_name => "Contact name";
  String get contact_phone => "Phone number";
  String get contact_add => "Add";
  String a11y_call(String name) => "Call $name";
  String get contact_remove => "Remove contact";
  String a11y_remove_contact(String name) => "Remove contact $name";
  String contact_remove_t(String name) => "Remove $name?";
  String get contact_remove_b => "The contact is removed from the emergency card on this phone.";
  String get scan_t => "Scan their QR code";
  String get scan_b => "For someone with their own Balsm account. They approve the request in their app.";
  String get link_section => "Linked accounts";
  String get link_requests => "Link requests";
  String link_asks(String relation) => "Asked to add you as $relation";
  String get link_waiting => "Waiting for approval";
  String get link_read_only => "View only";
  String get link_someone => "Balsm member";
  String link_sent(Gender gender) => "Request sent. They'll see it in their Balsm app.";
  String link_not_found(Gender gender) => "This code is no longer valid. Ask them to show their current code.";
  String link_exists(Gender gender) => "You've already asked to link with this person, or you're already linked.";
  String link_failed(Gender gender) => "Couldn't send the request. Try again.";
  String link_offline(Gender gender) => "No internet. Reconnect and try again.";
  String link_action_failed(Gender gender) => "Couldn't update the link. Try again.";
  String link_linked_toast(String name, Gender gender) => "You're now linked with $name";
  String get link_card_section => "Their emergency card";
  String link_card_updated(String date) => "Updated $date";
  String get link_card_not_shared => "Not shared";
  String get link_card_not_shared_b => "They haven't shared their emergency card with you.";
  String link_card_stale(Gender gender) => "Ask them to open Balsm to refresh their card.";
  String get link_share_t => "Share my emergency card";
  String link_share_b(Gender gender) =>
      "Only their phone can open it, not Balsm or anyone else. You can turn it off at any time.";
  String link_share_failed(Gender gender) => "Couldn't change sharing. Try again.";
  String get link_unlink => "Unlink";
  String link_unlink_t(String name) => "Unlink from $name?";
  String get link_unlink_b => "Neither of you will see the other's shared card any more.";
  String get link_unlinked_toast => "Unlinked";
  String get link_dot_a11y => "A link request is waiting";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'bar_viewing':
        return bar_viewing;
      case 'bar_your_profile':
        return bar_your_profile;
      case 'bar_change':
        return bar_change;
      case 'bar_family':
        return bar_family;
      case 'bar_a11y':
        return bar_a11y;
      case 'picker_title':
        return picker_title;
      case 'picker_sub':
        return picker_sub;
      case 'picker_you':
        return picker_you;
      case 'picker_you_a11y':
        return picker_you_a11y;
      case 'manage_family':
        return manage_family;
      case 'picker_note':
        return picker_note;
      case 'acc_sub':
        return acc_sub;
      case 'acc_signed_in':
        return acc_signed_in;
      case 'acc_family_t':
        return acc_family_t;
      case 'acc_family_b':
        return acc_family_b;
      case 'title':
        return title;
      case 'add_member':
        return add_member;
      case 'intro':
        return intro;
      case 'empty_t':
        return empty_t;
      case 'empty_b':
        return empty_b;
      case 'stays_local':
        return stays_local;
      case 'stays_local_backup':
        return stays_local_backup;
      case 'manual_t':
        return manual_t;
      case 'manual_b':
        return manual_b;
      case 'group_family':
        return group_family;
      case 'group_neighbours':
        return group_neighbours;
      case 'new_group':
        return new_group;
      case 'new_group_ph':
        return new_group_ph;
      case 'rel_son':
        return rel_son;
      case 'rel_daughter':
        return rel_daughter;
      case 'rel_child':
        return rel_child;
      case 'rel_mother':
        return rel_mother;
      case 'rel_father':
        return rel_father;
      case 'rel_parent':
        return rel_parent;
      case 'rel_brother':
        return rel_brother;
      case 'rel_sister':
        return rel_sister;
      case 'rel_sibling':
        return rel_sibling;
      case 'rel_spouse':
        return rel_spouse;
      case 'rel_wife':
        return rel_wife;
      case 'rel_husband':
        return rel_husband;
      case 'rel_partner':
        return rel_partner;
      case 'rel_grandparent':
        return rel_grandparent;
      case 'rel_relative':
        return rel_relative;
      case 'rel_friend':
        return rel_friend;
      case 'rel_neighbour':
        return rel_neighbour;
      case 'rel_guardian':
        return rel_guardian;
      case 'rel_caregiver':
        return rel_caregiver;
      case 'rel_other':
        return rel_other;
      case 'pick_son':
        return pick_son;
      case 'pick_daughter':
        return pick_daughter;
      case 'pick_mother':
        return pick_mother;
      case 'pick_father':
        return pick_father;
      case 'pick_sister':
        return pick_sister;
      case 'pick_brother':
        return pick_brother;
      case 'pick_spouse':
        return pick_spouse;
      case 'pick_neighbour':
        return pick_neighbour;
      case 'pick_friend':
        return pick_friend;
      case 'pick_other':
        return pick_other;
      case 'age_years':
        return age_years;
      case 'age_months':
        return age_months;
      case 'age_and':
        return age_and;
      case 'born':
        return born;
      case 'tile_card':
        return tile_card;
      case 'no_allergies':
        return no_allergies;
      case 'allergies_n':
        return allergies_n;
      case 'tile_meds':
        return tile_meds;
      case 'no_meds':
        return no_meds;
      case 'meds_n':
        return meds_n;
      case 'tile_records':
        return tile_records;
      case 'no_records':
        return no_records;
      case 'records_n':
        return records_n;
      case 'tile_medical':
        return tile_medical;
      case 'no_blood':
        return no_blood;
      case 'conditions_n':
        return conditions_n;
      case 'tile_trends':
        return tile_trends;
      case 'trends_n':
        return trends_n;
      case 'trends_none':
        return trends_none;
      case 'tile_preg_off':
        return tile_preg_off;
      case 'medical_intro':
        return medical_intro;
      case 'medical_conditions':
        return medical_conditions;
      case 'medical_allergies_none':
        return medical_allergies_none;
      case 'medical_conditions_none':
        return medical_conditions_none;
      case 'medical_allergy_ph':
        return medical_allergy_ph;
      case 'medical_condition_ph':
        return medical_condition_ph;
      case 'medical_add':
        return medical_add;
      case 'medical_remove':
        return medical_remove;
      case 'medical_row_sub':
        return medical_row_sub;
      case 'medical_locked':
        return medical_locked;
      case 'trends_empty_t':
        return trends_empty_t;
      case 'trends_empty_b':
        return trends_empty_b;
      case 'trends_nothing':
        return trends_nothing;
      case 'member_menu':
        return member_menu;
      case 'edit_details':
        return edit_details;
      case 'edit_medical':
        return edit_medical;
      case 'close_profile':
        return close_profile;
      case 'close_confirm_t':
        return close_confirm_t;
      case 'close_confirm_b':
        return close_confirm_b;
      case 'closed_toast':
        return closed_toast;
      case 'close_member':
        return close_member;
      case 'edit_title':
        return edit_title;
      case 'save_changes':
        return save_changes;
      case 'step_basic':
        return step_basic;
      case 'step_1_of_2':
        return step_1_of_2;
      case 'step_2_of_2':
        return step_2_of_2;
      case 'f_relation':
        return f_relation;
      case 'f_name':
        return f_name;
      case 'f_name_ph':
        return f_name_ph;
      case 'f_a11y_need_name':
        return f_a11y_need_name;
      case 'f_a11y_name_long':
        return f_a11y_name_long;
      case 'f_a11y_need_relation':
        return f_a11y_need_relation;
      case 'f_a11y_need_dob':
        return f_a11y_need_dob;
      case 'f_a11y_dob_future':
        return f_a11y_dob_future;
      case 'f_a11y_need_sex':
        return f_a11y_need_sex;
      case 'f_group':
        return f_group;
      case 'f_dob':
        return f_dob;
      case 'f_dob_ph':
        return f_dob_ph;
      case 'consent_next':
        return consent_next;
      case 'f_sex':
        return f_sex;
      case 'sex_female':
        return sex_female;
      case 'sex_male':
        return sex_male;
      case 'f_blood':
        return f_blood;
      case 'optional':
        return optional;
      case 'blood_unsure':
        return blood_unsure;
      case 'next':
        return next;
      case 'save':
        return save;
      case 'consent_title':
        return consent_title;
      case 'consent_body_f':
        return consent_body_f;
      case 'consent_body_m':
        return consent_body_m;
      case 'consent_stays':
        return consent_stays;
      case 'consent_stays_backup':
        return consent_stays_backup;
      case 'consent_close':
        return consent_close;
      case 'consent_check_f':
        return consent_check_f;
      case 'consent_check_m':
        return consent_check_m;
      case 'consent_hint':
        return consent_hint;
      case 'add_cta':
        return add_cta;
      case 'save_failed':
        return save_failed;
      case 'card_brand':
        return card_brand;
      case 'card_allergies':
        return card_allergies;
      case 'card_conditions':
        return card_conditions;
      case 'card_none':
        return card_none;
      case 'card_contacts':
        return card_contacts;
      case 'card_no_contacts':
        return card_no_contacts;
      case 'card_note':
        return card_note;
      case 'own_card_note':
        return own_card_note;
      case 'add_contact':
        return add_contact;
      case 'contact_name':
        return contact_name;
      case 'contact_phone':
        return contact_phone;
      case 'contact_add':
        return contact_add;
      case 'a11y_call':
        return a11y_call;
      case 'contact_remove':
        return contact_remove;
      case 'a11y_remove_contact':
        return a11y_remove_contact;
      case 'contact_remove_t':
        return contact_remove_t;
      case 'contact_remove_b':
        return contact_remove_b;
      case 'scan_t':
        return scan_t;
      case 'scan_b':
        return scan_b;
      case 'link_section':
        return link_section;
      case 'link_requests':
        return link_requests;
      case 'link_asks':
        return link_asks;
      case 'link_waiting':
        return link_waiting;
      case 'link_read_only':
        return link_read_only;
      case 'link_someone':
        return link_someone;
      case 'link_sent':
        return link_sent;
      case 'link_not_found':
        return link_not_found;
      case 'link_exists':
        return link_exists;
      case 'link_failed':
        return link_failed;
      case 'link_offline':
        return link_offline;
      case 'link_action_failed':
        return link_action_failed;
      case 'link_linked_toast':
        return link_linked_toast;
      case 'link_card_section':
        return link_card_section;
      case 'link_card_updated':
        return link_card_updated;
      case 'link_card_not_shared':
        return link_card_not_shared;
      case 'link_card_not_shared_b':
        return link_card_not_shared_b;
      case 'link_card_stale':
        return link_card_stale;
      case 'link_share_t':
        return link_share_t;
      case 'link_share_b':
        return link_share_b;
      case 'link_share_failed':
        return link_share_failed;
      case 'link_unlink':
        return link_unlink;
      case 'link_unlink_t':
        return link_unlink_t;
      case 'link_unlink_b':
        return link_unlink_b;
      case 'link_unlinked_toast':
        return link_unlinked_toast;
      case 'link_dot_a11y':
        return link_dot_a11y;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class AttributionStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const AttributionStrings(this._parent);
  String chip_a11y(String who) => "Edit history: $who";
  String by(String name) => "By $name";
  String edited_by(String name) => "Edited by $name";
  String get someone => "Someone else";
  String get you => "You";
  String get history_title => "Edit history";
  String get history_sub => "Who added or changed this entry, and when.";
  String added_this(String name) => "$name added this";
  String edited_this(String name) => "$name edited this";
  String shared_this(String name) => "$name shared this";
  String you_added(Gender gender) => "You added this";
  String you_edited(Gender gender) => "You edited this";
  String get role_family => "Family";
  String get role_doctor => "Doctor";
  String get role_clinic => "Clinic";
  String get locked => "Balsm keeps this history and it can’t be changed.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'chip_a11y':
        return chip_a11y;
      case 'by':
        return by;
      case 'edited_by':
        return edited_by;
      case 'someone':
        return someone;
      case 'you':
        return you;
      case 'history_title':
        return history_title;
      case 'history_sub':
        return history_sub;
      case 'added_this':
        return added_this;
      case 'edited_this':
        return edited_this;
      case 'shared_this':
        return shared_this;
      case 'you_added':
        return you_added;
      case 'you_edited':
        return you_edited;
      case 'role_family':
        return role_family;
      case 'role_doctor':
        return role_doctor;
      case 'role_clinic':
        return role_clinic;
      case 'locked':
        return locked;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class MaintenanceStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const MaintenanceStrings(this._parent);
  String get eyebrow => "Maintenance";
  String get strip_title => "Maintenance · view only";
  String get strip_details => "Details";
  String get ro_title => "Balsm is under maintenance";
  String get ro_body => "We’re improving Balsm. You can still read everything on your phone.";
  String get block_title => "Balsm is down for maintenance";
  String get block_body => "We’re doing urgent work to keep your health data safe. The app will be back shortly.";
  String get pre_body =>
      "Signing in and creating accounts are paused. For now, use Balsm on this device only. Connect your account later.";
  String get paused_title => "Adding and editing are paused for now";
  String paused_body(Gender gender) => "Balsm is under maintenance. Try again when it ends. Nothing is lost.";
  String get still_available => "Still available";
  String get paused_for_now => "Paused for now";
  String get ok_view => "View your records, medicines and results";
  String get ok_card => "Your emergency card and QR code";
  String get ok_doses => "Your medicine times and doses on your phone";
  String get paused_log => "Adding readings, records and medicines";
  String get paused_sync => "Syncing and sharing with doctors";
  String get paused_signin => "Signing in and creating accounts";
  String get got_it => "Got it";
  String get open_card => "Open my emergency card";
  String get device_only => "Use on this device only";
  String call_emergency(String number, Gender gender) => "Call emergency $number";
  String check_again(Gender gender) => "Check again";
  String get checking => "Checking…";
  String until(String time) => "Until about $time";
  String until_tomorrow(String time) => "Until about $time tomorrow";
  String get end_unknown => "We’ll share the end time soon";
  String get sheet_eyebrow => "View-only mode";
  String get close => "Close";
  String left_hm(int h, int m) => "Back in about $h h $m min";
  String left_h(int h) => "Back in about $h h";
  String left_m(int m) => "Back in about $m min";
  String get left_unknown => "Duration not announced yet";
  String get progress_label => "Maintenance progress";
  String strip_a11y(String countdown) => "Maintenance details. $countdown";
  String get message_title => "Message from the Balsm team";
  String get data_safe => "Your data on this phone is safe. Nothing will be deleted.";
  String get fab_paused => "Adding is paused during maintenance";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'eyebrow':
        return eyebrow;
      case 'strip_title':
        return strip_title;
      case 'strip_details':
        return strip_details;
      case 'ro_title':
        return ro_title;
      case 'ro_body':
        return ro_body;
      case 'block_title':
        return block_title;
      case 'block_body':
        return block_body;
      case 'pre_body':
        return pre_body;
      case 'paused_title':
        return paused_title;
      case 'paused_body':
        return paused_body;
      case 'still_available':
        return still_available;
      case 'paused_for_now':
        return paused_for_now;
      case 'ok_view':
        return ok_view;
      case 'ok_card':
        return ok_card;
      case 'ok_doses':
        return ok_doses;
      case 'paused_log':
        return paused_log;
      case 'paused_sync':
        return paused_sync;
      case 'paused_signin':
        return paused_signin;
      case 'got_it':
        return got_it;
      case 'open_card':
        return open_card;
      case 'device_only':
        return device_only;
      case 'call_emergency':
        return call_emergency;
      case 'check_again':
        return check_again;
      case 'checking':
        return checking;
      case 'until':
        return until;
      case 'until_tomorrow':
        return until_tomorrow;
      case 'end_unknown':
        return end_unknown;
      case 'sheet_eyebrow':
        return sheet_eyebrow;
      case 'close':
        return close;
      case 'left_hm':
        return left_hm;
      case 'left_h':
        return left_h;
      case 'left_m':
        return left_m;
      case 'left_unknown':
        return left_unknown;
      case 'progress_label':
        return progress_label;
      case 'strip_a11y':
        return strip_a11y;
      case 'message_title':
        return message_title;
      case 'data_safe':
        return data_safe;
      case 'fab_paused':
        return fab_paused;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class OwnSyncStrings implements i69n.I69nMessageBundle {
  final Strings _parent;
  const OwnSyncStrings(this._parent);
  String get sync_what => "What’s backed up and synced";
  String get row_title => "Profiles and data to back up and sync";
  String row_own(int n) => "${_plural(n, one: '1 with its own sync', other: '$n with their own sync')}";
  String get row_meta =>
      "Your backup always has every profile. Choose where each kind syncs, for everyone or for chosen profiles.";
  String get intro =>
      "Your backup has every profile and all its data. Choose where each kind is also synced, for everyone or for the profiles you pick.";
  String get intro_no_backup =>
      "Backup is off. Choose where each kind is synced, for everyone or for the profiles you pick.";
  String get sync_all => "Sync all";
  String get rec_both => "Backed up and synced";
  String get rec_backed => "Backed up";
  String get rec_synced => "Synced";
  String get pk_select => "Select";
  String get pk_all => "Select all";
  String get pk_none => "Clear all";
  String pk_count(int n, int m) => "$n of $m selected";
  String pk_first(Gender gender) => "Pick one or more";
  String pk_change(int n) => "Change location · ${_plural(n, one: '1 kind', other: '$n kinds')}";
  String get pk_back => "Back";
  String pk_kinds(int n) => "${_plural(n, one: '1 kind', other: '$n kinds')}";
  String get pk_records => "All records";
  String get pk_records_what => "Lab tests, scans, medicines and the rest, together";
  String pk_stop(int n) =>
      "${_plural(n, one: 'Stop syncing 1 kind. It stays on this device.', other: 'Stop syncing $n kinds. They stay on this device.')}";
  String pk_only(int n, String clouds) =>
      "${_plural(n, one: 'It will sync to $clouds only.', other: 'All $n kinds will sync to $clouds only.')}";
  String pk_move(int n, String from, String to) =>
      "Move ${_plural(n, one: '1 kind', other: '$n kinds')} from $from to $to.";
  String pk_sync(int n, String clouds) => "Sync ${_plural(n, one: '1 kind', other: '$n kinds')} to $clouds.";
  String pk_move_btn(int n) => "Move ${_plural(n, one: '1 kind', other: '$n kinds')}";
  String pk_stopped(int n) => "${_plural(n, one: '1 kind', other: '$n kinds')} no longer syncing";
  String pk_moved(int n, String to) => "${_plural(n, one: '1 kind', other: '$n kinds')} moved to $to";
  String pk_syncing(int n, String clouds) => "${_plural(n, one: '1 kind', other: '$n kinds')} syncing to $clouds";
  String gl_ok(String when) => "Up to date · $when";
  String get gl_running => "Backing up…";
  String gl_running_n(int percent) => "Backing up… $percent%";
  String get gl_off => "Only on this device";
  String get gl_off_synced => "Not backed up";
  String get gl_turn_on => "Turn on";
  String get gl_never => "No backup yet";
  String gl_stale(int n) => "No backup for $n days";
  String get gl_offline => "Waiting for internet";
  String get gl_wifi => "Waiting for Wi-Fi";
  String get gl_paused => "Backup paused";
  String get gl_full => "Cloud is full";
  String get gl_signed_out => "Signed out of the cloud";
  String get gl_password => "Password needed";
  String get gl_low => "Device storage is low";
  String get gl_attention => "Backup needs attention";
  String get for_whom => "For whom";
  String get all_profiles => "All profiles";
  String get you => "You";
  String get own_choice => "Own choice";
  String get own_choice_a11y => "own choice";
  String get mixed => "Mixed";
  String get help_all =>
      "Every profile without its own choice follows this. Pick one or more profiles to change only theirs.";
  String help_some(String names, Gender gender) =>
      "Changes here are only for $names. Anything you don’t change follows All profiles. Pick more than one to change them together.";
  String not_same(String names) => "Not the same for $names";
  String and(String first, String last) => "$first and $last";
  String get comma => ", ";
  String get new_title => "Add new profiles automatically";
  String get new_on => "Profiles you add later follow All profiles. Adults have to agree first";
  String get new_off => "Profiles you add later are backed up, but not synced until you choose";
  String get new_off_no_backup => "Profiles you add later stay on this device until you choose";
  String get done => "Done";
  String sum_both(String cloud) => "Device · backup and sync in $cloud";
  String sum_apart(String backup, String sync) => "Device · backup in $backup · syncs to $sync";
  String clouds(int n) => "${_plural(n, one: '1 cloud', other: '$n clouds')}";
  String get st_not_yet => "Not synced yet";
  String get st_not_stored => "Synced. Some of it couldn’t be saved here";
  String get st_phone_full => "This phone is full. Free some space to finish syncing";
  String get st_syncing => "Syncing…";
  String st_syncing_n(int n, int m) => "Syncing… ($n of $m)";
  String st_synced(String when) => "Synced $when";
  String get st_synced_plain => "Synced";
  String get st_files => "Synced. Files still uploading";
  String get st_files_away => "Synced. Some files are not on this phone yet";
  String get st_offline => "Waiting for the internet";
  String get st_wifi => "Waiting for Wi-Fi";
  String st_signed_out(String cloud) => "Signed out of $cloud. Not syncing";
  String st_other_account(String cloud) => "Signed in to another $cloud account. Not syncing";
  String st_not_found(String cloud) => "The synced copy isn’t in this $cloud";
  String st_not_answering(String cloud) => "$cloud isn’t answering. Not syncing";
  String st_full(String cloud) => "$cloud is full. Not syncing";
  String get st_failed => "Couldn’t sync. Trying again";
  String get st_password => "Enter your password to sync";
  String get st_too_old => "Update Balsm to keep syncing";
  String get st_paused => "Paused. Check deleted items";
  String get st_account => "Paused. Check your choices";
  String get st_agreement => "Waiting for their agreement";
  String st_waits(String names) => "Waiting for $names to agree";
  String st_waits_n(int n) => "Waiting for $n adults to agree";
  String st_once(String names, int n) => "will sync once ${_plural(n, one: '$names agrees', other: '$names agree')}";
  String st_once_n(int n) => "will sync once $n adults agree";
  String st_only(String names, String state) => "Only $names: $state";
  String st_only_n(int n, String state) => "Only $n profiles: $state";
  String st_removing(String cloud) => "Waiting to be removed from $cloud";
  String get st_elsewhere => "Turned off on your other phone";
  String get st_gone => "The synced copy is gone";
  String st_last(String when) => "last synced $when";
  String get ago_now => "just now";
  String ago_min(int n) => "$n min ago";
  String ago_hours(int n) => "${_plural(n, one: '1 hour ago', other: '$n hours ago')}";
  String ago_days(int n) => "${_plural(n, one: '1 day ago', other: '$n days ago')}";
  String get kind_nothing => "Nothing to sync yet";
  String kind_where_help(String kind) => "Where “$kind” is kept is chosen for all of it together, in Storage & cloud.";
  String kind_files(String size) => "Files that sync from this phone: $size";
  String get photo_elsewhere => "This check-in has a photo. It is not on this phone yet.";
  String get file_uploading => "Still uploading. It reaches your other phones once it is in your cloud.";
  String get file_away => "This file is not on this phone yet. Balsm gets it when it syncs.";
  String get file_damaged => "This file arrived damaged. Balsm will try again.";
  String file_large(int mb) =>
      "Too large to sync (over $mb MB). It stays on this phone, and in your backup when backup is on.";
  String file_large_there(int mb) => "Too large to sync (over $mb MB). It stays on the phone it was added on.";
  String get file_rest =>
      "Balsm closed while preparing this file. It tries again tomorrow. The file is safe on this phone.";
  String get file_rest_there => "Balsm closed while saving this file here. It tries again tomorrow.";
  String get file_not_here => "This file is not on this phone.";
  String get file_nowhere =>
      "This file is not on this phone, and not in your cloud. It may still be on the phone it was added on.";
  String file_away_n(int n, String which, int total) =>
      "${_plural(n, one: 'File', other: 'Files')} $which of $total ${_plural(n, one: 'is', other: 'are')} not on this phone yet. Balsm gets ${_plural(n, one: 'it', other: 'them')} when it syncs.";
  String file_which(int n, String which, int total, String words) =>
      "${_plural(n, one: 'File', other: 'Files')} $which of $total: $words";
  String get photo_replace =>
      "This check-in has a photo that is not on this phone yet. A photo you add here replaces it.";
  String get ed_back => "All data";
  String get ed_same => "same as all profiles";
  String get ed_own => "own choice";
  String get ed_mixed => "not the same for each";
  String get ed_device => "Always kept here. Works offline.";
  String get ed_not_connected => "Not connected";
  String get ed_connect => "Connect";
  String ed_connect_a11y(String cloud) => "Connect $cloud";
  String get ed_backup_here => "Your backup is here · tick to sync too";
  String get ed_syncing => "Syncing here";
  String get ed_will => "Will sync";
  String get ed_will_go => "Copy will be deleted";
  String get ed_will_go_sync => "Sync copy will be deleted";
  String get ks_backup => "Backup";
  String get ks_no_backup => "Not backed up";
  String get ks_none => "Not backed up or synced";
  String ed_moving(String cloud) => "Deleted once all is in $cloud";
  String get ed_connected => "Connected";
  String get ed_some_people => "Synced for some of these profiles";
  String get ed_some_kinds => "Some of these are here";
  String get ed_iphone => "Only on iPhone";
  String get ed_soon => "Coming soon";
  String get ed_gone => "Deleted on save";
  String get ed_gone_sync => "Sync copy deleted on save";
  String get ed_phones_first => "Sync all phones first";
  String ed_failed(String kind) => "Not finished: $kind";
  String ed_who(String names) => "for $names";
  String get group_home => "Whole account";
  String get home_has => "Family profiles, basic info, medical profile, settings";
  String get home_copied => "copied with records";
  String get home_locked => "Whole account · change it in All profiles";
  String get home_in => "What’s in it";
  String get home_family => "Family profiles";
  String get home_basic => "Basic info";
  String get home_settings => "App settings";
  String home_move(String from, String to) =>
      "We move family profiles, basic info, medical profile and settings from $from to $to, then remove them from the old one.";
  String home_move_btn(String to) => "Move everything to $to";
  String home_copy_in(String clouds) => "Copy of basic info in $clouds, with your records";
  String get home_note =>
      "One cloud for the whole account, so two copies never disagree. A copy of basic info goes wherever records sync, so they always say whose they are.";
  String get home_no_android => "Android devices won’t get this. Choose Google Drive if you use both.";
  String get home_not_here => "This is for records only. The home cloud isn’t changed here.";
  String ed_backup_note(String cloud) => "Your backup in $cloud is separate and always includes this.";
  String get group_rest => "Records and history";
  String get ed_differ => "Their choices differ. Tick a cloud to make them the same there.";
  String get ed_save => "Save & sync";
  String get ed_sync_now => "Sync now";
  String get ed_device_only => "Keep on this device only";
  String get ed_syncing_btn => "Syncing…";
  String ed_pick(Gender gender) => "Tick a cloud first";
  String get ed_same_btn => "Use the same as all profiles";
  String get ed_encrypted => "Encrypted on this phone before upload. You choose where it goes.";
  String get ed_saved => "Saved";
  String get ed_leave_title => "Save your change?";
  String get ed_leave_body => "You changed where this syncs, and it is not saved yet.";
  String get ed_leave_drop => "Don’t save";
  String get pr_looking => "Getting your data ready";
  String get pr_reading => "Reading the synced copy";
  String get pr_adding => "Adding to this device";
  String get pr_sending => "Sending";
  String get pr_files_up => "Sending files";
  String get pr_files_down => "Getting files";
  String pr_count(int n, int m) => "$n of $m";
  String on_title(String cloud) => "Sync with $cloud";
  String on_looking(String cloud) => "Checking $cloud…";
  String get on_p1_t => "The same on your phones";
  String on_p1_b(String cloud) => "What you choose is kept the same on every phone that uses your $cloud.";
  String get on_p2_t => "Only you can open it";
  String get on_p2_b => "It is encrypted on this phone first. Google and Balsm can’t read it.";
  String get on_p2_b_icloud => "It is encrypted on this phone first. Apple and Balsm can’t read it.";
  String get on_p3_t => "Nothing syncs until you choose";
  String get on_p3_b =>
      "After this, pick the kinds of data and the profiles. Deleting something then deletes it on your other phones too.";
  String on_agree(Gender gender) => "I agree that the data I choose is kept, encrypted, in my own cloud";
  String on_agree_first(Gender gender) => "Tick that you agree first";
  String get on_mobile => "Also use mobile data";
  String get on_mobile_sub => "Off: Wi-Fi only. For backups too";
  String get mobile_body =>
      "You’re not on Wi-Fi. Syncing now uses mobile data, and charges may apply. “Always allow” is for backups too.";
  String get on_pw_have => "Your password";
  String get on_pw_have_b => "Use the password of your backup. It opens the synced data on your other phones.";
  String get on_pw_first => "Enter your password first";
  String get on_pw_new => "Next, choose a password. It opens your synced data on your other phones, and your backup.";
  String get on_pw_icloud =>
      "Next, choose a password. It opens your synced data on your other phones. Without one, another iPhone needs iCloud Keychain on both, which Balsm can’t check, or a code from this one.";
  String get on_pw_all => "The password you choose here will also open what you already sync with your other cloud.";
  String get on_pw_new_body => "It opens your synced data on your other phones, and your backup.";
  String get on_btn => "Turn on sync";
  String get on_no_password => "Turn on without a password";
  String get on_wait => "Keep this open until it is done.";
  String get on_others => "Another Balsm account syncs here too. It stays separate.";
  String get on_rejoin =>
      "Sync was on here before. What you changed or deleted since then will be sent to your other phones.";
  String get jo_title => "You already sync here";
  String get jo_title_maybe => "Synced data was found";
  String jo_mine(String cloud, String when) => "Your $cloud has Balsm data that you sync, started $when.";
  String jo_maybe(String cloud, String when) => "This $cloud has synced Balsm data, started $when. Is it yours?";
  String get jo_no => "No, start my own";
  String get jo_own => "Start a new copy instead";
  String get jo_pw => "Enter the password you chose when you turned on sync or backup on your other phone.";
  String get jo_pw_wrong => "That password isn’t right. Try again.";
  String get jo_pw_lost =>
      "Forgot it? Scan a code, or choose a new password on the phone that still syncs: open Storage & cloud, then the cloud.";
  String get jo_no_password =>
      "This data has no password. It opens by itself when iCloud Keychain is on, on both iPhones. That can take a few minutes. Or scan a code from the iPhone that syncs.";
  String get jo_no_password_code => "This data has no password. To open it, scan a code from the iPhone that syncs.";
  String get jo_open => "Open";
  String get jo_what => "What will happen";
  String jo_in(int n, String kind) =>
      "$kind: ${_plural(n, one: '1 item comes to this phone', other: '$n items come to this phone')}";
  String jo_out(int n, String kind) =>
      "$kind: ${_plural(n, one: '1 item goes to your other phones', other: '$n items go to your other phones')}";
  String get jo_same => "Everything is already the same here and there.";
  String get jo_unread =>
      "Balsm could not read what your other phone chose. It may still be sending. Try again in a moment.";
  String get jo_btn => "Join";
  String get jo_unfinished =>
      "Your other phone began to turn on sync here, but did not finish. Finish it there first, then try again here. Or turn on sync on this phone.";
  String get jo_too_new => "Your other phone has a newer Balsm. Update Balsm here first.";
  String er_denied(String cloud) => "Balsm needs access to its own hidden folder in your $cloud. Nothing was changed.";
  String get er_offline => "No internet. Nothing was changed.";
  String er_signed_out(String cloud) => "You’re signed out of $cloud. Connect again.";
  String get er_icloud_out =>
      "This iPhone is signed out of iCloud, or iCloud is off for Balsm. Check it in Settings, then try again.";
  String get er_icloud_silent =>
      "iCloud isn’t answering. The iPhone may want the password of your Apple Account. Open its Settings, sign in if it asks, then try again.";
  String er_other_account(String cloud) => "This phone is signed in to another $cloud account. Nothing was changed.";
  String er_full(String cloud) => "Your $cloud is full. Free some space, then try again.";
  String er_failed(String cloud) => "$cloud didn’t answer. Try again in a moment.";
  String get er_failed_plain => "That didn’t work. Try again in a moment.";
  String get er_busy => "A restore is running. Try again when it has finished.";
  String get er_retry => "Try again";
  String ad_title(String name) => "Does $name agree?";
  String ad_body(String name) =>
      "$name is an adult. Syncing sends their data, encrypted, to your own cloud and to your other phones. Ask them first. Balsm asks you this once.";
  String get ad_yes => "They agree";
  String get ad_no => "Not now";
  String ad_left_out(String name) => "$name is not synced until they agree";
  String ad_left_out_n(int n) =>
      "${_plural(n, one: '1 adult is not synced until they agree', other: '$n adults are not synced until they agree')}";
  String get ad_people => "Waiting for them to agree";
  String get ad_people_body => "They are adults. Nothing of theirs is synced until you say that they agree.";
  String get ad_people_none => "Everyone has agreed.";
  String ad_ask_a11y(String name) => "Say that $name agrees";
  String get jc_title => "Add another phone";
  String get jc_sub => "Show a code that it scans to open your synced data";
  String jc_how(String cloud) =>
      "On the other phone, open Storage & cloud, then $cloud. When it says that your data was found, tap “Scan a code from your other phone”.";
  String get jc_once =>
      "The code works once, for 5 minutes, and only with your own cloud account. Show it only to your other phone.";
  String get jc_show => "Show the code";
  String get jc_reason => "Show the code that opens your synced data";
  String get jc_no_lock =>
      "This phone has no screen lock, so Balsm doesn’t show the code. Set one in the phone’s settings, or use your password on the other phone.";
  String get jc_refused => "The phone wasn’t unlocked, so the code isn’t shown.";
  String get jc_making => "Making the code. If Balsm is syncing, it comes right after that.";
  String get jc_ready => "The code is on the screen";
  String get jc_qr_a11y => "Code for your other phone. Hold its camera in front of this screen.";
  String jc_until(String time) => "Works once, until $time";
  String get jc_type => "Can’t scan? Show a code to type";
  String get jc_typed => "Type this on the other phone:";
  String get jc_done => "Done";
  String get jc_again => "Make a new code";
  String get jc_over => "The 5 minutes are over. That code no longer works.";
  String get jc_left => "You left Balsm, so that code no longer works.";
  String get jc_seen => "The screen was captured or recorded, so that code no longer works.";
  String jc_seen_still(String time) =>
      "The screen was captured or recorded, and the code couldn’t be stopped. It still works until $time. Once you’re online, “Make a new code” stops it.";
  String jc_left_still(String time) =>
      "You left Balsm, and the code couldn’t be stopped. It still works until $time. Once you’re online, “Make a new code” stops it.";
  String get jc_ending => "Stopping the code…";
  String get js_btn => "Scan a code from your other phone";
  String get js_title => "Open with a code";
  String js_how(String cloud) =>
      "On the phone that syncs, open Storage & cloud, then $cloud, and tap “Add another phone”.";
  String get js_point => "Point the camera at the code on your other phone";
  String get js_not => "That isn’t a code from “Add another phone”";
  String get js_bad =>
      "That code doesn’t work: it was used, is older than 5 minutes, or has a mistake. Check the letters, or make a new one on your other phone.";
  String get js_gone => "That code no longer works. Make a new one on your other phone.";
  String get js_no_camera => "You can type the code below instead.";
  String get js_type => "Can’t scan? Type the code";
  String js_length(int n) => "The code has $n letters and numbers.";
  String get js_first => "Scan or type the code first";
  String get cl_title => "Synced here";
  String get cl_accounts => "Sync: cloud accounts";
  String get cl_intro => "Everything is kept on this device. Choose what to sync, and to which cloud.";
  String get cl_intro_device => "Your account is device-only, so you can sync only to a cloud of your own.";
  String get cl_connect_hint => "Connect a cloud to sync to it.";
  String cl_connected_n(int n) => "Connected · ${_plural(n, one: '1 category', other: '$n categories')}";
  String get cl_connected_none => "Connected · nothing synced yet";
  String cl_syncs_n(int n) => "Syncs ${_plural(n, one: '1 category', other: '$n categories')}";
  String cl_backup(String how) => "Backup: $how";
  String cl_sync(String how) => "Sync: $how";
  String cl_disconnect_a11y(String cloud) => "Disconnect sync from $cloud";
  String cl_dis_title(String cloud) => "Stop syncing with $cloud?";
  String get cl_dis_body => "What is on this phone stays here either way. A backup there is not touched.";
  String get cl_dis_here => "Stop on this phone";
  String get cl_dis_here_b => "The synced copy stays for your other phones.";
  String get cl_dis_all => "Delete the copy for all my phones";
  String cl_dis_all_b(String cloud) =>
      "Syncing stops on every phone, and the copy in $cloud is deleted. Files that are only there come to this phone first. Each phone keeps what it has.";
  String get cl_cancel => "Cancel";
  String get lo_title => "Not everything is on this phone";
  String lo_files(int n, String cloud) => "${_plural(n, one: '1 file is', other: '$n files are')} only in $cloud.";
  String lo_unread(String cloud) => "Balsm could not read everything in $cloud, so there may be more.";
  String get lo_lost => "If you go on, that copy is deleted. What is on none of your phones is lost.";
  String lo_kept(String cloud) =>
      "If you go on, this phone can’t get them any more. They stay in $cloud for your other phones.";
  String get lo_first => "To get them first, connect to Wi-Fi and use “Sync now”.";
  String get lo_go => "Go on without them";
  String get cl_stopped => "Sync is off on this phone";
  String get cl_deleted => "The synced copy was deleted";
  String get cl_delete => "Delete the synced copy";
  String get cl_flag_off =>
      "Sync isn’t available right now, and nothing is being sent. Your synced copy is still in your cloud.";
  String get cl_password => "Choose a new password";
  String get cl_password_sub => "For your synced data, and your backup when it is on";
  String get cl_password_done => "Your new password is saved";
  String get cl_new_key => "Start again with a new key";
  String get cl_new_key_sub => "If a phone was lost or stolen";
  String get cl_new_key_body =>
      "Balsm makes a new synced copy in this cloud, gets the files only the old one has, and deletes that. A lost device can’t read anything new there. Your other devices have to join again.";
  String get cl_new_key_btn => "Start again";
  String get at_open => "Enter password";
  String get at_open_title => "Enter your password to sync";
  String at_other_body(String cloud) =>
      "Your synced copy is in a different $cloud account. Nothing is sent or deleted until you switch back.";
  String get at_other_btn => "Choose account";
  String get at_other_icloud =>
      "Your synced copy is in a different iCloud account. Nothing is sent or deleted until you switch back in the iPhone’s Settings.";
  String get at_not_found_body =>
      "It may be in another account, or it was deleted. Balsm can’t tell which. What is on this phone stays here. Go back to the other account, start again with a new copy, or turn sync off here.";
  String get at_not_found_again =>
      "Balsm makes a new synced copy here. If the old one is in another account, it stays there. Your other phones have to join the new one.";
  String at_left_title(String cloud) => "An old synced copy may still be in $cloud";
  String get at_left_body =>
      "It is from before Balsm was installed again on this phone. Keep it if another phone syncs with it, or if it may have data that you need. Once deleted, it can’t be brought back.";
  String get at_left_first =>
      "It is from before Balsm was installed again on this phone, and it may be the only good copy. You can delete it after you join a copy or look at what is in this one.";
  String get at_left_look => "See what is in it";
  String get at_left_delete => "Delete it";
  String get at_full_title => "This phone is full";
  String get at_full_body =>
      "What arrived can’t be saved. Nothing is lost: it stays in your cloud. Free some space on this phone, then try again.";
  String get sa_title => "Not saved on this phone";
  String get sa_body =>
      "They stay in your cloud and on your other phone. Balsm tries again each time it syncs. An update of Balsm may help.";
  String get sa_newer_title => "Needs a newer Balsm";
  String get sa_newer_body =>
      "This came from a phone with a newer Balsm. Update Balsm here to see it. Until then it stays in your cloud.";
  String sa_item(String kind, String name) => "$kind: $name";
  String sa_more(int n) => "and $n more";
  String get at_gone_title => "The synced copy is gone";
  String at_gone_body(String cloud) =>
      "It was deleted on another phone or in $cloud. What is on this phone stays here. Start again with a new copy?";
  String get at_gone_btn => "Start again";
  String get at_gone_stop => "Turn sync off here";
  String get at_account_title => "Two accounts became one";
  String get at_account_body =>
      "Sync is paused so that nothing is sent unasked. Check what syncs below, then carry on.";
  String get at_account_btn => "Carry on syncing";
  String get at_paused_title => "Were these deleted on purpose?";
  String at_paused_body(int n, String kind, String who) =>
      "${_plural(n, one: '1 item is', other: '$n items are')} gone from $kind ($who) on this phone. Nothing was deleted elsewhere.";
  String get at_paused_yes => "Yes, delete them everywhere";
  String get at_paused_no => "No, bring them back";
  String get at_same_title => "Same person?";
  String at_same_body(String name) => "Your cloud has $name. Is this someone you already have on this phone?";
  String at_same_n(int n) => "Family profiles on this phone: $n";
  String get at_same_none => "No, add as a new profile";
  String at_same_pick(String name) => "Yes, $name";
  String get at_same_in_use => "This profile already syncs as another person. Add it as a new profile instead.";
  String get rv_title => "Changed on two phones";
  String rv_deleted(String name) => "$name was deleted on one phone and changed on another. Balsm kept it.";
  String rv_differs(String name) => "$name is not the same on your phones. Which one is right?";
  String get rv_meanwhile => "This changed again meanwhile, so your answer wasn’t saved. Check it and choose again.";
  String get rv_keep => "Keep it";
  String get rv_delete => "Delete it";
  String get rv_in_use => "in use now";
  String get rv_before => "from before sync";
  String rv_item_in(String kind) => "An item in $kind";
  String rv_reading(String at) => "The reading of $at";
  String rv_check_in(String at) => "The check-in of $at";
  String rv_measure(String at) => "The measurement of $at";
  String get rv_from_here => "from this phone";
  String get rv_from_there => "from another phone";
  String get rv_file => "File";
  String get rv_file_here => "File on this phone";
  String get rv_file_there => "File on the other phone";
  String get rv_photo_here => "Photo on this phone";
  String get rv_photo_there => "Photo on the other phone";
  String rv_temp(String n) => "Temperature $n °C";
  String rv_details(String name) => "$name’s details";
  String get rv_details_own => "Your details";
  String rv_whose(String item, String who) => "$item ($who)";
  String get rv_yes => "Yes";
  String get rv_no => "No";
  String get rv_empty => "Empty";
  RvFieldsOwnSyncStrings get rv_fields => RvFieldsOwnSyncStrings(this);
  String rv_what(String fields) => "What differs: $fields";
  String get rv_plan_name => "name";
  String get rv_plan_dose => "amount";
  String get rv_plan_times => "times";
  String get rv_plan_dates => "dates";
  String get rv_plan_controlled => "controlled medicine";
  String get rv_plan_note => "note";
  String get rv_plan_nothing => "nothing Balsm can show";
  String get md_no_dose => "No amount";
  String md_daily(String times) => "Every day at $times";
  String md_days(String days, String times) => "$days at $times";
  String md_once(String times) => "Once, at $times";
  String md_hours(int n, String times) => "Every ${_plural(n, one: 'hour', other: '$n hours')} from $times";
  String md_every(int n, String times) => "Every ${_plural(n, one: 'day', other: '$n days')} at $times";
  String md_first(String day) => "First day: $day";
  String md_last(String day) => "Last day: $day";
  String md_stopped(String day) => "Stopped. Last day: $day";
  String get md_open => "No end date";
  String md_note(String note) => "Note: $note";
  String get md_asked => "Two versions. Choose the right one above.";
  String get md_asked_there => "Two versions of this medicine. Choose the right one on the Medicines screen.";
  String get md_deleted => "Deleted on one phone. Keep it or delete it above.";
  String get md_deleted_there => "Deleted on one phone. Keep it or delete it on the Medicines screen.";
  String get md_same_t => "The same medicine twice?";
  String md_same_b(String name) =>
      "$name is in your list more than once, perhaps typed in on two phones. If you keep one, the others are stopped. Their doses stay in the history.";
  String md_same_both(String name) =>
      "You kept a different $name on each phone. Which one is right? Until you choose, the first one stays in your list.";
  String get md_same_keep => "Keep only this one";
  String get md_same_all => "Keep them all";
  String get md_none_t => "Is this medicine stopped?";
  String md_none_b(String name) =>
      "$name was in your list more than once, and your phones stopped different ones. Now none of them is in your list. Is that right?";
  String get md_none_yes => "Yes, they are all stopped";
  String get md_none_back => "No, put this one back in my list";
  String md_none_yes_done(String name) => "$name stays stopped";
  String md_none_back_done(String name) => "$name is in your list again";
  String md_stale(String when) => "Last synced $when";
  String get md_never => "Not synced on this phone yet";
  String get md_stale_body => "Doses logged on your other phone may be missing.";
  String del_also(String cloud) => "It also goes from your other phones and from $cloud.";
  String del_also_n(String cloud) => "They also go from your other phones and from $cloud.";
  String del_also_kind(String kind, String cloud) => "$kind: also deleted from your other phones and from $cloud.";
  String rs_left_out(int n) =>
      "${_plural(n, one: '1 deleted item was not brought back', other: '$n deleted items were not brought back')}, because you sync that kind and deleted it.";
  String rs_replace(String kinds) =>
      "For what you sync ($kinds), your cloud’s newer state wins, deletions too. To bring back an older state of a kind, turn its sync off first.";
  String get rs_open => "Open sync choices";
  String get ac_go_online => "Your sync stays as it is, with the same copy in your cloud.";
  String get pv_intro_body =>
      "Before you continue, please review how we handle your data. Your health data stays on your device, unless you choose to back it up or sync it to your own cloud. Then it is encrypted first.";
  String get pv_collect_body =>
      "Only basic account details: email, country and language. Your health records are kept on your device. If you turn on backup or sync, an encrypted copy goes to your own iCloud or Google Drive. Balsm can’t read it.";
  String get consent_stays =>
      "Their data stays on your phone. It is backed up with yours if backup is on, and synced only if they agree.";
  String get stays_local => "Your family’s data stays on this phone, and in your own cloud if you back up or sync.";
  String get go_done_help =>
      "Email verified. Your account is now on Balsm and your password can be recovered. Your health data stays on this device, and in your own cloud if you back up or sync.";
  String get go_help =>
      "We'll send a code to your email to verify it. Your data stays on this device, and in your own cloud if you back up or sync.";
  String get pf_secure => "Your details stay on this device, and in your own cloud if you back up or sync.";
  String get care_add_note =>
      "Only the name is needed. What you add stays on your device, and in your own cloud if you back up or sync.";
  String care_import_note(Gender gender) =>
      "Check each contact's type, then add them. They stay on your device, and in your own cloud if you back up or sync.";
  String get pv_deletion_body =>
      "Deleting your account erases your data from our system and from this device, and deletes the synced copy in your cloud.";
  String get where_body => "Your backup goes into your own account. Sync is separate.";
  String get store_whole_journal =>
      "Backup copies your whole journal as one encrypted file. Sync is chosen per kind of data.";
  String get eco_share_text =>
      "I use Balsm to track my health: free and open. My data stays on my phone, and in my own cloud if I choose. Get it here:";
  String care_add_help(Gender gender) =>
      "Add the doctors, pharmacies and caregivers you deal with. Everything you add stays on this device, and in your own cloud if you back up or sync.";
  String get saved_local => "Saved on this phone.";
  String ac_rm_title(String cloud) => "Your synced data in $cloud";
  String get ac_rm_body => "Your other phones may still use it. Delete it only if you don’t need it any more.";
  String get ac_rm_keep => "Keep it there";
  String get ac_rm_delete => "Delete it too";
  String ac_owed(String cloud) =>
      "The synced copy in $cloud could not be deleted yet. Balsm tries again when you open it with internet.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'sync_what':
        return sync_what;
      case 'row_title':
        return row_title;
      case 'row_own':
        return row_own;
      case 'row_meta':
        return row_meta;
      case 'intro':
        return intro;
      case 'intro_no_backup':
        return intro_no_backup;
      case 'sync_all':
        return sync_all;
      case 'rec_both':
        return rec_both;
      case 'rec_backed':
        return rec_backed;
      case 'rec_synced':
        return rec_synced;
      case 'pk_select':
        return pk_select;
      case 'pk_all':
        return pk_all;
      case 'pk_none':
        return pk_none;
      case 'pk_count':
        return pk_count;
      case 'pk_first':
        return pk_first;
      case 'pk_change':
        return pk_change;
      case 'pk_back':
        return pk_back;
      case 'pk_kinds':
        return pk_kinds;
      case 'pk_records':
        return pk_records;
      case 'pk_records_what':
        return pk_records_what;
      case 'pk_stop':
        return pk_stop;
      case 'pk_only':
        return pk_only;
      case 'pk_move':
        return pk_move;
      case 'pk_sync':
        return pk_sync;
      case 'pk_move_btn':
        return pk_move_btn;
      case 'pk_stopped':
        return pk_stopped;
      case 'pk_moved':
        return pk_moved;
      case 'pk_syncing':
        return pk_syncing;
      case 'gl_ok':
        return gl_ok;
      case 'gl_running':
        return gl_running;
      case 'gl_running_n':
        return gl_running_n;
      case 'gl_off':
        return gl_off;
      case 'gl_off_synced':
        return gl_off_synced;
      case 'gl_turn_on':
        return gl_turn_on;
      case 'gl_never':
        return gl_never;
      case 'gl_stale':
        return gl_stale;
      case 'gl_offline':
        return gl_offline;
      case 'gl_wifi':
        return gl_wifi;
      case 'gl_paused':
        return gl_paused;
      case 'gl_full':
        return gl_full;
      case 'gl_signed_out':
        return gl_signed_out;
      case 'gl_password':
        return gl_password;
      case 'gl_low':
        return gl_low;
      case 'gl_attention':
        return gl_attention;
      case 'for_whom':
        return for_whom;
      case 'all_profiles':
        return all_profiles;
      case 'you':
        return you;
      case 'own_choice':
        return own_choice;
      case 'own_choice_a11y':
        return own_choice_a11y;
      case 'mixed':
        return mixed;
      case 'help_all':
        return help_all;
      case 'help_some':
        return help_some;
      case 'not_same':
        return not_same;
      case 'and':
        return and;
      case 'comma':
        return comma;
      case 'new_title':
        return new_title;
      case 'new_on':
        return new_on;
      case 'new_off':
        return new_off;
      case 'new_off_no_backup':
        return new_off_no_backup;
      case 'done':
        return done;
      case 'sum_both':
        return sum_both;
      case 'sum_apart':
        return sum_apart;
      case 'clouds':
        return clouds;
      case 'st_not_yet':
        return st_not_yet;
      case 'st_not_stored':
        return st_not_stored;
      case 'st_phone_full':
        return st_phone_full;
      case 'st_syncing':
        return st_syncing;
      case 'st_syncing_n':
        return st_syncing_n;
      case 'st_synced':
        return st_synced;
      case 'st_synced_plain':
        return st_synced_plain;
      case 'st_files':
        return st_files;
      case 'st_files_away':
        return st_files_away;
      case 'st_offline':
        return st_offline;
      case 'st_wifi':
        return st_wifi;
      case 'st_signed_out':
        return st_signed_out;
      case 'st_other_account':
        return st_other_account;
      case 'st_not_found':
        return st_not_found;
      case 'st_not_answering':
        return st_not_answering;
      case 'st_full':
        return st_full;
      case 'st_failed':
        return st_failed;
      case 'st_password':
        return st_password;
      case 'st_too_old':
        return st_too_old;
      case 'st_paused':
        return st_paused;
      case 'st_account':
        return st_account;
      case 'st_agreement':
        return st_agreement;
      case 'st_waits':
        return st_waits;
      case 'st_waits_n':
        return st_waits_n;
      case 'st_once':
        return st_once;
      case 'st_once_n':
        return st_once_n;
      case 'st_only':
        return st_only;
      case 'st_only_n':
        return st_only_n;
      case 'st_removing':
        return st_removing;
      case 'st_elsewhere':
        return st_elsewhere;
      case 'st_gone':
        return st_gone;
      case 'st_last':
        return st_last;
      case 'ago_now':
        return ago_now;
      case 'ago_min':
        return ago_min;
      case 'ago_hours':
        return ago_hours;
      case 'ago_days':
        return ago_days;
      case 'kind_nothing':
        return kind_nothing;
      case 'kind_where_help':
        return kind_where_help;
      case 'kind_files':
        return kind_files;
      case 'photo_elsewhere':
        return photo_elsewhere;
      case 'file_uploading':
        return file_uploading;
      case 'file_away':
        return file_away;
      case 'file_damaged':
        return file_damaged;
      case 'file_large':
        return file_large;
      case 'file_large_there':
        return file_large_there;
      case 'file_rest':
        return file_rest;
      case 'file_rest_there':
        return file_rest_there;
      case 'file_not_here':
        return file_not_here;
      case 'file_nowhere':
        return file_nowhere;
      case 'file_away_n':
        return file_away_n;
      case 'file_which':
        return file_which;
      case 'photo_replace':
        return photo_replace;
      case 'ed_back':
        return ed_back;
      case 'ed_same':
        return ed_same;
      case 'ed_own':
        return ed_own;
      case 'ed_mixed':
        return ed_mixed;
      case 'ed_device':
        return ed_device;
      case 'ed_not_connected':
        return ed_not_connected;
      case 'ed_connect':
        return ed_connect;
      case 'ed_connect_a11y':
        return ed_connect_a11y;
      case 'ed_backup_here':
        return ed_backup_here;
      case 'ed_syncing':
        return ed_syncing;
      case 'ed_will':
        return ed_will;
      case 'ed_will_go':
        return ed_will_go;
      case 'ed_will_go_sync':
        return ed_will_go_sync;
      case 'ks_backup':
        return ks_backup;
      case 'ks_no_backup':
        return ks_no_backup;
      case 'ks_none':
        return ks_none;
      case 'ed_moving':
        return ed_moving;
      case 'ed_connected':
        return ed_connected;
      case 'ed_some_people':
        return ed_some_people;
      case 'ed_some_kinds':
        return ed_some_kinds;
      case 'ed_iphone':
        return ed_iphone;
      case 'ed_soon':
        return ed_soon;
      case 'ed_gone':
        return ed_gone;
      case 'ed_gone_sync':
        return ed_gone_sync;
      case 'ed_phones_first':
        return ed_phones_first;
      case 'ed_failed':
        return ed_failed;
      case 'ed_who':
        return ed_who;
      case 'group_home':
        return group_home;
      case 'home_has':
        return home_has;
      case 'home_copied':
        return home_copied;
      case 'home_locked':
        return home_locked;
      case 'home_in':
        return home_in;
      case 'home_family':
        return home_family;
      case 'home_basic':
        return home_basic;
      case 'home_settings':
        return home_settings;
      case 'home_move':
        return home_move;
      case 'home_move_btn':
        return home_move_btn;
      case 'home_copy_in':
        return home_copy_in;
      case 'home_note':
        return home_note;
      case 'home_no_android':
        return home_no_android;
      case 'home_not_here':
        return home_not_here;
      case 'ed_backup_note':
        return ed_backup_note;
      case 'group_rest':
        return group_rest;
      case 'ed_differ':
        return ed_differ;
      case 'ed_save':
        return ed_save;
      case 'ed_sync_now':
        return ed_sync_now;
      case 'ed_device_only':
        return ed_device_only;
      case 'ed_syncing_btn':
        return ed_syncing_btn;
      case 'ed_pick':
        return ed_pick;
      case 'ed_same_btn':
        return ed_same_btn;
      case 'ed_encrypted':
        return ed_encrypted;
      case 'ed_saved':
        return ed_saved;
      case 'ed_leave_title':
        return ed_leave_title;
      case 'ed_leave_body':
        return ed_leave_body;
      case 'ed_leave_drop':
        return ed_leave_drop;
      case 'pr_looking':
        return pr_looking;
      case 'pr_reading':
        return pr_reading;
      case 'pr_adding':
        return pr_adding;
      case 'pr_sending':
        return pr_sending;
      case 'pr_files_up':
        return pr_files_up;
      case 'pr_files_down':
        return pr_files_down;
      case 'pr_count':
        return pr_count;
      case 'on_title':
        return on_title;
      case 'on_looking':
        return on_looking;
      case 'on_p1_t':
        return on_p1_t;
      case 'on_p1_b':
        return on_p1_b;
      case 'on_p2_t':
        return on_p2_t;
      case 'on_p2_b':
        return on_p2_b;
      case 'on_p2_b_icloud':
        return on_p2_b_icloud;
      case 'on_p3_t':
        return on_p3_t;
      case 'on_p3_b':
        return on_p3_b;
      case 'on_agree':
        return on_agree;
      case 'on_agree_first':
        return on_agree_first;
      case 'on_mobile':
        return on_mobile;
      case 'on_mobile_sub':
        return on_mobile_sub;
      case 'mobile_body':
        return mobile_body;
      case 'on_pw_have':
        return on_pw_have;
      case 'on_pw_have_b':
        return on_pw_have_b;
      case 'on_pw_first':
        return on_pw_first;
      case 'on_pw_new':
        return on_pw_new;
      case 'on_pw_icloud':
        return on_pw_icloud;
      case 'on_pw_all':
        return on_pw_all;
      case 'on_pw_new_body':
        return on_pw_new_body;
      case 'on_btn':
        return on_btn;
      case 'on_no_password':
        return on_no_password;
      case 'on_wait':
        return on_wait;
      case 'on_others':
        return on_others;
      case 'on_rejoin':
        return on_rejoin;
      case 'jo_title':
        return jo_title;
      case 'jo_title_maybe':
        return jo_title_maybe;
      case 'jo_mine':
        return jo_mine;
      case 'jo_maybe':
        return jo_maybe;
      case 'jo_no':
        return jo_no;
      case 'jo_own':
        return jo_own;
      case 'jo_pw':
        return jo_pw;
      case 'jo_pw_wrong':
        return jo_pw_wrong;
      case 'jo_pw_lost':
        return jo_pw_lost;
      case 'jo_no_password':
        return jo_no_password;
      case 'jo_no_password_code':
        return jo_no_password_code;
      case 'jo_open':
        return jo_open;
      case 'jo_what':
        return jo_what;
      case 'jo_in':
        return jo_in;
      case 'jo_out':
        return jo_out;
      case 'jo_same':
        return jo_same;
      case 'jo_unread':
        return jo_unread;
      case 'jo_btn':
        return jo_btn;
      case 'jo_unfinished':
        return jo_unfinished;
      case 'jo_too_new':
        return jo_too_new;
      case 'er_denied':
        return er_denied;
      case 'er_offline':
        return er_offline;
      case 'er_signed_out':
        return er_signed_out;
      case 'er_icloud_out':
        return er_icloud_out;
      case 'er_icloud_silent':
        return er_icloud_silent;
      case 'er_other_account':
        return er_other_account;
      case 'er_full':
        return er_full;
      case 'er_failed':
        return er_failed;
      case 'er_failed_plain':
        return er_failed_plain;
      case 'er_busy':
        return er_busy;
      case 'er_retry':
        return er_retry;
      case 'ad_title':
        return ad_title;
      case 'ad_body':
        return ad_body;
      case 'ad_yes':
        return ad_yes;
      case 'ad_no':
        return ad_no;
      case 'ad_left_out':
        return ad_left_out;
      case 'ad_left_out_n':
        return ad_left_out_n;
      case 'ad_people':
        return ad_people;
      case 'ad_people_body':
        return ad_people_body;
      case 'ad_people_none':
        return ad_people_none;
      case 'ad_ask_a11y':
        return ad_ask_a11y;
      case 'jc_title':
        return jc_title;
      case 'jc_sub':
        return jc_sub;
      case 'jc_how':
        return jc_how;
      case 'jc_once':
        return jc_once;
      case 'jc_show':
        return jc_show;
      case 'jc_reason':
        return jc_reason;
      case 'jc_no_lock':
        return jc_no_lock;
      case 'jc_refused':
        return jc_refused;
      case 'jc_making':
        return jc_making;
      case 'jc_ready':
        return jc_ready;
      case 'jc_qr_a11y':
        return jc_qr_a11y;
      case 'jc_until':
        return jc_until;
      case 'jc_type':
        return jc_type;
      case 'jc_typed':
        return jc_typed;
      case 'jc_done':
        return jc_done;
      case 'jc_again':
        return jc_again;
      case 'jc_over':
        return jc_over;
      case 'jc_left':
        return jc_left;
      case 'jc_seen':
        return jc_seen;
      case 'jc_seen_still':
        return jc_seen_still;
      case 'jc_left_still':
        return jc_left_still;
      case 'jc_ending':
        return jc_ending;
      case 'js_btn':
        return js_btn;
      case 'js_title':
        return js_title;
      case 'js_how':
        return js_how;
      case 'js_point':
        return js_point;
      case 'js_not':
        return js_not;
      case 'js_bad':
        return js_bad;
      case 'js_gone':
        return js_gone;
      case 'js_no_camera':
        return js_no_camera;
      case 'js_type':
        return js_type;
      case 'js_length':
        return js_length;
      case 'js_first':
        return js_first;
      case 'cl_title':
        return cl_title;
      case 'cl_accounts':
        return cl_accounts;
      case 'cl_intro':
        return cl_intro;
      case 'cl_intro_device':
        return cl_intro_device;
      case 'cl_connect_hint':
        return cl_connect_hint;
      case 'cl_connected_n':
        return cl_connected_n;
      case 'cl_connected_none':
        return cl_connected_none;
      case 'cl_syncs_n':
        return cl_syncs_n;
      case 'cl_backup':
        return cl_backup;
      case 'cl_sync':
        return cl_sync;
      case 'cl_disconnect_a11y':
        return cl_disconnect_a11y;
      case 'cl_dis_title':
        return cl_dis_title;
      case 'cl_dis_body':
        return cl_dis_body;
      case 'cl_dis_here':
        return cl_dis_here;
      case 'cl_dis_here_b':
        return cl_dis_here_b;
      case 'cl_dis_all':
        return cl_dis_all;
      case 'cl_dis_all_b':
        return cl_dis_all_b;
      case 'cl_cancel':
        return cl_cancel;
      case 'lo_title':
        return lo_title;
      case 'lo_files':
        return lo_files;
      case 'lo_unread':
        return lo_unread;
      case 'lo_lost':
        return lo_lost;
      case 'lo_kept':
        return lo_kept;
      case 'lo_first':
        return lo_first;
      case 'lo_go':
        return lo_go;
      case 'cl_stopped':
        return cl_stopped;
      case 'cl_deleted':
        return cl_deleted;
      case 'cl_delete':
        return cl_delete;
      case 'cl_flag_off':
        return cl_flag_off;
      case 'cl_password':
        return cl_password;
      case 'cl_password_sub':
        return cl_password_sub;
      case 'cl_password_done':
        return cl_password_done;
      case 'cl_new_key':
        return cl_new_key;
      case 'cl_new_key_sub':
        return cl_new_key_sub;
      case 'cl_new_key_body':
        return cl_new_key_body;
      case 'cl_new_key_btn':
        return cl_new_key_btn;
      case 'at_open':
        return at_open;
      case 'at_open_title':
        return at_open_title;
      case 'at_other_body':
        return at_other_body;
      case 'at_other_btn':
        return at_other_btn;
      case 'at_other_icloud':
        return at_other_icloud;
      case 'at_not_found_body':
        return at_not_found_body;
      case 'at_not_found_again':
        return at_not_found_again;
      case 'at_left_title':
        return at_left_title;
      case 'at_left_body':
        return at_left_body;
      case 'at_left_first':
        return at_left_first;
      case 'at_left_look':
        return at_left_look;
      case 'at_left_delete':
        return at_left_delete;
      case 'at_full_title':
        return at_full_title;
      case 'at_full_body':
        return at_full_body;
      case 'sa_title':
        return sa_title;
      case 'sa_body':
        return sa_body;
      case 'sa_newer_title':
        return sa_newer_title;
      case 'sa_newer_body':
        return sa_newer_body;
      case 'sa_item':
        return sa_item;
      case 'sa_more':
        return sa_more;
      case 'at_gone_title':
        return at_gone_title;
      case 'at_gone_body':
        return at_gone_body;
      case 'at_gone_btn':
        return at_gone_btn;
      case 'at_gone_stop':
        return at_gone_stop;
      case 'at_account_title':
        return at_account_title;
      case 'at_account_body':
        return at_account_body;
      case 'at_account_btn':
        return at_account_btn;
      case 'at_paused_title':
        return at_paused_title;
      case 'at_paused_body':
        return at_paused_body;
      case 'at_paused_yes':
        return at_paused_yes;
      case 'at_paused_no':
        return at_paused_no;
      case 'at_same_title':
        return at_same_title;
      case 'at_same_body':
        return at_same_body;
      case 'at_same_n':
        return at_same_n;
      case 'at_same_none':
        return at_same_none;
      case 'at_same_pick':
        return at_same_pick;
      case 'at_same_in_use':
        return at_same_in_use;
      case 'rv_title':
        return rv_title;
      case 'rv_deleted':
        return rv_deleted;
      case 'rv_differs':
        return rv_differs;
      case 'rv_meanwhile':
        return rv_meanwhile;
      case 'rv_keep':
        return rv_keep;
      case 'rv_delete':
        return rv_delete;
      case 'rv_in_use':
        return rv_in_use;
      case 'rv_before':
        return rv_before;
      case 'rv_item_in':
        return rv_item_in;
      case 'rv_reading':
        return rv_reading;
      case 'rv_check_in':
        return rv_check_in;
      case 'rv_measure':
        return rv_measure;
      case 'rv_from_here':
        return rv_from_here;
      case 'rv_from_there':
        return rv_from_there;
      case 'rv_file':
        return rv_file;
      case 'rv_file_here':
        return rv_file_here;
      case 'rv_file_there':
        return rv_file_there;
      case 'rv_photo_here':
        return rv_photo_here;
      case 'rv_photo_there':
        return rv_photo_there;
      case 'rv_temp':
        return rv_temp;
      case 'rv_details':
        return rv_details;
      case 'rv_details_own':
        return rv_details_own;
      case 'rv_whose':
        return rv_whose;
      case 'rv_yes':
        return rv_yes;
      case 'rv_no':
        return rv_no;
      case 'rv_empty':
        return rv_empty;
      case 'rv_fields':
        return rv_fields;
      case 'rv_what':
        return rv_what;
      case 'rv_plan_name':
        return rv_plan_name;
      case 'rv_plan_dose':
        return rv_plan_dose;
      case 'rv_plan_times':
        return rv_plan_times;
      case 'rv_plan_dates':
        return rv_plan_dates;
      case 'rv_plan_controlled':
        return rv_plan_controlled;
      case 'rv_plan_note':
        return rv_plan_note;
      case 'rv_plan_nothing':
        return rv_plan_nothing;
      case 'md_no_dose':
        return md_no_dose;
      case 'md_daily':
        return md_daily;
      case 'md_days':
        return md_days;
      case 'md_once':
        return md_once;
      case 'md_hours':
        return md_hours;
      case 'md_every':
        return md_every;
      case 'md_first':
        return md_first;
      case 'md_last':
        return md_last;
      case 'md_stopped':
        return md_stopped;
      case 'md_open':
        return md_open;
      case 'md_note':
        return md_note;
      case 'md_asked':
        return md_asked;
      case 'md_asked_there':
        return md_asked_there;
      case 'md_deleted':
        return md_deleted;
      case 'md_deleted_there':
        return md_deleted_there;
      case 'md_same_t':
        return md_same_t;
      case 'md_same_b':
        return md_same_b;
      case 'md_same_both':
        return md_same_both;
      case 'md_same_keep':
        return md_same_keep;
      case 'md_same_all':
        return md_same_all;
      case 'md_none_t':
        return md_none_t;
      case 'md_none_b':
        return md_none_b;
      case 'md_none_yes':
        return md_none_yes;
      case 'md_none_back':
        return md_none_back;
      case 'md_none_yes_done':
        return md_none_yes_done;
      case 'md_none_back_done':
        return md_none_back_done;
      case 'md_stale':
        return md_stale;
      case 'md_never':
        return md_never;
      case 'md_stale_body':
        return md_stale_body;
      case 'del_also':
        return del_also;
      case 'del_also_n':
        return del_also_n;
      case 'del_also_kind':
        return del_also_kind;
      case 'rs_left_out':
        return rs_left_out;
      case 'rs_replace':
        return rs_replace;
      case 'rs_open':
        return rs_open;
      case 'ac_go_online':
        return ac_go_online;
      case 'pv_intro_body':
        return pv_intro_body;
      case 'pv_collect_body':
        return pv_collect_body;
      case 'consent_stays':
        return consent_stays;
      case 'stays_local':
        return stays_local;
      case 'go_done_help':
        return go_done_help;
      case 'go_help':
        return go_help;
      case 'pf_secure':
        return pf_secure;
      case 'care_add_note':
        return care_add_note;
      case 'care_import_note':
        return care_import_note;
      case 'pv_deletion_body':
        return pv_deletion_body;
      case 'where_body':
        return where_body;
      case 'store_whole_journal':
        return store_whole_journal;
      case 'eco_share_text':
        return eco_share_text;
      case 'care_add_help':
        return care_add_help;
      case 'saved_local':
        return saved_local;
      case 'ac_rm_title':
        return ac_rm_title;
      case 'ac_rm_body':
        return ac_rm_body;
      case 'ac_rm_keep':
        return ac_rm_keep;
      case 'ac_rm_delete':
        return ac_rm_delete;
      case 'ac_owed':
        return ac_owed;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class RvFieldsOwnSyncStrings implements i69n.I69nMessageBundle {
  final OwnSyncStrings _parent;
  const RvFieldsOwnSyncStrings(this._parent);
  String get name => "Name";
  String get severity => "Severity";
  String get is_controlled_substance => "Controlled medicine";
  String get icd10_code => "Diagnosis code";
  String get onset_year => "Year it started";
  String get phone => "Phone";
  String get phone2 => "Second phone";
  String get email => "Email";
  String get relation => "Relationship";
  String get is_primary => "First to call";
  String get blood_type => "Blood type";
  String get weight_kg => "Weight (kg)";
  String get height_cm => "Height (cm)";
  String get type => "Type";
  String get specialty => "Specialty";
  String get clinic => "Clinic";
  String get address => "Address";
  String get map_url => "Map link";
  String get notes => "Notes";
  String get display_name => "Name";
  String get date_of_birth => "Date of birth";
  String get sex => "Sex";
  String get gender => "Gender";
  String get national_id => "National ID";
  String get relationship => "Relationship";
  String get created_at => "Date added";
  String get title => "Title";
  String get recorded_on => "Date";
  String get fetal_hr_bpm => "Heart rate (bpm)";
  String get efw_g => "Est. weight (g)";
  String get other => "Other measurement";
  String get tags => "Tags";
  String get result_note => "Result";
  String get taken_at => "Date";
  String get filing => "Type";
  String get file => "About the file";
  String get attachment => "File";
  String get attachment_kind => "Kind of file";
  String get clinician => "Prescribed by";
  String get reference => "Reference";
  String get items => "Medicines";
  String get issued_at => "Date issued";
  String get valid_until => "Valid until";
  String get source => "Added by";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'severity':
        return severity;
      case 'is_controlled_substance':
        return is_controlled_substance;
      case 'icd10_code':
        return icd10_code;
      case 'onset_year':
        return onset_year;
      case 'phone':
        return phone;
      case 'phone2':
        return phone2;
      case 'email':
        return email;
      case 'relation':
        return relation;
      case 'is_primary':
        return is_primary;
      case 'blood_type':
        return blood_type;
      case 'weight_kg':
        return weight_kg;
      case 'height_cm':
        return height_cm;
      case 'type':
        return type;
      case 'specialty':
        return specialty;
      case 'clinic':
        return clinic;
      case 'address':
        return address;
      case 'map_url':
        return map_url;
      case 'notes':
        return notes;
      case 'display_name':
        return display_name;
      case 'date_of_birth':
        return date_of_birth;
      case 'sex':
        return sex;
      case 'gender':
        return gender;
      case 'national_id':
        return national_id;
      case 'relationship':
        return relationship;
      case 'created_at':
        return created_at;
      case 'title':
        return title;
      case 'recorded_on':
        return recorded_on;
      case 'fetal_hr_bpm':
        return fetal_hr_bpm;
      case 'efw_g':
        return efw_g;
      case 'other':
        return other;
      case 'tags':
        return tags;
      case 'result_note':
        return result_note;
      case 'taken_at':
        return taken_at;
      case 'filing':
        return filing;
      case 'file':
        return file;
      case 'attachment':
        return attachment;
      case 'attachment_kind':
        return attachment_kind;
      case 'clinician':
        return clinician;
      case 'reference':
        return reference;
      case 'items':
        return items;
      case 'issued_at':
        return issued_at;
      case 'valid_until':
        return valid_until;
      case 'source':
        return source;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}
