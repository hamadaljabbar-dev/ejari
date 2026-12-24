import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';

/// «الدخول السهل»: asks for the fingerprint or screen lock when the app opens.
class AppLock {
  static final _a = LocalAuthentication();
  static Future<bool> on() async => (await SharedPreferences.getInstance()).getBool('bio') ?? false;
  static Future<bool> can() async {
    try {
      return await _a.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> check() async {
    try {
      return await _a.authenticate(localizedReason: 'أكد هويتك حتى تدخل أجرلي'.tr);
    } catch (_) {
      return false;
    }
  }

  static Future<void> set(bool v) async => (await SharedPreferences.getInstance()).setBool('bio', v);
}

class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  bool? _ok;
  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    if (!await AppLock.on()) return setState(() => _ok = true);
    final ok = await AppLock.check();
    if (mounted) setState(() => _ok = ok);
  }

  @override
  Widget build(BuildContext context) {
    if (_ok == true) return widget.child;
    return Scaffold(
      body: Center(
        child: _ok == null
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.fingerprint, size: 72),
                const SizedBox(height: 12),
                SizedBox(width: 200, child: FilledButton(onPressed: _run, child: Text('افتح بالبصمة'.tr))),
              ]),
      ),
    );
  }
}
