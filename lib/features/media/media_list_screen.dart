import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../domain/media_item.dart';
import '../devices/devices_screen.dart';
import '../devices/google_cast_picker_screen.dart';
import '../player/player_screen.dart';
import '../../services/drivers/google_cast_sender_adapter.dart';

class MediaListScreen extends StatelessWidget {
  const MediaListScreen({
    super.key,
    required this.items,
    this.protectedMediaDetected = false,
    this.bridgeDiagnostics = const [],
  });

  final List<MediaItem> items;
  final bool protectedMediaDetected;
  final List<String> bridgeDiagnostics;

  String? _castContentType(MediaItem item) {
    switch (item.kind.toUpperCase()) {
      case 'HLS':
        return 'application/x-mpegURL';
      case 'DASH':
        return item.mimeType ?? 'application/dash+xml';
      case 'STREAM':
        return null;
      default:
        return item.mimeType;
    }
  }

  Future<void> _openPreferredPlayback(BuildContext context, MediaItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final sender = GoogleCastSenderAdapter();
    final uri = Uri.tryParse(item.url);
    if (uri == null || !const ['http', 'https'].contains(uri.scheme)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Este vídeo não possui uma URL HTTP/HTTPS direta para transmissão.')),
      );
      return;
    }
    if (sender.isConnected) {
      try {
        await sender.play(uri, title: item.title,
          contentType: _castContentType(item));
        messenger.showSnackBar(
          const SnackBar(content: Text('Comando enviado ao receptor Cast. A reprodução ainda depende da confirmação da TV.')),
        );
      } catch (error) {
        messenger.showSnackBar(
          SnackBar(content: Text('Não foi possível enviar para a TV: $error. Use “Assistir no celular” para reprodução local.')),
        );
      }
      return;
    }
    await navigator.push(MaterialPageRoute(builder: (_) => GoogleCastPickerScreen(
      media: uri,
      title: item.title,
      contentType: _castContentType(item),
    )));
  }

  Future<void> _handleCastButton(BuildContext context) async {
    if (items.isEmpty) {
      _showCastStatus(context);
      return;
    }
    if (items.length == 1) {
      await _openPreferredPlayback(context, items.first);
      return;
    }
    final selected = await showModalBottomSheet<MediaItem>(
      context: context,
      builder: (sheetContext) => SafeArea(child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Escolha o vídeo para transmitir')),
          ...items.map((item) => ListTile(
            leading: const Icon(Icons.cast),
            title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(item.kind),
            onTap: () => Navigator.pop(sheetContext, item),
          )),
        ],
      )),
    );
    if (selected != null && context.mounted) await _openPreferredPlayback(context, selected);
  }

  void _showCastStatus(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Transmissão para TV'),
        content: const Text(
          'Escolha um receptor Google Cast para iniciar uma sessão. Para televisores sem Google Cast, use a opção Transmitir para Smart TV (DLNA) no menu do vídeo, se o modelo anunciar AVTransport.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Entendi')),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const GoogleCastPickerScreen()));
            },
            child: const Text('Ver dispositivos'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Lista de vídeos'),
      actions: [
        IconButton(
          tooltip: 'Transmitir para TV',
          onPressed: () => _handleCastButton(context),
          icon: const Icon(Icons.cast),
        ),
      ],
    ),
    body: Column(children: [
      if (bridgeDiagnostics.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Diagnóstico MSE · Media Source Extensions',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  ...bridgeDiagnostics.map((line) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(line, style: Theme.of(context).textTheme.bodySmall),
                  )),
                  const SizedBox(height: 4),
                  const Text(
                    'Os fragmentos foram contabilizados, mas ainda não foram reconstruídos em um arquivo transmissível.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (protectedMediaDetected)
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline),
                SizedBox(width: 10),
                Expanded(child: Text(
                  'Um player foi detectado, mas a fonte não está disponível como URL direta. Isso pode ocorrer com blob/MSE, players incorporados em outros domínios ou streams sem extensão/MIME identificável. A detecção não garante que a mídia possa ser transmitida; é necessário obter uma fonte exportável e compatível com o receptor.',
                )),
              ]),
            ),
          ),
        ),
      Expanded(child: items.isEmpty
        ? Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(protectedMediaDetected
                ? 'Player em execução detectado, mas sem URL de mídia direta exportável. O WebCast Pro ainda não conseguiu obter uma fonte que possa ser enviada à TV.'
                : 'Nenhuma mídia direta detectada nesta página. Alguns sites usam DRM, blob ou segmentos protegidos.'),
          ))
        : ListView.builder(itemCount: items.length, itemBuilder: (context, index) {
          final item = items[index];
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.movie)),
            title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              item.kind == 'STREAM'
                  ? 'Formato não identificado · tentativa de transmissão direta\\n${item.url}'
                  : '${item.kind}\\n${item.url}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'play') {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(item: item)));
                } else if (v == 'dlna') {
                  final uri = Uri.tryParse(item.url);
                  if (uri == null || !const ['http', 'https'].contains(uri.scheme)) {
                    _showCastStatus(context);
                  } else {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => DevicesScreen(
                      mediaUri: uri,
                      mediaTitle: item.title,
                      mediaMimeType: item.mimeType,
                    )));
                  }
                } else if (v == 'copy') {
                  await Clipboard.setData(ClipboardData(text: item.url));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link copiado.')),
                    );
                  }
                } else if (v == 'cast') {
                  final uri = Uri.tryParse(item.url);
                  if (uri == null || !const ['http', 'https'].contains(uri.scheme)) {
                    _showCastStatus(context);
                  } else {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => GoogleCastPickerScreen(
                      media: uri,
                      title: item.title,
                      contentType: _castContentType(item),
                    )));
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'play', child: Text('Assistir no celular')),
                PopupMenuItem(value: 'cast', child: Text('Transmitir para Google Cast')),
                PopupMenuItem(value: 'dlna', child: Text('Transmitir para Smart TV (DLNA)')),
                PopupMenuItem(value: 'copy', child: Text('Copiar link')),
              ],
            ),
            onTap: () => _openPreferredPlayback(context, item),
          );
        })),
    ]),
  );
}
