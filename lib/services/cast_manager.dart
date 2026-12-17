import '../domain/cast_device.dart';
import 'ssdp_discovery.dart';

class CastManager {
  CastManager(this._ssdp);
  final SsdpDiscovery _ssdp;
  Future<List<CastDevice>> discover() => _ssdp.discover();
}
