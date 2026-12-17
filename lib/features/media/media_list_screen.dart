import 'package:material_ui/material_ui.dart';
import '../../domain/media_item.dart';
import '../player/player_screen.dart';

class MediaListScreen extends StatelessWidget {
  const MediaListScreen({super.key, required this.items});
  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lista de vídeos'), actions: [
      IconButton(onPressed: () {}, icon: const Icon(Icons.closed_caption)),
      IconButton(onPressed: () {}, icon: const Icon(Icons.cast)),
    ]),
    body: Column(children: [
      const SwitchListTile(
        value: false,
        onChanged: null,
        title: Text('Encaminhar o vídeo através do telefone'),
        subtitle: Text('O proxy ainda não está conectado ao fluxo de reprodução.'),
      ),
      Expanded(child: items.isEmpty
        ? const Center(child: Text('Nenhuma mídia detectada nesta página.'))
        : ListView.builder(itemCount: items.length, itemBuilder: (context, index) {
          final item = items[index];
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.movie)),
            title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${item.kind}\\n${item.url}', maxLines: 3, overflow: TextOverflow.ellipsis),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'play') Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(item: item)));
                if (v == 'copy') ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copiado indisponível nesta versão.')));
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'play', child: Text('Assistir no aplicativo')),
                PopupMenuItem(value: 'copy', child: Text('Copiar link')),
              ],
            ),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(item: item))),
          );
        })),
    ]),
  );
}
