import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import 'more_sections.dart';

/// Pick a point on the map: drag the map under the centre pin, or jump to the GPS position.
Future<(double, double)?> pickPoint(BuildContext context) =>
    Navigator.of(context).push<(double, double)>(MaterialPageRoute(builder: (_) => const MapPickScreen()));

class MapPickScreen extends StatefulWidget {
  const MapPickScreen({super.key});
  @override
  State<MapPickScreen> createState() => _MapPickScreenState();
}

class _MapPickScreenState extends State<MapPickScreen> {
  final _map = MapController();
  LatLng _c = const LatLng(35.4681, 44.3922); // Kirkuk

  Future<void> _gps() async {
    final p = await myPosition(context);
    if (p == null) return;
    _c = LatLng(p.$1, p.$2);
    _map.move(_c, 16);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _gps());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('حدد الموقع'.tr)),
        body: Stack(alignment: Alignment.center, children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(initialCenter: _c, initialZoom: 13, onPositionChanged: (c, _) => _c = c.center),
            children: [TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'iq.ejari.app')],
          ),
          const Padding(padding: EdgeInsets.only(bottom: 40), child: Icon(Icons.location_pin, size: 48, color: Colors.redAccent)),
          PositionedDirectional(
            end: 16,
            bottom: 100,
            child: FloatingActionButton.small(heroTag: 'gps', onPressed: _gps, child: const Icon(Icons.my_location)),
          ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kYellow, foregroundColor: kBlack),
              onPressed: () => Navigator.of(context).pop((double.parse(_c.latitude.toStringAsFixed(5)), double.parse(_c.longitude.toStringAsFixed(5)))),
              child: Text('اعتمد هذا الموقع'.tr),
            ),
          ),
        ),
      );
}
