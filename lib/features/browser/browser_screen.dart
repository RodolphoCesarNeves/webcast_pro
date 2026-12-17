import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../data/app_database.dart';
import '../../domain/media_item.dart';
import '../../services/media_sniffer.dart';
import '../devices/devices_screen.dart';
import '../media/media_list_screen.dart';
import 'library_screen.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});
  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final WebViewController _web;
  final _address = TextEditingController(text: 'https://www.google.com');
  final _sniffer = MediaSniffer();
  final List<MediaItem> _media = [];
  final List<String> _tabs = ['https://www.google.com'];
  bool _desktop = false;
  bool _loading = true;
  String? _webError;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0D1118))
      ..addJavaScriptChannel('WebCastChannel',
          onMessageReceived: (message) => _capture(message.message))
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (url) {
          _address.text = url;
          _webError = null;
          _capture(url);
          if (mounted) setState(() => _loading = true);
        },
        onPageFinished: (url) {
          _address.text = url;
          if (mounted) setState(() => _loading = false);
          _installSniffer();
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame != false && mounted) {
            setState(() {
              _loading = false;
              _webError = '${error.description} (código ${error.errorCode})';
            });
          }
        },
        onNavigationRequest: (request) {
          _capture(request.url);
          return NavigationDecision.navigate;
        },
      ))
      ..loadRequest(Uri.parse(_tabs.first));
  }

  void _capture(String url) {
    final item = _sniffer.parse(url, pageUrl: _address.text);
    if (item != null && mounted && !_media.any((m) => m.url == item.url)) {
      setState(() => _media.add(item));
    }
  }

  Future<void> _installSniffer() async {
    const js = '''
      (function() {
        if (window.__webcastSnifferInstalled) return;
        window.__webcastSnifferInstalled = true;
        function report(u) { try { WebCastChannel.postMessage(u); } catch(e) {} }
        function scan(root) {
          if (!root || !root.querySelectorAll) return;
          root.querySelectorAll('video, source').forEach(function(e) {
            if (e.currentSrc) report(e.currentSrc);
            if (e.src) report(e.src);
          });
        }
        scan(document);
        new MutationObserver(function(records) {
          records.forEach(function(record) {
            record.addedNodes.forEach(function(node) {
              if (node.nodeType === 1) {
                if ((node.tagName === 'VIDEO' || node.tagName === 'SOURCE') && node.src) report(node.src);
                scan(node);
              }
            });
          });
        }).observe(document.documentElement, {childList:true, subtree:true});
        document.addEventListener('play', function(e) {
          if (e.target && e.target.currentSrc) report(e.target.currentSrc);
        }, true);
        document.addEventListener('loadedmetadata', function(e) {
          if (e.target && e.target.currentSrc) report(e.target.currentSrc);
        }, true);
      })();
    ''';
    try { await _web.runJavaScript(js); } catch (_) {}
  }

  Future<void> _go() async {
    var value = _address.text.trim();
    if (value.isEmpty) return;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'https://$value';
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) {
      _showMessage('Endereço inválido.');
      return;
    }
    try {
      await _web.loadRequest(uri);
      await AppDatabase.instance.addHistory(value, value);
    } catch (error) {
      if (mounted) setState(() { _loading = false; _webError = error.toString(); });
    }
  }

  void _showMessage(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _openLibrary(LibrarySection section) async {
    Navigator.pop(context);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LibraryScreen(
      section: section,
      onOpenUrl: (url) async {
        _address.text = url;
        await _web.loadRequest(Uri.parse(url));
      },
    )));
  }

  void _newTab() {
    setState(() => _tabs.add('https://www.google.com'));
    _web.loadRequest(Uri.parse(_tabs.last));
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: Drawer(child: ListView(children: [
      const DrawerHeader(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end, children: [
          Icon(Icons.connected_tv, size: 46, color: Color(0xFFFFC928)),
          SizedBox(height: 10),
          Text('WebCast Pro', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text('Navegador e transmissor de mídia · 0.2.0'),
        ])),
      _drawerItem(Icons.star, 'Favoritos', LibrarySection.favorites),
      _drawerItem(Icons.history, 'Histórico do navegador', LibrarySection.history),
      _drawerItem(Icons.download, 'Downloads', LibrarySection.downloads),
      const Divider(),
      _drawerItem(Icons.folder, 'Arquivos do telefone', LibrarySection.phoneFiles),
      _drawerItem(Icons.live_tv, 'IPTV', LibrarySection.iptv),
      _drawerItem(Icons.video_library, 'Mídia recente', LibrarySection.recent),
      _drawerItem(Icons.queue_music, 'Lista de reprodução', LibrarySection.playlist),
      const Divider(),
      _drawerItem(Icons.settings, 'Configurações', LibrarySection.settings),
      _drawerItem(Icons.info_outline, 'Ajuda & Sobre', LibrarySection.about),
    ])),
    appBar: AppBar(
      leading: Builder(builder: (ctx) => IconButton(icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(ctx).openDrawer())),
      titleSpacing: 0,
      title: TextField(
        controller: _address,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _go(),
        decoration: const InputDecoration(hintText: 'Pesquisar ou digitar endereço', border: InputBorder.none),
      ),
      actions: [
        IconButton(icon: const Icon(Icons.arrow_forward), tooltip: 'Acessar endereço', onPressed: _go),
        IconButton(icon: const Icon(Icons.refresh), onPressed: () => _web.reload()),
        IconButton(icon: Icon(Icons.play_circle_fill, color: _media.isEmpty ? Colors.white38 : const Color(0xFFFFC928)),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MediaListScreen(items: _media)))),
        IconButton(icon: const Icon(Icons.tab), tooltip: '${_tabs.length} abas', onPressed: _newTab),
        IconButton(icon: const Icon(Icons.cast), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DevicesScreen()))),
        PopupMenuButton<String>(onSelected: (v) async {
          if (v == 'desktop') {
            setState(() => _desktop = !_desktop);
            await _web.setUserAgent(_desktop
              ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120 Safari/537.36'
              : null);
            await _web.reload();
          } else if (v == 'clear') {
            await _web.clearCache();
            _showMessage('Cache do navegador limpo.');
          } else if (v == 'copy') {
            await Clipboard.setData(ClipboardData(text: _address.text));
            _showMessage('Endereço copiado.');
          } else if (v == 'favorite') {
            await AppDatabase.instance.addFavorite(_address.text, _address.text);
            _showMessage('Página adicionada aos favoritos.');
          }
        }, itemBuilder: (_) => [
          PopupMenuItem(value: 'desktop', child: Text(_desktop ? 'Modo móvel' : 'Modo desktop')),
          const PopupMenuItem(value: 'favorite', child: Text('Adicionar aos favoritos')),
          const PopupMenuItem(value: 'clear', child: Text('Limpar cache')),
          const PopupMenuItem(value: 'copy', child: Text('Copiar endereço')),
        ]),
      ],
    ),
    body: Column(children: [
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      Expanded(child: Stack(children: [
        WebViewWidget(controller: _web),
        if (_webError != null)
          Positioned.fill(child: ColoredBox(color: const Color(0xFF0D1118), child: Center(child: Padding(
            padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off, size: 48),
              const SizedBox(height: 12),
              const Text('Não foi possível carregar esta página', style: TextStyle(fontSize: 18), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(_webError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(onPressed: () { setState(() => _webError = null); _go(); }, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
            ]),
          )))),
      ])),
    ]),
  );

  Widget _drawerItem(IconData icon, String title, LibrarySection section) =>
    ListTile(leading: Icon(icon), title: Text(title), onTap: () => _openLibrary(section));
}
