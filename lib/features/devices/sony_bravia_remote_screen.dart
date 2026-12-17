import 'package:material_ui/material_ui.dart';
import '../../services/drivers/sony_bravia_adapter.dart';

class SonyBraviaRemoteScreen extends StatefulWidget {
  const SonyBraviaRemoteScreen({super.key, required this.address});

  final String address;

  @override
  State<SonyBraviaRemoteScreen> createState() => _SonyBraviaRemoteScreenState();
}

class _SonyBraviaRemoteScreenState extends State<SonyBraviaRemoteScreen> {
  final SonyBraviaAdapter _adapter = SonyBraviaAdapter();
  final TextEditingController _pskController = TextEditingController();
  String _status = 'Informe a PSK se o controle IP da TV exigir autenticação.';
  bool _busy = false;

  String? get _psk =>
      _pskController.text.trim().isEmpty ? null : _pskController.text.trim();

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) setState(() => _status = success);
    } catch (error) {
      if (mounted) setState(() => _status = 'Falha: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() => _run(() async {
    final result = await _adapter.getPowerStatus(widget.address, psk: _psk);
    if (result['error'] != null) throw StateError(result['error'].toString());
  }, 'A TV respondeu ao comando de status.');

  Widget _key(String label, String code, {IconData? icon}) => Expanded(
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: OutlinedButton(
        onPressed: _busy
            ? null
            : () => _run(
                  () => _adapter.sendKey(widget.address, code, psk: _psk),
                  'Comando $label enviado à TV.',
                ),
        child: icon == null ? Text(label) : Icon(icon),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Controle Sony BRAVIA')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('TV: ${widget.address}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _pskController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Chave PSK (opcional)',
            helperText: 'Use a chave configurada em Rede > Controle IP na TV Sony.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _busy ? null : _check,
          icon: const Icon(Icons.link),
          label: const Text('Testar conexão com a BRAVIA'),
        ),
        if (_busy) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(_status),
        ),
        const Divider(),
        Row(children: [
          _key('Vol −', 'volumeDown'),
          _key('Mute', 'mute'),
          _key('Vol +', 'volumeUp'),
        ]),
        Row(children: [
          _key('Home', 'home'),
          _key('Voltar', 'back'),
          _key('OK', 'confirm'),
        ]),
        Row(children: [
          _key('↑', 'up', icon: Icons.keyboard_arrow_up),
        ]),
        Row(children: [
          _key('←', 'left', icon: Icons.keyboard_arrow_left),
          _key('↓', 'down', icon: Icons.keyboard_arrow_down),
          _key('→', 'right', icon: Icons.keyboard_arrow_right),
        ]),
        const SizedBox(height: 12),
        const Text(
          'Requisitos: celular e TV na mesma rede; Controle IP habilitado na BRAVIA; autenticação PSK informada quando configurada. A reprodução de vídeo usa Google Cast ou DLNA, não o controle IRCC.',
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _pskController.dispose();
    _adapter.close();
    super.dispose();
  }
}
