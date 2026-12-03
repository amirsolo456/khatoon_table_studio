# Khatoon Table Studio — Flutter / Dart v0.3.0

جدول‌ساز ویدئوی فارسی برای اندروید. نسخه آزمایشی، بدون APK تأییدشده.

## Windows / Android Studio

با Flutter 3.41.9 / Dart 3.11.5 یا نسخه سازگار، Android SDK، Git و پلاگین‌های Flutter و Dart:

```powershell
git clone https://github.com/amirsolo456/khatoon_table_studio.git
cd khatoon_table_studio
powershell -ExecutionPolicy Bypass -File .\setup.ps1
flutter analyze
flutter test
```

اسکریپت جدید برخلاف نسخه ZIP قبلی، اسکلت اندروید را در همین پوشه clone می‌سازد و lib و test را بازنویسی نمی‌کند. فایل‌های Java از native به android کپی می‌شوند. پوشه android تولیدشده و تنظیمات IDE در Git نگهداری نمی‌شوند؛ برای اعمال تغییرات native بعد از git pull دوباره setup.ps1 را اجرا کنید. نسخه video_player_android به 2.8.9 اصلاح شده است. Flutter/Dart SDK باید نصب و در PATH باشد.

در Android Studio از File > Open همان پوشه حاوی pubspec.yaml را انتخاب کنید. Flutter SDK path را در صورت درخواست تعیین کنید. برای اجرای اندروید، ابتدا مجوزهای SDK را تأیید و گوشی یا شبیه‌ساز را متصل کنید:

```powershell
flutter doctor --android-licenses
flutter devices
flutter run
```

بدون گوشی یا emulator هم می‌توانید کامپایل APK را امتحان کنید:

```powershell
flutter build apk --debug
```

مسیر APK در صورت موفقیت: build/app/outputs/flutter-apk/app-debug.apk

## اجزا

- lib/main.dart: رابط فارسی Material 3، انتخاب و پخش فیلم، ویرایش جدول و زمان هر خانه، جابه‌جایی، تنظیم اندازه و شفافیت، پیش‌نمایش، قبول/رد پیشنهاد AI و خروجی.
- lib/table_model.dart: مدل Dart، محدودسازی مختصات و زمان‌ها و JSON.
- native/MainActivity.java: پل MethodChannel و Media3 Transformer، ذخیره MediaStore.
- native/TablePainter.java و TableModel.java: رندر جدول هنگام export؛ پیش‌نمایش Dart ممکن است اختلاف جزئی با فونت و شکست خطوط خروجی داشته باشد.
- native/AiEngine.java: استخراج AAC، رونویسی Whisper، نمونه‌برداری تا چهار فریم و پیشنهاد ساختار و زمان‌بندی با OpenAI API.
- test/table_model_test.dart: سه تست مدل.

## روش استفاده

فیلم را از گالری وارد کنید. تعداد سطر و ستون، عنوان ستون‌ها، متن و زمان نمایش هر خانه، محل، اندازه و بازه نمایش جدول را تنظیم کنید. ستون سمت راست می‌تواند عنوان سطر باشد. با غیرفعال کردن راهنمای موقعیت، زمان‌بندی واقعی را ببینید. پیشنهاد AI فقط پس از تأیید جایگزین جدول فعلی می‌شود. خروجی در Movies/Khatoon ذخیره می‌شود.

## محدودیت‌ها و امنیت

- یک فیلم و یک جدول در هر جلسه. ذخیره پروژه هنوز اضافه نشده. حداکثر ۱۰ سطر داده و ۵ ستون. زمان هدرها وابسته به شروع جدول است. کاهش تعداد سطر/ستون می‌تواند خانه‌های حذف‌شده را پاک کند.
- حالت دستی اینترنت نمی‌خواهد. AI صدا و نمونه فریم‌ها را به OpenAI ارسال می‌کند؛ فقط با رضایت کاربر و کلید API خود او. کلید در سورس یا APK قرار نگیرد. سرویس API هزینه جداگانه دارد؛ برای انتشار عمومی از بک‌اند امن استفاده کنید.
- تحلیل صوت در نسخه فعلی محدود به AAC و حداکثر ۲۴ مگابایت صوت استخراج‌شده است. مدل‌های API ممکن است تغییر کنند؛ قبل از انتشار آن‌ها را بررسی کنید.
- این نسخه در محیط تولید روی Flutter SDK یا گوشی کامپایل و آزمایش نشده است. سازگاری Media3/codec، چرخش فیلم، زمان‌بندی و خروجی واقعی باید تست شوند.
- تست دستی پیشنهادی: MP4 کوتاه H.264/AAC؛ جدول ۲×۳؛ زمان‌های ۲، ۴ و ۶ ثانیه؛ تغییر محل و اندازه؛ پخش؛ خروجی و بررسی صدا، نسبت تصویر و زمان‌بندی؛ رد پیشنهاد AI و حفظ جدول دستی.

## دریافت اصلاحات بعدی

```powershell
git pull
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

منابع: https://docs.flutter.dev/cookbook/plugins/play-video و https://developer.android.com/media/implement/editing-app و https://developers.openai.com/api/docs/guides/speech-to-text

## v0.3.0

- انتخاب انیمیشن متن (بدون، محو، زوم، حرکت از پایین، راست، باز شدن از راست) و مدت آن؛ گردی گوشه از صفر تا گرد؛ رندر مشترک از نظر منطق در Flutter و Android.
- افکت‌های صوتی داخلی پاپ، کلیک، زنگ، ووش با تنظیم بلندی و شنیدن نمونه؛ در خروجی با صدای اصلی فیلم از طریق Media3 ترکیب می‌شوند. صداهای هم‌زمان در یک زمان ادغام می‌شوند؛ پیش‌نمایش وابسته به زمان‌سنج پخش و تقریبی است. خروجی صوتی فعلاً مونو/استریو؛ محدودیت ۵۱۲ مگابایت برای WAV موقت. افکت پیش‌فرض خاموش است.
- لمس پیش‌نمایش اسکرول صفحه را قفل می‌کند؛ با برداشتن انگشت آزاد می‌شود. در حالت راهنمای موقعیت، جدول با حرکت انگشت جابه‌جا می‌شود.
- تغییرات نسخه ۰.۳ هنوز روی دستگاه واقعی کامپایل و تست نشده‌اند. برای اعمال فایل جدید SoundEffects.java حتماً setup.ps1 را پس از git pull اجرا کنید.
