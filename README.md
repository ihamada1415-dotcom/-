# راوي 📚 — ركّز مع غيرك

تطبيق تركيز بفكرة Forest، لكن بدل الشجرة يكون لك **شخصية ثلاثية الأبعاد** (مرسومة في Blender) تجلس على كرسي في **مكتبة مشتركة** جنب شخصيات الناس الثانيين، وتشوفون بعض بشكل مباشر.

- **اجلس وابدأ**: تختار المدة، وشخصيتك تمشي للمكتبة وتجلس تقرأ.
- **حرق الروم 🔥**: إذا طلعت من التطبيق (أكثر من 5 ثواني) أو ضغطت «استسلام»، شخصيتك تقوم من الكرسي وتطلع من المكتبة قدام الكل، والجلسة تنحسب محروقة.
- **قفل الشاشة عادي** 🔒: ما يحرق الجلسة.
- **انقطع النت / انقفل التطبيق بالقوة**: السيرفر ينتظر 20 ثانية، وإذا ما رجعت يقوّم شخصيتك.
- **نجحت ⭐**: شخصيتك تحتفل وتطلع، وتاخذ عملة على كل دقيقة.
- **المكتبة العامة**: 12 كرسي، وإذا امتلأت تنفتح مكتبة ثانية تلقائيًا.
- **غرف خاصة**: تسوي غرفة وتعطي الكود (6 خانات) لأصحابك، أو تدعو أصدقاءك منها مباشرة. صاحب الغرفة يغيّر اسمها، وغرفك تنحفظ للرجوع السريع.
- **الأصدقاء 👥**: كل واحد له كود صداقة. تشوف مين يركّز الحين ووين، وتنضم له بضغطة، ومعكم ترتيب حسب مجموع التركيز.
- **المستويات والأوسمة 🏅**: كل دقيقة تركيز ترفع مستواك (زائر ← قارئ ← باحث ← ... ← راوي)، و12 وسام (سلسلة أيام، جلسة طويلة، سهران يذاكر...)، ولبس جديد ينفتح بالمستوى.
- **الجو 🎧**: ثلاث أوقات للمكتبة (الليل، الغروب، ليلة مطر مع خيوط مطر وبرق على الشباك)، وأصوات خلفية تدور بلا انقطاع (مكتبة، مطر، مدفأة، هدوء)، ومؤثرات لما تجلس وتخلّص أو تحرق.

| الرئيسية | المكتبة | أثناء الجلسة | حرقت الروم |
|---|---|---|---|
| ![](docs/screenshots/screen_home.png) | ![](docs/screenshots/screen_library.png) | ![](docs/screenshots/screen_session.png) | ![](docs/screenshots/screen_burned.png) |

| الأصدقاء | السجل والأوسمة | شخصيتك |
|---|---|---|
| ![](docs/screenshots/screen_friends.png) | ![](docs/screenshots/screen_stats.png) | ![](docs/screenshots/screen_avatar.png) |

| الجو والأصوات | ليلة مطر |
|---|---|
| ![](docs/screenshots/screen_ambience.png) | ![](docs/screenshots/screen_library_rain.png) |

**الشكل:** شخصيتين واقعيتين ثلاثية الأبعاد، **ولد وبنت**، كل واحد بخياراته (شعر طويل أو قصير، دقن للولد، غترة أو شماغ مع عقال، حجاب، كاب، ثوب، عباية وغيرها). ومعها رمش، تقليب صفحات، مشي، واحتفال. المكتبة مرسومة بطبقات: نافذة ليلية، رفوف، لمبات معلّقة بإضاءة، غبار طاير، وجمر أو نجوم لما أحد يحرق أو ينجح. الواجهة زجاجية داكنة بخط IBM Plex Sans Arabic، ومعها اهتزاز خفيف عند اللمس، وزر استسلام بالضغط المطوّل عشان ما تحرق بالغلط.

## التقنيات
Flutter (Riverpod، go_router، CustomPainter) و Firebase (Auth مجهول، Firestore، Realtime Database للحضور، Cloud Functions).

## التشغيل

### 1. أنشئ مشروع Firebase واربطه
```bash
dart pub global activate flutterfire_cli
flutterfire configure
```
`flutterfire configure` يحط `google-services.json` و `GoogleService-Info.plist` في مكانها. بعدها فعّل من Firebase Console:
- **Authentication** ← Anonymous
- **Firestore** و **Realtime Database**

### 2. انشر القواعد والدوال
```bash
cd functions && npm install && cd ..
firebase deploy --only firestore,database,functions
```
(Cloud Functions تحتاج خطة Blaze.)

### 3. شغّل التطبيق
```bash
flutter run
```

### نسخة تجريبية بدون Firebase إطلاقًا
```bash
flutter run -t lib/main_demo.dart          # على الجوال
flutter build web -t lib/main_demo.dart    # نسخة ويب
```
قاعدة بيانات وهمية بالذاكرة، فيها شخصيات تدخل وتحرق وتنجح من نفسها، وفيها مدة «1 دقيقة» للتجربة السريعة.

### التجربة محليًا بدون مشروع حقيقي (Emulator)
```bash
firebase emulators:start
flutter run --dart-define=USE_EMULATOR=true --dart-define=EMULATOR_HOST=10.0.2.2   # محاكي أندرويد
```
لتجربة المكتبة المشتركة، شغّل التطبيق على جهازين أو محاكيين بنفس الوقت.

## الاختبارات
```bash
flutter test                      # منطق الجلسة + الكراسي + مشهد المكتبة + لقطات الشاشات
SCREENSHOT_DIR=$PWD/docs/screenshots flutter test test/visual   # يحدّث الصور
cd rules-test && npm install && npm test   # قواعد الأمان على Emulator
```

## هيكل الكود
| الملف | الوظيفة |
|---|---|
| `lib/features/session/session_controller.dart` | منطق الجلسة والحرق (مهلة السماح، قفل الشاشة، iOS) |
| `lib/features/session/lifecycle_guard.dart` | يربط دورة حياة التطبيق بالجلسة، ويكلّم الكود الأصلي |
| `android/.../MainActivity.kt`، `ios/Runner/ScreenStateChannel.swift` | يكشف قفل الشاشة |
| `lib/features/rooms/room_repository.dart` | حجز الكرسي (transaction)، والمكتبات العامة والغرف الخاصة |
| `lib/features/library/library_scene.dart` | رسم المكتبة وأنيميشن الدخول والجلوس والقيام |
| `lib/features/avatar/character_painter.dart` | رسم الشخصية (وضعيات وتعابير) |
| `lib/features/avatar/avatar_editor.dart` | محرر التخصيص (بشرة، شعر، غترة، شماغ، حجاب، ثوب، عباية...) |
| `lib/features/library/library_backdrop.dart` | خلفية المكتبة والطاولات والإضاءة |
| `lib/ui/components.dart`، `lib/theme.dart` | نظام التصميم: بطاقات زجاجية، أزرار، ألوان، خط |
| `lib/demo/`، `lib/main_demo.dart` | النسخة التجريبية (بوتات + قاعدة بيانات وهمية) |
| `lib/features/presence/presence_service.dart` | الحضور مع onDisconnect |
| `functions/src/index.ts` | حرق الجلسة عند الانقطاع، والعملات، وتنظيف الكراسي |
| `firestore.rules` | تمنع الغش: ما تقدر تعطي نفسك عملات أو تنجح قبل الوقت |

## ملاحظات
- **iOS**: ما فيه طريقة رسمية تكشف قفل الشاشة، فنعتمد على إشعارات Protected Data، وهذي تشتغل بس إذا الجهاز عليه رمز مرور. بدون رمز مرور، قفل الشاشة على iOS بينحسب خروج.
- iOS يوقف التطبيق بالخلفية، فقرار الحرق يصير لحظة الرجوع للتطبيق، أو من السيرفر إذا انقطع الاتصال.

## المشهد ثلاثي الأبعاد (Blender)

الغرفة، الكراسي، الطاولات، واللمبات مرسومة في Blender (Cycles) من السكربت
`tools/blender/library_scene.py`، وتطلع طبقات شفافة في `assets/library/`
يركّبها التطبيق: الغرفة ← الكراسي ← الطاولة ← الشخصيات ← اللمبات والكتب.
أرقام الكاميرا تطابق `SceneLayout` (والإسقاط محفوظ في `layout.json`).

إعادة الرندر:

```bash
python3 -m venv bvenv && bvenv/bin/pip install bpy
bvenv/bin/python tools/blender/library_scene.py --out assets/library --scale 2 --samples 96
# خلفيات الأجواء (تطلع bg_sunset.jpg و bg_rain.jpg بنفس الكاميرا):
bvenv/bin/python tools/blender/library_scene.py --out assets/library --scale 2 --samples 96 --theme sunset
bvenv/bin/python tools/blender/library_scene.py --out assets/library --scale 2 --samples 96 --theme rain
```

### الأصوات

كل الأصوات مولّدة بالكود (numpy) بدون أي ملفات خارجية، والحلقات تتكرر بدون قطع
(crossfade). تطلع بصيغة MP3 عشان تشتغل على iOS وأندرويد والويب:

```bash
python3 -m pip install numpy && python3 tools/audio/make_sounds.py   # يحتاج ffmpeg
```

### الشخصيات الثلاثية الأبعاد (ولد وبنت)

`tools/blender/human.py` يبني شخصيتين واقعيتين، **ولد وبنت**، من أجسام MakeHuman
عن طريق إضافة [MPFB2](https://github.com/makehumancommunity/mpfb2) (أصولها CC0).
الهيكل والوجه والعيون من MPFB. الشعر شعيرات حقيقية (Blender Curves) تتمشط
بالكود لكل وضعية، وتحتها طبقة بلون الشعر تخف عند خط الشعر عشان ما يبين
الجلد. الدقن تنقص بخط خد ورقبة مثل الحلاق، والحواجب طبيعية. اللبس مقصوص من
الجسم نفسه، فيتحرك معه.

- **الولد**: شعر قصير / طويل / كيرلي / كاب / غترة وعقال / شماغ وعقال، ودقن اختيارية. واللبس: تيشيرت، هودي، سويتر، جاكيت، ثوب.
- **البنت**: شعر طويل / قصير (bob) / كعكة / كيرلي / حجاب. واللبس: تيشيرت بأكمام طويلة، هودي، سويتر، جاكيت، عباية.

كل جنس يترندر لحاله: 33 إطار (يكتب، يقرأ، لابتوب، يسند خده، يقوم، يحتفل،
ويمشي **لجنب** و**لقدام** و**لورا**). كل إطار ينقسم **طبقات** رمادية (بشرة، عيون،
جفون للرمش، شعر لكل ستايل، لبس لكل نوع...)، والتطبيق يلوّنها بلون البشرة والشعر
واللبس. `pack_character.py` يقصها ويجمعها في أطالس WebP مع `characters.json`
داخل `assets/characters/m/` (الولد) و`assets/characters/f/` (البنت).

```bash
# مرة وحدة: MPFB2 كإضافة لـ bpy، وعيون MakeHuman
git clone https://github.com/makehumancommunity/mpfb2 ../makehumancommunity/mpfb2
mkdir -p ~/.config/blender/5.3/extensions/user_default
ln -s "$PWD/../makehumancommunity/mpfb2/src/mpfb" ~/.config/blender/5.3/extensions/user_default/mpfb
git clone --filter=blob:none --sparse https://github.com/makehumancommunity/makehuman ../makehumancommunity/makehuman
git -C ../makehumancommunity/makehuman sparse-checkout set makehuman/data/eyes

# الرندر (~35 دقيقة لكل جنس على CPU)
for g in m f; do
  bvenv/bin/python tools/blender/human.py -- --gender $g --render --out build/char$g --samples 48
  bvenv/bin/python tools/blender/pack_character.py --raw build/char$g/raw --out assets/characters/$g
done
# معاينة وحدة (وجه قريب):
bvenv/bin/python tools/blender/human.py -- --gender m --preview --pose stand --hair short --outfit tee --close
```

### الممر والدخول والخروج

كل صف طاولتين وبينهم **ممر بالنص**. اللي يدخل يجي من قدام (من تحت الشاشة)
وظهره لنا، يمشي بالممر لين صفه، بعدين لجنب لين كرسيه. واللي يطلع (حرق أو
نجح) يمشي لجنب للممر، بعدين لقدام ناحية الكاميرا ويكبر لين يطلع من تحت.
