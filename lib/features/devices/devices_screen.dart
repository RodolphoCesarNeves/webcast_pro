import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../domain/cast_device.dart';
import '../../domain/tv_compatibility_profile.dart';
import '../../services/cast_manager.dart';
import '../../services/ssdp_discovery.dart';
import '../../services/tv_connection_status.dart';
import 'google_cast_picker_screen.dart';
import '../../services/drivers/dlna_adapter.dart';
import '../../services/drivers/lg_webos_adapter.dart';
import 'sony_bravia_remote_screen.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, this.mediaUri, this.mediaTitle, this.mediaMimeType});
  final Uri? mediaUri;
  final String? mediaTitle;
  final String? mediaMimeType;
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final CastManager _manager = CastManager(SsdpDiscovery());
  final DlnaAdapter _dlna = DlnaAdapter();
  final LgWebOsAdapter _lgWebOs = LgWebOsAdapter();
  List<CastDevice> _devices = [];
  bool _loading = false;
  String? _error;
  final Map<String, bool?> _reachability = {};
  String? _checkingAddress;
  String? _transmittingAddress;

  @override
  void initState() { super.initState(); _scan(); }

  Future<void> _scan() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      final devices = await _manager.discover();
      if (mounted) {
        setState(() {
          _devices = devices;
          _reachability.clear();
        });
      }
    } on SocketException catch (error) {
      if (mounted) {
        setState(() => _error =
          'Não foi possível abrir o socket de descoberta. Confira a permissão de rede e se o celular está no mesmo Wi-Fi da TV. Detalhe: ${error.message}');
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Falha na descoberta de dispositivos: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkReachability(CastDevice device) async {
    setState(() => _checkingAddress = device.address);
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final uri = device.location ??
          Uri(scheme: 'http', host: device.address, port: device.port);
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 4));
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      final response = await request.close().timeout(const Duration(seconds: 4));
      await response.drain<void>();
      if (mounted) setState(() => _reachability[device.address] = response.statusCode < 500);
    } catch (_) {
      if (mounted) setState(() => _reachability[device.address] = false);
    } finally {
      client?.close(force: true);
      if (mounted) setState(() => _checkingAddress = null);
    }
  }


  Future<void> _selectDlnaForMse(CastDevice device) async {
    try {
      await _dlna.connect(device);
      TvConnectionStatus.selectReceiver(device);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${device.name} selecionada para receber mídia reconstruída via DLNA.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível selecionar esta TV para DLNA: $error')),
        );
      }
    }
  }

  Future<void> _transmitDlna(CastDevice device) async {
    final media = widget.mediaUri;
    if (media == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nenhuma URL direta de mídia foi selecionada para transmissão.')));
      return;
    }
    setState(() => _transmittingAddress = device.address);
    try {
      await _dlna.connect(device);
      await _dlna.play(device, media, title: widget.mediaTitle, mimeType: widget.mediaMimeType);
      TvConnectionStatus.connected(device: device.name, protocol: 'DLNA', receiver: device);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('A TV ${device.name} confirmou estado de reprodução.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha na transmissão DLNA: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _transmittingAddress = null);
    }
  }

  Future<void> _pairLg(CastDevice device) async {
    try {
      await _lgWebOs.connect(
        device.address,
        onPairingState: (state) {
          if (state.toString().toLowerCase().contains('prompt') && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Aceite a solicitação de pareamento na TV LG.')),
            );
          }
        },
      );
      TvConnectionStatus.connected(device: device.name, protocol: 'LG webOS');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sessão LG webOS conectada.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha no pareamento LG webOS: $error')),
        );
      }
    }
  }

  void _showDeviceDetails(CastDevice device) {
    final profile = TvCompatibilityProfile.identify(
      manufacturer: device.manufacturer ?? device.name,
      model: device.model ?? '',
      platform: device.platform ?? '',
    );
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(device.name, style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(device.endpoint),
              Text(device.protocol),
              Text('Sistema: ${profile.platform}'),
              Text('Protocolos previstos: ${profile.protocols.map((p) => p.name).join(', ')}'),
              Text(profile.notes),
              const SizedBox(height: 12),
              if (_checkingAddress == device.address)
                const LinearProgressIndicator()
              else if (_reachability[device.address] == true)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.wifi, color: Colors.green),
                  title: Text('Acessível na rede Wi-Fi'),
                  subtitle: Text('O dispositivo respondeu ao teste de rede. Isso não significa que uma sessão de transmissão esteja ativa.'),
                )
              else if (_reachability[device.address] == false)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.wifi_off, color: Colors.orange),
                  title: Text('Não foi possível confirmar acesso'),
                  subtitle: Text('O dispositivo foi descoberto por SSDP, mas não respondeu ao teste HTTP.'),
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _checkingAddress == device.address
                      ? null
                      : () => _checkReachability(device),
                  icon: const Icon(Icons.network_check),
                  label: const Text('Verificar conexão com a TV'),
                ),
              ),
              if (device.manufacturer != null || device.model != null) ...[
                const SizedBox(height: 6),
                Text('${device.manufacturer ?? ''} ${device.model ?? ''}'.trim()),
              ],
              const SizedBox(height: 8),
              if (profile.brand == TvBrand.sony)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SonyBraviaRemoteScreen(address: device.address),
                      ),
                    ),
                    icon: const Icon(Icons.settings_remote),
                    label: const Text('Abrir controle Sony BRAVIA'),
                  ),
                ),
              if (widget.mediaUri == null && _dlna.supports(device))
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _selectDlnaForMse(device),
                    icon: const Icon(Icons.cast_connected),
                    label: const Text('Selecionar para mídia MSE'),
                  ),
                ),
              if (widget.mediaUri != null && _dlna.supports(device))
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _transmittingAddress == device.address ? null : () => _transmitDlna(device),
                    icon: _transmittingAddress == device.address ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cast),
                    label: Text(_transmittingAddress == device.address ? 'Enviando e aguardando TV…' : 'Transmitir via DLNA'),
                  ),
                ),
              if (device.name.toLowerCase().contains('lg') ||
                  (device.platform ?? '').toLowerCase().contains('webos'))
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _pairLg(device),
                    icon: const Icon(Icons.link),
                    label: const Text('Parear controle LG webOS'),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Acessibilidade na rede não equivale a uma sessão de transmissão. O status de envio só é confirmado pelo protocolo/receptor.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _dlna.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dispositivos na rede'), actions: [
      IconButton(
        tooltip: 'Transmitir via Google Cast',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GoogleCastPickerScreen(
          media: widget.mediaUri,
          title: widget.mediaTitle,
        ))),
        icon: const Icon(Icons.cast),
      ),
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
              'Nenhum dispositivo compatível identificado. Confirme que celular e TV estão na mesma rede Wi-Fi e que a descoberta multicast está habilitada.',
              textAlign: TextAlign.center)))
          : ListView.builder(itemCount: _devices.length, itemBuilder: (context, index) {
              final device = _devices[index];
              final reachable = _reachability[device.address];
              return ListTile(
                leading: Icon(reachable == true ? Icons.tv : Icons.tv_outlined),
                title: Text(device.name),
                subtitle: Text(
                  '${device.endpoint} · ${device.protocol}\n${reachable == true ? 'Acessível na rede' : reachable == false ? 'Sem resposta ao teste HTTP' : 'Encontrado na rede · não conectado para transmissão'}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.info_outline),
                onTap: () => _showDeviceDetails(device),
              );
            }),
  );
}
