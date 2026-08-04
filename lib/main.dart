import 'package:flutter/material.dart';
import 'ui/scraper_dashboard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VietlottScraperApp());
}

class VietlottScraperApp extends StatelessWidget {
  const VietlottScraperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vietlott 6/45 Web Scraper',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF38BDF8),
        fontFamily: 'Roboto',
      ),
      home: const ScraperDashboard(),
    );
  }
}
