import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import '../core/favs.dart';
import '../core/fx.dart';
import '../core/i18n.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/social.dart';
import '../core/theme.dart';
import 'detail.dart';
import 'home.dart';
import 'social_screens.dart';
import 'widgets.dart';

/// A story from story_feed: k 'i' image or 'v' video, m media URL, c caption, u owner, ts.
class Story {
  final Map<String, dynamic> d;
  Story(this.d);
  String get id => '${d['id']}';
  String get owner => '${d['u'] ?? ''}';
  String get url => '${d['m'] ?? ''}';
  bool get video => d['k'] == 'v';
  String get caption => '${d['c'] ?? ''}';
  int get ts => d['ts'] is num ? (d['ts'] as num).toInt() : 0;
}

class Stories extends ChangeNotifier {
  Stories._();
  static final instance = Stories._();
  List<Story> all = [];
  final Set<String> seen = {};

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    seen.addAll(p.getStringList('st_seen') ?? const []);
    try {
      final r = await sb.rpc('story_feed');
      all = [if (r is List) for (final x in r) if (x is Map) Story(Map<String, dynamic>.from(x))];
    } catch (_) {}
    notifyListeners();
  }

  /// Owners in order: unseen first, newest first.
  List<String> get owners {
    final by = <String, List<Story>>{};
    for (final s in all) {
      (by[s.owner] ??= []).add(s);
    }
    final l = by.keys.toList();
    bool done(String u) => by[u]!.every((s) => seen.contains(s.id));
    int last(String u) => by[u]!.map((s) => s.ts).reduce((a, b) => a > b ? a : b);
    l.sort((a, b) => done(a) != done(b) ? (done(a) ? 1 : -1) : last(b).compareTo(last(a)));
    return l;
  }

  List<Story> of(String u) => all.where((s) => s.owner == u).toList()..sort((a, b) => a.ts.compareTo(b.ts));
  bool allSeen(String u) => of(u).every((s) => seen.contains(s.id));

  Future<void> markSeen(Story s) async {
    if (!seen.add(s.id)) return;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    p.setStringList('st_seen', seen.toList().reversed.take(300).toList());
    if (Api.signedIn) sb.rpc('story_view', params: {'p_id': s.id}).catchError((_) => null);
  }
}

/// The round avatars at the top of home.
class StoryRow extends StatefulWidget {
  const StoryRow({super.key});
  @override
  State<StoryRow> createState() => _StoryRowState();
}

class _StoryRowState extends State<StoryRow> {
  @override
  void initState() {
    super.initState();
    Stories.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Stories.instance, Social.instance]),
        builder: (context, _) {
          final st = Stories.instance, owners = st.owners;
          if (owners.isEmpty && !Api.signedIn) return const SizedBox.shrink();
          return SizedBox(
            height: 96,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
              if (Api.signedIn)
                _bubble(
                  context,
                  child: const CircleAvatar(radius: 28, backgroundColor: kYellow, child: Icon(Icons.add, color: kBlack, size: 30)),
                  label: 'أضف ستوري'.tr,
                  ring: false,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddStoryScreen())),
                ),
              for (final u in owners)
                _bubble(
                  context,
                  child: Avatar(Social.instance.photoOf(u), r: 28),
                  label: Social.instance.nameOf(u).split(' ').first,
                  ring: !st.allSeen(u),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => StoryViewer(start: u))),
                ),
            ]),
          );
        },
      );

  Widget _bubble(BuildContext context, {required Widget child, required String label, required bool ring, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 68,
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring ? kYellow : Colors.grey.withValues(alpha: .4), width: 2.5)),
                child: child,
              ),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );
}

// ---------------- viewer

class StoryViewer extends StatefulWidget {
  final String start;
  const StoryViewer({super.key, required this.start});
  @override
  State<StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<StoryViewer> with SingleTickerProviderStateMixin {
  late final List<String> _owners = Stories.instance.owners;
  late int _u = _owners.indexOf(widget.start).clamp(0, _owners.length - 1);
  int _i = 0;
  VideoPlayerController? _v;
  late final AnimationController _bar = AnimationController(vsync: this)..addStatusListener((s) => s == AnimationStatus.completed ? _next() : null);

  List<Story> get _list => Stories.instance.of(_owners[_u]);

  @override
  void initState() {
    super.initState();
    final l = _list;
    final k = l.indexWhere((s) => !Stories.instance.seen.contains(s.id));
    _i = k < 0 ? 0 : k;
    _show();
  }

  Future<void> _show() async {
    _bar.stop();
    _v?.dispose();
    _v = null;
    final s = _list[_i];
    Stories.instance.markSeen(s);
    if (s.video) {
      final v = VideoPlayerController.networkUrl(Uri.parse(s.url));
      _v = v;
      setState(() {});
      try {
        await v.initialize();
        if (_v != v || !mounted) return;
        v.play();
        _bar.duration = v.value.duration > Duration.zero ? v.value.duration : const Duration(seconds: 15);
      } catch (_) {
        _bar.duration = const Duration(seconds: 3);
      }
    } else {
      _bar.duration = const Duration(seconds: 6);
    }
    if (mounted) setState(() => _bar.forward(from: 0));
  }

  void _next() {
    if (_i < _list.length - 1) {
      _i++;
    } else if (_u < _owners.length - 1) {
      _u++;
      _i = 0;
    } else {
      Navigator.of(context).pop();
      return;
    }
    _show();
  }

  void _prev() {
    if (_i > 0) {
      _i--;
    } else if (_u > 0) {
      _u--;
      _i = 0;
    }
    _show();
  }

  @override
  void dispose() {
    _v?.dispose();
    _bar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _list[_i], own = s.owner == Api.myPhone;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapUp: (d) => d.globalPosition.dx < MediaQuery.of(context).size.width / 2 ? _next() : _prev(),
        onLongPressStart: (_) {
          _bar.stop();
          _v?.pause();
        },
        onLongPressEnd: (_) {
          _bar.forward();
          _v?.play();
        },
        onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) > 200 ? Navigator.of(context).pop() : null,
        child: Stack(fit: StackFit.expand, children: [
          if (s.video)
            _v != null && _v!.value.isInitialized
                ? Center(child: AspectRatio(aspectRatio: _v!.value.aspectRatio, child: VideoPlayer(_v!)))
                : const Center(child: CircularProgressIndicator())
          else
            Img(s.url, fit: BoxFit.contain),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  for (var k = 0; k < _list.length; k++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: AnimatedBuilder(
                          animation: _bar,
                          builder: (_, __) => LinearProgressIndicator(
                            value: k < _i ? 1 : k > _i ? 0 : _bar.value,
                            minHeight: 2.5,
                            color: Colors.white,
                            backgroundColor: Colors.white30,
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              ListTile(
                leading: Avatar(Social.instance.photoOf(s.owner), r: 18),
                title: Text(Social.instance.nameOf(s.owner), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: Text(ago(s.ts), style: const TextStyle(color: Colors.white70)),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: s.owner))),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (own)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.white),
                      onPressed: () async {
                        await sb.rpc('story_del', params: {'p_id': s.id}).catchError((_) => null);
                        await Stories.instance.load();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.of(context).pop()),
                ]),
              ),
              const Spacer(),
              if (s.caption.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.black45,
                  child: Text(s.caption, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
                ),
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: FilledButton(
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: s.owner))),
                          child: Text((own ? 'شوف إعلاناتي' : 'شوف إعلاناته').tr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                    if (!own) const SizedBox(width: 10),
                    if (!own) SizedBox(
                      height: 56,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2A2A2A), foregroundColor: Colors.white, minimumSize: const Size(96, 56)),
                        onPressed: () async {
                          if (!Api.signedIn) return;
                          await sb.rpc('story_report', params: {'p_id': s.id}).catchError((_) => null);
                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('شكراً، وصل البلاغ'.tr)));
                        },
                        child: Text('إبلاغ'.tr, style: const TextStyle(fontSize: 17)),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ---------------- add a story

class AddStoryScreen extends StatefulWidget {
  const AddStoryScreen({super.key});
  @override
  State<AddStoryScreen> createState() => _AddStoryScreenState();
}

class _AddStoryScreenState extends State<AddStoryScreen> {
  XFile? _f;
  bool _video = false, _busy = false;
  final _cap = TextEditingController();
  VideoPlayerController? _v;

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick(bool video, ImageSource src) async {
    final p = ImagePicker();
    final f = video ? await p.pickVideo(source: src, maxDuration: const Duration(seconds: 30)) : await p.pickImage(source: src, maxWidth: 1440, maxHeight: 1440, imageQuality: 82);
    if (f == null) return;
    if (video && await f.length() > 40 * 1024 * 1024) return _snack('الفيديو كبير. اختار فيديو أقصر');
    _v?.dispose();
    _v = null;
    if (video) {
      final c = VideoPlayerController.file(File(f.path));
      await c.initialize();
      c.setLooping(true);
      c.play();
      _v = c;
    }
    setState(() {
      _f = f;
      _video = video;
    });
  }

  Future<void> _send() async {
    if (_f == null) return;
    setState(() => _busy = true);
    try {
      final ext = _video ? 'mp4' : 'jpg';
      final url = await Api.upload(await _f!.readAsBytes(), ext, _video ? 'video/mp4' : 'image/jpeg');
      final r = await sb.rpc('story_add', params: {'p_url': url, 'p_kind': _video ? 'v' : 'i', 'p_cap': _cap.text.trim(), 'p_lk': ''});
      final d = r is Map ? r : const {};
      if (d['ok'] case true || 1) {
        await Stories.instance.load();
        _snack('تم نشر الستوري');
        if (mounted) Navigator.of(context).pop();
        return;
      }
      _snack(d['err'] == 'rate'
          ? 'وصلت للحد اليومي (3 ستوريات)'
          : d['err'] == 'nolisting'
              ? 'انشر إعلان (عقار أو سيارة أو مادة) أولاً حتى تقدر تضيف ستوري'
              : 'تعذر النشر، حاول مرة ثانية');
    } catch (_) {
      _snack('تعذر النشر، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    _v?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('أضف ستوري'.tr)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          AspectRatio(
            aspectRatio: 9 / 14,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                color: Colors.black,
                child: _f == null
                    ? Center(child: Text('اختار صورة أو فيديو'.tr, style: TextStyle(color: Colors.white70)))
                    : _video
                        ? (_v == null ? const SizedBox() : Center(child: AspectRatio(aspectRatio: _v!.value.aspectRatio, child: VideoPlayer(_v!))))
                        : FutureBuilder(future: _f!.readAsBytes(), builder: (_, s) => s.hasData ? Image.memory(s.data!, fit: BoxFit.contain) : const SizedBox()),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            OutlinedButton.icon(onPressed: () => _pick(false, ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: Text('صورة بالكاميرا'.tr)),
            OutlinedButton.icon(onPressed: () => _pick(false, ImageSource.gallery), icon: const Icon(Icons.image_outlined), label: Text('صورة من المعرض'.tr)),
            OutlinedButton.icon(onPressed: () => _pick(true, ImageSource.camera), icon: const Icon(Icons.videocam_outlined), label: Text('صوّر فيديو'.tr)),
            OutlinedButton.icon(onPressed: () => _pick(true, ImageSource.gallery), icon: const Icon(Icons.video_library_outlined), label: Text('فيديو من المعرض'.tr)),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _cap, maxLength: 120, decoration: InputDecoration(hintText: 'اكتب كلام على الستوري (اختياري)'.tr)),
          Text('الستوري يختفي بعد 24 ساعة. لحد 3 ستوريات باليوم.'.tr, style: TextStyle(fontSize: 12)),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(onPressed: _f == null || _busy ? null : _send, child: _busy ? const CircularProgressIndicator() : Text('انشر الستوري'.tr)),
          ),
        ),
      );
}

// ---------------- reels: listings that have a video, full screen, swipe up

class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key});
  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  final _pg = PageController();
  late final List<Prop> _l = Listings.instance.all.where((p) => p.visible && p.video.isNotEmpty && p.status != 'u').toList();
  final Map<int, VideoPlayerController> _c = {};
  int _cur = 0;
  int _heartN = 0;
  Offset? _heartAt;

  @override
  void initState() {
    super.initState();
    _prep(0);
  }

  Future<void> _prep(int i) async {
    for (final k in _c.keys.toList()) {
      if ((k - i).abs() > 1) _c.remove(k)?.dispose();
    }
    for (final k in [i, i + 1]) {
      if (k >= _l.length || _c.containsKey(k)) continue;
      final v = VideoPlayerController.networkUrl(Uri.parse(_l[k].video));
      _c[k] = v;
      v.initialize().then((_) {
        v.setLooping(true);
        if (mounted && _cur == k) v.play();
        if (mounted) setState(() {});
      }).catchError((_) {});
    }
    _c.forEach((k, v) => k == i ? (v.value.isInitialized ? v.play() : null) : v.pause());
  }

  @override
  void dispose() {
    for (final v in _c.values) {
      v.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white, title: Text('ريلز'.tr)),
        extendBodyBehindAppBar: true,
        body: _l.isEmpty
            ? Center(child: Text('ماكو فيديوهات حالياً'.tr, style: TextStyle(color: Colors.white)))
            : PageView.builder(
                controller: _pg,
                scrollDirection: Axis.vertical,
                itemCount: _l.length,
                onPageChanged: (i) {
                  _cur = i;
                  _heartN = 0;
                  _prep(i);
                },
                itemBuilder: (_, i) {
                  final p = _l[i], v = _c[i];
                  return GestureDetector(
                    onTap: () => v == null ? null : (v.value.isPlaying ? v.pause() : v.play()),
                    onDoubleTapDown: (d) => _heartAt = d.localPosition,
                    onDoubleTap: () {
                      if (!Favs.instance.has(p.id)) Favs.instance.toggle(p.id);
                      Fx.ok();
                      setState(() => _heartN++);
                    },
                    child: Stack(fit: StackFit.expand, children: [
                      v != null && v.value.isInitialized
                          ? Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))
                          : Stack(fit: StackFit.expand, children: [Img(p.thumb), const Center(child: CircularProgressIndicator())]),
                      if (_heartN > 0 && i == _cur)
                        Positioned(
                          left: (_heartAt?.dx ?? MediaQuery.sizeOf(context).width / 2) - 60,
                          top: (_heartAt?.dy ?? MediaQuery.sizeOf(context).height / 2) - 60,
                          child: IgnorePointer(
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey(_heartN),
                              tween: Tween(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 800),
                              builder: (_, t, __) => Opacity(
                                opacity: t < .7 ? 1 : (1 - t) / .3,
                                child: Transform.scale(
                                  scale: t < .3 ? .4 + t * 3 : 1.3 - (t - .3) * .3,
                                  child: const Icon(Icons.favorite, color: Colors.redAccent, size: 120, shadows: [Shadow(blurRadius: 20, color: Colors.black54)]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 60, 16, 28),
                          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87])),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            if (p.city.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(color: kBlack, borderRadius: BorderRadius.circular(999), border: Border.all(color: kYellow, width: 2)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.location_on_outlined, color: kYellow, size: 18),
                                  const SizedBox(width: 4),
                                  Text(p.city, style: const TextStyle(color: kYellow, fontWeight: FontWeight.w800, fontSize: 16)),
                                ]),
                              ),
                            const SizedBox(height: 8),
                            Text(p.title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            Row(children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(16)),
                                child: Text(money(p.price) + (p.isRent ? ' / ${'شهرياً'.tr}' : ''),
                                    style: const TextStyle(color: kBlack, fontSize: 18, fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(width: 8),
                              if (p.size.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(16)),
                                  child: Text('📐 ${p.size} م²', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                                ),
                            ]),
                          ]),
                        ),
                      ),
                      PositionedDirectional(
                        end: 14,
                        bottom: 200,
                        child: Column(children: [
                          FavButton(p.id),
                          const SizedBox(height: 14),
                          IconButton(
                            icon: const Icon(Icons.home_outlined, color: Colors.white, size: 30),
                            onPressed: () {
                              v?.pause();
                              Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(p)));
                            },
                          ),
                          const SizedBox(height: 8),
                          IconButton(
                            icon: const Icon(Icons.person_outline, color: Colors.white, size: 30),
                            onPressed: () {
                              v?.pause();
                              Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: p.owner)));
                            },
                          ),
                        ]),
                      ),
                      PositionedDirectional(
                        start: 14,
                        top: MediaQuery.of(context).size.height * .42,
                        child: Column(children: [
                          for (final up in [true, false])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: IconButton.filled(
                                style: IconButton.styleFrom(backgroundColor: kYellow, foregroundColor: kBlack, minimumSize: const Size(56, 56)),
                                icon: Icon(up ? Icons.arrow_drop_up : Icons.arrow_drop_down, size: 32),
                                onPressed: () => _pg.animateToPage((i + (up ? -1 : 1)).clamp(0, _l.length - 1),
                                    duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                              ),
                            ),
                        ]),
                      ),
                    ]),
                  );
                },
              ),
      );
}
