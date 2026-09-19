# makkah_tura1
A new Flutter project.


# مكة تُرى | Makkah Tura

تطبيق سياحي وتقني للتعريف بالمعالم في مكة المكرمة،
ومساعدة المستخدم على استكشاف المعالم والتعرف عليها باستخدام الصور.

## التقنيات المستخدمة

- Flutter
- Dart
- Flask
- Python
- MySQL
- Gemini AI
- OpenStreetMap
- flutter_map

## متطلبات التشغيل

- Flutter SDK
- Dart
- Python
- XAMPP
- MySQL
- Gemini API Key

## تشغيل قاعدة البيانات

1. تشغيل Apache و MySQL من XAMPP.
2. إنشاء قاعدة بيانات باسم:

makkah_tura


## إعداد Backend

الدخول إلى مجلد:

backend

إنشاء ملف:

.env

اعتمادًا على:

.env.example

ثم إضافة بيانات MySQL ومفتاح Gemini API الخاص بالجهاز.

## تثبيت مكتبات Python

من داخل مجلد backend:

pip install -r requirements.txt

## تشغيل Flask

python app.py

## تشغيل Flutter

من مجلد المشروع:

flutter pub get

ثم:

flutter run

## ملاحظات

- ملف `.env` لا يتم رفعه إلى GitHub.
- كل جهاز يستخدم بيانات قاعدة البيانات ومفاتيح API الخاصة به.
- قاعدة بيانات المستخدمين تبدأ فارغة عند إعداد المشروع على جهاز جديد.



## Getting Started
This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.