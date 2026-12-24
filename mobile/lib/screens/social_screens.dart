import 'dart:async';
import 'package:share_plus/share_plus.dart';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/i18n.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/social.dart';
import '../core/fx.dart';
import '../core/theme.dart';
import 'detail.dart';
import 'home.dart';
import 'widgets.dart';
import 'more_sections.dart' show openUrl, waLink;

Prop? propById(String id) {
  for (final p in Listings.instance.all) {
    if (p.id == id) return p;
  }
  return null;
}

String ago(int ts) {
  final m = ((DateTime.now().millisecondsSinceEpoch - ts) / 60000).round();
  if (m < 1) return 'هسه';
  if (m < 60) return 'قبل $m د';
  if (m < 1440) return 'قبل ${(m / 60).round()} س';
  return 'قبل ${(m / 1440).round()} يوم';
}

class Avatar extends StatelessWidget {
  final String url;
  final double r;
  const Avatar(this.url, {super.key, this.r = 22});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: r,
        backgroundColor: kYellow.withValues(alpha: .25),
        child: url.isEmpty ? Icon(Icons.person, size: r, color: kBlack) : ClipOval(child: SizedBox.square(dimension: r * 2, child: Img(url))),
      );
}

// ---------------- inbox

class InboxScreen extends StatefulWidget {
  final bool tab;
  const InboxScreen({super.key, this.tab = false});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await Future.wait([Social.instance.loadChats(), if (Social.instance.users.isEmpty) Social.instance.loadUsers()]);
    } catch (_) {}
  }

  List<Object> _sections(Social s) {
    final prop = <Thread>[], want = <Thread>[], other = <Thread>[];
    for (final t in s.threads.where((t) => !t.support)) {
      if (propById(t.propId) != null) {
        prop.add(t);
      } else if (t.msgs.any((m) => m.d['w'] != null)) {
        want.add(t);
      } else {
        other.add(t);
      }
    }
    return [
      if (prop.isNotEmpty) ...['رسائل العقارات', ...prop],
      if (want.isNotEmpty) ...['طلبات السكن', ...want],
      if (other.isNotEmpty) ...['رسائل التوصيل والسوق', ...other],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('الرسائل'.tr), automaticallyImplyLeading: !widget.tab),
        body: ListenableBuilder(
          listenable: Social.instance,
          builder: (context, _) {
            final s = Social.instance, me = s.phone;
            return RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Material(
                  color: kYellow,
                  borderRadius: BorderRadius.circular(22),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen(threadKey: 'support'))),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: const Color(0xFFDDA600), borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.shield_outlined, color: kBlack, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('خدمة العملاء'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 19, fontWeight: FontWeight.w800, color: kBlack)),
                            Text('راسلنا بأي وقت'.tr, style: const TextStyle(fontSize: 16, color: kBlack)),
                          ]),
                        ),
                        const Icon(Icons.chevron_left, color: kBlack),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (final x in _sections(s))
                  if (x is String)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10, top: 4),
                      child: Text(x.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF7A6200))),
                    )
                  else
                  Builder(builder: (context) {
                    final t = x as Thread;
                    final dark = Theme.of(context).brightness == Brightness.dark;
                    final o = t.other(me), name = s.nameOf(o), photo = s.photoOf(o), prop = propById(t.propId);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Material(
                        color: dark ? const Color(0xFF1C1C1C) : Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22), side: BorderSide(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA))),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(threadKey: t.key))),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              photo.isNotEmpty
                                  ? Avatar(photo, r: 30)
                                  : CircleAvatar(
                                      radius: 30,
                                      backgroundColor: const Color(0xFFF2662B),
                                      child: Text(name.isEmpty ? '?' : name.characters.first,
                                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800))),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(name, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
                                  Text(t.last.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: s.unreadIn(t) > 0 ? null : Theme.of(context).hintColor, fontSize: 15, fontWeight: s.unreadIn(t) > 0 ? FontWeight.w700 : null)),
                                  if (prop != null) ...[
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                      decoration: BoxDecoration(
                                          color: kYellow.withValues(alpha: .15),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(color: kYellow.withValues(alpha: .5))),
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        const Icon(Icons.home_outlined, size: 18),
                                        const SizedBox(width: 4),
                                        Flexible(child: Text(prop.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                                      ]),
                                    ),
                                  ],
                                ]),
                              ),
                              Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(ago(t.last.ts), style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor)),
                                if (s.unreadIn(t) > 0)
                                  Container(
                                    margin: const EdgeInsets.only(top: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(10)),
                                    child: Text('${s.unreadIn(t)}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                                  ),
                              ]),
                            ]),
                          ),
                        ),
                      ),
                    );
                  }),
              ]),
            );
          },
        ),
      );
}

// ---------------- one chat

class ChatScreen extends StatefulWidget {
  final String threadKey;
  final Prop? prop; // set when starting a chat from a listing
  const ChatScreen({super.key, required this.threadKey, this.prop});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _c = TextEditingController();
  Timer? _poll;
  bool _sending = false;
  String? _reply; // quoted text of the message being answered

  bool get _support => widget.threadKey == 'support';

  @override
  void initState() {
    super.initState();
    Social.instance.openThread = widget.threadKey;
    Social.instance.markRead(widget.threadKey);
    Social.instance.openTyping(widget.threadKey);
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => Social.instance.loadChats().then((_) => Social.instance.markRead(widget.threadKey)).catchError((_) {}));
  }

  @override
  void dispose() {
    if (Social.instance.openThread == widget.threadKey) Social.instance.openThread = null;
    Social.instance.closeTyping();
    Social.instance.markRead(widget.threadKey);
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _send([String? quick]) async {
    var t = (quick ?? _c.text).trim();
    if (t.isEmpty || _sending) return;
    if (_reply != null) {
      final q = _reply!.split('\n').last;
      t = '↩ «${q.length > 40 ? '${q.substring(0, 40)}…' : q}»\n$t';
    }
    setState(() => _sending = true);
    try {
      if (_support) {
        await Social.instance.sendSupport(t);
      } else {
        final parts = widget.threadKey.split('|');
        final th = Social.instance.thread(widget.threadKey);
        final owner = th.msgs.isNotEmpty ? th.last.a : (widget.prop ?? propById(parts[0]))?.owner ?? '';
        await Social.instance.sendDm(parts[0], owner, parts[1], t);
      }
      _c.clear();
      _reply = null;
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الإرسال، تأكد من الإنترنت'.tr)));
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = Social.instance, me = s.phone;
    final prop = widget.prop ?? (_support ? null : propById(widget.threadKey.split('|')[0]));
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final th = s.thread(widget.threadKey);
        final other = _support ? '' : (th.msgs.isNotEmpty ? th.other(me) : (prop?.owner ?? ''));
        final msgs = th.msgs.reversed.toList();
        final quick = _support
            ? const ['عندي مشكلة بإعلاني', 'شلون أنشر إعلان؟']
            : prop?.owner == me
                ? const ['هلا بيك، العقار متوفر', 'متى تحب تجي تشوفه؟']
                : const ['هل لازال متوفر؟', 'شنو آخر سعر؟', 'أكدر أشوفه اليوم؟'];
        return Scaffold(
          appBar: AppBar(
            title: _support
                ? Text('خدمة العملاء'.tr)
                : InkWell(
                    onTap: other.isEmpty ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: other))),
                    child: Row(children: [
                      Avatar(s.photoOf(other), r: 17),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(s.nameOf(other), overflow: TextOverflow.ellipsis),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: s.typing(widget.threadKey)
                                ? Text('يكتب الآن…'.tr, key: const ValueKey(1), style: const TextStyle(fontSize: 12, color: Color(0xFF22B07D), fontWeight: FontWeight.w700))
                                : const SizedBox(key: ValueKey(0)),
                          ),
                        ]),
                      ),
                    ]),
                  ),
          ),
          body: Column(children: [
            if (prop != null)
              ListTile(
                tileColor: Theme.of(context).cardTheme.color,
                leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 52, height: 44, child: Img(prop.thumb))),
                title: Text(prop.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(money(prop.price)),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(prop))),
              ),
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: msgs.length,
                itemBuilder: (_, i) {
                  final m = msgs[i];
                  final mine = _support ? m.from == 'u' : m.from == me;
                  return Dismissible(
                    key: ValueKey('r${m.ts}${m.from}'),
                    direction: DismissDirection.horizontal,
                    dismissThresholds: const {DismissDirection.startToEnd: .25, DismissDirection.endToStart: .25},
                    background: const Align(alignment: AlignmentDirectional.centerStart, child: Padding(padding: EdgeInsets.all(12), child: Icon(Icons.reply, color: kYellow))),
                    secondaryBackground: const Align(alignment: AlignmentDirectional.centerEnd, child: Padding(padding: EdgeInsets.all(12), child: Icon(Icons.reply, color: kYellow))),
                    confirmDismiss: (_) async {
                      Fx.tap();
                      setState(() => _reply = m.text);
                      return false;
                    },
                    child: Align(
                    alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: mine ? kYellow : Theme.of(context).cardTheme.color,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (m.text.startsWith('↩ «') && m.text.contains('»\n')) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 8, 3),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: .08), borderRadius: BorderRadius.circular(8), border: BorderDirectional(start: BorderSide(color: mine ? kBlack : kYellow, width: 3))),
                            child: Text(m.text.substring(3, m.text.indexOf('»\n')), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: mine ? Colors.black54 : Theme.of(context).hintColor)),
                          ),
                          SelectableText(m.text.substring(m.text.indexOf('»\n') + 2), style: TextStyle(color: mine ? kBlack : null, fontSize: 15)),
                        ] else
                          SelectableText(m.text, style: TextStyle(color: mine ? kBlack : null, fontSize: 15)),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(ago(m.ts), style: TextStyle(fontSize: 10, color: mine ? Colors.black54 : Theme.of(context).hintColor)),
                          if (mine && !_support) ...[
                            const SizedBox(width: 4),
                            Builder(builder: (_) {
                              final seen = s.readBy(widget.threadKey, other) >= m.ts;
                              return Text(seen ? '✓✓' : '✓', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: seen ? const Color(0xFF2266D6) : Colors.black45));
                            }),
                          ],
                        ]),
                      ]),
                    ),
                  ));
                },
              ),
            ),
            if (_reply != null)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 4, 6),
                decoration: BoxDecoration(
                  color: kYellow.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                  border: const BorderDirectional(start: BorderSide(color: kYellow, width: 4)),
                ),
                child: Row(children: [
                  const Icon(Icons.reply, size: 18, color: Color(0xFF7A6200)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_reply!.split('\n').last, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _reply = null)),
                ]),
              ),
            if (quick.isNotEmpty && _reply == null)
              SizedBox(
                height: 52,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                  for (final q in quick)
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: ActionChip(
                        backgroundColor: kYellow.withValues(alpha: .15),
                        side: BorderSide(color: kYellow.withValues(alpha: .6)),
                        shape: const StadiumBorder(),
                        label: Text(q, style: const TextStyle(fontWeight: FontWeight.w600)),
                        onPressed: () => _send(q),
                      ),
                    ),
                ]),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      onChanged: (_) => Social.instance.sendTyping(widget.threadKey),
                      decoration: InputDecoration(
                        hintText: 'اكتب رسالة'.tr,
                        fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF262626) : Colors.white,
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: kYellow.withValues(alpha: .5))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kYellow, width: 2)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 50,
                    width: 96,
                    child: FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size(96, 50), padding: EdgeInsets.zero),
                        onPressed: _sending ? null : _send,
                        child: Text('إرسال'.tr, style: const TextStyle(fontWeight: FontWeight.w800))),
                  ),
                ]),
              ),
            ),
            if (!_support)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                child: Row(children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.tonalIcon(
                        onPressed: () {
                          final mine = Listings.instance.all.where((p) => p.owner == me).toList();
                          if (mine.isEmpty) return;
                          _send('${mine.first.title} https://ejari.site/?p=${mine.first.id}');
                        },
                        icon: const Icon(Icons.home_outlined),
                        label: Text('شارك إعلانك'.tr),
                      ),
                    ),
                  ),
                  if (prop != null && prop.phone.isNotEmpty && prop.owner != me) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: () => openUrl(waLink(prop.phone, 'هلا، أسأل عن إعلانك ${prop.title} بتطبيق أجرلي')),
                          icon: const Icon(Icons.chat),
                          label: Text('فتح واتساب'.tr),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
          ]),
        );
      },
    );
  }
}

// ---------------- public profile

class ProfileScreen extends StatefulWidget {
  final String phone;
  const ProfileScreen({super.key, required this.phone});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _busy = false;
  String _seen = '';

  Future<void> _loadSeen() async {
    try {
      final r = await sb.rpc('seen_get', params: {'p_phones': [widget.phone]});
      final ls = r is Map ? (r[widget.phone] as num?)?.toInt() ?? 0 : 0;
      if (ls == 0) return;
      final d = DateTime.now().millisecondsSinceEpoch - ls, m = d ~/ 60000, h = m ~/ 60, dd = h ~/ 24;
      final t = d < 300000
          ? '🟢 ${'نشط الآن'.tr}'
          : m < 60
              ? '${'آخر ظهور قبل'.tr} $m ${'دقيقة'.tr}'
              : h < 24
                  ? '${'آخر ظهور قبل'.tr} $h ${'ساعة'.tr}'
                  : dd < 30
                      ? '${'آخر ظهور قبل'.tr} $dd ${'يوم'.tr}'
                      : '';
      if (mounted) setState(() => _seen = t);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    if (Social.instance.users.isEmpty) Social.instance.loadUsers().catchError((_) {});
    _loadSeen();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Social.instance,
        builder: (context, _) {
          final s = Social.instance, ph = widget.phone, own = ph == s.phone;
          final u = s.users[ph] ?? (own ? s.me : const {});
          final list = Listings.instance.all.where((p) => p.owner == ph && p.visible).toList();
          final on = s.following.contains(ph);
          final un = '${u['un'] ?? ''}';
          return Scaffold(
            appBar: AppBar(title: Text(s.nameOf(ph))),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: kYellow),
                      child: Avatar('${u['photo'] ?? ''}', r: 44),
                    ),
                    const SizedBox(height: 10),
                    Text('${u['name'] ?? 'معلن'}', style: GoogleFonts.notoKufiArabic(fontSize: 22, fontWeight: FontWeight.w800)),
                    if (un.isNotEmpty) Text('@$un', textDirection: TextDirection.ltr, style: TextStyle(color: Theme.of(context).hintColor)),
                    if (_seen.isNotEmpty) Text(_seen, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                    const SizedBox(height: 14),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      _stat('${(u['fl'] as List? ?? const []).length}', 'يتابع'),
                      _stat('${s.followersOf(ph)}', 'المتابعون'),
                      _stat('${list.length}', 'الإعلانات'),
                    ]),
                    const SizedBox(height: 14),
                    if (!own && Api.signedIn)
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          style: on ? FilledButton.styleFrom(backgroundColor: Theme.of(context).dividerColor.withValues(alpha: .25), foregroundColor: Theme.of(context).colorScheme.onSurface) : null,
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  try {
                                    await s.toggleFollow(ph);
                                  } catch (_) {}
                                  if (mounted) setState(() => _busy = false);
                                },
                          child: Text((on ? 'إلغاء المتابعة' : 'تابع').tr, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.tonalIcon(
                        onPressed: () => SharePlus.instance.share(ShareParams(text: '${'تصفح إعلاناتي على أجرلي'.tr}: https://ejari.site/?u=${un.isNotEmpty ? un : ph}')),
                        icon: const Icon(Icons.share_outlined),
                        label: Text('شارك الصفحة'.tr, style: const TextStyle(fontSize: 17)),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text('الإعلانات'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800))),
                CircleAvatar(radius: 13, backgroundColor: Theme.of(context).dividerColor.withValues(alpha: .3), child: Text('${list.length}', style: const TextStyle(fontSize: 12))),
              ]),
              const SizedBox(height: 16),
              for (final p in list) Padding(padding: const EdgeInsets.only(bottom: 14), child: PropCard(p)),
              if (list.isEmpty) Padding(padding: EdgeInsets.all(32), child: Center(child: Text('ماكو إعلانات حالياً'.tr))),
            ]),
          );
        },
      );

  Widget _stat(String n, String l) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(children: [Text(n, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF7A6200))), Text(l.tr)]),
      );
}

// ---------------- edit my profile

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _name = TextEditingController(text: Social.instance.name);
  final _un = TextEditingController(text: '${Social.instance.me['un'] ?? ''}');
  late String _photo = Social.instance.photo;
  bool _busy = false;

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, maxWidth: 320, maxHeight: 320, imageQuality: 80, preferredCameraDevice: CameraDevice.front);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      _photo = await Api.upload(await f.readAsBytes(), 'jpg', 'image/jpeg');
    } catch (_) {
      _snack('تعذر رفع الصورة');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final un = _un.text.trim().toLowerCase().replaceFirst('@', '');
    if (un.isNotEmpty && !RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(un)) return _snack('اسم المستخدم: 3-20 حرفاً إنجليزياً أو أرقام');
    setState(() => _busy = true);
    try {
      if (un.isNotEmpty && un != Social.instance.me['un'] && (await sb.rpc('un_taken', params: {'v': un})) == true) {
        _snack('اسم المستخدم محجوز');
      } else {
        await Social.instance.saveMe({if (_name.text.trim().isNotEmpty) 'name': _name.text.trim(), 'un': un, 'photo': _photo});
        if (mounted) Navigator.of(context).pop();
        return;
      }
    } catch (_) {
      _snack('تعذر الحفظ');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('تعديل الملف'.tr)),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Center(child: Avatar(_photo, r: 48)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton.icon(onPressed: _busy ? null : () => _pick(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: Text('كاميرا'.tr)),
            TextButton.icon(onPressed: _busy ? null : () => _pick(ImageSource.gallery), icon: const Icon(Icons.image_outlined), label: Text('المعرض'.tr)),
            if (_photo.isNotEmpty) TextButton(onPressed: () => setState(() => _photo = ''), child: Text('حذف'.tr)),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: InputDecoration(labelText: 'الاسم'.tr)),
          const SizedBox(height: 12),
          TextField(controller: _un, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'اسم المستخدم'.tr, hintText: 'username')),
          Padding(padding: EdgeInsets.all(6), child: Text('اسم المستخدم يصير رابط صفحتك (3-20 حرف إنجليزي أو رقم)'.tr, style: TextStyle(fontSize: 12))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const CircularProgressIndicator() : Text('حفظ'.tr)),
        ]),
      );
}

// ---------------- notifications

class NotifsScreen extends StatefulWidget {
  const NotifsScreen({super.key});
  @override
  State<NotifsScreen> createState() => _NotifsScreenState();
}

class _NotifsScreenState extends State<NotifsScreen> {
  String _f = '';
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await Future.wait([Social.instance.loadNotifs(), if (Social.instance.users.isEmpty) Social.instance.loadUsers()]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('الإشعارات'.tr)),
        body: ListenableBuilder(
          listenable: Social.instance,
          builder: (context, _) {
            final s = Social.instance;
            final all = s.notifs.where((n) => kNotifText.containsKey(n['k']) || '${n['t'] ?? ''}'.isNotEmpty).toList();
            final l = _f.isEmpty ? all : all.where((n) => n['k'] == _f).toList();
            final now = DateTime.now(), today = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
            String day(Map n) {
              final t = _t(n['ts']);
              return t >= today ? 'اليوم' : (t >= today - 86400000 ? 'أمس' : 'أقدم');
            }
            const kinds = {'m': (Icons.chat_bubble_outline, Color(0xFF14A3A3)), 'v': (Icons.visibility_outlined, Color(0xFF2E7CF6)), 'f': (Icons.favorite_border, Color(0xFFE0457B))};
            Widget chip(String k, Widget label) => Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(showCheckmark: false, label: label, selected: _f == k, onSelected: (_) => setState(() => _f = k)),
                );
            return RefreshIndicator(
              onRefresh: _load,
              child: l.isEmpty
                  ? ListView(children: [SizedBox(height: 160), Center(child: Text('ماكو إشعارات'.tr))])
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: l.length + 1,
                      itemBuilder: (_, j) {
                        if (j == 0) {
                          return SizedBox(
                            height: 52,
                            child: ListView(scrollDirection: Axis.horizontal, children: [
                              chip('', Text('${'الكل'.tr} ${all.length}')),
                              for (final e in kinds.entries)
                                chip(e.key, Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(e.value.$1, size: 18),
                                  const SizedBox(width: 4),
                                  Text('${all.where((n) => n['k'] == e.key).length}'),
                                ])),
                            ]),
                          );
                        }
                        final i = j - 1;
                        final n = l[i], from = '${n['from'] ?? ''}', k = '${n['k']}';
                        final head = i == 0 || day(l[i - 1]) != day(n);
                        final p = propById('${n['pid'] ?? ''}');
                        final who = from == 'support' || from.isEmpty ? 'أجرلي'.tr : s.nameOf(from);
                        final txt = kNotifText[k]?.tr ?? '${n['t']}';
                        final kd = kinds[k];
                        final row = _Row(ListTile(
                          leading: kd != null
                              ? CircleAvatar(radius: 24, backgroundColor: kd.$2, child: Icon(kd.$1, color: Colors.white))
                              : from == 'support' || from.isEmpty
                                  ? const CircleAvatar(radius: 24, backgroundColor: kYellow, child: Icon(Icons.notifications, color: kBlack))
                                  : Avatar(s.photoOf(from), r: 24),
                          title: Text('$who $txt'),
                          subtitle: Text([if (p != null) p.title, ago(_t(n['ts']))].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () {
                            final nav = Navigator.of(context);
                            if (k == 'm' && from.isNotEmpty) {
                              final key = s.threads.where((t) => !t.support && t.propId == '${n['pid']}' && t.other(s.phone) == from).map((t) => t.key).firstOrNull;
                              nav.push(MaterialPageRoute(builder: (_) => key == null ? const InboxScreen() : ChatScreen(threadKey: key)));
                            } else if (k == 's') {
                              nav.push(MaterialPageRoute(builder: (_) => const ChatScreen(threadKey: 'support')));
                            } else if (k == 'f') {
                              nav.push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: from)));
                            } else if (p != null) {
                              nav.push(MaterialPageRoute(builder: (_) => DetailScreen(p)));
                            }
                          },
                        ));
                        final swipe = Dismissible(
                          key: ValueKey('${n['_id'] ?? n['ts']}'),
                          background: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(16)),
                            alignment: AlignmentDirectional.centerEnd,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: const Icon(Icons.delete_outline, color: Colors.white),
                          ),
                          secondaryBackground: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(16)),
                            alignment: AlignmentDirectional.centerStart,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: const Icon(Icons.delete_outline, color: Colors.white),
                          ),
                          onDismissed: (_) {
                            Fx.tap();
                            Social.instance.deleteNotif(n);
                          },
                          child: row,
                        );
                        if (!head) return swipe;
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                            child: Text(day(n).tr, style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
                          ),
                          swipe,
                        ]);
                      },
                    ),
            );
          },
        ),
      );

  int _t(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
}


/// A list row in the site's style: a white rounded card with a thin border.
class _Row extends StatelessWidget {
  final Widget child;
  const _Row(this.child);
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1C1C1C) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: child),
    );
  }
}
