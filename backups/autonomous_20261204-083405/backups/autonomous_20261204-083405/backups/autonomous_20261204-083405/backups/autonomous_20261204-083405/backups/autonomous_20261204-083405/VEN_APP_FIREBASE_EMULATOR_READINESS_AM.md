# VEN APP: تقرير جاهزية Firebase Emulator

**الحالة العامة:** تم تنفيذ تكامل محلي فعلي مع Firebase والتحقق منه بالمحاكيات والاختبارات. هذا لا يعني أن التطبيق جاهز للإنتاج؛ بناء APK تعذر بسبب مهلة اتصال بمستودع Google Maven، كما أن إعداد وظائف الإدارة والإنتاج يحتاج موافقات المالك.

## A. الملفات التي تمت مراجعتها

- Flutter: `flutter_integration/lib/config/app_config.dart`، `main.dart`، خدمات المقالات والمصادقة والإشعارات والمفضلة وFirebase، وشاشات الحساب والتسجيل والتفاصيل والإعدادات.
- Firebase: `firebase.json`، `firestore.rules`، `storage.rules`، `firestore.indexes.json`، واختبارات `firebase/rules_tests`.
- البيانات: نماذج `news/models.py` ومصدّر `ops/data/export_django_to_json.py`.
- إعداد Android وiOS: معرفات التطبيق وملفات إعداد Firebase الأصلية.

## B. الملفات المنشأة أو المعدلة في هذه المرحلة

- Flutter: `flutter_integration/lib/services/firebase_runtime.dart`، وخدمات `firebase_content_repository.dart`، `firebase_auth_service.dart`، `article_service.dart`، `auth_service.dart`، `bookmark_service.dart`، `notification_service.dart`، `feedback_service.dart`.
- Flutter UI: `flutter_integration/lib/main.dart`، وشاشات `account_screen.dart`، `auth_screen.dart`، `article_detail_screen.dart`، `notification_history_screen.dart`، `settings_screen.dart`.
- الاختبارات والإعدادات: `flutter_integration/test/firebase_content_repository_test.dart`، `firebase/rules_tests/rules.test.cjs`، `firebase/rules_tests/package.json`، وملف القفل `firebase/rules_tests/package-lock.json`.
- Firebase: `firebase.json`، `firestore.rules`، `storage.rules`، وملف الفهارس الجديد `firestore.indexes.json`.
- البيانات والتقرير: `ops/data/export_django_to_json.py`، وهذا التقرير.

كان مستودع العمل متسخاً قبل بدء هذه المرحلة وفيه تغييرات كثيرة غير مرتبطة. لم أعدّل أو أحذف بقية التغييرات ولم أنفذ Git reset أو commit.

## C. الميزات المنفذة فعلياً

- تهيئة Firebase قبل تشغيل واجهة التطبيق. إعداد المحاكيات محصور في Debug عبر `USE_FIREBASE_EMULATORS`; عنوان Android Emulator الافتراضي هو `10.0.2.2`، ويمكن تغييره بمتغيرات البناء. لا يُفعّل مسار المحاكيات في Release.
- Release يختار Firebase بدلاً من عنوان Render/Django. فشل تهيئة Firebase لا يمنع تشغيل غلاف التطبيق للضيف؛ عمليات البيانات تعرض مسارات الخطأ والمحاولة مجدداً.
- قراءة أخبار Firestore من `news`، والتصنيفات النشطة، وتفاصيل المقال، والبحث متعدد الكلمات، والصفحات باستخدام cursor. توجد فهارس مركبة مطلوبة في `firestore.indexes.json`.
- المصادقة بالبريد الإلكتروني وكلمة المرور، وإنشاء وقراءة ملف المستخدم، وتسجيل الخروج. تسجيل الدخول في Firebase يستخدم البريد الإلكتروني؛ تسجيل الدخول باسم المستخدم غير مدعوم لأن قواعد الخصوصية تمنع بحثاً عاماً عن البريد.
- المفضلة تُحفظ في Firestore للمستخدم المسجل؛ وضع الضيف يحتفظ بالمفضلة المحلية الحالية.
- تفضيلات الإشعارات وسجلها وتسجيل أجهزة FCM تُستخدم عبر Firestore في وضع Firebase. إرسال Push من خادم غير منفذ.
- إرسال الملاحظات يستخدم Firestore، مع قيود للقيم والمالك وقراءة الإدارة.
- صور المقال تُقرأ من Firebase Storage، مع معالجة حالة الصورة المفقودة، ذاكرة التخزين المؤقت للصورة في Flutter، وفحص محلي لتوقيع JPEG/PNG/WebP والحجم حتى 10 MB. لا توجد أزرار تنزيل أو حفظ للمعرض.
- قواعد Firestore وStorage تمنع الكتابة غير المصرح بها، وتقيّد المفضلة والملفات الشخصية والأجهزة للمستخدم، وتتطلب claim موثوقاً `editor` أو `superadmin` للنشر والرفع.

## D. الميزات غير المكتملة

- لا يوجد مجلد Cloud Functions أو خادم Firebase Admin. لذلك لا يوجد مسار موثوق لتعيين custom claims، أو واجهة نشر أخبار إدارية تعمل على Firebase، أو إرسال FCM من خادم.
- مشاركة روابط المقال، تسجيل دخول لوحة الإدارة، إعدادات الإعلانات/الإصدار، وبعض الخدمات الاختيارية لا تزال مرتبطة بواجهة Django أو تتوقف عند غياب URL. لم يُضف لها fallback إنتاجي إلى Django؛ يجب استكمالها بخدمات Firebase أو اعتمادها كميزات غير متاحة قبل الإطلاق.
- ضغط الصور غير منفذ. قواعد Storage تستطيع فحص الحجم وMIME وامتداد الملف، لكنها لا تفحص توقيع بايتات الملف؛ الفحص الفعلي للتوقيع حالياً على العميل فقط.
- لم يتم إعداد App Check أو ضوابط حدّ معدل لإرسال الملاحظات العامة؛ يلزم ذلك للحد من إساءة الاستخدام.
- لم تُنشر فهارس أو قواعد إلى المشروع الحي، ولم تُستورد بيانات إلى Firestore.
- لم يتم اختبار تثبيت التطبيق على Android Emulator بسبب فشل تنزيل مكتبة Android المطلوبة؛ اختبارات Flutter المحلية لا تعادل اختبار جهاز متصل بالمحاكي.

## E. خدمات Emulator

تم تشغيل Auth وFirestore وStorage بنجاح عبر Firebase CLI على المشروع الوهمي `demo-ven-app` ثم إيقافها بعد الاختبار. لم يُشغّل Functions لعدم وجود تطبيق Functions في المستودع. إصدار CLI هو `15.34.2`. Java 17 الافتراضي غير مدعوم لهذا الإصدار؛ تم استخدام JDK 27 الموجود محلياً. ظهر تحذير Java داخلي غير مانع وتحذير تكرار Emulator Suite، لكن الاختبارات اكتملت وتوقفت الخدمات.

## F. أوامر الاختبار والنتائج الفعلية

- `flutter pub get`: نجح.
- `flutter analyze`: لا توجد أخطاء؛ ظهرت 20 ملاحظة معلوماتية عن deprecations وتفضيلات `const`.
- `flutter test --reporter expanded`: نجحت الاختبارات كاملة، **93 اختباراً**.
- `npm --prefix firebase/rules_tests run test:emulators`: **11 اختباراً ناجحاً، 0 فشل**؛ يتضمن إنشاء حساب Auth حقيقياً في المحاكي، إنشاء ملف Firestore ومفضلة بهوية Auth نفسها، وقراءة الأخبار والتصنيفات والتفاصيل والبحث والصفحات واختبارات قواعد Storage.
- `npm audit --prefix firebase/rules_tests --audit-level=high`: لا توجد ثغرات بعد تثبيت override لـ`@grpc/grpc-js`؛ النتيجة 0 vulnerabilities.
- `python ops/data/export_django_to_json.py --dry-run`: صحيح؛ 8 تصنيفات و7 مقالات، بلا أخطاء أو تكرار IDs/slugs.
- تصديران متتاليان إلى مجلد مؤقت أعطيا hashes متطابقة. الملفات المتطابقة لم تُكتب فوقها، وحُذف مجلد الاختبار المؤقت فقط.
- `flutter build apk --debug --dart-define=USE_FIREBASE_BACKEND=true --dart-define=USE_FIREBASE_EMULATORS=true`: فشل مرتين قبل اكتمال البناء بسبب `Read timed out` عند تنزيل `firebase-firestore-27.1.0.aar` من `dl.google.com`. لا أعد ذلك نجاحاً في البناء.
- لم يُجرّب Release build: لا توجد ملفات توقيع Android `key.properties` أو `key.jks`.

## G. نتائج اختبارات الأمان

اختبارات المحاكي أثبتت منع الضيف والمستخدم العادي من نشر الأخبار، منع تعديل المستخدم لدوره أو ملف مستخدم آخر، حصر المفضلة والأجهزة بمالكها، قبول feedback مضبوط فقط، ومنع المستخدم العادي من قراءة feedback أو رفع صور. اختبرت كذلك قراءة الصور العامة ورفض MIME/امتداد غير متطابق وحجم أكبر من 10 MB. كل الاختبارات الـ11 اجتازت.

## H. المتطلبات الناقصة أو العوائق

- للوصول إلى Firebase Console وإعداد الإنتاج يلزم قرار المالك وموافقة منفصلة على أي تفعيل للفوترة. لم أفعّل Blaze.
- يلزم إصلاح/استقرار الاتصال بـGoogle Maven لتنزيل `firebase-firestore-27.1.0.aar`، ثم إعادة بناء APK.
- يلزم مفتاح توقيع إصدار Android وإعدادات المتجر. iOS لا يمكن بناؤه محلياً على Windows.
- قاعدة SQLite الحالية لا تحتوي عمود `accounts_customuser.firebase_uid` المتوقع من Django model. المصدّر اكتشف ذلك دون تعديل قاعدة البيانات، وحافظ على `authorId` وأصدر تحذيراً بأن `authorUid` غير متاح.

## I. إجراءات Firebase Console المطلوبة من المالك لاحقاً

- التحقق من إعداد مشروع `ven-app-eefd2` وتفعيل Email/Password Auth.
- إنشاء/التحقق من Firestore وقاعدة Storage الإنتاجية، ثم مراجعة ونشر القواعد والفهارس بعد موافقة صريحة.
- تحديد خطة إدارة claims ومهام النشر والإشعارات بخادم موثوق أو Cloud Functions.
- إعداد App Check، نطاقات الروابط، وسياسة الصور.
- مراجعة متطلبات خطة Firebase والفوترة لخدمات Storage/Functions قبل أي تفعيل. لا ينفذ هذا التقرير أي إجراء حي.
- اعتماد خطة ترحيل البيانات بعد تدقيق المطابقة والنسخ الاحتياطية، مع إبقاء Django/PostgreSQL مصدراً للرجوع حتى اكتمال parity.

## J. حدود الإنتاج والسلامة

لم يتم تفعيل الفوترة، أو نشر قواعد/فهارس/وظائف إلى المشروع الحي، أو ترحيل أو حذف بيانات الإنتاج، أو تنفيذ أوامر قواعد بيانات مدمرة. اختبارات Firebase استخدمت `demo-ven-app` فقط. لم يُعثر على مفاتيح Admin SDK أو service-account خاصة داخل مصادر Flutter. ملفات Google Services الأصلية تحتوي إعدادات تطبيق Firebase العامة وليست اعتماد Admin SDK. لم أغيّر نماذج Django أو قاعدة PostgreSQL؛ التغيير في مسار البيانات اقتصر على تحسين أداة التصدير الآمنة.

## K. حالة Git

كان هناك عدد كبير من الملفات المعدلة وغير المتتبعة قبل العمل. الحالة النهائية تضم 260 مدخلاً عند احتساب كل الملفات غير المتتبعة منفردة؛ يشمل ذلك تغييرات سابقة وملفات مولدة محلية. لم أعدّل أو أحذف التغييرات السابقة خارج نطاق الملفات المذكورة في القسم B، ولم أنشئ commit أو branch. حُذفت فقط ملفات Emulator debug logs التي أنشأتها اختبارات هذه المرحلة.
