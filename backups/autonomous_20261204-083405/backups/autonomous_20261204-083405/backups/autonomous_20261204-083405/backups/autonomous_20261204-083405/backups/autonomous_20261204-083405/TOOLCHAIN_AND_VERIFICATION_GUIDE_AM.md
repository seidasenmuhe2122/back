# VEN APP — የToolchain ማዘጋጃና ሙሉ ሙከራ መመሪያ

ይህ መመሪያ Windows 10/11 ላይ በፕሮጀክቱ ላይ Flutter/Dart፣ Android SDK፣ Django dependencies እና Firebase Firestore Emulator ለማዘጋጀት ነው። ሁሉንም ሙከራዎች በአንድ PowerShell ስክሪፕት ያስኬዳል።

## 1. ማዘጋጀት

1. ZIP ፋይሉን በWindows ኮምፒውተርህ ላይ አውጣ።
2. የAndroid upload keystore እና `android/key.properties` በግል አካባቢህ ውስጥ ካሉ በተመሳሳይ project ውስጥ አስቀምጥ። እነዚህን በChatGPT፣ Git ወይም ZIP ውስጥ አታስገባ።
3. PowerShell ክፈት። የWindows `winget` እና የመደበኛ internet መዳረሻ ያስፈልጋሉ።
4. ወደ ፕሮጀክቱ አቃፊ ግባ።
5. የሚከተለውን አንድ ጊዜ አስኪድ፦

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\scripts\setup-and-verify-windows.ps1
```

ስክሪፕቱ ከሌሉ JDK 21፣ Node.js LTS፣ Python 3.12/3.13፣ Flutter stable፣ Android SDK Platform 36፣ Build Tools 36.0.0፣ NDK 28.2.13676358 እና Firebase CLI ለመጫን ይሞክራል። የመጀመሪያ ጭነት ብዙ ጊዜና የኢንተርኔት ዳታ ሊወስድ ይችላል።

## 2. በራስ-ሰር የሚፈተሹት

- `flutter doctor -v`
- `flutter pub get`
- `flutter analyze`
- `flutter test --reporter expanded` — ሙሉ Flutter unit/widget test suite
- `python manage.py check`
- `python manage.py test --verbosity 2` — ሙሉ Django tests
- `python manage.py makemigrations --check --dry-run`
- Firebase Firestore Emulator ላይ `firestore-tests/firestore.rules.test.cjs` የSecurity Rules ሙከራዎች
- የupload key እና `key.properties` ካሉ signed APK እና AAB build፤ ካልሆነ debug APK ብቻ ይገነባል እና signed build እንደ BLOCKED ይመዘገባል።

የውጤት ሪፖርቶች `verification-output/` ውስጥ ይቀመጣሉ። የተሳኩ፣ የወደቁ እና የተዘገዩ ሙከራዎች በተለያየ ሁኔታ ይታያሉ።

## 3. Legacy Production Data Migration

በፕሮጀክቱ ውስጥ `migrate_legacy_data_to_firestore` የሚባል የDjango management command አለ። በነባሪው **dry-run ብቻ** ነው፤ ምንም Firestore ውሂብ አይጽፍም።

የመጀመሪያ ደረጃ ሙከራውን በተረጋገጠ የlegacy SQL backup ላይ ብቻ አስኪድ፦

```powershell
.\.venv\Scripts\python.exe manage.py migrate_legacy_data_to_firestore --report verification-output\migration-dry-run.json
```

የdry-run ሪፖርቱ የFirestore Rules የርዝመት/Status ገደቦችን የሚጥሱ የCategory፣ Tag እና Article መስኮችንም ያሳያል። እነዚህ ስህተቶች ካሉ `--apply` ከመጻፉ በፊት ይቆማል። የምንጭ ውሂብ ብዛት፣ የFirestore መዳረሻ፣ የመድገም/skip ስርዓት፣ የምስል መጠን፣ የrole mapping እና የrollback እቅድ ከተረጋገጡ በኋላ ብቻ የapply ደረጃ ሊታሰብ ይችላል። የProduction Firestore ላይ ቀጥታ apply አታድርግ፤ መጀመሪያ non-production Firebase project ላይ rehearsal አድርግ።

**አስፈላጊ፦** ይህ migration የFirebase Auth ተጠቃሚዎችን አይፈጥርም፣ `adminRoles` ወይም custom claims አይቀይርም። የlegacy SQL ውሂብን አይሰርዝም። የFirebase service-account JSON፣ token፣ database password ወይም signing password በChatGPT አትላክ፤ በአካባቢያዊ environment/secret manager ብቻ አስቀምጥ።

## 4. የአሁኑ አካባቢ ገደብ

ይህን ፋይል የሚያዘጋጀው ስክሪፕት በWindows ኮምፒውተርህ ላይ ይሰራል። የእኔ የስራ አካባቢ ውጫዊ DNS/Internet መዳረሻ ስለሌለው Flutter፣ Gradle፣ npm እና pip አውርዶ እዚህ መጫን አልቻልኩም። ስለዚህ ይህ ስክሪፕት እስካሁን በWindows ላይ አልተሄደም፤ ሪፖርቱ ውጤት እስኪመጣ ድረስ ሙከራዎቹን PASS ብሎ አይቆጥርም።
