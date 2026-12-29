// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;
import 'messages.i69n.dart';

String get _languageCode => 'ar';
String get _localeName => 'ar';

class Messages_ar extends Messages {
  const Messages_ar();
  AccountMessages_ar get account => AccountMessages_ar(this);
  HandleMessages_ar get handle => HandleMessages_ar(this);
  String get backupTitle => "التخزين والسحابة";
  String get backupNow => "نسخ احتياطي الآن";
  String get confirmIdentityTitle => "تأكيد هويتك";
  String get confirmIdentityBody => "يتطلب تغيير دولتك تأكيد هويتك. سيُطلب منك تسجيل الدخول مجددًا.";
  String get privacyDisclosureTitle => "إشعار الخصوصية";
  String privacyDisclosureBody(String authority) => "بياناتك الآن تحت إشراف $authority. اقرأ شروط الخصوصية الجديدة.";
  String get iUnderstand => "فهمت";
  String get loadError => "تعذّر تحميل حسابك. حاول مرة أخرى.";
  String get noAccount => "لا يوجد حساب.";
  String get selected => "محدد";
  String get countryWarning => "لتغيير الدولة، أعد تسجيل الدخول.";
  String get languageIntro => "اختر لغتك المفضلة.";
  String get handleFormatHint => "استخدم من 3 إلى 30 حرفًا إنجليزيًا أو رقمًا أو _ فقط.";
  String get handleCheckFailed => "تعذّر التحقق من هذا الاسم. حاول مرة أخرى.";
  String get claimTitle => "احجز اسم المستخدم";
  String get claimIntro => "اختر اسم مستخدم فريدًا. يمكن للآخرين البحث عنك به.";
  String get suggestions => "اقتراحات";
  String get claimAction => "حجز الاسم";
  String get sectionAccount => "الحساب";
  String get sectionBackup => "النسخ الاحتياطي";
  String get sectionPrivacy => "الخصوصية";
  String get sectionEmergency => "الطوارئ";
  String get rowHandle => "اسم المستخدم";
  String get notSet => "غير محدد";
  String get rowSessions => "الأجهزة";
  String get rowDeleteAccount => "حذف الحساب";
  String get rowEmergencyCard => "بطاقة الطوارئ";
  String get notAvailableYet => "غير متاح بعد.";
  String get backupUnavailable => "النسخ الاحتياطي السحابي غير متاح الآن.";
  String backupKept(String target) => "نسختك الاحتياطية في $target محفوظة";
  String get backupRestore => "استعادة";
  String get targetIcloud => "آي كلاود";
  String get targetDrive => "جوجل درايف";
  String get statusNever => "لا توجد نسخة احتياطية بعد";
  String get statusSyncing => "جارٍ النسخ الاحتياطي…";
  String statusProgress(String done, String total) => "جارٍ نسخ $done من $total ملف";
  String statusSynced(String when) => "آخر نسخة احتياطية $when";
  String statusStale(String when) => "آخر نسخة احتياطية $when. مرّ أكثر من أسبوع، فانسخ احتياطيًا الآن.";
  String get statusOffline => "لا يوجد اتصال. سيتم النسخ عند الاتصال.";
  String get statusError => "لم تكتمل آخر نسخة احتياطية. ستُعاد المحاولة.";
  String get statusNotAnswering => "لا يستجيب آي كلاود. ربما يطلب الجهاز كلمة مرور حساب Apple: يلزم فتح الإعدادات.";
  String statusSignedOut(String target) => "هذا الجهاز غير مسجّل في $target.";
  String statusQuotaFull(String target) => "مساحة $target ممتلئة. أفرغ بعض المساحة ثم أعد النسخ الاحتياطي.";
  String get statusOwnedElsewhere => "أنشأ هذه النسخة جهاز آخر، أو هذا الجهاز قبل إعادة تثبيت بلسم.";
  String get statusNeedsPassword => "أضف كلمة مرور لبدء النسخ الاحتياطي.";
  String statusLowSpace(String size) => "أفرغ $size على هذا الجهاز لإجراء النسخ الاحتياطي.";
  String get statusPaused => "النسخ الاحتياطي متوقف مؤقتًا.";
  String get agoNow => "الآن";
  String agoMinutes(String n) => "قبل $n د";
  String agoHours(String n) => "قبل $n س";
  String agoDays(String n) => "قبل $n ي";
  String get backUpSeparately => "النسخ من هذا الجهاز بدلًا منه";
  String get backupNotRun => "لم يتم تشغيل النسخ الاحتياطي.";
  String get cellularTitle => "النسخ عبر بيانات الهاتف";
  String get passwordAdd => "إضافة كلمة مرور";
  String get passwordChange => "تغيير كلمة المرور";
  String get passwordRemove => "إزالة كلمة المرور";
  String get passwordSaved => "تم حفظ كلمة المرور";
  String get passwordRemoved => "تمت إزالة كلمة المرور";
  String get passwordSheetTitle => "اختر كلمة مرور للنسخة";
  String get passwordRequiredBody => "تُقفل نسختك بهذه الكلمة، وستحتاجها لاسترجاعها على جهاز جديد.";
  String get passwordOptionalBody =>
      "اختياري. نسختك مقفلة أصلًا بمفتاح جهازك. كلمة المرور قفل ثانٍ، وتفتح النسخة على أي جهاز.";
  String get passwordField => "كلمة المرور";
  String get passwordConfirmField => "أعد كتابتها";
  String get passwordSave => "حفظ والمتابعة";
  String get passwordSkip => "ليس الآن";
  String get passwordCancel => "إلغاء";
  String get bannerAdd => "إضافة كلمة مرور";
  String get deleteBackup => "حذف النسخة الاحتياطية";
  String get deleteBackupDone => "تم حذف النسخة الاحتياطية";
  String deleteBackupFailed(String target) => "لم تُحذف النسخة الاحتياطية. قد تكون ما زالت في $target.";
  String get stopTitle => "إيقاف النسخ الاحتياطي؟";
  String get stopConfirm => "إيقاف النسخ الاحتياطي";
  String get cancel => "إلغاء";
  String get backingUp => "جارٍ النسخ الاحتياطي…";
  String get backupComplete => "اكتمل النسخ الاحتياطي";
  String get firstPasswordFailed => "تعذّر حفظ كلمة مرور النسخة، لذا بقي النسخ الاحتياطي متوقفًا. حاول مجددًا.";
  String get backupFailed => "لم يكتمل النسخ الاحتياطي.";
  String get replaceTitle => "استبدال نسختك الاحتياطية؟";
  String replaceBody(String date) => "ستُستبدل نسختك الاحتياطية من $date. هل تريد استعادتها بدلًا من ذلك؟";
  String get replaceBodyNoDate => "ستُستبدل نسختك الاحتياطية. هل تريد استعادتها بدلًا من ذلك؟";
  String get replaceConfirm => "استبدال";
  String erasedOld(String target) => "حُذفت النسخة القديمة في $target لأن حسابًا أزلته كان لا يزال يجب محوه منها.";
  String get switchFailed => "لم تُنقل النسخة الاحتياطية. تبقى حيث كانت.";
  String get connectDrive => "ربط Google Drive";
  String get driveNotConnected => "لم يُربط Google Drive. لم يتغيّر شيء.";
  String get restoreFromDrive => "الاستعادة من Google Drive";
  String get restoreTitle => "الاسترجاع من نسخة احتياطية";
  String get finishRestore => "إكمال الاستعادة";
  String get finishRestoreSub => "لم تكتمل استعادة على هذا الجهاز";
  String get consentDeclinedNote =>
      "انسخ يومياتك احتياطيًا إلى سحابتك الخاصة، مشفّرة بالكامل، ليتمكن جهاز جديد من استعادتها.";
  String get localeTag => "ar";
  String sizeGb(String n) => "$n جيجابايت";
  String sizeMb(String n) => "$n ميجابايت";
  String todayAt(String time) => "اليوم، $time";
  String get secCloudBackup => "النسخ الاحتياطي";
  String get secWhen => "متى ننسخ";
  String get secRestore => "الاسترجاع";
  String get secStop => "إيقاف أو حذف";
  String get stOffTitle => "النسخ الاحتياطي متوقف";
  String get stOffBody => "بياناتك على هذا الجهاز فقط.";
  String get turnOn => "تشغيل النسخ الاحتياطي";
  String stRunningPct(String pct) => "جارٍ النسخ… $pct%";
  String stRunningFiles(String done, String total) => "الملفات: $done من $total. يمكنك استخدام بلسم أثناء ذلك.";
  String get stRunningBody => "يمكنك استخدام بلسم أثناء ذلك.";
  String get stOkTitle => "نسختك محدَّثة";
  String stOkBody(String when, String target) => "آخر نسخة: $when في $target";
  String stOkBodySize(String when, String target, String size) => "آخر نسخة: $when في $target · $size";
  String stNeverBody(String target) => "انسخ الآن لإنشاء أول نسخة في $target.";
  String stStaleTitleFew(String n) => "لا نسخة احتياطية منذ $n أيام";
  String stStaleTitleMany(String n) => "لا نسخة احتياطية منذ $n يومًا";
  String get wifiOnlyTitle => "في انتظار الواي فاي";
  String get wifiOnlyBody => "ستبدأ النسخة التالية عند الاتصال بالواي فاي. يمكنك السماح بالنسخ عبر بيانات الهاتف.";
  String get mobileAskTitle => "استخدام بيانات الهاتف؟";
  String get mobileAskBody => "أنت غير متصل بالواي فاي. النسخ الآن يستخدم بيانات الهاتف، وقد تُحتسب رسوم.";
  String get mobileAskOnce => "استخدمها هذه المرة";
  String get mobileAskAlways => "اسمح ببيانات الهاتف دائمًا";
  String get mobileAskWait => "انتظر الواي فاي";
  String get stOfflineTitle => "في انتظار الإنترنت";
  String get stOfflineBody => "ستبدأ النسخة التالية عند الاتصال. لم يضع شيء من جهازك.";
  String get stErrorTitle => "لم تكتمل آخر نسخة";
  String get stErrorBody => "سيحاول بلسم مجددًا تلقائيًا. لم يضع شيء من جهازك.";
  String stDriveTitle(String target) => "تم تسجيل الخروج من $target";
  String stFullTitle(String target) => "مساحة $target ممتلئة";
  String stFullIcloudBody(String target) => "لا مكان للنسخة في $target. أفرغ بعض المساحة من الإعدادات، ثم حاول مجددًا.";
  String stFullDriveBody(String need, String free) => "تحتاج النسخة $need، والمتاح $free فقط.";
  String stFullBody(String target) => "لا مكان للنسخة في $target. أفرغ بعض المساحة، ثم حاول مجددًا.";
  String get tryAgain => "حاول مجددًا";
  String get stLowTitle => "جهازك شبه ممتلئ";
  String stLowBody(String size) => "يحتاج بلسم نحو $size فارغة لتجهيز النسخة. أفرغ بعض المساحة ثم حاول مجددًا.";
  String get stLowBodyUnknown => "يحتاج بلسم مساحة فارغة أكبر لتجهيز النسخة. أفرغ بعض المساحة ثم حاول مجددًا.";
  String get seeSpace => "ما الذي يشغل المساحة؟";
  String get stNeedPwTitle => "أضف كلمة مرور للنسخة";
  String stNeedPwBody(String target) => "النسخ إلى $target يحتاج كلمة مرور. لن يُرفع شيء قبل إضافتها.";
  String get stPausedTitle => "النسخ متوقف مؤقتًا";
  String stPausedBody(String target) =>
      "النسخ متوقف مؤقتًا حتى لا تُستبدل نسختك في $target. يمكنك استرجاعها إلى هذا الجهاز، أو نسخ هذا الجهاز بدلًا منها.";
  String get stPausedReplace => "نسخ هذا الجهاز بدلًا منها";
  String get stOtherTitle => "توجد نسخة أخرى هنا بالفعل";
  String stOtherBodyNamed(String device, String target) =>
      "أُنشئت على «$device»: جهاز آخر، أو هذا الجهاز قبل إعادة تثبيت بلسم. لا ينسخ هذا الجهاز إلى $target حتى لا تُكتب نسخة فوق أخرى.";
  String stOtherBody(String target) =>
      "أنشأها جهاز آخر، أو هذا الجهاز قبل إعادة تثبيت بلسم. لا ينسخ هذا الجهاز إلى $target حتى لا تُكتب نسخة فوق أخرى.";
  String get privacyTitle => "لا يقرؤها أحد غيرك";
  String get privacyKeychain =>
      "تُقفل النسخة قبل أن تغادر جهازك بمفتاح لا يملكه إلا أجهزة Apple الخاصة بك. لا تستطيع Apple ولا Google ولا بلسم قراءتها.";
  String get privacyPassword =>
      "تُقفل النسخة بكلمة المرور التي تختارها قبل أن تغادر جهازك. لا تستطيع Apple ولا Google ولا بلسم قراءتها.";
  String cellularSub(String wifi) => "عند الإيقاف، ننسخ على $wifi فقط. قد تُحتسب رسوم بيانات.";
  String get passwordAddSub => "اختياري. قفل ثانٍ يفتح النسخة على أي جهاز.";
  String passwordAddRequiredSub(String target) => "مطلوبة للنسخ إلى $target";
  String get passwordChangeSub => "تُقفل النسخة بالكلمة الجديدة فورًا";
  String get passwordRemoveSub => "تبقى مقفلة بمفتاح جهازك";
  String get pwRequiredAndroid => "كلمة المرور مطلوبة دائمًا على أندرويد.";
  String get restoreSub => "يسأل قبل تغيير أي شيء على هذا الجهاز";
  String get stopRowSub => "تختار: إبقاء آخر نسخة أو حذفها";
  String deleteRowSub(String target) => "من $target. يبقى ما على الجهاز.";
  String get stopKeep => "إبقاء النسخ الاحتياطي";
  String get deleteTitle => "حذف النسخة الاحتياطية؟";
  String deleteLineCloud(String target) => "نحذف النسخة من $target نهائيًا ونوقف النسخ.";
  String get deleteLinePhone => "كل ما على هذا الجهاز يبقى كما هو.";
  String get deleteAck => "أفهم أنه لا يمكن التراجع";
  String moveTitle(String target) => "النقل إلى $target؟";
  String moveLineFresh(String target) => "ننشئ نسخة جديدة كاملة في $target.";
  String moveLineDeleteOld(String old) =>
      "بعد اكتمالها، نحذف النسخة القديمة من $old. لن تكون لديك نسختان في الوقت نفسه.";
  String get moveConfirm => "النقل";
  String get rmPwTitle => "إزالة كلمة مرور النسخة؟";
  String get rmPwBody =>
      "ستبقى نسختك مقفلة بمفتاح لا يملكه إلا أجهزة Apple الخاصة بك، وتفتحها على جهاز Apple جديد ببصمة الوجه أو الإصبع أو الرمز. لن تفتح على أندرويد إلا بمفتاح الاسترداد.";
  String get rmPwKeep => "إبقاؤها";
  String get pwWhatTitle => "ما كلمة مرور النسخة؟";
  String get pwWhatBodyIos =>
      "تُقفل نسختك قبل أن تغادر هذا الجهاز. يمكنك إضافة كلمة مرور تفتحها على أي جهاز. إن نسيتها، لا نستطيع استعادتها لك.";
  String get pwWhatBodyAndroid =>
      "ستختار كلمة مرور تُقفل نسختك قبل أن تغادر هذا الجهاز، وتفتحها على جهاز جديد. إن نسيتها، لا نستطيع استعادتها لك.";
  String get pwChangeTitle => "كلمة مرور جديدة للنسخة";
  String get pwChangeBody => "ستُقفل نسختك بالكلمة الجديدة من الآن. كلمة المرور القديمة لن تفتحها بعد ذلك.";
  String pwRuleLength(String min) => "$min أحرف على الأقل";
  String get pwRuleMatch => "الكلمتان متطابقتان";
  String get pwWarnTitle => "لا نستطيع استعادتها لك";
  String get pwWarnBody =>
      "لا تعرف بلسم كلمة المرور هذه. إن نسيتها، لا يمكن فتح النسخة. احفظها في مدير كلمات المرور أو في مكان آمن.";
  String get pwSavedAck => "حفظت كلمة المرور في مكان آمن";
  String get pwSaveNew => "حفظ كلمة المرور الجديدة";
  String get targetBalsmCloud => "بلسم كلاود";
  String get secClouds => "السحابات";
  String get cloudsHint => "اضغط على سحابة لترى نسختها ومساحتها، أو لفصلها.";
  String get cloudBadge => "النسخ الاحتياطي";
  String get cloudRowBackup => "النسخة";
  String get cloudSyncsOne => "مزامنة فئة واحدة";
  String cloudSyncsMany(String n) => "مزامنة $n فئات";
  String get cloudConnected => "مربوط";
  String get cloudAppleAccount => "حساب Apple على هذا الجهاز";
  String get cloudNotConnected => "غير مربوط";
  String get cloudSignedOut => "غير مسجّل الدخول";
  String get cloudBalsmSoon => "النسخ قريبًا";
  String get cloudBalsmSoonSync => "النسخ قريبًا · المزامنة متاحة";
  String get pwShow => "إظهار كلمة المرور";
  String get pwHide => "إخفاء كلمة المرور";
  String get comingSoon => "قريبًا";
  String get cloudConnect => "ربط";
  String get cloudDisconnect => "فصل";
  String get cloudTurnOff => "إيقاف";
  String get secBackupHere => "النسخة الاحتياطية هنا";
  String get secBackup => "النسخ الاحتياطي";
  String bothClouds(String a, String b) => "$a و$b";
  String get alsoHere => "انسخ هنا أيضًا";
  String alsoHereSub(String target) => "نسخة ثانية هنا، مع $target. تستهلك مساحة في الاثنتين.";
  String get secStopHere => "إيقاف";
  String get stopHere => "أوقف النسخ هنا";
  String stopHereSub(String target) => "تبقى نسختك في $target. نحذف هذه النسخة الثانية.";
  String stopHereTitle(String target) => "إيقاف النسخ إلى $target؟";
  String stopHereLineDelete(String target) => "تُحذف النسخة الموجودة في $target.";
  String stopHereLineMain(String target) => "يستمر النسخ الاحتياطي في $target.";
  String stopHereLineNoMain(String target) => "لا توجد نسخة مكتملة في $target بعد، فهذه نسختك الوحيدة.";
  String stopHereFailed(String target) => "لم تُحذف النسخة في $target، فلم يتغيّر شيء. تحقق من الاتصال وحاول مجددًا.";
  String get secondOtherTitle => "توجد نسخة أقدم هنا";
  String secondOtherBody(String target) => "جهاز آخر أنشأ النسخة في $target. نسختك الأساسية لم تتأثر.";
  String get secondReplace => "استبدلها بنسخة هذا الجهاز";
  String secondReplaceTitle(String target) => "استبدال النسخة في $target؟";
  String get secondReplaceLine => "تُحذف النسخة التي أنشأها الجهاز الآخر، مع سجلها.";
  String get secondReplaceWarn => "إن كنت لا تزال تستخدم ذلك الجهاز، يتوقف نسخه الاحتياطي هناك.";
  String disconnectLineSecond(String second, String target) =>
      "يستمر النسخ الاحتياطي في $second فقط. تبقى آخر نسخة في $target لكنها لا تتجدد.";
  String get keysOwed =>
      "تم التغيير في نسختك الاحتياطية. ما زالت نسخة في السحابة تُفتح بكلمة المرور القديمة أو مفتاح الاسترداد القديم. سيحدّثها بلسم في أقرب وقت ممكن.";
  String get moveHere => "نقل النسخة الاحتياطية إلى هنا";
  String moveHereSub(String target) => "هنا فقط، بدلًا من $target.";
  String backUpTo(String target) => "النسخ الاحتياطي إلى $target";
  String get backUpToSub => "نسخة مقفلة من كل شيء على هذا الجهاز";
  String get balsmSoonNote => "النسخ إلى بلسم كلاود قريبًا، مقفل بالطريقة نفسها.";
  String disconnectTitle(String target) => "فصل $target؟";
  String disconnectLineBackup(String target) =>
      "يتوقف النسخ الاحتياطي. تبقى آخر نسخة في $target ويمكنك الاسترجاع منها أو حذفها لاحقًا.";
  String disconnectLineNothing(String target) => "يتوقف النسخ. لم يُنسخ شيء من هذا الجهاز إلى $target.";
  String get disconnectLineSync => "تتوقف مزامنة أي بيانات إلى هذه السحابة.";
  String stStaleBody(String target, String date, String wifi) =>
      "آخر نسخة في $target كانت يوم $date. لم يتمكن بلسم من النسخ تلقائيًا؛ انسخ الآن وأنت على $wifi.";
  String stDriveBody(String target) =>
      "لا يستطيع بلسم الوصول إلى نسختك في $target. سجّل الدخول مجددًا لمتابعة النسخ. لم يضع شيء من جهازك.";
  String get signInGoogle => "تسجيل الدخول إلى جوجل";
  String get stIcloudOutTitle => "هذا الجهاز غير مسجّل في آي كلاود";
  String get stIcloudOutBody =>
      "لا يستطيع بلسم الوصول إلى نسختك حتى تسجّل الدخول بحساب Apple في الإعدادات. لم يضع شيء من جهازك.";
  String get stIcloudOutNeverBody => "لم يُنسخ شيء بعد. سجّل الدخول بحساب Apple في الإعدادات، ثم حاول مجددًا.";
  String get outIcloudBody =>
      "لم يُنسخ شيء، والنسخ الاحتياطي ما زال متوقفًا. سجّل الدخول بحساب Apple في الإعدادات، ثم حاول مجددًا.";
  String get outIcloudStill => "ما زال الجهاز غير مسجّل في آي كلاود.";
  String get outIcloudUnchanged => "هذا الجهاز غير مسجّل في آي كلاود. لم يتغيّر شيء.";
  String get outDriveTitle => "لم يُربط Google Drive";
  String get outDriveBody =>
      "لم يُنسخ شيء، والنسخ الاحتياطي ما زال متوقفًا. لاستخدام Google Drive، اسمح لبلسم عندما تسألك Google.";
  String get outDriveStill => "ما زال Google Drive غير مربوط.";
  String outUse(String target) => "استخدام $target بدلًا منه";
  String get outLater => "يمكنك تشغيل النسخ في أي وقت من الملف الشخصي › التخزين والسحابة.";
  String get takeTitle => "النسخ من هذا الجهاز؟";
  String takeBody(String target) =>
      "يبدأ هذا الجهاز نسخة خاصة به في $target. تبقى نسخة الجهاز الآخر كما هي، ويتابع ذلك الجهاز النسخ إليها.";
  String get takeNote => "إن كان على ذلك الجهاز ما ليس هنا، استرجعه هنا أولًا حتى لا يضيع.";
  String get takeRestoreFirst => "استرجاع نسختها أولًا";
  String get takeConfirm => "النسخ من هذا الجهاز";
  String get incrLine => "بعد النسخة الأولى نرفع الملفات الجديدة والمعدّلة فقط، لذا يكون النسخ سريعًا وخفيفًا.";
  String get secYourBackup => "النسخة وما فيها";
  String get whatsInTitle => "ما الذي في نسختك؟";
  String get whatsInSub => "كل اليوميات والملفات. لا تشمل إعدادات هذا الجهاز.";
  String get whatsInYes => "يُنسخ";
  String get whatsInNo => "لا يُنسخ";
  String get whatsInProfiles => "كل الملفات على هذا الجهاز: ملفك وملفات عائلتك";
  String get whatsInMeds => "الأدوية ومواعيدها وسجل الجرعات";
  String get whatsInRecords => "السجلات والتحاليل والأشعة والتقارير والوصفات";
  String get whatsInFiles => "كل ملف وصورة أرفقتها";
  String get whatsInAppPreferences => "تفضيلات التطبيق، مثل اللغة والمظهر";
  String get whatsInPhoneSettings => "إعدادات خاصة بهذا الجهاز، مثل أذونات التنبيهات";
  String get whatsInMaps => "خرائط بلا إنترنت: لا تُنسخ؛ نزّلها من جديد بعد الاسترجاع";
  String get whatsInDeleted => "حين تحذف ملفًا أو حسابًا، يُزال من النسخة أيضًا في النسخ التالي.";
  String get gotIt => "حسنًا";
  String get turnOffBody => "لن ننسخ أي شيء جديد. ماذا نفعل بالنسخة الموجودة؟";
  String get turnOffChoice => "النسخة الموجودة";
  String turnOffKeep(String target) => "إبقاؤها في $target";
  String turnOffKeepSub(String date) => "نسخة $date تبقى، ويمكنك الاسترجاع منها لاحقًا.";
  String get turnOffKeepSubNoDate => "آخر نسخة تبقى، ويمكنك الاسترجاع منها لاحقًا.";
  String get turnOffDelete => "حذفها";
  String turnOffDeleteSub(String target) => "تُحذف من $target مع كل نسخها السابقة.";
  String get turnOffNote => "كل ما على هذا الجهاز يبقى كما هو. ما تضيفه من الآن سيكون على هذا الجهاز فقط.";
  String get turnOffKeepConfirm => "إيقاف النسخ وإبقاء النسخة";
  String get turnOffDeleteConfirm => "إيقاف النسخ وحذف النسخة";
  String get deleteLineNothing => "إن ضاع الجهاز بعد ذلك، لن يكون هناك ما تسترجعه.";
  String get close => "إغلاق";
  String get healthOkTitle => "النسخة قابلة للاسترجاع";
  String healthOkOn(String date) => "آخر فحص ناجح: $date";
  String get healthOkNow => "آخر فحص: الآن";
  String get healthCheckingTitle => "نتحقق من النسخة…";
  String get healthCheckingBody => "نفتح نسخة تجريبية في الخلفية. لا يتغير شيء.";
  String get healthBadTitle => "آخر فحص وجد مشكلة";
  String healthBadBody(String date) => "في $date لم يُفتح جزء من النسخة. انسخ الآن لصنع نسخة كاملة جديدة.";
  String get healthNeverTitle => "لم تُفحص بعد";
  String get healthNeverBody => "نفتح نسخة تجريبية مرة في الأسبوع تقريبًا لنتأكد أن نسختك قابلة للاسترجاع.";
  String get healthCheckNow => "افحص الآن";
  String get healthCouldNotCheck => "تعذّر الفحص الآن. حاول لاحقًا.";
  String get healthNothingYet => "لا شيء لفحصه بعد: لم يصنع هذا الجهاز نسخة هنا.";
  String get healthNothingPaused => "لا شيء لفحصه والنسخ متوقف مؤقتًا. استرجع نسختك، أو انسخ هذا الجهاز أولًا.";
  String get healthNothingOther => "لا شيء لفحصه هنا: أنشأ هذه النسخة جهاز آخر، أو هذا الجهاز قبل إعادة تثبيت بلسم.";
  String get historyTitle => "سجل النسخ";
  String get historyRowSub => "نسخة لكل يوم من آخر 7 أيام، ونسخة أسبوعية قبلها";
  String historyNote(String target) =>
      "نحتفظ في $target بنسخة لكل يوم من آخر 7 أيام، ونسخة لكل أسبوع من الأسابيع الأربعة قبلها. تُحفظ ملفاتك مرة واحدة وتشترك فيها كل النسخ، لذا لا تأخذ النسخ القديمة مساحة تُذكر.";
  String get historyDays => "آخر 7 أيام";
  String get historyWeekly => "أسبوعيًا";
  String get historyLatest => "الأحدث";
  String get historyEarlier => "نسخة سابقة";
  String historyFrom(String size, String device) => "$size · من $device";
  String get historyBeforeRestore => "حُفظت قبل استرجاع";
  String get historyFooter => "النسخ الأقدم تُحذف تلقائيًا";
  String get historyEmpty => "لا نسخ بعد. تظهر هنا بعد أول نسخة احتياطية.";
  String get historyError => "تعذّر تحميل سجل النسخ. تحقق من الاتصال وحاول مجددًا.";
  String get historyFailed => "تعذّر تحميل سجل النسخ. حاول مجددًا.";
  String historyRestoreTitle(String date) => "الاسترجاع من نسخة $date؟";
  String get historyRestoreBody =>
      "قد تكون على هذا الجهاز تغييرات أحدث من هذه النسخة. في الخطوة التالية تختار: إضافة ما ينقص فقط، أو استبدال ما على الجهاز.";
  String get historyRestoreNote => "لا يتغير شيء قبل أن تختار.";
  String get historyContinue => "متابعة";
  String get freqTitle => "النسخ التلقائي";
  String get freqDaily => "يوميًا";
  String get freqWeekly => "أسبوعيًا";
  String get freqMonthly => "شهريًا";
  String get freqManual => "يدويًا فقط";
  String freqNote(String wifi) =>
      "يعمل النسخ التلقائي في الخلفية، على $wifi ما لم تسمح ببيانات الهاتف. يمكنك النسخ الآن في أي وقت.";
  String get recoveryKeyTitle => "مفتاح الاسترداد";
  String recoveryKeySaved(String date) => "محفوظ لديك منذ $date. يمكنك إنشاء مفتاح جديد.";
  String get recoveryKeyRemove => "إزالة مفتاح الاسترداد";
  String get recoveryKeyRemoveSub => "لن تُفتح النسخة إلا بكلمة المرور أو بالمفتاح المُزامَن";
  String get recoveryKeyRemoveTitle => "إزالة مفتاح الاسترداد؟";
  String get recoveryKeyRemoveBody =>
      "يتوقف المفتاح الذي حفظته عن العمل. بعدها لا تُفتح النسخة إلا بكلمة مرور النسخة، أو بمفتاح النسخة إن وصل إلى جهازك الجديد بالمزامنة.";
  String get recoveryKeyRemoveConfirm => "إزالة المفتاح";
  String get recoveryKeyRemoveKeep => "إبقاؤه";
  String get recoveryKeyRemoved => "أُزيل مفتاح الاسترداد";
  String get rkHeadline => "مفتاح الاسترداد";
  String get rkBody =>
      "بهذا المفتاح تفتح نسختك على جهاز جديد إن لم يكن مفتاح النسخة معك. احفظه بعيدًا عن هذا الجهاز: في مدير كلمات المرور أو مكتوبًا في مكان آمن.";
  String get rkCopy => "نسخ";
  String get rkCopied => "نُسخ";
  String get rkWarn => "لا تحتفظ بلسم بنسخة منه. إن ضاع المفتاح وكلمة المرور معًا، لا يمكن فتح النسخة.";
  String get rkAck => "حفظت المفتاح في مكان آمن خارج هذا الجهاز";
  String get rkDone => "تم";
  String get rkInsteadAndroid => "تفعيل قفل الشاشة بدلًا من ذلك";
  String get rkInsteadIos => "تشغيل سلسلة مفاتيح آي كلاود بدلًا من ذلك";
  String get rkKeychainTitle => "تشغيل سلسلة مفاتيح آي كلاود";
  String get rkKeychainHowTo =>
      "على هذا الجهاز، افتح الإعدادات › اسمك › آي كلاود › كلمات المرور وسلسلة المفاتيح، ثم شغّلها. يُحفظ مفتاح نسختك هناك، وقد لا تحتاج إلى مفتاح الاسترداد.";
  String get rkScreenLockTitle => "تفعيل قفل الشاشة";
  String get rkScreenLockHowTo =>
      "على هذا الجهاز، افتح الإعدادات › الأمان › قفل الشاشة، ثم اختر رقمًا سريًا أو نقشًا أو كلمة مرور. قد تختلف الأسماء على جهازك.";
  String get rkError => "تعذّر إنشاء مفتاح الاسترداد. تحقق من الاتصال وحاول مجددًا.";
  String get keyCardTitle => "نسختك تحتاج قفلًا";
  String get keyCardIos => "سلسلة مفاتيح آي كلاود متوقفة، لذا لا يُحفظ مفتاح النسخة. شغّلها، أو اختر كلمة مرور للنسخة.";
  String get useAnotherAccount => "استخدام حساب آخر";
  String get passwordRequiredBodyIos =>
      "سلسلة مفاتيح آي كلاود متوقفة، لذا تُقفل نسختك بهذه الكلمة بدلًا من ذلك. ستحتاجها لاسترجاعها على جهاز جديد.";
  String get passwordAddKeySub => "مطلوبة حتى يُحفظ مفتاح جهازك بأمان";
  String get pwRequiredIos => "كلمة المرور مطلوبة لأن سلسلة مفاتيح آي كلاود متوقفة. شغّلها لتصبح اختيارية.";
  String get rmPwCurrent => "أدخل كلمة المرور الحالية للتأكيد";
  String get rmPwWrong => "كلمة المرور غير صحيحة. حاول مرة أخرى.";
  String get secLock => "كيف تُقفل النسخة";
  String get phoneKeyTitle => "مفتاح جهازك";
  String get phoneKeyOnAndroid => "مع حساب Google ويحميه قفل الشاشة. على جهاز جديد تفتح النسخة بقفل الشاشة.";
  String get phoneKeyOnIos =>
      "في سلسلة مفاتيح آي كلاود. على جهاز Apple جديد تفتح النسخة ببصمة الوجه أو الإصبع أو الرمز.";
  String get phoneKeyOffAndroid => "لا يمكن حفظه بأمان: لا يوجد قفل شاشة على هذا الجهاز.";
  String get phoneKeyOffIos => "لا يمكن حفظه: سلسلة مفاتيح آي كلاود متوقفة.";
  String get phoneKeyOn => "يعمل";
  String get phoneKeyOff => "متوقف";
  String get recoveryKeyOptional => "اختياري. للانتقال بين آيفون وأندرويد.";
  String get keyCardTurnOn => "تشغيل سلسلة مفاتيح آي كلاود";
  String get keyCardPassword => "اختيار كلمة مرور للنسخة";
  String get keychainHowTo => "من الإعدادات › اسمك › آي كلاود › كلمات المرور وسلسلة المفاتيح. سنتحقق مجددًا عند عودتك.";
  String get protectTitle => "مقفلة بمفتاح جهازك";
  String get protectBody =>
      "قبل أن تغادر النسخة جهازك، نقفلها بمفتاح يُحفظ في سلسلة مفاتيح آي كلاود. لا كلمة مرور تتذكرها.";
  String get protectNewPhone => "على جهاز جديد";
  String get protectStepAccount => "سجّل الدخول بحساب Apple نفسه";
  String get protectStepUnlock => "افتحها ببصمة الوجه أو الإصبع أو رمز الجهاز";
  String get protectAddPassword => "إضافة كلمة مرور أيضًا";
  String get protectRecoveryTitle => "ستنتقل بين آيفون وأندرويد؟";
  String get protectRecoverySub => "احفظ مفتاح استرداد. مفتاح الجهاز لا ينتقل بينهما.";
  String get protectTurnOn => "تشغيل النسخ الاحتياطي";
  String get noSyncTitle => "شغّل سلسلة مفاتيح آي كلاود لتتجنب كلمة المرور";
  String get noSyncBody =>
      "نقفل النسخة بمفتاح يُحفظ في سلسلة مفاتيح آي كلاود، وهي متوقفة الآن. بدونها نحتاج كلمة مرور للنسخة.";
  String get noSyncNote => "من الإعدادات › اسمك › آي كلاود › كلمات المرور وسلسلة المفاتيح. نعيدك إلى هنا بعد تشغيلها.";
  String get noSyncUsePassword => "استخدام كلمة مرور للنسخة بدلًا من ذلك";
  String get moveLinePassword => "النسخة تحتاج كلمة مرور، سنطلبها في الخطوة التالية.";
  String get stepBack => "رجوع";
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
        return super[key];
    }
  }
}

class AccountMessages_ar extends AccountMessages {
  final Messages_ar _parent;
  const AccountMessages_ar(this._parent) : super(_parent);
  String get settings => "الإعدادات";
  String get country => "الدولة";
  String get language => "اللغة";
  String get offline => "لا يوجد إنترنت. اتصل بالإنترنت أولًا.";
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
        return super[key];
    }
  }
}

class HandleMessages_ar extends HandleMessages {
  final Messages_ar _parent;
  const HandleMessages_ar(this._parent) : super(_parent);
  String get title => "اختر اسم المستخدم";
  String get available => "متاح";
  String get taken => "غير متاح. جرّب غيره.";
  String get placeholder => "مثال: layla_hassan";
  String get invalid => "استخدم من 3 إلى 30 حرفًا إنجليزيًا أو رقمًا أو _ فقط.";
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
        return super[key];
    }
  }
}
