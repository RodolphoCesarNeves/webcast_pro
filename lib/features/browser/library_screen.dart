import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import '../../data/app_database.dart';
import '../../domain/media_item.dart';
import '../player/player_screen.dart';

enum LibrarySection { favorites, history, downloads, phoneFiles, iptv, recent, playlist, settings, about }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.section, this.onOpenUrl});
  final LibrarySection section;
  final ValueChanged<String>? onOpenUrl;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _playlistUrl = TextEditingController();
  bool _busy = false;
  String? _message;

  String get _title => switch (widget.section) {
    LibrarySection.favorites => 'Favoritos',
    LibrarySection.history => 'Histórico do navegador',
    LibrarySection.downloads => 'Downloads',
    LibrarySection.phoneFiles => 'Arquivos do telefone',
    LibrarySection.iptv => 'IPTV',
    LibrarySection.recent => 'Mídia recente',
    LibrarySection.playlist => 'Lista de reprodução',
    LibrarySection.settings => 'Configurações',
    LibrarySection.about => 'Ajuda & Sobre',
  };

  Future<List<Map<String, Object?>>> _load() => switch (widget.section) {
    LibrarySection.favorites => AppDatabase.instance.getFavorites(),
    LibrarySection.history => AppDatabase.instance.getHistory(),
    LibrarySection.recent => AppDatabase.instance.getRecentMedia(),
    LibrarySection.playlist => AppDatabase.instance.getPlaylist(),
    _ => Future.value(const <Map<String, Object?>>[]),
  };

  Future<void> _importIptv() async {
    final uri = Uri.tryParse(_playlistUrl.text.trim());
    if (uri == null || !const ['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) {
      setState(() => _message = 'Informe uma URL HTTP ou HTTPS válida para a lista M3U.');
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('Servidor respondeu HTTP ${response.statusCode}.');
      String? title;
      var added = 0;
      for (final raw in response.body.replaceAll(String.fromCharCode(13), '').split(String.fromCharCode(10))) {
        final line = raw.trim();
        if (line.startsWith('#EXTINF:')) {
          final comma = line.lastIndexOf(',');
          title = comma >= 0 ? line.substring(comma + 1).trim() : 'Canal IPTV';
        } else if (line.isNotEmpty && !line.startsWith('#')) {
          final mediaUri = Uri.tryParse(line);
          if (mediaUri != null && const ['http', 'https'].contains(mediaUri.scheme) && mediaUri.host.isNotEmpty) {
            await AppDatabase.instance.addToPlaylist(MediaItem(url: mediaUri.toString(), title: title ?? 'Canal IPTV', kind: 'IPTV'));
            added++;
          }
          title = null;
        }
      }
      setState(() => _message = added == 0 ? 'Nenhum canal válido foi encontrado na lista.' : '$added canais importados para a lista de reprodução.');
    } catch (error) {
      setState(() => _message = 'Falha ao importar lista: $error');
    } finally {
      if (mounted) { setState(() => _busy = false); }
    }
  }

  @override
  void dispose() { _playlistUrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_title), actions: [
      if (widget.section == LibrarySection.history)
        IconButton(tooltip: 'Limpar histórico', icon: const Icon(Icons.delete_outline), onPressed: () async {
          await AppDatabase.instance.clearHistory();
          if (mounted) setState(() {});
        }),
    ]),
    body: switch (widget.section) {
      LibrarySection.favorites || LibrarySection.history || LibrarySection.recent || LibrarySection.playlist =>
        FutureBuilder<List<Map<String, Object?>>>(
          future: _load(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) { return const Center(child: CircularProgressIndicator()); }
            if (snapshot.hasError) { return Center(child: Text('Não foi possível carregar: ${snapshot.error}')); }
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) { return Center(child: Text(switch (widget.section) {
              LibrarySection.favorites => 'Você ainda não salvou favoritos.',
              LibrarySection.history => 'Seu histórico está vazio.',
              LibrarySection.recent => 'Nenhuma mídia reproduzida recentemente.',
              _ => 'Sua lista de reprodução está vazia.',
            })); }
            return ListView.builder(itemCount: rows.length, itemBuilder: (context, index) {
              final row = rows[index];
              final url = row['url'] as String? ?? '';
              final title = row['title'] as String? ?? url;
              return ListTile(
                leading: Icon(widget.section == LibrarySection.favorites ? Icons.star : Icons.play_circle_outline),
                title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: widget.section == LibrarySection.favorites || widget.section == LibrarySection.playlist
                  ? IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async {
                      if (widget.section == LibrarySection.favorites) {
                        await AppDatabase.instance.removeFavorite(url);
                      } else {
                        await AppDatabase.instance.removeFromPlaylist(url);
                      }
                      if (mounted) setState(() {});
                    }) : null,
                onTap: () {
                  if (widget.section == LibrarySection.recent || widget.section == LibrarySection.playlist) {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(item: MediaItem(url: url, title: title, kind: row['kind'] as String? ?? 'MP4'))));
                  } else {
                    widget.onOpenUrl?.call(url);
                    Navigator.pop(context);
                  }
                },
              );
            });
          },
        ),
      LibrarySection.iptv => ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Importe uma lista M3U por URL para organizar seus canais.'),
        const SizedBox(height: 12),
        TextField(controller: _playlistUrl, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'URL da lista M3U', hintText: 'https://servidor/lista.m3u')),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: _busy ? null : _importIptv, icon: const Icon(Icons.playlist_add), label: Text(_busy ? 'Importando...' : 'Importar lista')),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
        TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LibraryScreen(section: LibrarySection.playlist))), child: const Text('Abrir lista de reprodução')),
      ]),
      LibrarySection.downloads => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('O gerenciador de downloads ainda não está implementado. Esta tela agora abre corretamente; o próximo passo é adicionar fila, progresso e armazenamento dos arquivos.'))),
      LibrarySection.phoneFiles => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('O acesso aos arquivos do telefone requer integração com o seletor de arquivos e permissões do Android. Essa integração ainda está pendente.'))),
      LibrarySection.settings => const _SettingsPanel(),
      LibrarySection.about => const Padding(padding: EdgeInsets.all(20), child: Text('WebCast Pro 0.2.0\n\nNavegador Android e organizador de mídia. A transmissão para cada marca/protocolo depende de um driver compatível e de testes no dispositivo real.')),
    },
  );
}

class _SettingsPanel extends StatefulWidget {
  const _SettingsPanel();
  @override
  State<_SettingsPanel> createState() => _SettingsPanelState();
}
class _SettingsPanelState extends State<_SettingsPanel> {
  bool _desktop = false;
  bool _javascript = true;
  @override
  Widget build(BuildContext context) => ListView(children: [
    SwitchListTile(value: _javascript, onChanged: (v) => setState(() => _javascript = v), title: const Text('JavaScript'), subtitle: const Text('Necessário para sites modernos e detecção de mídia.')),
    SwitchListTile(value: _desktop, onChanged: (v) => setState(() => _desktop = v), title: const Text('Preferir sites para computador'), subtitle: const Text('Preferência visual; a aplicação do agente do navegador será conectada ao WebView.')),
    const ListTile(leading: Icon(Icons.info_outline), title: Text('Privacidade'), subtitle: Text('Favoritos, histórico e listas ficam armazenados localmente no aparelho.')),
  ]);
}
