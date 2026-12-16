import 'package:material_ui/material_ui.dart';

import 'src/auth/auth_bootstrap.dart';
import 'src/auth/auth_gate.dart';
import 'src/auth/auth_service.dart';
import 'src/report/report.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final services = await initializeFirebase();
    runApp(MyApp(auth: services.auth, reports: services.reports));
  } on AuthFailure catch (error) {
    runApp(MyApp(setupMessage: error.message));
  } catch (_) {
    runApp(
      const MyApp(setupMessage: 'Firebase gagal dimulai. Periksa konfigurasi.'),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.auth, this.reports, this.setupMessage});

  final AuthService? auth;
  final ReportServices? reports;
  final String? setupMessage;

  @override
  Widget build(BuildContext context) {
    final service = auth;
    return MaterialApp(
      title: 'Reresik',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF23663E)),
      ),
      home: service != null
          ? AuthGate(auth: service, reports: reports)
          : Scaffold(
              appBar: AppBar(title: const Text('Reresik')),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(setupMessage ?? 'Firebase belum dikonfigurasi.'),
                ),
              ),
            ),
    );
  }
}
