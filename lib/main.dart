import 'package:material_ui/material_ui.dart';

import 'src/account/account_summary.dart';
import 'src/auth/auth_bootstrap.dart';
import 'src/auth/auth_gate.dart';
import 'src/auth/auth_service.dart';
import 'src/fundraising/fundraising_listing.dart';
import 'src/fundraising/simulated_donation.dart';
import 'src/fundraising/simulated_donation_history.dart';
import 'src/fundraising/simulated_disbursement.dart';
import 'src/notification/app_notification.dart';
import 'src/notification/push_service.dart';
import 'src/onboarding/intro_setting.dart';
import 'src/report/report.dart';
import 'src/sharing/public_card.dart';
import 'src/sharing/work_party_enrollment.dart';
import 'src/sharing/work_party_invitation.dart';
import 'src/sharing/work_party_link.dart';
import 'src/sharing/work_party_listing.dart';
import 'src/ui/theme.dart';
import 'src/ui/theme_mode_setting.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final uri = currentWorkPartyUri();
  final themeMode = await ThemeModeSetting.load();
  final intro = await IntroSetting.load();
  try {
    final services = await initializeFirebase();
    final listings = services.listings;
    runApp(
      MyApp(
        themeMode: themeMode,
        intro: intro,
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
        cards: services.cards,
        summary: AccountSummaryLoader(
          reports: services.reports?.repository,
          enrollments: services.enrollments,
          invitations: listings is WorkPartyInvitationRepository
              ? listings as WorkPartyInvitationRepository
              : null,
          donations: services.donationHistory,
        ),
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
    this.intro,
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
    this.cards,
    this.summary,
    this.initialListingId,
    this.setupMessage,
  });

  /// Null keeps the app on the phone setting without a choice in Profil.
  final ThemeModeSetting? themeMode;

  /// Null skips the onboarding and the guides.
  final IntroSetting? intro;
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

  /// Titles and photos owners chose to publish.
  final PublicCardRepository? cards;

  /// Null hides the totals on Beranda, Aksi Saya and Profil.
  final AccountSummaryLoader? summary;
  final String? initialListingId;
  final String? setupMessage;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String? _listingId;

  @override
  void initState() {
    super.initState();
    _setInitialListing();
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
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) =>
          PublicCardScope(repository: widget.cards, child: child!),
      debugShowCheckedModeBanner: false,
      theme: reresikTheme(Brightness.light),
      darkTheme: reresikTheme(Brightness.dark),
      themeMode: mode,
      home: service != null
          ? AuthGate(
              key: ValueKey(service),
              auth: service,
              themeMode: widget.themeMode,
              intro: widget.intro,
              reports: widget.reports,
              listings: widget.listings,
              enrollments: widget.enrollments,
              fundraisingListings: widget.fundraisingListings,
              donations: widget.donations,
              donationHistory: widget.donationHistory,
              disbursements: widget.disbursements,
              notifications: widget.notifications,
              push: widget.push,
              summary: widget.summary,
              listingId: _listingId,
              onSelectListing: _selectListing,
            )
          : Scaffold(
              appBar: AppBar(title: const Text('Reresik')),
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
