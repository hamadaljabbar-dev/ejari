import 'package:flutter/material.dart';

import '../core/api.dart';

/// Native sign-up and password reset: otp-send, then signup / reset-otp on ejari-auth.
class SignupScreen extends StatefulWidget {
  final bool reset;
  const SignupScreen({super.key, this.reset = false});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _name = TextEditingController(), _ph = TextEditingController(), _pw = TextEditingController(), _code = TextEditingController();
  bool _sent = false, _busy = false, _hide = true;
  String? _err;

  Future<void> _run(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _err = null;
    });
    String? e;
    try {
      e = await f();
    } catch (_) {
      e = Api.errMsg('network');
    }
    if (mounted) setState(() {
      _busy = false;
      _err = e;
    });
  }

  Future<String?> _send() async {
    final ph = _ph.text.trim();
    if (!RegExp(r'^07\d{9}$').hasMatch(ph)) return Api.errMsg('bad_phone');
    if (!widget.reset && _name.text.trim().isEmpty) return Api.errMsg('no_name');
    if (_pw.text.length < 8) return Api.errMsg('short_pw');
    final r = await Api.fn('otp-send', {'phone': ph, 'purpose': widget.reset ? 'reset' : 'signup'});
    if (r['error'] != null) return Api.errMsg('${r['error']}');
    setState(() => _sent = true);
    return null;
  }

  Future<String?> _confirm() async {
    final ph = _ph.text.trim(), code = _code.text.trim();
    if (code.isEmpty) return 'اكتب رمز التحقق';
    if (widget.reset) {
      final r = await Api.fn('reset-otp', {'phone': ph, 'pw': _pw.text, 'code': code});
      if (r['error'] != null) return Api.errMsg('${r['error']}');
      final e = await Api.login(ph, _pw.text);
      if (e == null && mounted) Navigator.of(context).pop();
      return e;
    }
    final r = await Api.fn('signup', {'name': _name.text.trim(), 'phone': ph, 'pw': _pw.text, 'inv': '', 'code': code});
    final e = await Api.useSession(r);
    if (e == null && mounted) Navigator.of(context).pop();
    return e;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.reset ? 'نسيت كلمة السر' : 'حساب جديد')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (!widget.reset) ...[
            TextField(controller: _name, enabled: !_sent, decoration: const InputDecoration(labelText: 'اسمك', prefixIcon: Icon(Icons.person_outline))),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _ph,
            enabled: !_sent,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رقم الهاتف', hintText: '07XXXXXXXXX', prefixIcon: Icon(Icons.phone_outlined)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pw,
            enabled: !_sent,
            obscureText: _hide,
            decoration: InputDecoration(
              labelText: widget.reset ? 'كلمة السر الجديدة' : 'كلمة السر',
              helperText: '8 أحرف على الأقل',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _hide = !_hide)),
            ),
          ),
          if (_sent) ...[
            const SizedBox(height: 16),
            const Text('دزّينا رمز تحقق لرقمك. اكتبه هنا:'),
            const SizedBox(height: 8),
            TextField(controller: _code, keyboardType: TextInputType.number, textDirection: TextDirection.ltr, autofocus: true, decoration: const InputDecoration(labelText: 'رمز التحقق')),
            TextButton(onPressed: _busy ? null : () => setState(() => _sent = false), child: const Text('تعديل الرقم أو إعادة الإرسال')),
          ],
          if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : () => _run(_sent ? _confirm : _send),
            child: _busy
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(_sent ? (widget.reset ? 'غيّر كلمة السر' : 'أنشئ الحساب') : 'أرسل رمز التحقق'),
          ),
        ]),
      );
}
