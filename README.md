# Reresik

Aplikasi Flutter untuk pelaporan sampah liar dan aksi pembersihan komunitas.
Versi saat ini memuat navigasi lima menu serta daftar, masuk, dan keluar
dengan Firebase Authentication. Firestore, kamera, GPS, dan alur aksi belum
terpasang.

## Jalankan dengan Firebase Auth Emulator

Gunakan Flutter dengan Dart yang memenuhi batas SDK di `pubspec.yaml` dan
Node.js untuk Firebase CLI. Jalankan dari folder yang berisi `pubspec.yaml`.

```sh
flutter pub get
npx --yes firebase-tools@15.40.0 emulators:start --only auth --project demo-reresik
```

Biarkan emulator menyala. Buka terminal kedua:

```sh
flutter run -d chrome --dart-define=RERESIK_AUTH_EMULATOR=true
```

Untuk Android Emulator, ganti `chrome` dengan ID perangkat dari
`flutter devices`. Mode ini khusus debug. Gunakan akun uji, bukan akun
pribadi. Akun lokal hilang saat emulator dihentikan, kecuali data diekspor.

## Sambungkan ke Firebase cloud

1. Buat atau pilih proyek di Firebase Console, lalu aktifkan **Authentication > Sign-in method > Email/Password**.
2. Daftarkan aplikasi Android dengan application ID `com.example.reresik`, atau buat aplikasi Web untuk uji browser. Ambil konfigurasi klien dari aplikasi yang sesuai dengan target.
3. Buat file `firebase.local.json` di luar repo. Isi dengan nilai dari konfigurasi aplikasi, bukan kunci service account:

   ```json
   {
     "FIREBASE_PROJECT_ID": "nilai projectId",
     "FIREBASE_APP_ID": "nilai appId",
     "FIREBASE_API_KEY": "nilai apiKey",
     "FIREBASE_MESSAGING_SENDER_ID": "nilai messagingSenderId"
   }
   ```

   Opsional untuk web: `FIREBASE_AUTH_DOMAIN` jika berbeda dari `<projectId>.firebaseapp.com`.
4. Jalankan `flutter run --dart-define-from-file=../firebase.local.json`. Untuk target web, tambahkan `-d chrome`. Untuk APK nanti, gunakan `flutter build apk --dart-define-from-file=../firebase.local.json` dengan konfigurasi **Android**, tanpa flag emulator.

## Cek perubahan

```sh
flutter analyze
flutter test
```
