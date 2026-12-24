import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../fundraising/firebase_fundraising_listing_repository.dart';
import '../fundraising/fundraising_listing.dart';
import '../fundraising/firebase_simulated_donation_repository.dart';
import '../fundraising/simulated_donation.dart';
import '../fundraising/firebase_simulated_donation_history_repository.dart';
import '../fundraising/simulated_donation_history.dart';
import '../fundraising/simulated_disbursement.dart';
import '../fundraising/firebase_simulated_disbursement_repository.dart';
import '../notification/app_notification.dart';
import '../notification/device_push_service.dart';
import '../notification/push_event_client.dart';
import '../notification/push_service.dart';
import '../report/device_report_services.dart';
import '../report/firebase_report_repository.dart';
import '../report/report.dart';
import '../report/report_photo_client.dart';
import '../sharing/firebase_work_party_enrollment_repository.dart';
import '../sharing/firebase_work_party_listing_repository.dart';
import '../sharing/public_card.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_listing.dart';
import 'auth_service.dart';
import 'reset_email_client.dart';
import '../report/device_report_gallery.dart';

Uri? photoGatewayUrl(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.pathSegments.any((segment) => segment == '.' || segment == '..')) {
    return null;
  }
  return uri;
}

Future<
  ({
    AuthService auth,
    ReportServices? reports,
    WorkPartyListingRepository? listings,
    WorkPartyEnrollmentRepository? enrollments,
    FundraisingListingRepository? fundraisingListings,
    SimulatedDonationRepository? donations,
    SimulatedDonationHistoryRepository? donationHistory,
    SimulatedDisbursementRepository? disbursements,
    NotificationFeed? notifications,
    PushService? push,
    PublicCardRepository? cards,
  })
>
initializeFirebase() async {
  const useEmulator = bool.fromEnvironment('RERESIK_AUTH_EMULATOR');
  if (useEmulator) {
    if (!kDebugMode) {
      throw const AuthFailure(
        'Emulator Firebase hanya tersedia dalam mode debug.',
      );
    }
    final app = await Firebase.initializeApp(demoProjectId: 'demo-reresik');
    final auth = FirebaseAuth.instanceFor(app: app);
    // FlutterFire maps localhost to 10.0.2.2 on Android.
    await auth.useAuthEmulator('localhost', 9099);
    final firestore = _initializeFirestore(app, emulator: true);
    final photoOrigin = Uri(
      scheme: 'http',
      host: kIsWeb ? '127.0.0.1' : '10.0.2.2',
      port: const int.fromEnvironment('RERESIK_PHOTO_PORT', defaultValue: 5100),
    );
    final reports = _initializeReports(
      auth,
      firestore,
      photoOrigin: photoOrigin,
    );
    // FCM has no emulator, so events are not announced here.
    final listings = firestore == null
        ? null
        : FirebaseWorkPartyListingRepository(firestore);
    final enrollments = firestore == null
        ? null
        : FirebaseWorkPartyEnrollmentRepository(firestore);
    return (
      auth: FirebaseAuthService(auth),
      reports: reports,
      listings: listings,
      enrollments: enrollments,
      notifications: _notifications(reports, listings, enrollments),
      push: null,
      cards: firestore == null ? null : FirebasePublicCardRepository(firestore),
      fundraisingListings: firestore == null
          ? null
          : FirebaseFundraisingListingRepository(firestore),
      donations: firestore == null
          ? null
          : FirebaseSimulatedDonationRepository(firestore),
      donationHistory: firestore == null
          ? null
          : FirebaseSimulatedDonationHistoryRepository(firestore),
      disbursements: firestore == null
          ? null
          : FirebaseSimulatedDisbursementRepository(firestore),
    );
  }

  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');

  if (projectId.isEmpty ||
      appId.isEmpty ||
      apiKey.isEmpty ||
      senderId.isEmpty) {
    throw const AuthFailure(
      'Firebase belum dikonfigurasi. Ikuti petunjuk di README.',
    );
  }

  final app = await Firebase.initializeApp(
    options: FirebaseOptions(
      projectId: projectId,
      appId: appId,
      apiKey: apiKey,
      messagingSenderId: senderId,
      authDomain: authDomain.isEmpty
          ? '$projectId.firebaseapp.com'
          : authDomain,
    ),
  );
  final firestore = _initializeFirestore(app);
  final auth = FirebaseAuth.instanceFor(app: app);
  const photoUrl = String.fromEnvironment('RERESIK_PHOTO_URL');
  // Do not send ID tokens to plaintext or malformed endpoints in cloud mode.
  final securePhotoOrigin = photoGatewayUrl(photoUrl);
  final events = PushEventClient(
    securePhotoOrigin,
    (uid) => _tokenFor(auth, uid),
  );
  final reports = _initializeReports(
    auth,
    firestore,
    photoOrigin: securePhotoOrigin,
    events: events,
  );
  final listings = firestore == null
      ? null
      : FirebaseWorkPartyListingRepository(firestore, events: events);
  final enrollments = firestore == null
      ? null
      : FirebaseWorkPartyEnrollmentRepository(firestore);
  return (
    auth: FirebaseAuthService(
      auth,
      resetEmail: ResetEmailClient(securePhotoOrigin),
    ),
    reports: reports,
    listings: listings,
    enrollments: enrollments,
    notifications: _notifications(reports, listings, enrollments),
    cards: firestore == null ? null : FirebasePublicCardRepository(firestore),
    push: firestore == null
        ? null
        : await DevicePushService.start(
            firestore,
            () => FirebaseMessaging.instance,
          ),
    fundraisingListings: firestore == null
        ? null
        : FirebaseFundraisingListingRepository(firestore),
    donations: firestore == null
        ? null
        : FirebaseSimulatedDonationRepository(firestore),
    donationHistory: firestore == null
        ? null
        : FirebaseSimulatedDonationHistoryRepository(firestore),
    disbursements: firestore == null
        ? null
        : FirebaseSimulatedDisbursementRepository(firestore),
  );
}

NotificationFeed? _notifications(
  ReportServices? reports,
  FirebaseWorkPartyListingRepository? listings,
  WorkPartyEnrollmentRepository? enrollments,
) {
  final repository = reports?.repository;
  if (repository == null) return null;
  return RepositoryNotificationFeed(
    reports: repository,
    decisions: repository is CleanupDecisionReader
        ? repository as CleanupDecisionReader
        : null,
    invitations: listings,
    enrollments: enrollments,
  );
}

Future<String?> _tokenFor(FirebaseAuth auth, String uid) async {
  final user = auth.currentUser;
  if (user == null || user.uid != uid) return null;
  final token = await user.getIdToken();
  return auth.currentUser?.uid == uid ? token : null;
}

FirebaseFirestore? _initializeFirestore(
  FirebaseApp app, {
  bool emulator = false,
}) {
  if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final firestore = FirebaseFirestore.instanceFor(app: app);
    if (emulator) firestore.useFirestoreEmulator('localhost', 8080);
    return firestore;
  } catch (error) {
    debugPrint('Firestore initialization failed: ${error.runtimeType}');
    return null;
  }
}

ReportServices? _initializeReports(
  FirebaseAuth auth,
  FirebaseFirestore? firestore, {
  Uri? photoOrigin,
  PushEventClient? events,
}) {
  if (firestore == null) return null;
  final photos = ReportPhotoClient(photoOrigin, (uid) => _tokenFor(auth, uid));
  return ReportServices(
    camera: DeviceReportCamera(),
    gallery: DeviceReportGallery(),
    locator: const DeviceReportLocator(),
    repository: FirebaseReportRepository(firestore, photos, events: events),
  );
}
