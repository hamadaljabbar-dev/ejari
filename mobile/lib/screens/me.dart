import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/api.dart';
import '../core/favs.dart';
import '../core/social.dart';
import 'home.dart';
import 'mine.dart';
import 'sections.dart';
import 'settings.dart';
import 'signup.dart';
import 'social_screens.dart';

class MeScreen extends StatelessWidget {
  const MeScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: sb.auth.onAuthStateChange,
        builder: (context, _) => Api.signedIn ? const _Account() : const LoginForm(),
      );
}

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});
  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _id = TextEditingController(), _pw = TextEditingController();
  bool _busy = false, _hide = true;
  String? _err;

  Future<void> _go() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) return setState(() => _err = 'اكتب رقمك وكلمة السر');
    setState(() {
      _busy = true;
      _err = null;
    });
    final e = await Api.login(_id.text, _pw.text);
    if (mounted) setState(() {
      _busy = false;
      _err = e;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تسجيل الدخول')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Center(child: Image.asset('assets/icon.png', width: 96)),
          const SizedBox(height: 24),
          TextField(
            controller: _id,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رقم الموبايل', hintText: '07XXXXXXXXX', prefixIcon: Icon(Icons.phone_iphone)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pw,
            obscureText: _hide,
            onSubmitted: (_) => _go(),
            decoration: InputDecoration(
              labelText: 'كلمة السر',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _hide = !_hide)),
            ),
          ),
          if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _go, child: _busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Text('دخول')),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignupScreen())),
            child: const Text('ما عندك حساب؟ سجّل هنا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignupScreen(reset: true))),
            child: const Text('نسيت كلمة السر؟'),
          ),
        ]),
      );
}

class _Account extends StatefulWidget {
  const _Account();
  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account> {
  @override
  void initState() {
    super.initState();
    if (Social.instance.me.isEmpty) Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    return ListenableBuilder(
      listenable: Social.instance,
      builder: (context, _) {
        final s = Social.instance;
        return Scaffold(
          appBar: AppBar(title: const Text('حسابي'), actions: [
            IconButton(icon: const Icon(Icons.notifications_outlined), onPressed: () => push(const NotifsScreen())),
          ]),
          body: ListView(children: [
            ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Avatar(s.photo, r: 30),
              title: Text(s.name.isEmpty ? 'حسابي' : s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              subtitle: Text(s.phone, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => push(const EditProfileScreen()),
            ),
            const Divider(height: 1),
            ListTile(leading: const Icon(Icons.storefront_outlined), title: const Text('صفحتي'), onTap: () => push(ProfileScreen(phone: s.phone))),
            ListTile(leading: const Icon(Icons.list_alt), title: const Text('إعلاناتي'), onTap: () => push(const MineScreen())),
            ListTile(
              leading: const Icon(Icons.favorite_border),
              title: const Text('المفضلة'),
              onTap: () => push(const Scaffold(body: HomeScreen(favsOnly: true))),
            ),
            ListTile(leading: const Icon(Icons.apps), title: const Text('كل الأقسام'), onTap: () => push(const SectionsScreen())),
            ListTile(leading: const Icon(Icons.chat_bubble_outline), title: const Text('الرسائل'), onTap: () => push(const InboxScreen())),
            ListTile(leading: const Icon(Icons.notifications_outlined), title: const Text('الإشعارات'), onTap: () => push(const NotifsScreen())),
            ListTile(leading: const Icon(Icons.settings_outlined), title: const Text('الإعدادات'), onTap: () => push(const SettingsScreen())),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.redAccent),
              title: const Text('تسجيل الخروج', style: TextStyle(color: Colors.redAccent)),
              onTap: () async {
                await Api.logout();
                Social.instance.clear();
              },
            ),
          ]),
        );
      },
    );
  }
}
