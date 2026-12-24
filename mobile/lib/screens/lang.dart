import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/i18n.dart';
import '../core/theme.dart';

/// First-launch language choice, like the site: logo, then the four languages.
/// Set by main.dart: builds the app's home screen.
late Widget Function() home;

class LangScreen extends StatelessWidget {
  final bool fromSettings;
  const LangScreen({super.key, this.fromSettings = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: fromSettings ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(28), children: [
            Center(child: ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/icon.png', width: 110, height: 110))),
            const SizedBox(height: 18),
            Text('أجرلي', textAlign: TextAlign.center, style: GoogleFonts.notoKufiArabic(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('اختر اللغة · Choose language', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
            const SizedBox(height: 26),
            for (final l in kLangs)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: dark ? const Color(0xFF1C1C1C) : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: L.lang.value == l.$1 ? kYellow : (dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)), width: 1.5),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      final nav = Navigator.of(context);
                      await L.set(l.$1);
                      // The navigator survives the app rebuild, so start it again on a fresh home.
                      nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => home()), (_) => false);
                    },
                    child: SizedBox(
                      height: 60,
                      child: Center(child: Text(l.$2, style: GoogleFonts.notoKufiArabic(fontSize: 19, fontWeight: FontWeight.w700))),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
