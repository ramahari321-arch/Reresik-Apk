import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'src/auth/auth_bootstrap.dart';
import 'src/auth/auth_gate.dart';
import 'src/auth/auth_service.dart';
import 'src/fundraising/fundraising_listing.dart';
import 'src/fundraising/simulated_donation.dart';
import 'src/fundraising/simulated_donation_history.dart';
import 'src/fundraising/simulated_disbursement.dart';
import 'src/notification/app_notification.dart';
import 'src/notification/push_service.dart';
import 'src/onboarding/onboarding.dart';
import 'src/report/report.dart';
import 'src/sharing/work_party_enrollment.dart';
import 'src/sharing/work_party_link.dart';
import 'src/sharing/work_party_listing.dart';
import 'src/ui/components.dart';
import 'src/ui/theme.dart';
import 'src/ui/theme_mode_setting.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final uri = currentWorkPartyUri();
  final themeMode = await ThemeModeSetting.load();
  final onboarding = await OnboardingSetting.load();
  try {
    final services = await initializeFirebase();
    runApp(
      MyApp(
        themeMode: themeMode,
        onboarding: onboarding,
        auth: services.auth,
        reports: services.reports,
        listings: services.listings,
        enrollments: services.enrollments,
        fundraisingListings: services.fundraisingListings,
        donations: services.donations,
        donationHistory: services.donationHistory,
        disbursements: services.disbursements,
        notifications: services.notifications,
        push: services.push,
        initialListingId: uri == null ? null : workPartyListingIdFromUri(uri),
      ),
    );
  } on AuthFailure catch (error) {
    runApp(MyApp(themeMode: themeMode, setupMessage: error.message));
  } catch (_) {
    runApp(
      MyApp(
        themeMode: themeMode,
        setupMessage: 'Firebase gagal dimulai. Periksa konfigurasi.',
      ),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.themeMode,
    this.onboarding,
    this.auth,
    this.reports,
    this.listings,
    this.enrollments,
    this.fundraisingListings,
    this.donations,
    this.donationHistory,
    this.disbursements,
    this.notifications,
    this.push,
    this.initialListingId,
    this.setupMessage,
  });

  /// Null keeps the app on the phone setting without a choice in Profil.
  final ThemeModeSetting? themeMode;

  /// Null skips the introduction.
  final OnboardingSetting? onboarding;
  final AuthService? auth;
  final ReportServices? reports;
  final WorkPartyListingRepository? listings;
  final WorkPartyEnrollmentRepository? enrollments;
  final FundraisingListingRepository? fundraisingListings;
  final SimulatedDonationRepository? donations;
  final SimulatedDonationHistoryRepository? donationHistory;
  final SimulatedDisbursementRepository? disbursements;
  final NotificationFeed? notifications;
  final PushService? push;
  final String? initialListingId;
  final String? setupMessage;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String? _listingId;
  bool _introduce = false;

  @override
  void initState() {
    super.initState();
    _setInitialListing();
    // A shared link opens its invitation first; the introduction can wait.
    _introduce = widget.onboarding?.value == false && _listingId == null;
  }

  @override
  void didUpdateWidget(MyApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialListingId != widget.initialListingId) {
      _setInitialListing();
    }
  }

  void _setInitialListing() {
    final id = widget.initialListingId;
    _listingId = isWorkPartyListingId(id) ? id : null;
  }

  void _finishIntroduction() {
    unawaited(widget.onboarding?.finish());
    setState(() => _introduce = false);
  }

  void _selectListing(String? id) {
    if (id == _listingId || (id != null && !isWorkPartyListingId(id))) return;
    replaceWorkPartyLocation(id);
    setState(() => _listingId = id);
  }

  @override
  Widget build(BuildContext context) {
    final setting = widget.themeMode;
    if (setting == null) return _app(ThemeMode.system);
    return ValueListenableBuilder(
      valueListenable: setting,
      builder: (context, mode, _) => _app(mode),
    );
  }

  Widget _app(ThemeMode mode) {
    final service = widget.auth;
    return MaterialApp(
      title: 'Reresik',
      debugShowCheckedModeBanner: false,
      theme: reresikTheme(Brightness.light),
      darkTheme: reresikTheme(Brightness.dark),
      themeMode: mode,
      home: service != null && _introduce
          ? OnboardingScreen(onDone: _finishIntroduction)
          : service != null
          ? AuthGate(
              key: ValueKey(service),
              auth: service,
              themeMode: widget.themeMode,
              reports: widget.reports,
              listings: widget.listings,
              enrollments: widget.enrollments,
              fundraisingListings: widget.fundraisingListings,
              donations: widget.donations,
              donationHistory: widget.donationHistory,
              disbursements: widget.disbursements,
              notifications: widget.notifications,
              push: widget.push,
              listingId: _listingId,
              onSelectListing: _selectListing,
            )
          : Scaffold(
              appBar: AppBar(
                flexibleSpace: const HeaderBackground(),
                title: const Text('Reresik'),
              ),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    widget.setupMessage ?? 'Firebase belum dikonfigurasi.',
                  ),
                ),
              ),
            ),
    );
  }
}
