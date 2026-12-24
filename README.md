# Reresik

Aplikasi Flutter untuk pelaporan sampah liar dan aksi pembersihan komunitas.
Versi saat ini memuat navigasi lima menu, Firebase Authentication, dan pembuatan
laporan dari tab **Lapor** atau tombol **Buat laporan**. Ambil foto lewat kamera
dalam aplikasi, ambil koordinat GPS, pilih kategori dan volume, isi deskripsi,
lalu periksa dan kirim. Setelah mengambil GPS, tekan **Gunakan lokasi** untuk
mengonfirmasi titik. Bila perlu, pilih **Sesuaikan titik** untuk menyeret pin
di kisi lokal atau memakai tombol arah (5 m per langkah, maksimal 100 m dari
GPS awal). **Kembalikan ke GPS** memulihkan titik awal. Laporan menyimpan titik
yang dikonfirmasi dan akurasi pembacaan GPS, bukan akurasi pin hasil koreksi.
**Aksi Saya > Laporan Saya** menampilkan laporan akun yang sedang masuk, mulai
dari yang terbaru. Daftar memuat maksimal 20 laporan per halaman. Gunakan
**Segarkan** untuk mengambil daftar terbaru dan **Muat lebih banyak** untuk
lanjut. Foto hanya dimuat saat membuka detail. Setelah pengiriman dikonfirmasi,
**Lihat laporan** membuka detail laporan yang baru dikirim.

Pemilik dapat memilih **Mulai kerja bakti** di detail laporan berstatus
`Dilaporkan`. Masukkan tanggal (`DD-MM-YYYY`), waktu (`HH:mm`), zona waktu
(`WIB`, `WITA`, atau `WIT`), titik temu, dan kuota relawan. **Simpan aksi privat**
mengubah status menjadi `Aksi Berjalan` setelah server mengonfirmasi. Detail
menampilkan jadwal pada zona yang dipilih. Jika hasil penyimpanan belum pasti,
ulangi dengan data yang sama atau pilih **Periksa laporan di server**. Buka
ulang detail untuk melihat data terbaru; segarkan riwayat atau peta untuk
melihat status terbaru di daftar.

Sebagai alternatif yang saling eksklusif, pemilik laporan `Dilaporkan` dapat
memilih **Mulai galang dana**. Isi target rupiah (Rp1–Rp1.000.000.000), 1–5
rincian biaya yang totalnya sama dengan target, serta tanggal, jam, dan zona
waktu batas akhir (maksimal 365 hari). **Simpan kampanye privat** mengunci jenis
aksi setelah server mengonfirmasi; hasil belum pasti dapat dicek atau dicoba
lagi dengan data sama. Kampanye hanya terlihat oleh pemilik, berstatus
`Aksi Berjalan` sebagai rencana, **bukan** tanda uang sudah diterima. Belum ada
donasi, pembayaran, pencairan, pembagian publik, atau bukti kerja bakti untuk
kampanye ini. Pilihan kerja bakti lama tetap berjalan terpisah.

Setelah kampanye privat tersimpan, pemilik dapat memilih **Terbitkan ringkasan
kampanye**, meninjau target, batas waktu, dan zona yang akan dilihat akun lain,
lalu menekan **Konfirmasi terbitkan ringkasan**. Tidak ada publikasi otomatis.
**Beranda > Galang dana terbuka** menampilkan maksimal 20 ringkasan kampanye
yang belum melewati batas waktu. Akun lain hanya melihat target dan batas
waktu; rincian biaya, lokasi, laporan, dan foto tetap privat. **Segarkan
kampanye** memuat ulang daftar. Jika hasil publikasi belum pasti, pemilik
memilih **Segarkan status publikasi** sebelum mencoba kembali. Donasi
simulasi, progres dana, dan penarikan publikasi belum tersedia.

Pada ringkasan kampanye aktif, donatur dapat memasukkan nominal Rp1 sampai
target, melihat pratinjau, lalu menekan **Konfirmasi donasi simulasi**.
Simulasi tercatat sekali per akun per kampanye; ulangi konfirmasi atau
**Segarkan status donasi** untuk memeriksa hasil dari server. Tidak ada
transfer, rekening, saldo, atau pembayaran nyata. Catatan simulasi hanya
dapat dibaca akun donatur sendiri.
Progres kampanye menampilkan rupiah simulasi tercatat dan jumlah akun
berpartisipasi, tanpa identitas donatur. Nilai progres dapat melewati target;
indikator visual berhenti pada 100%. Kampanye lama tanpa agregat menampilkan
status progres belum tersedia: catatan donasi sebelum fitur progres **tidak
terhitung** dan tidak diklaim sebagai nol atau total historis. Donasi Saya
tersedia pada **Aksi Saya > Donasi Saya** sebagai riwayat privat akun
sejak fitur riwayat tersedia. Item riwayat membuka ringkasan kampanye;
catatan donasi lama tetap ada di detail kampanye, tetapi belum diindeks
ke riwayat. Bukan pembayaran atau saldo sungguhan.

Setelah bukti pembersihan kampanye disetujui admin, admin dapat membuka
**Pencairan simulasi kampanye**, memasukkan ID laporan, lalu mengonfirmasi
catatan sekali. Nominal mengikuti progres agregat donasi simulasi sejak
fitur progres tersedia dan harus lebih dari nol; tidak mewakili donasi lama.
Pemilik melihat catatan privat di detail laporannya. Ini hanya pencatatan
simulasi: tanpa rekening, saldo, atau transfer nyata.

Setelah jadwal kerja bakti tiba, pemilik membuka detail dari **Aksi Saya** atau
**Peta** dan memilih **Ambil bukti pembersihan**. Tekan **Ambil foto sesudah**
untuk memotret dan meminta pembacaan GPS baru. Tidak ada pilihan galeri atau
koreksi pin bukti. Tinjauan menampilkan akurasi dan jarak dari titik laporan
yang tersimpan. Jarak ≤50 m ditandai sesuai; jarak >50 m tetap bisa dikirim.
**Kirim bukti pembersihan** mengubah status menjadi `Menunggu Verifikasi`
setelah server mengonfirmasi. **Coba kirim ulang bukti** menggunakan foto dan
ID yang sama jika hasil belum pasti; draf tetap tersedia saat pindah tab atau
membuka kembali detail dalam sesi akun yang sama. Pemilik tetap bisa menarik
publikasi. Peserta yang sudah bergabung tetap memiliki jadwal dan titik temu.

Kerja bakti tetap privat sampai pemilik mengonfirmasi **Bagikan aksi** (terbuka)
atau **Khusus undangan** pada detail laporan. Untuk aksi terbuka, pilih
**Wilayah umum** secara manual: Kota Yogyakarta, Kabupaten
Sleman, Kabupaten Bantul, Kabupaten Kulon Progo, Kabupaten Gunungkidul, atau
Di luar DI Yogyakarta. **Tinjau berbagi** menampilkan jadwal dengan zona waktu
dan wilayah terpilih. **Konfirmasi bagikan** menerbitkan ringkasan yang dapat
dilihat oleh semua akun yang masuk. **Beranda > Kerja bakti terbuka** memuat
maksimal 20 jadwal mendatang, dari yang paling awal; tekan **Segarkan aksi**
untuk memuat ulang.

Di web HTTP(S), **Salin tautan** menyalin alamat aplikasi saat ini dengan
`?kerja-bakti=<id>` tanpa kode akses. Alamat localhost hanya dapat dibuka pada
perangkat tempat server berjalan. Tautan tetap dituju setelah masuk, muat ulang,
atau keluar lalu masuk kembali; **Tutup aksi terbuka** menghapus tujuan dari
alamat. Android dapat melihat dan mengelola aksi lewat aplikasi.

Jika hasil belum pasti, pilih **Periksa berbagi di server** atau ulangi upaya
yang sama. **Tarik aksi** dan **Konfirmasi tarik** menghapus ringkasan, tanpa
menghapus aksi privat. Aksi yang ditarik tidak dapat dibagikan ulang.

Pada detail laporan dengan aksi terbuka aktif, pemilik dapat memilih
**Buka pendaftaran**, meninjau apa yang akan dibagikan, lalu memilih
**Konfirmasi buka pendaftaran**. Kuota dan jumlah relawan terlihat di detail
aksi terbuka bagi semua akun yang masuk. Titik temu hanya tersedia bagi
peserta terdaftar. Pemilik tetap melihat titik temu pada laporan privatnya
dan tidak memakai kursi relawan.

Relawan memilih **Gabung** pada detail aksi terbuka. Membuka tautan, masuk,
atau menyegarkan halaman tidak mendaftarkan akun. Jika hasil belum pasti,
pilih **Periksa pendaftaran di server** atau **Coba gabung lagi**; percobaan
ulang memakai ID aksi dan akun yang sama. **Sudah bergabung** hanya tampil
setelah pendaftaran dikonfirmasi. **Aksi Saya** tetap membuka **Laporan Saya**
secara default; pilih **Aksi Diikuti** untuk melihat jadwal terbaru dahulu dan
membuka titik temu masing-masing. Penarikan publikasi menutup pendaftaran
baru tanpa membatalkan jadwal, menghapus pendaftaran, atau mencabut titik temu
peserta terdaftar. Pembatalan ikut dan daftar peserta belum tersedia.

Untuk aksi privat, pilih **Khusus undangan**, pilih **Wilayah umum**, lalu
**Tinjau khusus undangan** dan **Konfirmasi khusus undangan**. Minta relawan
menekan **Salin kode akun** di **Profil**, tempel kode ke **Kode akun relawan**,
lalu tekan **Kirim undangan**. Relawan membuka **Aksi Saya → Undangan** lalu
memilih **Gabung** pada detail. Setelah aksi ditarik, undangan tetap terlihat di
kotak masuk, tetapi undangan baru dan pendaftaran ditutup. Peserta masih
melihat jadwal dan titik temu di **Aksi Diikuti**.

Tab **Peta > Peta laporan saya** menampilkan pin dari koordinat laporan akun
yang sedang masuk. Latar jalan di tab ini dan di formulir Lapor berasal dari
OpenStreetMap, jadi butuh internet; tanpa internet, pin tetap tampil di latar
polos. Server OpenStreetMap menerima alamat IP dan area peta yang dibuka, tetapi
tidak menerima isi laporan atau akun. Tulisan **© OpenStreetMap contributors**
wajib tetap terlihat, dan ubin peta tidak boleh diunduh massal untuk mode luring
([aturan ubin](https://operations.osmfoundation.org/policies/tiles/)). Server
gratis itu cocok untuk prototipe; ganti penyedia sebelum dipakai banyak orang.
Tab Peta tidak meminta izin GPS. Daftar pin tetap diambil dari server. Peta
mulai dari lokasi terbaru yang dapat ditampilkan. **Muat lebih banyak** menambah
halaman tanpa menggeser peta; maksimal tiga halaman (60 laporan). Gunakan
**Segarkan** untuk memulai lagi dari halaman pertama. Jika pemuatan gagal, pin
yang sudah dimuat tetap tersedia dan pemuatan bisa dicoba lagi. Buka **Daftar
laporan di peta** untuk memilih satu laporan ketika pin bertumpuk, berada di
luar tampilan, atau lokasinya tidak dapat digambar. Kembali dari detail
mempertahankan tampilan peta dan halaman yang sudah dimuat. Riwayat lengkap ada
di **Aksi Saya**.

## Onboarding dan panduan

Setelah login pertama, aplikasi menampilkan 5 slide perkenalan. Sesudahnya,
panduan menyorot tombol di tiap halaman saat pertama dibuka. Keduanya dicatat di
HP dan bisa diulang lewat **Profil > Lihat ulang panduan**. Foto di
`assets/photos/` dibuat dengan AI.

## Judul dan foto publik

Setelah membagikan aksi atau kampanye, pemilik dapat memberi judul dan memilih
apakah foto laporan ikut tampil. Foto publik adalah salinan kecil (640 piksel,
paling besar 100 KB, tanpa metadata) di `publicCards/{listingId}`; foto asli tetap
di bucket privat. Mematikan foto menghapus salinannya. Rules diuji dengan
`test/emulator/card-rules.cjs`.

## Akun

- **Lupa kata sandi?** di halaman Masuk meminta gateway (`/v1/password-reset`)
  mengirim email Reresik lewat Brevo. Batasnya 1 email per 2 menit dan 5 per
  hari untuk satu alamat, serta 200 per hari untuk semua. Kalau gateway gagal
  atau belum punya kunci Brevo, email bawaan Firebase yang dikirim. Pesannya sama untuk email yang terdaftar maupun tidak.
- Tautan email membuka halaman `hosting/akun` (HTML biasa, tanpa SDK). Halaman
  itu juga menangani verifikasi dan pergantian email, karena Firebase memakai
  satu alamat untuk semua email akun. Isi email reset ada di
  `supabase/functions/photo/reset-email.mjs`.
- Kata sandi diganti lewat **Profil > Ganti kata sandi**, dengan kata sandi lama.
- Nama diubah lewat **Profil > Ubah nama**.
- Peran admin adalah custom claim `admin: true`. Setelah diberikan, menu
  **Admin** muncul saat Profil dibuka, tanpa login ulang.

## Notifikasi

Lonceng di **Beranda** membuka daftar notifikasi: bukti disetujui atau ditolak,
undangan kerja bakti, dan kerja bakti yang mulai dalam 24 jam. Daftar disusun
dari dokumen yang sudah boleh dibaca akun (20 data terbaru per sumber), jadi
tidak ada koleksi notifikasi di server. Status sudah dibaca disimpan di HP.

Di Android, tombol **Aktifkan** atau saklar di **Profil** meminta izin. Sesudahnya:

- **Pengingat kerja bakti** muncul sehari dan sejam sebelumnya. Jadwalnya
  dipasang di HP saat daftar dimuat, dan bisa meleset beberapa menit.
- **Push** untuk keputusan admin dan undangan dikirim lewat Firebase Cloud
  Messaging oleh `POST /v1/notify` di gateway foto. Aplikasi pengirim hanya
  menyebut ID kejadian; gateway membacanya lagi dari Firestore, menolak yang
  lebih tua dari 10 menit, dan menentukan sendiri isi pesannya.

ID instalasi HP disimpan di `users/{uid}/devices` dan dihapus saat **Keluar**.
Push tidak tersedia di web maupun emulator. Rules diuji dengan
`test/emulator/device-rules.cjs` saat emulator Auth dan Firestore menyala.

## Build APK Android untuk anggota tim

Yang dibutuhkan:

- Flutter 3.50.1 atau yang lebih baru.
- Android Studio atau Android SDK dengan platform 37. Terima lisensinya dengan
  `flutter doctor --android-licenses`.
- **JDK 21**. Gradle proyek ini gagal dengan Java 27 (`Unsupported class file
  major version 71`).
- Ruang kosong sekitar 10 GB. Build pertama mengunduh NDK, CMake, dan komponen
  Gradle.

Langkah:

1. Clone repo ini.
2. Minta `firebase.android.local.json` ke pemilik proyek. Taruh **satu folder di
   atas** repo dan jangan di-commit:

   ```text
   Final-Project/
   ├── firebase.android.local.json
   └── reresik/
   ```

3. Dari folder `reresik`, jalankan di PowerShell:

   ```powershell
   $env:JAVA_HOME = "C:\path\ke\jdk-21"
   flutter pub get
   flutter build apk --debug --target-platform android-arm64 --dart-define-from-file=../firebase.android.local.json
   ```

4. Hasilnya ada di `build/app/outputs/flutter-apk/app-debug.apk`. Pasang lewat
   USB dengan `adb install -r`, atau salin ke HP lalu buka berkasnya.

Bila RAM laptop 12 GB atau kurang, batasi memori Gradle sebelum build:

```powershell
$env:GRADLE_OPTS = "-Dorg.gradle.jvmargs=-Xmx2560m -Dorg.gradle.workers.max=2"
```

Catatan:

- `--target-platform android-arm64` cocok untuk hampir semua HP baru. Hapus opsi
  itu bila HP-nya 32-bit.
- Di HP Xiaomi, nyalakan **Install via USB** di Opsi Pengembang.
- APK dari laptop lain memakai tanda tangan berbeda. Hapus aplikasi lama di HP
  sebelum memasangnya.
- Build tidak memerlukan `service-account.json`. Berkas itu kunci server dan
  tidak boleh dibagikan.

## Jalankan dengan Firebase Emulator Suite

Gunakan Flutter dengan Dart yang memenuhi batas SDK di `pubspec.yaml`, Node.js
yang didukung Firebase CLI, dan Java JDK 21 pada `PATH` untuk Firestore dan
Storage Emulator. Jalankan dari folder yang berisi `pubspec.yaml`.

```sh
flutter pub get
npx --yes firebase-tools@15.40.0 emulators:start --only auth,firestore,storage --project demo-reresik
```

Biarkan emulator menyala. Jalankan layanan foto lokal sesuai
[`photo_service/README.md`](photo_service/README.md) dengan proyek `demo-reresik`.
Lalu jalankan Flutter:

```sh
flutter run -d chrome --web-port=8085 --dart-define=RERESIK_AUTH_EMULATOR=true
```

Jika `CHROME_EXECUTABLE` mengarah ke Brave, target `chrome` membuka Brave.
Alternatifnya, pakai `-d web-server`, lalu buka `http://localhost:8085` di Brave.
Kamera dan lokasi web memerlukan izin browser dan origin aman (HTTPS atau
localhost). Untuk Android Emulator, gunakan ID
perangkat dari `flutter devices` dan hapus `--web-port=8085`. Setel kamera dan
lokasi perangkat virtual bila perlu. Mode khusus debug ini memakai Auth `9099`,
Firestore `8080`, dan Storage `9199`. Flutter mengakses layanan foto pada
`127.0.0.1:5100` (web) atau `10.0.2.2:5100` (Android Emulator). Jika port
layanan diubah, samakan `--dart-define=RERESIK_PHOTO_PORT=<port>`.
Gunakan akun uji. Data lokal hilang saat emulator dihentikan kecuali diekspor.

## Sambungkan ke Firebase cloud

Langkah lengkap, termasuk gateway foto Supabase, akun admin, dan batas gratis,
ada di [`docs/persiapan-cloud.md`](docs/persiapan-cloud.md).

1. Buat atau pilih proyek di Firebase Console, lalu aktifkan **Authentication > Sign-in method > Email/Password**.
2. Daftarkan aplikasi Android dengan application ID `com.fpmobile.reresik`, atau buat aplikasi Web untuk uji browser. Ambil konfigurasi klien dari aplikasi yang sesuai dengan target.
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
4. Gunakan Cloud Firestore `(default)` untuk fitur berbasis dokumen. Mode cloud
   menerima `RERESIK_PHOTO_URL` berupa URL dasar HTTPS gateway foto, misalnya
   `https://<ref>.supabase.co/functions/v1/photo` (tanpa query, fragment, atau
   kredensial URL). Path dasar dipertahankan; klien menambahkan
   `/v1/reports/...`. Tanpa URL valid, unggah/baca foto
   tetap gagal tertutup; aplikasi tidak memakai Storage SDK sebagai cadangan.
   Gateway yang ada di `photo_service/` **hanya emulator** dan tidak dapat
   dipakai sebagai gateway cloud; gateway cloud ada di
   `supabase/functions/photo/`. Jangan isi URL ini sebelum gateway itu
   teruji di cloud dan mendapat izin deploy. URL tidak memberi izin deploy atau build.
5. Tinjau dan terbitkan `firestore.rules` ke proyek tujuan. `storage.rules`
   hanya untuk emulator dan tidak perlu diterbitkan.
   Kerja bakti memerlukan `firestore.rules` yang mengizinkan transisi status
    dan berbagi satu kali, pembukaan pendaftaran, dan gabung. Emulator memakai
    aturan dari `firebase.json`.
   Terbitkan juga `firestore.indexes.json` lewat Firebase CLI dan tunggu sampai
    indeks koleksi `reports` (`uid` ASC, `createdAt` DESC) aktif. Tidak ada
    pengaktifan tagihan atau deployment otomatis.
6. Jalankan `flutter run --dart-define-from-file=../firebase.local.json`. Untuk target web, tambahkan `-d chrome`. Untuk APK nanti, gunakan `flutter build apk --dart-define-from-file=../firebase.local.json` dengan konfigurasi **Android**, tanpa flag emulator.

## Data laporan

- Foto laporan awal boleh dari kamera atau galeri. Foto galeri disimpan dengan
  `photoSource: "gallery"` dan diberi label di detail serta di halaman admin.
  Waktunya diambil dari EXIF bila ada, selain itu memakai waktu pemilihan. Bukti
  pembersihan selalu dari kamera.
- Foto dari kamera dan galeri diproses menjadi JPEG tanpa EXIF, sisi terpanjang maksimal
  1280 piksel dan ukuran maksimal 1 MiB. Tampilan lokasi menyertakan perkiraan
  akurasi; aplikasi menunggu hasil GPS hingga 20 detik.
- Menutup kamera, pindah tab, atau keluar dari akun membatalkan pembukaan kamera
  dan hasil yang masih diproses. Di web, trek kamera dihentikan saat pembukaan
  dibatalkan, termasuk jika trek baru tersedia setelah pembatalan. Dialog izin
  bawaan dan inisialisasi Android yang sudah berjalan harus selesai sebelum
  kamera dibuka lagi. GPS dan tinjau dapat dipakai setelah pembatalan.
  File cache Android atau URL blob web dari hasil yang
  dikembalikan plugin dibersihkan setelah dibaca atau dibuang. Jika plugin gagal
  sebelum mengembalikan jalur file, aplikasi tidak dapat menghapus file itu.
- Foto disimpan sebagai `reports/{uid}/{reportId}/before.jpg`. Dokumen
  `reports/{reportId}` menyimpan jalur itu, bukan URL unduhan, beserta UID,
  koordinat, akurasi, kategori, volume, deskripsi (maksimal 500 karakter dan
  2000 byte UTF-8), waktu foto dari perangkat, waktu server, dan status
  `Dilaporkan`. Kamera, koordinat, dan waktu foto adalah masukan pengguna,
  bukan bukti terverifikasi. Firestore tidak memeriksa keberadaan foto di Storage.
- Aturan menolak akses lain secara default. Kueri daftar harus membatasi UID ke
  akun yang masuk dan menyertakan limit 1–21 (satu hasil tambahan untuk
  mengecek halaman berikutnya). Unggah dan baca foto memakai HTTP ke layanan
  foto, dengan ID token Firebase di header `Authorization` dan JPEG maksimal
  1 MiB. Endpoint `GET`/`PUT` memakai `/v1/reports/{uid}/{reportId}/before`
  atau `/v1/reports/{uid}/{reportId}/after/{attemptId}`. `reportId` berbentuk
  `{uid}_{20 alfanumerik}`. Endpoint tidak menerima jalur Storage atau URL
  unduhan.
  Klien tidak dapat menimpa foto. ID berawalan UID agar
  transaksi bisa membaca dokumen yang belum ada untuk ID milik akun tersebut
  tanpa membuka data akun lain.
- Laporan yang ditolak dapat diperbaiki; foto pengganti memakai ID baru karena
  foto sebelumnya tidak dapat ditimpa. Jika hasil kirim belum pasti, ulangi
  dengan data dan ID yang sama. Opsi **Tinggalkan laporan** meminta konfirmasi
  sebelum membuang draf; pengiriman sebelumnya mungkin tetap berhasil. Foto
  yang sudah terunggah bisa tersisa tanpa dokumen. Draf hanya disimpan selama
  sesi aplikasi.
- Untuk memulai kerja bakti, pemilik menambahkan `action` dan mengganti
  `Dilaporkan` menjadi `Aksi Berjalan` dalam
  transaksi yang sama. Map `action` berisi `kind: kerja_bakti`, `scheduledAt`
  (timestamp UTC), `timeZone`, `meetingPoint` (1–160 unit UTF-16 setelah trim,
  maksimal 640 byte UTF-8), dan `volunteerQuota` (bilangan bulat 1–100).
  Jadwal harus setelah waktu server dan paling jauh 365 hari dari waktu server.
  Aksi yang tersimpan tidak dapat diubah atau ditambahkan lagi. Pengiriman
  ulang laporan yang sama tidak mengubah aksi atau statusnya.
- Bukti pembersihan hanya bisa dikirim pemilik aksi `kerja_bakti` yang masih
  `Aksi Berjalan` atau `Bukti Ditolak`, setelah `scheduledAt` tiba menurut waktu server. Pembacaan
  GPS harus segar dan waktu fix berada dalam ±20 detik dari waktu rana.
  Aplikasi menghitung jarak Haversine ke titik laporan tersimpan dan memakai
  jarak mentah untuk ambang 50 m, sebelum pembulatan tampilan.
- Transaksi bukti mengubah status dan menambahkan `cleanupEvidence` dengan
  tepat lima field: `photoPath`, `capturedAt`, `submittedAt`, `distanceMeters`,
  dan `accuracyMeters`. Semua field laporan lain tetap. `submittedAt` adalah
  waktu server; `capturedAt` harus antara jadwal dan waktu server +5 menit.
  Koordinat GPS bukti, EXIF, dan URL unduhan tidak disimpan oleh aplikasi.
- JPEG bukti privat berada di `reports/{uid}/{reportId}/evidence/{attemptId}/after.jpg`
  (ID percobaan 20 karakter alfanumerik). Layanan foto memeriksa pemilik,
  status, jenis, dan jadwal. `PUT` awal maupun bukti hanya membuat objek baru
  atau menerima percobaan ulang dengan byte identik. Transaksi Firestore
  hanya berjalan dengan satu percobaan SDK;
  hasil diperiksa lewat snapshot server tanpa cache atau penulisan tertunda.
  Jika dua percobaan bersaing, hanya satu yang tercatat pada laporan; blob
  yang tidak tercatat bisa tersisa dan klien tidak bisa menghapusnya.
- **Admin** tersedia hanya jika token Firebase Auth memuat custom claim boolean
  `admin: true`. Aplikasi menyegarkan token saat membuka antrean dan menutup
   akses saat sesi berubah atau klaim belum dikonfirmasi ulang. Penolakan
   baca foto memicu cek klaim dan muat ulang antrean jika akses masih sah.
   Layanan foto memeriksa klaim akun terbaru pada setiap permintaan.
  Antrean hanya berisi `Menunggu Verifikasi`, urut `cleanupEvidence.submittedAt`
  lalu ID dokumen, 20 hasil per halaman dan satu penanda halaman berikutnya.
- Admin tidak dapat menilai laporan sendiri. Foto sebelum dan foto sesudah
  percobaan aktif dibaca lewat layanan foto terautentikasi tanpa URL unduhan.
  **Setujui** butuh kedua JPEG berhasil didekode dan konfirmasi eksplisit.
  **Tolak** tetap tersedia jika foto rusak atau tidak ada dan memerlukan catatan
  setelah trim (maksimal 500 unit UTF-16 dan 2.000 byte UTF-8).
- Keputusan satu transaksi hanya mengubah status ke `Selesai` atau
  `Bukti Ditolak`, sekaligus membuat `reports/{reportId}/cleanupReviews/{attemptId}`
  dengan `evidence` (salinan persis), `decision` (`approved`/`rejected`), `note`,
  `adminUid`, dan `decidedAt` (waktu server). Riwayat tidak bisa didaftar,
  diedit, atau dihapus. Pemilik dan admin dapat membaca dokumen berdasarkan ID
  persis. Jika respons hilang, aplikasi mengunci keputusan dan catatan untuk
  retry, lalu mencocokkannya dengan dokumen server untuk percobaan itu.
- Pemilik melihat catatan penolakan di detail laporan. Ambil foto dan GPS baru
  dengan ID percobaan yang belum dipakai dan waktu rana minimal `decidedAt`.
  Mengirim ulang hanya mengganti bukti aktif; JPEG dan keputusan lama tetap ada.
  Retry bukti yang sudah pernah tercatat tidak mengembalikan status atau foto lama.
- Storage Rules menolak semua akses klien langsung ke `reports/` termasuk
  pembacaan metadata, unduhan, pembuatan, perubahan, dan penghapusan.
  Pemeriksaan dekode pada aplikasi tidak dapat dipaksakan oleh
  Firestore terhadap penulisan langsung oleh admin. Kamera, waktu rana, GPS,
  jarak, dan akurasi dari klien tidak teratestasi. URL unduhan lama yang
  mungkin sudah beredar tidak dicabut oleh fitur ini.
- Ringkasan publik dan undangan tetap berisi tiga field, tanpa status atau
  data bukti. Jadwal yang telah tiba menutup publikasi, undangan, dan gabung baru.
  Pemilik tetap dapat menarik publikasi dan peserta tetap dapat melihat jadwal
  serta titik temu setelah penolakan atau persetujuan.
- Berbagi aksi menambahkan `listingId` sekali ke laporan privat. Transaksi yang
  sama membuat `workPartyListings/{id}` dengan tepat tiga kolom: `scheduledAt`
  (timestamp persis dari aksi privat), `timeZone` (zona waktu aksi privat), dan
  `areaCode` (pilihan wilayah terkontrol). ID listing acak, 20 karakter.
  `workPartyListingLinks/{id}` hanya menyimpan `reportId` dan tidak dapat dibaca
  oleh klien. Penarikan menghapus listing saja; pointer dan link tetap ada.
- Ringkasan terbuka tidak memuat UID, ID laporan, foto, deskripsi, koordinat,
  titik temu, atau kuota. Daftar Beranda dan tampilan tautan menyembunyikan
   aksi yang jadwalnya sudah lewat untuk pemirsa yang belum bergabung. Aturan
   pembacaan ringkasan tidak berubah. Penarikan tidak dapat menghapus data
   yang telah disalin.
- Pembukaan pendaftaran menulis tepat dua dokumen baru dalam satu transaksi:
  `workPartyEnrollments/{id}` (`volunteerQuota: int`, `volunteerCount: int`,
  mulai dari 0) dan `workPartyMeetingPoints/{id}` (`meetingPoint: string`). Kuota
  dan titik temu berasal dari aksi privat yang tertaut. Tidak ada perubahan
  format, URL, atau penulisan publikasi versi sebelumnya. Untuk listing aktif
   lama, pembacaan kuota mengonfirmasi dokumen belum ada. Rules mengizinkan
   pembacaan langsung kuota aksi terbuka oleh akun masuk selagi listing aktif;
   titik temu hanya dapat dibaca langsung dengan pendaftaran milik akun itu.
- Gabung menambah `volunteerCount` tepat 1 dan membuat
  `users/{uid}/workPartyRegistrations/{id}` dalam satu transaksi. Dokumen
  pendaftaran tidak dapat diubah dan hanya berisi `scheduledAt` (timestamp
  persis dari listing), `timeZone`, `areaCode`, dan `joinedAt` (timestamp server).
  Rules menolak kursi inisiator, jadwal lewat menurut waktu server, listing
  yang ditarik, dan jumlah di atas kuota. Daftar pendaftaran terbatas ke akun
  sendiri, dengan `scheduledAt` menurun, kursor dokumen, dan batas 21 (20 hasil
  plus satu penanda halaman berikutnya). Daftar dan detail peserta tidak
  membaca dokumen laporan atau foto.
- Transaksi pembukaan dan gabung memakai satu upaya SDK. Aplikasi memeriksa
  snapshot server untuk mendeteksi hasil yang responsnya hilang; cache dan
  perubahan lokal yang tertunda tidak dianggap konfirmasi. Butuh koneksi
  server untuk konfirmasi. Daftar dan kuota bukan data live; segarkan untuk
  memeriksa perubahan. Jam perangkat hanya menyaring tampilan; waktu server
   menentukan izin penulisan.
- **Khusus undangan** adalah pilihan sekali pakai di detail laporan, sebelum
  memilih wilayah dan menekan **Konfirmasi khusus undangan**. Transaksi
  menulis `listingId` dan `invitationOnly: true` ke laporan, ringkasan tiga
  kolom ke `workPartyInvitationListings/{id}`, link internal, kuota mulai dari
  0 dan titik temu dengan skema yang sama seperti aksi terbuka. Ringkasan
  hanya dapat dibaca pemilik dan akun yang diundang, tanpa daftar publik atau
  tautan web. Pendaftaran langsung tersedia untuk penerima undangan.
- Relawan menekan **Profil → Salin kode akun** dan memberikan kode Firebase
  ke pemilik aksi. Pemilik menempel kode di **Kode akun relawan** lalu menekan
  **Kirim undangan**. Kode berupa UID Firebase 28 karakter alfanumerik,
  peka huruf besar/kecil. Aplikasi tidak mencari atau memeriksa keberadaan akun.
  Pengiriman ke kode yang sama mengonfirmasi undangan yang sama. Dokumen
  `users/{uid}/workPartyInvitations/{id}` tetap berisi `scheduledAt`,
  `timeZone`, `areaCode`, dan `invitedAt` (timestamp server). Penerima melihat
  riwayat sendiri di **Aksi Saya → Undangan**, urut `invitedAt` menurun, 20
  hasil per halaman. Pemilik tidak memiliki daftar penerima.
- Penerima membuka undangan lalu memilih **Gabung** untuk memakai satu kursi.
  Undangan saja tidak membuka titik temu. **Tarik aksi** menghapus ringkasan
  aktif privat dan menutup undangan, pembacaan kuota, dan pendaftaran baru.
  Snapshot undangan tetap ada; peserta terdaftar tetap bisa membuka jadwal
  dan titik temu di **Aksi Diikuti**. Mode tidak dapat diubah atau dibuka ulang.

## Cek perubahan

```sh
flutter analyze
flutter test
```
