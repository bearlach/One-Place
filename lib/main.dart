import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:mobile_dua/screens/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // WAJIB dipanggil sebelum runApp kalau pakai EasyLocalization
  await EasyLocalization.ensureInitialized();

  await Supabase.initialize(
    url: 'https://uytlmgavevrrmfklmfdv.supabase.co',
    publishableKey: 'sb_publishable_Gpi_2ELD0RwUFjVJm-GNzw_iK2qc3v7',
  );

  // Kalau waktu sign in user TIDAK centang "Remember me", sesi
  // login lama akan di-clear tiap kali aplikasi dibuka ulang,
  // jadi user harus login ulang. Kalau dicentang (atau belum
  // pernah login sama sekali), sesi lama dibiarkan tetap aktif.
  final prefs = await SharedPreferences.getInstance();
  final rememberMe = prefs.getBool('remember_me') ?? true;
  if (!rememberMe) {
    await Supabase.instance.client.auth.signOut();
  }

  // ============================================================
  // Dengerin perubahan auth secara global. Waktu user klik link
  // konfirmasi email baru di inbox, event 'userUpdated' bakal
  // muncul di sini -- baru di titik ini tabel parents/child ikut
  // disinkronin, bukan langsung pas user klik Save di Edit Profile.
  // ============================================================
  Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
    if (data.event == AuthChangeEvent.userUpdated) {
      final user = data.session?.user;
      if (user == null) return;

      final role = user.userMetadata?['role'] as String? ?? 'child';
      final table = role == 'parents' ? 'parents' : 'child';

      try {
        await Supabase.instance.client
            .from(table)
            .update({'email': user.email}).eq('id_user', user.id);
      } catch (e) {
        debugPrint('Gagal sinkron email ke tabel: $e');
      }
    }
  });

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('id')],
      path: 'assets/translations', // folder json terjemahan
      fallbackLocale: const Locale('id'), // default Bahasa Indonesia
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Your App',
      // 3 baris ini yang bikin MaterialApp ngerti sistem bahasa
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF9B2D7),
        ),
        useMaterial3: true,
      ),
      home: const WelcomeScreen(),
    );
  }
}