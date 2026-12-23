import 'package:material_ui/material_ui.dart';

import 'src/auth/auth_bootstrap.dart';
import 'src/auth/auth_gate.dart';
import 'src/auth/auth_service.dart';
import 'src/fundraising/fundraising_listing.dart';
import 'src/fundraising/simulated_donation.dart';
import 'src/fundraising/simulated_donation_history.dart';
import 'src/fundraising/simulated_disbursement.dart';
import 'src/report/report.dart';
import 'src/sharing/work_party_enrollment.dart';
import 'src/sharing/work_party_link.dart';
import 'src/sharing/work_party_listing.dart';
import 'src/ui/components.dart';
import 'src/ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final uri = currentWorkPartyUri();
  try {
    final services = await initializeFirebase();
    runApp(
      MyApp(
        auth: services.auth,
        reports: services.reports,
        listings: services.listings,
        enrollments: services.enrollments,
        fundraisingListings: services.fundraisingListings,
        donations: services.donations,
        donationHistory: services.donationHistory,
        disbursements: services.disbursements,
        initialListingId: uri == null ? null : workPartyListingIdFromUri(uri),
      ),
    );
  } on AuthFailure catch (error) {
    runApp(MyApp(setupMessage: error.message));
  } catch (_) {
    runApp(
      const MyApp(setupMessage: 'Firebase gagal dimulai. Periksa konfigurasi.'),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.auth,
    this.reports,
    this.listings,
    this.enrollments,
    this.fundraisingListings,
    this.donations,
    this.donationHistory,
    this.disbursements,
    this.initialListingId,
    this.setupMessage,
  });

  final AuthService? auth;
  final ReportServices? reports;
  final WorkPartyListingRepository? listings;
  final WorkPartyEnrollmentRepository? enrollments;
  final FundraisingListingRepository? fundraisingListings;
  final SimulatedDonationRepository? donations;
  final SimulatedDonationHistoryRepository? donationHistory;
  final SimulatedDisbursementRepository? disbursements;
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
    final service = widget.auth;
    return MaterialApp(
      title: 'Reresik',
      debugShowCheckedModeBanner: false,
      theme: reresikTheme(),
      home: service != null
          ? AuthGate(
              key: ValueKey(service),
              auth: service,
              reports: widget.reports,
              listings: widget.listings,
              enrollments: widget.enrollments,
              fundraisingListings: widget.fundraisingListings,
              donations: widget.donations,
              donationHistory: widget.donationHistory,
              disbursements: widget.disbursements,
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
