import 'package:material_ui/material_ui.dart';
import 'package:flutter_chrome_cast/discovery.dart';
import 'package:flutter_chrome_cast/entities.dart';
import '../../services/drivers/google_cast_sender_adapter.dart';

class GoogleCastPickerScreen extends StatefulWidget {
  const GoogleCastPickerScreen({super.key, this.media, this.title, this.contentType});

  final Uri? media;
  final String? title;
  final String? contentType;

  @override
  State<GoogleCastPickerScreen> createState() => _GoogleCastPickerScreenState();
}

class _GoogleCastPickerScreenState extends State<GoogleCastPickerScreen> {
  final GoogleCastSenderAdapter _sender = GoogleCastSenderAdapter();
  bool _connecting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    GoogleCastDiscoveryManager.instance.startDiscovery();
  }

  Future<void> _connect(GoogleCastDevice device) async {
    setState(() { _connecting = true; _error = null; });
    try {
      await _sender.connect(device);
      await _sender.sessions.firstWhere((_) => _sender.isConnected)
          .timeout(const Duration(seconds: 15));
      if (widget.media != null) {
        await _sender.play(widget.media!, title: widget.title, contentType: widget.contentType);
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Falha ao iniciar sessão Google Cast: $error');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect() async {
    try {
      await _sender.disconnect();
    } catch (error) {
      if (mounted) setState(() => _error = 'Falha ao desconectar: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Google Cast')),
    body: Column(children: [
      StreamBuilder<GoogleCastSession?>(
        stream: _sender.sessions,
        builder: (context, snapshot) {
          final connected = _sender.isConnected;
          return Card(
            margin: const EdgeInsets.all(12),
            child: ListTile(
              leading: Icon(connected ? Icons.cast_connected : Icons.cast,
                  color: connected ? Colors.green : null),
              title: Text(connected ? 'Sessão Google Cast ativa' : 'Sem sessão de transmissão'),
              subtitle: Text(connected
                  ? 'A TV confirmou uma sessão Cast.'
                  : 'Encontrar um dispositivo não significa estar conectado.'),
              trailing: connected
                  ? TextButton(onPressed: _disconnect, child: const Text('Desconectar'))
                  : null,
            ),
          );
        },
      ),
      if (_error != null)
        Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
      Expanded(
        child: StreamBuilder<List<GoogleCastDevice>>(
          stream: _sender.devices,
          builder: (context, snapshot) {
            final devices = snapshot.data ?? const <GoogleCastDevice>[];
            if (snapshot.hasError) {
              return Center(child: Text('Erro na descoberta Google Cast: ${snapshot.error}'));
            }
            if (devices.isEmpty) {
              return const Center(child: Text(
                'Nenhum receptor Google Cast encontrado. Confirme que a TCL e o celular estão na mesma rede Wi-Fi.',
                textAlign: TextAlign.center,
              ));
            }
            return ListView.builder(
              itemCount: devices.length,
              itemBuilder: (context, index) {
                final device = devices[index];
                return ListTile(
                  leading: const Icon(Icons.tv),
                  title: Text(device.friendlyName),
                  subtitle: Text(device.modelName ?? 'Receptor Google Cast'),
                  trailing: _connecting
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.chevron_right),
                  onTap: _connecting ? null : () => _connect(device),
                );
              },
            );
          },
        ),
      ),
    ]),
  );
}
