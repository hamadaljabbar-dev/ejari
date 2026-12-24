import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/api.dart';
import 'mine.dart';
import 'web_page.dart';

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
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WebPage(path: '?a=signup', title: 'حساب جديد'))),
            child: const Text('ما عندك حساب؟ سجّل هنا'),
          ),
        ]),
      );
}

class _Account extends StatelessWidget {
  const _Account();
  @override
  Widget build(BuildContext context) {
    final phone = Api.myPhone;
    void web(String path, String title) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebPage(path: path, title: title)));
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(children: [
        if (phone.isNotEmpty) ListTile(leading: const Icon(Icons.person), title: Text(phone, textDirection: TextDirection.ltr)),
        ListTile(leading: const Icon(Icons.list_alt), title: const Text('إعلاناتي'), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MineScreen()))),
        ListTile(leading: const Icon(Icons.chat_bubble_outline), title: const Text('الرسائل'), onTap: () => web('?a=inbox', 'الرسائل')),
        ListTile(leading: const Icon(Icons.settings_outlined), title: const Text('الإعدادات'), onTap: () => web('?a=me', 'الإعدادات')),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.redAccent),
          title: const Text('تسجيل الخروج', style: TextStyle(color: Colors.redAccent)),
          onTap: Api.logout,
        ),
      ]),
    );
  }
}
