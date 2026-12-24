# Persiapan cloud Reresik

Panduan menyiapkan Firebase dan Supabase agar aplikasi dapat dipakai di HP tanpa
server laptop. Status 23 Desember 2026: rules, indeks, dan gateway sudah
terpasang, dan alur foto serta
kiriman push sampai ke FCM lulus dengan akun sementara; uji HP **belum**. Deploy ulang, pemakaian cloud, `flutter run` di HP, dan build APK rilis masing-masing
memerlukan izin pemilik proyek. Angka batas gratis dicek 23 Desember 2026.

| Bagian | Layanan | Paket |
|---|---|---|
| Login dan peran admin | Firebase Authentication | Spark (gratis) |
| Laporan, aksi, kampanye | Cloud Firestore `(default)` | Spark (gratis) |
| Berkas foto | Supabase Storage, bucket **privat** | Free |
| Pemeriksa izin foto | Supabase Edge Function `photo` | Free |

Firebase Storage tidak dipakai karena wajib paket Blaze. Jangan menjalankan
`firebase deploy` tanpa `--only firestore`: `firebase.json` juga memuat
`storage.rules` untuk emulator.

## 1. Folder rahasia

Semua berkas berisi kunci disimpan di luar repo dan di luar folder yang
tersinkron ke cloud. Perintah di panduan ini memakai PowerShell.

```powershell
New-Item -ItemType Directory -Force "$HOME\reresik-rahasia"
```

| Nilai | Rahasia? | Tempat |
|---|---|---|
| Kunci service account Firebase (JSON) | **Ya** | folder rahasia, lalu secret Edge Function |
| Kunci `sb_secret_...` Supabase | **Ya** | secret Edge Function saja |
| Konfigurasi klien Firebase (`apiKey`, `appId`, ...) | Tidak, ikut terpasang di aplikasi | `../firebase.android.local.json` |
| URL gateway | Tidak | `../firebase.android.local.json` |

Kunci rahasia tidak boleh masuk `firebase.android.local.json`, sebab isi berkas itu
tertanam di aplikasi. Jangan pula menempelkannya di chat, tangkapan layar, atau
GitHub. Bila bocor, cabut di konsol masing-masing dan buat yang baru.

## 2. Firebase

1. Buat proyek di Firebase Console, tetap di paket **Spark**.
2. **Authentication > Sign-in method**: aktifkan **Email/Password**.
3. **Firestore Database**: buat database `(default)` dalam **production mode**.
   Lokasi tidak dapat diubah setelah dibuat; pilih yang dekat, misalnya Jakarta.
4. **Project settings > Your apps**: daftarkan aplikasi Android dengan
   application ID `com.fpmobile.reresik`. `google-services.json` tidak perlu
   dipasang; aplikasi membaca nilainya lewat `--dart-define-from-file`.
5. **Project settings > Service accounts > Generate new private key**: simpan
   sebagai `$HOME\reresik-rahasia\service-account.json`.
6. Isi `firebase.android.local.json` satu folder di atas repo:

   ```json
   {
     "FIREBASE_PROJECT_ID": "nilai project_id",
     "FIREBASE_APP_ID": "nilai mobilesdk_app_id",
     "FIREBASE_API_KEY": "nilai current_key",
     "FIREBASE_MESSAGING_SENDER_ID": "nilai project_number",
     "RERESIK_PHOTO_URL": "https://<ref>.supabase.co/functions/v1/photo"
   }
   ```

   Nama nilai di atas mengikuti isi `google-services.json`.

### Rules dan indeks (perlu izin deploy)

Dari folder yang berisi `firebase.json`:

```powershell
npx --yes firebase-tools@15.40.0 login
npx --yes firebase-tools@15.40.0 deploy --only firestore --project <project-id>
```

Perintah itu menerbitkan `firestore.rules` dan dua indeks koleksi `reports`:

| Indeks | Dipakai oleh |
|---|---|
| `uid` naik, `createdAt` turun | Laporan Saya |
| `status` naik, `cleanupEvidence.submittedAt` naik | antrean verifikasi admin |

Tunggu sampai keduanya berstatus **Enabled** di konsol. Sebelum itu, kedua
daftar tersebut gagal dimuat.

## 3. Supabase

1. Buat proyek di paket **Free**, region dekat (misalnya Singapore). Catat
   **project ref**, yaitu 20 huruf di URL proyek.
2. **Storage > New bucket**: nama `reresik-photo`, **Public bucket mati**,
   batas berkas 1 MB, tipe MIME `image/jpeg`. Jangan menambah policy untuk
   `anon` atau `authenticated`; hanya gateway yang boleh mengakses bucket.
3. **Settings > API Keys**: buat secret key baru khusus gateway
   (`sb_secret_...`). Jangan memakai `service_role` lama; Supabase
   menghentikannya awal 2027.

### Secret Edge Function

Buat berkas env dari kunci service account:

```powershell
$d = "$HOME\reresik-rahasia"
$sa = Get-Content "$d\service-account.json" -Raw | ConvertFrom-Json
$key = $sa.private_key.Replace("`r","").Replace("`n",'\n')
@(
  "FIREBASE_PROJECT_ID=$($sa.project_id)"
  "FIREBASE_CLIENT_EMAIL=$($sa.client_email)"
  "FIREBASE_PRIVATE_KEY=`"$key`""
  "RERESIK_PHOTO_BUCKET=reresik-photo"
  "RERESIK_STORAGE_SECRET_KEY="
) | Set-Content "$d\photo.env" -Encoding ascii
notepad "$d\photo.env"
```

Tempel kunci `sb_secret_...` setelah `RERESIK_STORAGE_SECRET_KEY=`, lalu simpan.

- `BREVO_API_KEY` dan `RERESIK_EMAIL_FROM` (pengirim yang sudah diverifikasi di
  Brevo) opsional. Tanpa keduanya, email reset memakai template bawaan Firebase.
- `SUPABASE_URL` disediakan otomatis. Nama berawalan `SUPABASE_` ditolak.
- **Jangan** mengisi `RERESIK_PHOTO_EMULATOR`, `RERESIK_DOCKER_BRIDGE`,
  `FIREBASE_AUTH_EMULATOR_HOST`, atau `FIRESTORE_EMULATOR_HOST`. Gateway menolak
  menyala bila host emulator terisi di mode cloud.
- `RERESIK_WEB_ORIGINS` hanya untuk uji lewat browser, misalnya
  `http://localhost:8085`. Aplikasi HP tidak memerlukannya.

### Pasang gateway (perlu izin deploy)

Docker Desktop harus menyala. Dari folder yang berisi `supabase/`:

```powershell
npx --yes supabase@3.8.0 login
npx --yes supabase@3.8.0 secrets set --remote=<ref> --env-file "$HOME\reresik-rahasia\photo.env"
npx --yes supabase@3.8.0 functions deploy photo --remote=<ref> --no-verify-jwt
Remove-Item "$HOME\reresik-rahasia\photo.env"
```

- `--no-verify-jwt` wajib. Tanpa itu Supabase menolak token Firebase sebelum
  sampai ke gateway. Gateway tetap memeriksa token Firebase sendiri.
- Jangan memakai `--use-api`. Batas bundle di jalur itu 5 MB, sedangkan bundle
  gateway terukur 58 MB mentah dan sekitar 5,1 MB setelah kompresi Brotli.
  Jalur Docker dibatasi 20 MB.

Pemeriksaan pertama tanpa akun:

```powershell
curl.exe -i https://<ref>.supabase.co/functions/v1/photo/v1/reports/a/b/before
```

| Jawaban | Arti |
|---|---|
| `401` dengan `Authentication required` | Gateway menyala |
| `401` dengan pesan lain | Kemungkinan `--no-verify-jwt` terlewat |
| `5xx` | Fungsi gagal menyala; periksa nama dan isi secret, lalu log fungsi |

## 4. Akun uji dan admin

Siapkan minimal **dua akun berbeda** lewat pendaftaran di aplikasi. Admin tidak
dapat menilai laporannya sendiri.

| Akun | Peran |
|---|---|
| A | Pelapor, pemilik aksi atau kampanye |
| B | Admin, menyetujui atau menolak bukti A |
| C (opsional) | Relawan atau donatur |

Peran admin diberikan dari laptop dengan Admin SDK, bukan dari aplikasi. Simpan
skrip ini sebagai `$HOME\reresik-rahasia\admin.mjs`:

```js
import { readFileSync } from 'node:fs';
import { cert, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const [email, mode] = process.argv.slice(2);
if (!email || !['beri', 'cabut'].includes(mode)) {
  console.error('Pakai: node admin.mjs <email> beri|cabut');
  process.exit(1);
}
const key = new URL('./service-account.json', import.meta.url);
initializeApp({ credential: cert(JSON.parse(readFileSync(key, 'utf8'))) });
const user = await getAuth().getUserByEmail(email);
const { admin, ...claims } = user.customClaims ?? {};
if (mode === 'beri') claims.admin = true;
await getAuth().setCustomUserClaims(user.uid, claims);
console.log(`Admin ${mode === 'beri' ? 'aktif' : 'dicabut'}.`);
```

```powershell
cd "$HOME\reresik-rahasia"
npm install firebase-admin@13.7.0
node admin.mjs <email-akun-B> beri
```

Setelah itu akun B keluar lalu masuk lagi agar tokennya memuat peran baru.

## 5. Batas gratis

| Layanan | Batas | Dampak untuk Reresik |
|---|---|---|
| Supabase Storage | 1 GB | Sekitar 500 laporan bila foto sebelum dan sesudah masing-masing 1 MB |
| Supabase egress | 5 GB per bulan | Sekitar 5.000 kali buka foto 1 MB |
| Edge Function | 500.000 panggilan per bulan | Satu panggilan per unggah atau buka foto |
| Edge Function | CPU 2 detik, memori 256 MB, 150 detik | Foto 1 MB lulus satu per satu |
| Proyek Supabase | 2 proyek aktif | Dijeda setelah 1 minggu tidak aktif |
| Firestore | 1 GiB, 50.000 baca dan 20.000 tulis per hari | Cukup untuk demo |

Bila proyek Supabase dijeda, foto tidak dapat dibuka sampai proyek dipulihkan
dari dashboard. Periksa sehari sebelum presentasi.

## 6. Yang sudah dan belum terbukti

Terbukti di cloud pada 23 Desember 2026 lewat API, dengan token Firebase asli
dan foto 1 MB: unggah, buka, tolak bukti, kirim ulang, setujui, sampai
`Selesai`. Unggah memerlukan 2 sampai 6 detik dan membuka foto 1 sampai 4 detik;
permintaan pertama setelah gateway lama diam dapat mencapai 7 detik. Aplikasi
menunggu paling lama 20 detik.

Belum terbukti: aplikasi di HP lewat data seluler, build Android, dan beberapa
pengguna sekaligus.

Notifikasi push terbukti sampai FCM: rules dan gateway baru sudah terpasang, FCM
API (V1) aktif, dan kunci server diterima. **Belum terbukti** push muncul di layar,
karena itu hanya dapat diuji di HP asli.

Sebelum rilis publik: bersihkan foto tanpa laporan, batasi kuota per akun, ganti
kunci penanda tangan APK, serta persempit izin service account gateway.

## 7. Urutan uji HP (perlu izin)

Laptop memerlukan Android SDK dan NDK `28.2.13676358`. Bila NDK belum ada, build
pertama mengunduhnya; sediakan ruang kosong beberapa GB.

1. Terbitkan rules dan indeks, lalu pasang secret dan gateway.
2. Daftarkan akun A dan B, beri B peran admin.
3. `flutter run --dart-define-from-file=../firebase.android.local.json` ke HP.
4. Cabut USB, matikan server di laptop, buka aplikasi dari ikonnya memakai data
   seluler.
5. A membuat laporan berfoto dan memulai aksi; B menolak bukti; A mengirim
   ulang; B menyetujui; status menjadi `Selesai`.

## Membatalkan

```powershell
npx --yes supabase@3.8.0 functions delete photo --remote=<ref>
```

Cabut juga secret key di Supabase dan kunci service account di Google Cloud
Console (**IAM > Service Accounts > Keys**). Bucket dan data Firestore tidak ikut
terhapus.

## Sumber

- [Batas Edge Functions](https://supabase.com/docs/guides/functions/limits)
- [Ukuran bundle Edge Functions](https://supabase.com/kb/troubleshooting/edge-function-bundle-size-issues)
- [Secret Edge Functions](https://supabase.com/docs/guides/functions/secrets)
- [Kunci API Supabase](https://supabase.com/docs/guides/getting-started/api-keys)
- [Paket dan kuota Supabase](https://supabase.com/docs/guides/platform/billing-on-supabase)
- [Kuota Firestore](https://firebase.google.com/docs/firestore/quotas)
- [Firebase Admin SDK](https://firebase.google.com/docs/admin/setup)
