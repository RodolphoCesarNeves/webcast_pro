import 'package:material_ui/material_ui.dart';
import '../../domain/cast_device.dart';
import '../../services/cast_manager.dart';
import '../../services/ssdp_discovery.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final CastManager _manager = CastManager(SsdpDiscovery());
  List<CastDevice> _devices = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _devices = await _manager.discover();
    } catch (error) {
      _error = error.toString();
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dispositivos na rede'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _scan,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _devices.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum dispositivo SSDP encontrado. '
                        'Verifique se celular e TV estão na mesma Wi-Fi.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _devices.length,
                      itemBuilder: (context, index) {
                        final device = _devices[index];
                        return ListTile(
                          leading: const Icon(Icons.tv),
                          title: Text(device.name),
                          subtitle: Text(
                            '${device.endpoint} · ${device.protocol}',
                          ),
                          trailing: const Icon(Icons.info_outline),
                          onTap: () {
                            showModalBottomSheet<void>(
                              context: context,
                              builder: (context) => SafeArea(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        device.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(device.endpoint),
                                      const SizedBox(height: 8),
                                      const Text(
                                        'O dispositivo foi descoberto, mas o '
                                        'driver de transmissão deste protocolo '
                                        'ainda precisa ser integrado.',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
    );
  }
}
