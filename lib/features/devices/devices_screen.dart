import 'dart:io';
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
  void initState() { super.initState(); _scan(); }

  Future<void> _scan() async {
    if (!mounted) { return; }
    setState(() { _loading = true; _error = null; });
    try {
      final devices = await _manager.discover();
      if (mounted) { setState(() => _devices = devices); }
    } on SocketException catch (error) {
      if (mounted) { setState(() => _error =
        'O Android bloqueou a abertura do socket de rede. Verifique se a versão instalada tem a permissão INTERNET e acesso à rede local. Detalhe: ${error.message}'); }
    } catch (error) {
      if (mounted) { setState(() => _error = 'Falha na descoberta de dispositivos: $error'); }
    } finally {
      if (mounted) { setState(() => _loading = false); }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dispositivos na rede'), actions: [
      IconButton(onPressed: _loading ? null : _scan, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
        ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off, size: 44),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton.icon(onPressed: _scan, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
            ])))
        : _devices.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text(
              'Nenhum dispositivo SSDP encontrado. Confirme que celular e TV estão na mesma rede Wi-Fi e que o roteador permite descoberta multicast.',
              textAlign: TextAlign.center)))
          : ListView.builder(itemCount: _devices.length, itemBuilder: (context, index) {
              final device = _devices[index];
              return ListTile(
                leading: const Icon(Icons.tv),
                title: Text(device.name),
                subtitle: Text('${device.endpoint} · ${device.protocol}'),
                trailing: const Icon(Icons.info_outline),
                onTap: () => showModalBottomSheet<void>(context: context, builder: (context) => SafeArea(
                  child: Padding(padding: const EdgeInsets.all(16), child: Column(
                    mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(device.name, style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(device.endpoint),
                      const SizedBox(height: 8),
                      const Text('Dispositivo encontrado na rede. A reprodução remota depende do driver específico do protocolo; a descoberta, sozinha, não garante compatibilidade de transmissão.'),
                    ]))))
              );
            }),
  );
}
