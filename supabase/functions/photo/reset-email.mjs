const safe = (text) => text.replace(/[&<>"']/g, (char) => `&#${char.charCodeAt(0)};`);

/** Tables and inline styles, because email apps ignore most other CSS. */
export function resetEmail(email, link) {
  return { subject: 'Buat kata sandi baru untuk Reresik', html: `<!doctype html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head><body style="margin:0">
<div style="background:#f3f5f0;padding:24px 12px;font-family:Inter,Arial,sans-serif;color:#18241f">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;margin:0 auto;background:#ffffff;border:1px solid #e4e9df;border-radius:20px">
<tr><td style="padding:28px 28px 0">
<table role="presentation" cellpadding="0" cellspacing="0"><tr>
<td><img src="https://reresik.web.app/akun/logo.png" width="40" height="40" alt="" style="display:block;border-radius:10px"></td>
<td style="padding-left:12px;font-size:18px;font-weight:bold;color:#18241f">Reresik</td>
</tr></table>
</td></tr>
<tr><td style="padding:24px 28px 0;font-size:22px;line-height:28px;font-weight:bold;color:#18241f">Buat kata sandi baru</td></tr>
<tr><td style="padding:12px 28px 0;font-size:15px;line-height:23px;color:#18241f">Halo,<br><br>Ada permintaan untuk mengganti kata sandi akun Reresik <b>${safe(email)}</b>. Tekan tombol di bawah untuk membuat yang baru.</td></tr>
<tr><td style="padding:24px 28px 0"><a href="${safe(link)}" style="display:block;background:#217006;color:#ffffff;text-decoration:none;text-align:center;font-size:16px;line-height:24px;font-weight:bold;padding:14px 24px;border-radius:14px">Buat kata sandi baru</a></td></tr>
<tr><td style="padding:20px 28px 0;font-size:13px;line-height:20px;color:#5f6b65">Kalau tombolnya tidak berfungsi, buka tautan ini:<br><a href="${safe(link)}" style="color:#217006;word-break:break-all">${safe(link)}</a></td></tr>
<tr><td style="padding:20px 28px 28px;font-size:13px;line-height:20px;color:#5f6b65">Tidak merasa meminta ini? Abaikan saja, kata sandimu tidak berubah. Jangan teruskan email ini ke siapa pun.</td></tr>
</table>
<p style="max-width:480px;margin:16px auto 0;text-align:center;font-size:12px;color:#5f6b65">Reresik &middot; Bersih bersama, mulai dari kita.</p>
</div>
</body></html>` };
}
