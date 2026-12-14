# কৃষকের বন্ধু

ZIP আলাদা ফোল্ডারে খুলুন। এটি মূল প্রজেক্টের নির্বাচিত ফাইলসহ আপডেট। মূল app/android ফোল্ডার রেখে দিন। মূল ফাইলের ব্যাকআপ নিয়ে শুধু পরিবর্তিত ফাইল কপি করুন। আগে থেকে .gitignore থাকলে নতুন নিয়মগুলো শেষে যোগ করুন।

## কম্পিউটারে পরীক্ষা
প্রজেক্টের root থেকে Python 3.12 দিয়ে PowerShell-এ চালান।

    py -3.12 -m venv .venv
    .\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt
    $env:KB_ADMIN_TOKEN = [guid]::NewGuid().ToString("N")
    .\.venv\Scripts\python.exe -m uvicorn backend.main:app --port 8000

http://127.0.0.1:8000 খুলুন। স্থানীয় টোকেন দেখতে একই টার্মিনালে সার্ভার চালানোর আগে $env:KB_ADMIN_TOKEN লিখুন। গোপন রাখুন।

## Render
GitHub main-এ Dockerfile, .dockerignore, render.yaml, backend ও app/assets/models রাখুন। Render Dashboard → New → Blueprint থেকে repo নিন। Free plan যাচাই করে deploy করুন। Root directory ফাঁকা রাখুন। /api/health পরীক্ষা করুন। /admin ব্যবহারকারী admin, পাসওয়ার্ড Render Environment এর KB_ADMIN_TOKEN। তথ্য সম্পাদনার জন্য একই টোকেন লাগবে।

Free demo-তে SQLite ও প্রতিকারের আপডেট হারাতে পারে। স্থায়ী রাখতে persistent disk /var/data-তে mount করে KB_DB=/var/data/kb.db দিন। এতে খরচ হতে পারে। মূল কম্পিউটারের ডেটাবেস এখানে নেই। public sync endpoint যাচাই ছাড়া রেকর্ড নেয়। বাস্তব ব্যবহারের আগে client authentication, rate limiting ও backup যোগ করুন।

## Android
বিদ্যমান অ্যাপে Settings-এ Render HTTPS URL দিন। শেষে /api দেবেন না। নতুন APK তৈরির জন্য মূল app ফোল্ডারে আপডেট করা lib/services/sync_service.dart বসান। android/app/src/main/AndroidManifest.xml-এ manifest এর ভিতরে application এর বাইরে <uses-permission android:name="android.permission.INTERNET"/> আছে কি না দেখুন। তারপর নিজের URL দিয়ে চালান।

    flutter pub get
    flutter build apk --release --dart-define=KB_URL=https://YOUR-SERVICE.onrender.com

APK পাবেন build/app/outputs/flutter-apk/app-release.apk ফাইলে। আগে সংরক্ষিত URL থাকলে Settings থেকে বদলান। মোবাইল ডেটা দিয়ে sync করে admin প্যানেলে দেখুন। ওয়েব ডেমোতে শুধু ছবি পরীক্ষা ও পরামর্শ আছে। Flutter-এর ইতিহাস, ভয়েস ও heatmap মোবাইলে রয়ে গেছে।
