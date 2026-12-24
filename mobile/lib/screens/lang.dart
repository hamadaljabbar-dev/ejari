import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/i18n.dart';

/// First-launch language choice, like the site: logo, then the four languages.
/// Set by main.dart: builds the app's home screen.
late Widget Function() home;

class LangScreen extends StatefulWidget {
  final bool fromSettings;
  const LangScreen({super.key, this.fromSettings = false});
  @override
  State<LangScreen> createState() => _LangScreenState();
}

const _sub = {'ar': 'Arabic', 'ku': 'Kurdish', 'tr': 'Turkish', 'en': 'English'};

class _LangScreenState extends State<LangScreen> {
  late String _sel = L.lang.value;

  Future<void> _done() async {
    final nav = Navigator.of(context);
    await L.set(_sel);
    // The navigator survives the app rebuild, so start it again on a fresh home.
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => home()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hint = Theme.of(context).hintColor;
    return Scaffold(
      appBar: widget.fromSettings ? AppBar() : null,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark ? const [Color(0xFF1E1A10), Color(0xFF121212), Color(0xFF101418)] : const [Color(0xFFFBF1D8), Color(0xFFF5F5F2), Color(0xFFE6F1F6)],
          ),
        ),
        child: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 40, 20, 20), children: [
                Center(child: Image.asset('assets/logo.png', width: 190, color: dark ? Colors.white : null, colorBlendMode: dark ? BlendMode.srcATop : null)),
                const SizedBox(height: 14),
                Text('عقارات · سيارات · خدمات · وظائف'.tr, textAlign: TextAlign.center, style: GoogleFonts.notoKufiArabic(fontSize: 16, fontWeight: FontWeight.w700, color: hint)),
                const SizedBox(height: 44),
                Text('اختر لغتك', style: GoogleFonts.notoKufiArabic(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('Choose your language', style: TextStyle(color: hint, fontSize: 15)),
                const SizedBox(height: 22),
                for (final l in kLangs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Material(
                      color: _sel == l.$1 ? (dark ? const Color(0xFF2A2312) : const Color(0xFFFBF2E0)) : (dark ? const Color(0xFF1C1C1C) : Colors.white),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: _sel == l.$1 ? const Color(0xFFE0B300) : (dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)), width: 2),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => setState(() => _sel = l.$1),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            Container(
                              width: 54,
                              height: 54,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: dark ? const Color(0xFF243036) : const Color(0xFFE6EFF1), borderRadius: BorderRadius.circular(14)),
                              child: Text(l.$1.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Color(0xFF7A6200))),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(l.$2, style: GoogleFonts.notoKufiArabic(fontSize: 19, fontWeight: FontWeight.w800)),
                                Text(_sub[l.$1] ?? '', style: TextStyle(color: hint, fontSize: 14)),
                              ]),
                            ),
                            if (_sel == l.$1)
                              const CircleAvatar(radius: 14, backgroundColor: Color(0xFF6B5300), child: Icon(Icons.check, size: 16, color: Color(0xFF121212))),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 58,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: _done,
                  child: Text('متابعة'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
