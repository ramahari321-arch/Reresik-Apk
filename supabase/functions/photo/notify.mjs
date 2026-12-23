const suffix = /^[A-Za-z0-9]{20}$/;
const reportPattern = /^([A-Za-z0-9_-]{1,107})_[A-Za-z0-9]{20}$/;
const accountPattern = /^[A-Za-z0-9]{28}$/;
const freshMs = 10 * 60 * 1000;

/** Turns a client's "this just happened" into a push, but only after reading the
 * event back from Firestore with the caller's own token. The text is fixed
 * here: a client can never choose what appears on someone else's phone. */
export function createNotify({ review, invitation, send, now = Date.now }) {
  const fresh = (time) => Math.abs(now() - new Date(time).getTime()) <= freshMs;
  return async function notify(user, token, event) {
    if (event?.type === 'review') {
      const owner = reportPattern.exec(event.reportId || '')?.[1];
      if (!owner || !suffix.test(event.attemptId || '')) return 400;
      const receipt = user.admin === true ? await review(event.reportId, event.attemptId, token) : null;
      if (!receipt || receipt.adminUid !== user.uid || !fresh(receipt.decidedAt)) return 403;
      const approved = receipt.decision === 'approved';
      await send(owner, {
        title: approved ? 'Laporanmu selesai' : 'Bukti pembersihan ditolak',
        body: approved ? 'Bukti pembersihanmu disetujui. Terima kasih!'
          : 'Buka untuk membaca catatan admin dan kirim ulang bukti.',
        tag: `review-${event.attemptId}`, target: `report:${event.reportId}`,
      });
      return 204;
    }
    if (event?.type === 'invitation') {
      if (!accountPattern.test(event.uid || '') || !suffix.test(event.listingId || '')) return 400;
      // Rules let only the recipient and the inviter read this document.
      const found = event.uid === user.uid ? null : await invitation(event.uid, event.listingId, token);
      if (!found || !fresh(found.invitedAt)) return 403;
      await send(event.uid, {
        title: 'Undangan kerja bakti', body: 'Kamu diundang ikut kerja bakti. Lihat jadwalnya.',
        tag: `invite-${event.listingId}`, target: 'invitations',
      });
      return 204;
    }
    return 400;
  };
}
