import 'package:material_ui/material_ui.dart';

import 'src/auth/auth_bootstrap.dart';
import 'src/auth/auth_gate.dart';
import 'src/auth/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(MyApp(auth: await initializeAuth()));
  } on AuthFailure catch (error) {
    runApp(MyApp(setupMessage: error.message));
  } catch (_) {
    runApp(
      const MyApp(setupMessage: 'Firebase gagal dimulai. Periksa konfigurasi.'),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.auth, this.setupMessage});

  final AuthService? auth;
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
          ? AuthGate(auth: service)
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
