'use strict';

// Opened from Firebase account emails: ?mode=…&oobCode=…&apiKey=…
// The API key only names the Firebase project; it is not a secret.
const query = new URLSearchParams(location.search);
const mode = query.get('mode');
const code = query.get('oobCode');
const apiKey = query.get('apiKey');
const minimumLength = 8;

const $ = (id) => document.getElementById(id);

async function call(method, body) {
  let response;
  try {
    response = await fetch(
      `https://identitytoolkit.googleapis.com/v1/accounts:${method}?key=${encodeURIComponent(apiKey)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(20000),
      },
    );
  } catch {
    throw new Error('OFFLINE');
  }
  const data = await response.json().catch(() => ({}));
  // Messages may carry details, for example "WEAK_PASSWORD : …".
  if (!response.ok) throw new Error((data.error?.message ?? '').split(' ')[0]);
  return data;
}

function show(title, text, action) {
  $('reset').hidden = true;
  $('message').hidden = false;
  $('message-title').textContent = title;
  $('message-text').textContent = text;
  const button = $('message-action');
  button.hidden = !action;
  button.disabled = false;
  if (action) {
    button.textContent = action.label;
    button.onclick = () => {
      button.disabled = true;
      action.run();
    };
  }
  document.title = `${title} · Reresik`;
  $('message-title').focus();
}

const again = 'Buka aplikasi Reresik, pilih “Lupa kata sandi?”, lalu minta tautan baru.';

/** Explains errors that end this link. Returns false for all others. */
function showDeadLink(error) {
  const text = {
    EXPIRED_OOB_CODE: ['Tautan sudah kedaluwarsa', again],
    INVALID_OOB_CODE: [
      'Tautan tidak berlaku lagi',
      `Tautan ini sudah dipakai, atau ada tautan yang lebih baru di emailmu. ${again}`,
    ],
    USER_DISABLED: ['Akun tidak aktif', 'Akun ini dinonaktifkan oleh pengelola.'],
    USER_NOT_FOUND: ['Akun tidak ditemukan', 'Akun ini sudah tidak ada.'],
    EMAIL_NOT_FOUND: ['Akun tidak ditemukan', 'Akun ini sudah tidak ada.'],
  }[error.message];
  if (text) show(...text);
  return Boolean(text);
}

function reason(error) {
  return {
    OFFLINE: 'Tidak bisa terhubung. Periksa internet, lalu coba lagi.',
    TOO_MANY_ATTEMPTS_TRY_LATER: 'Terlalu banyak percobaan. Coba lagi nanti.',
    WEAK_PASSWORD: 'Kata sandi terlalu mudah ditebak. Pilih yang lain.',
    PASSWORD_DOES_NOT_MEET_REQUIREMENTS: 'Kata sandi belum memenuhi syarat.',
  }[error.message] ?? 'Permintaan tidak berhasil. Coba lagi.';
}

async function openReset() {
  show('Memeriksa tautan…', 'Tunggu sebentar.');
  try {
    // Without a new password this only checks the code; it stays usable.
    const { email, requestType } = await call('resetPassword', { oobCode: code });
    if (requestType !== 'PASSWORD_RESET') throw new Error('INVALID_OOB_CODE');
    $('account').textContent = email;
    $('username').value = email;
  } catch (error) {
    if (!showDeadLink(error)) {
      show('Tautan belum bisa diperiksa', reason(error), { label: 'Coba lagi', run: openReset });
    }
    return;
  }
  $('message').hidden = true;
  $('reset').hidden = false;
  document.title = 'Buat kata sandi baru · Reresik';
  $('password').focus();
}

function invalid(field, message) {
  $(`${field}-error`).textContent = message;
  $(field).setAttribute('aria-invalid', String(Boolean(message)));
  return Boolean(message);
}

let saving = false;
$('reset').addEventListener('submit', async (event) => {
  event.preventDefault();
  if (saving) return;
  const password = $('password').value;
  $('form-error').textContent = '';
  const short = invalid('password', password.length < minimumLength ? `Gunakan minimal ${minimumLength} karakter.` : '');
  const different = invalid('repeat', $('repeat').value !== password ? 'Kata sandi belum sama.' : '');
  if (short || different) {
    $(short ? 'password' : 'repeat').focus();
    return;
  }
  saving = true;
  $('save').disabled = true;
  $('save').textContent = 'Menyimpan…';
  try {
    await call('resetPassword', { oobCode: code, newPassword: password });
    $('reset').reset();
    show('Kata sandi sudah diganti', 'Buka aplikasi Reresik, lalu masuk dengan kata sandi barumu.');
  } catch (error) {
    if (!showDeadLink(error)) $('form-error').textContent = reason(error);
  } finally {
    saving = false;
    $('save').disabled = false;
    $('save').textContent = 'Simpan kata sandi';
  }
});

$('reveal').addEventListener('click', () => {
  const reveal = $('password').type === 'password';
  for (const id of ['password', 'repeat']) $(id).type = reveal ? 'text' : 'password';
  $('reveal').textContent = reveal ? 'Tutup' : 'Lihat';
  $('reveal').setAttribute('aria-pressed', String(reveal));
});

// The console sends every account email to this page, not only resets.
// Mail scanners open links, so these wait for a tap.
const confirmations = {
  verifyEmail: ['Verifikasi email', 'Pastikan email ini milikmu.', 'Email sudah diverifikasi'],
  verifyAndChangeEmail: ['Ganti email', 'Konfirmasi email baru untuk akunmu.', 'Email sudah diganti'],
  recoverEmail: ['Kembalikan email lama', 'Pakai ini kalau bukan kamu yang mengganti email.', 'Email lama sudah kembali'],
};

function openConfirmation([title, text, done], note = text) {
  show(title, note, {
    label: title,
    run: async () => {
      try {
        await call('update', { oobCode: code });
        show(done, 'Kamu bisa kembali ke aplikasi Reresik.');
      } catch (error) {
        if (!showDeadLink(error)) openConfirmation([title, text, done], reason(error));
      }
    },
  });
}

if (!code || !apiKey) {
  show('Buka tautan dari emailmu', 'Halaman ini hanya bekerja lewat tautan di email dari Reresik.');
} else if (mode === 'resetPassword') {
  openReset();
} else if (Object.hasOwn(confirmations, mode)) {
  openConfirmation(confirmations[mode]);
} else {
  show('Tautan tidak dikenal', 'Buka lagi tautan lengkap dari emailmu.');
}
