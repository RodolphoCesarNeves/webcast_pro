class MediaItem {
  const MediaItem({
    required this.url,
    required this.kind,
    this.title = 'Vídeo detectado',
    this.pageUrl,
    this.mimeType,
  });

  final String url;
  final String kind;
  final String title;
  final String? pageUrl;
  final String? mimeType;

  Map<String, Object?> toMap() => {
        'url': url,
        'kind': kind,
        'title': title,
        'page_url': pageUrl,
        'mime_type': mimeType,
      };

  factory MediaItem.fromMap(Map<String, Object?> map) => MediaItem(
        url: map['url']! as String,
        kind: map['kind']! as String,
        title: map['title'] as String? ?? 'Vídeo detectado',
        pageUrl: map['page_url'] as String?,
        mimeType: map['mime_type'] as String?,
      );
}
