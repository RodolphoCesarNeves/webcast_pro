import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../data/app_database.dart';
import '../../domain/media_item.dart';
import '../../services/media_sniffer.dart';
import '../../services/media_manifest_capture.dart';
import '../../services/media_bridge_diagnostics.dart';
import '../../services/media_bridge_capture_store.dart';
import '../../services/media_bridge_remuxer.dart';
import '../../services/media_bridge_http_server.dart';
import '../../services/browser_navigation_policy.dart';
import '../devices/devices_screen.dart';
import '../../services/drivers/google_cast_sender_adapter.dart';
import '../../services/drivers/dlna_adapter.dart';
import '../../services/tv_connection_status.dart';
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
  final _manifestCapture = MediaManifestCapture();
  final List<MediaItem> _media = [];
  final Map<int, MediaBridgeBufferInfo> _mseBuffers = {};
  late final Future<MediaBridgeCaptureStore> _bridgeStoreFuture;
  Future<void> _bridgeWriteQueue = Future<void>.value();
  final _bridgeServer = MediaBridgeHttpServer();
  bool _remuxing = false;
  bool _desktop = false;
  bool _loading = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _popupBlocking = true;
  String? _allowedSiteHost;
  String? _userApprovedNavigationUrl;
  bool _protectedMediaDetected = false;
  String? _webError;


  @override
  void initState() {
    super.initState();
    _bridgeStoreFuture = _createBridgeStore();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0D1118))
      ..addJavaScriptChannel('WebCastChannel',
          onMessageReceived: (message) => _handleWebCastMessage(message.message))
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (url) {
          _allowedSiteHost ??= BrowserNavigationPolicy.siteBoundary(Uri.parse(url).host);
          _address.text = url;
          _webError = null;
          // Keep the media candidate when a CDN URL is opened as a top-level
          // navigation; otherwise the page-start callback would erase the
          // item captured by onNavigationRequest immediately before playback.
          if (!BrowserNavigationPolicy.isDirectMediaUrl(url)) {
            _media.clear();
            _mseBuffers.clear();
            _protectedMediaDetected = false;
          }
          _capture(url);
          // Install network hooks as soon as the new document starts. Waiting
          // until onPageFinished misses fetch/XHR requests already used by
          // players to load manifests and media segments during page startup.
          _installPageEnhancements();
          if (mounted) setState(() => _loading = true);
        },
        onPageFinished: (url) async {
          _address.text = url;
          // Re-run after document readiness in case the early injection ran
          // before the JavaScript context was available.
          await _installPageEnhancements();
          await AppDatabase.instance.addHistory(url, url);
          await _refreshNavigationState();
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame != false && mounted) {
            setState(() {
              _loading = false;
              _webError = error.errorCode == -2
                  ? 'Falha de DNS: o endereço não foi encontrado. Verifique a conexão Wi-Fi ou os dados móveis e tente novamente.'
                  : '${error.description} (código ${error.errorCode})';
            });
          }
        },
        onNavigationRequest: (request) {
          _capture(request.url);
          if (_popupBlocking && BrowserNavigationPolicy.isBlockedAdUrl(request.url)) {
            return NavigationDecision.prevent;
          }
          final requestedUrl = Uri.tryParse(request.url)?.toString();
          if (request.isMainFrame && requestedUrl != null && requestedUrl == _userApprovedNavigationUrl) {
            _userApprovedNavigationUrl = null;
            _allowedSiteHost = BrowserNavigationPolicy.siteBoundary(Uri.parse(requestedUrl).host);
            return NavigationDecision.navigate;
          }
          if (_popupBlocking && request.isMainFrame &&
              !BrowserNavigationPolicy.staysWithinSite(request.url, _allowedSiteHost) &&
              !BrowserNavigationPolicy.isDirectMediaUrl(request.url)) {
            _showMessage('Navegação bloqueada: link fora do domínio permitido. Digite outro endereço manualmente para trocar de site.');
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ))
      ..loadRequest(Uri.parse('https://www.google.com'));
  }


  Future<MediaBridgeCaptureStore> _createBridgeStore() async {
    final temporaryDirectory = await getTemporaryDirectory();
    final directory = Directory('${temporaryDirectory.path}/webcast_mse');
    final store = MediaBridgeCaptureStore(directory: directory);
    await store.initialize();
    return store;
  }

  void _handleWebCastMessage(String message) {
    final chunk = MediaBridgeChunk.tryParseMessage(message);
    if (chunk != null) {
      // Serialize writes so chunks from each append operation reach disk in
      // the same order in which the WebView bridge emitted them.
      _bridgeWriteQueue = _bridgeWriteQueue.then((_) async {
        try {
          final store = await _bridgeStoreFuture;
          await store.accept(chunk);
        } catch (_) {
          // A failed temporary write must never interrupt the web player.
        }
      });
      return;
    }
    final mseInfo = MediaBridgeBufferInfo.tryParseMessage(message);
    if (mseInfo != null) {
      if (mounted) setState(() => _mseBuffers[mseInfo.bufferId] = mseInfo);
      return;
    }
    const prefix = 'WEBCAST_USER_NAVIGATION:';
    if (message.startsWith(prefix)) {
      final current = Uri.tryParse(_address.text);
      final uri = BrowserNavigationPolicy.normalizeAddress(message.substring(prefix.length));
      if (current == null ||
          !BrowserNavigationPolicy.isGoogleDomain(current.host) ||
          uri == null ||
          BrowserNavigationPolicy.isBlockedAdUrl(uri.toString())) {
        return;
      }
      _userApprovedNavigationUrl = uri.toString();
      _allowedSiteHost = BrowserNavigationPolicy.siteBoundary(uri.host);
      _web.loadRequest(uri);
      return;
    }
    if (message.startsWith('WEBCAST_BLOB_MSE:') ||
        message.startsWith('WEBCAST_EMBEDDED_PLAYER:') ||
        message.startsWith('WEBCAST_PLAYER_ACTIVE:')) {
      // Keep a visible player-detected state even when the stream is exposed
      // only as blob/MSE or lives inside a cross-origin iframe. This is a
      // diagnostic signal, not a claim that the stream is directly castable.
      if (mounted && !_protectedMediaDetected) {
        setState(() => _protectedMediaDetected = true);
      }
      return;
    }
    const manifestPrefix = 'WEBCAST_MANIFEST:';
    if (message.startsWith(manifestPrefix)) {
      final payload = message.substring(manifestPrefix.length);
      final first = payload.indexOf('|');
      final second = first < 0 ? -1 : payload.indexOf('|', first + 1);
      if (first > 0 && second > first) {
        final kind = payload.substring(0, first);
        final url = payload.substring(first + 1, second);
        try {
          final source = Uri.decodeComponent(payload.substring(second + 1));
          _captureManifest(kind, url, source);
        } on FormatException {
          // Ignore malformed manifest messages without interrupting browsing.
        }
      }
      return;
    }
    const mediaPrefix = 'WEBCAST_MEDIA_RESOURCE:';
    if (message.startsWith(mediaPrefix)) {
      final separator = message.indexOf('|', mediaPrefix.length);
      if (separator > mediaPrefix.length) {
        _capture(message.substring(separator + 1), mimeType: message.substring(mediaPrefix.length, separator));
      }
      return;
    }
    const candidatePrefix = 'WEBCAST_MEDIA_CANDIDATE:';
    if (message.startsWith(candidatePrefix)) {
      final separator = message.indexOf('|', candidatePrefix.length);
      if (separator > candidatePrefix.length) {
        final reason = message.substring(candidatePrefix.length, separator);
        _captureCandidate(message.substring(separator + 1), reason);
      }
      return;
    }
    _capture(message);
  }

  void _captureManifest(String kind, String url, String source) {
    final candidates = _manifestCapture.parse(
      kind: kind,
      url: url,
      source: source,
      pageUrl: _address.text,
    );
    if (!mounted || candidates.isEmpty) return;
    final knownUrls = _media.map((item) => item.url).toSet();
    final additions = candidates.where((item) => !knownUrls.contains(item.url)).toList();
    if (additions.isNotEmpty) setState(() => _media.addAll(additions));
  }

  void _capture(String url, {String? mimeType}) {
    if (url.startsWith('WEBCAST_PROTECTED_MEDIA:')) {
      if (mounted && !_protectedMediaDetected) setState(() => _protectedMediaDetected = true);
      return;
    }
    final item = _sniffer.parse(url, pageUrl: _address.text, mimeType: mimeType);
    if (item != null && mounted && !_media.any((m) => m.url == item.url)) {
      setState(() => _media.add(item));
    }
  }

  void _captureCandidate(String url, String reason) {
    final item = _sniffer.parse(
      url,
      pageUrl: _address.text,
      title: 'Fluxo de mídia detectado · $reason',
      allowUnknownStream: true,
    );
    if (item != null && mounted && !_media.any((m) => m.url == item.url)) {
      setState(() => _media.add(item));
    }
  }

  Future<void> _reconstructMseAndCast() async {
    if (_remuxing) return;
    setState(() => _remuxing = true);
    try {
      await _bridgeWriteQueue;
      final store = await _bridgeStoreFuture;
      final files = await store.snapshotFiles();
      if (files.isEmpty) throw const FormatException('Nenhum fragmento MSE foi capturado. Reproduza o vídeo na página e tente novamente.');
      final remuxed = await MediaBridgeRemuxer().remux(files);
      final uri = await _bridgeServer.start(file: remuxed.file, contentType: 'video/mp4');
      final receiver = TvConnectionStatus.selectedReceiver.value ??
          (TvConnectionStatus.activeProtocol.value?.toLowerCase() == 'dlna'
              ? TvConnectionStatus.activeReceiver.value
              : null);
      if (receiver != null) {
        if (receiver == null) {
          _showMessage('Selecione primeiro uma TV DLNA na tela Dispositivos.');
          return;
        }
        final dlna = DlnaAdapter();
        try {
          await dlna.connect(receiver);
          await dlna.play(receiver, uri, title: 'WebCast Pro · mídia reconstruída', mimeType: 'video/mp4');
          _showMessage('Mídia reconstruída e confirmada em reprodução via DLNA.');
        } finally {
          dlna.close();
        }
        return;
      }
      if (!GoogleCastSenderAdapter().isConnected) {
        _showMessage('MP4 reconstruído (${(remuxed.bytes / 1024 / 1024).toStringAsFixed(1)} MiB). Conecte uma TV via Google Cast ou DLNA e tente novamente.');
        return;
      }
      await GoogleCastSenderAdapter().play(uri, title: 'WebCast Pro · mídia reconstruída', contentType: 'video/mp4');
      _showMessage('Mídia reconstruída e enviada ao Google Cast.');
    } catch (error) {
      _showMessage('Não foi possível reconstruir/transmitir esta captura: $error');
    } finally {
      if (mounted) setState(() => _remuxing = false);
    }
  }

  Future<void> _refreshNavigationState() async {
    final back = await _web.canGoBack();
    final forward = await _web.canGoForward();
    if (mounted) {
      setState(() {
        _canGoBack = back;
        _canGoForward = forward;
      });
    }
  }

  Future<void> _installPageEnhancements() async {
    final popupJs = _popupBlocking ? '''
      (function() {
        if (window.__webcastPopupBlocker) return;
        window.__webcastPopupBlocker = true;
        window.open = function() { return null; };
        document.addEventListener('click', function(event) {
          if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
          var link = event.target && event.target.closest ? event.target.closest('a[href]') : null;
          if (!link || link.hasAttribute('download')) return;
          var href = link.href || '';
          if (href.indexOf('http://') !== 0 && href.indexOf('https://') !== 0) return;
          var host = (location.hostname || '').toLowerCase();
          var googleOrigin = host === 'google.com' || host.endsWith('.google.com') ||
            host === 'google.com.br' || host.endsWith('.google.com.br') ||
            host === 'googleapis.com' || host.endsWith('.googleapis.com');
          if (!googleOrigin) return;
          try {
            var target = new URL(href);
            if (target.hostname === 'www.google.com' || target.hostname === 'google.com' || target.hostname === 'www.google.com.br' || target.hostname === 'google.com.br') {
              var destination = target.searchParams.get('q') || target.searchParams.get('url') || target.searchParams.get('adurl');
              if (destination && (destination.indexOf('http://') === 0 || destination.indexOf('https://') === 0)) href = destination;
            }
          } catch(e) {}
          event.preventDefault();
          try { WebCastChannel.postMessage('WEBCAST_USER_NAVIGATION:' + href); } catch(e) {}
        }, true);
        document.addEventListener('submit', function(event) {
          var form = event.target;
          if (form && form.target === '_blank') form.target = '_self';
        }, true);
      })();
    ''' : '''
      (function() {
        window.__webcastPopupBlocker = false;
      })();
    ''';

    const mediaJs = '''
      (function() {
        if (window.__webcastSnifferInstalled) return;
        window.__webcastSnifferInstalled = true;
        var seen = Object.create(null);
        var seenCount = 0;
        // Observe Media Source Extensions without changing the media payload.
        // This gives the native side trustworthy codec/fragment diagnostics.
        function installMseObserver() {
          try {
            if (!window.MediaSource || window.__webcastMseObserverInstalled) return;
            window.__webcastMseObserverInstalled = true;
            var originalAdd = MediaSource.prototype.addSourceBuffer;
            // Avoid collisions when the same browser screen navigates to a new page.
            var nextBufferId = Math.floor(Math.random() * 1000000000);
            MediaSource.prototype.addSourceBuffer = function(mimeType) {
              var sourceBuffer = originalAdd.apply(this, arguments);
              var id = nextBufferId++;
              var count = 0;
              var totalBytes = 0;
              var appendId = 0;
              var originalAppend = sourceBuffer.appendBuffer;
              try {
                sourceBuffer.appendBuffer = function(data) {
                  var bytes = 0;
                  try {
                    if (data instanceof ArrayBuffer) bytes = data.byteLength;
                    else if (ArrayBuffer.isView(data)) bytes = data.byteLength;
                  } catch(e) {}
                  // Let the browser validate and enqueue the append first. If it
                  // throws (for example because the buffer is updating), do not
                  // persist bytes that the site's player rejected.
                  var result = originalAppend.apply(this, arguments);
                  count++;
                  totalBytes += bytes;
                  var currentAppendId = appendId++;
                  try {
                    WebCastChannel.postMessage('WEBCAST_MSE_BUFFER:' +
                      encodeURIComponent(JSON.stringify({
                        id: id, mime: String(mimeType || ''),
                        count: count, lastBytes: bytes, totalBytes: totalBytes
                      })));
                  } catch(e) {}
                  // Copy bounded slices only after appendBuffer accepts the data.
                  // This avoids recording invalid appends as media fragments.
                  try {
                    if (bytes > 0 && bytes <= 128 * 1024 * 1024) {
                      var view = data instanceof ArrayBuffer
                        ? new Uint8Array(data)
                        : new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
                      var chunkSize = 24 * 1024;
                      var chunkCount = Math.ceil(view.byteLength / chunkSize);
                      for (var chunkIndex = 0; chunkIndex < chunkCount; chunkIndex++) {
                        var slice = view.subarray(chunkIndex * chunkSize,
                          Math.min((chunkIndex + 1) * chunkSize, view.byteLength));
                        var binary = '';
                        for (var offset = 0; offset < slice.length; offset++) {
                          binary += String.fromCharCode(slice[offset]);
                        }
                        WebCastChannel.postMessage('WEBCAST_MSE_CHUNK:' +
                          JSON.stringify({
                            bufferId: id, appendId: currentAppendId,
                            chunkIndex: chunkIndex, chunkCount: chunkCount,
                            data: btoa(binary)
                          }));
                      }
                    }
                  } catch(e) {}
                  return result;
                };
              } catch(e) {
                // Instrumentation must never prevent the site's player from working.
              }
              return sourceBuffer;
            };
          } catch(e) {}
        }
        installMseObserver();
        function report(u, mime, title) {
          try {
            if (!u || typeof u !== 'string') return;
            var absolute = new URL(u, location.href);
            if (absolute.protocol !== 'http:' && absolute.protocol !== 'https:') return;
            var type = (mime || '').split(';')[0].trim().toLowerCase();
            function hasMediaExtension(value) {
              var candidate = String(value || '').toLowerCase();
              for (var pass = 0; pass < 3; pass++) {
                if (['.mp4', '.m4v', '.mov', '.webm', '.m3u8', '.mpd'].some(function(ext) {
                  return candidate.indexOf(ext) !== -1;
                })) return true;
                try {
                  var decoded = decodeURIComponent(candidate);
                  if (decoded === candidate) break;
                  candidate = decoded;
                } catch (e) { break; }
              }
              return false;
            }
            var mediaLike = hasMediaExtension(absolute.href) ||
              type.indexOf('video/') === 0 ||
              type === 'application/vnd.apple.mpegurl' ||
              type === 'application/x-mpegurl' || type === 'application/dash+xml';
            if (!mediaLike) return;
            var key = absolute.href;
            if (seen[key]) return;
            seen[key] = true;
            WebCastChannel.postMessage('WEBCAST_MEDIA_RESOURCE:' + type + '|' + key);
          } catch(e) {}
        }
        function reportVideoCandidate(value, mime, reason) {
          try {
            if (!value || typeof value !== 'string') return;
            var absolute = new URL(value, location.href);
            if (absolute.protocol !== 'http:' && absolute.protocol !== 'https:') return;
            var type = (mime || '').split(';')[0].trim().toLowerCase();
            var known = type.indexOf('video/') === 0 ||
              type === 'application/vnd.apple.mpegurl' ||
              type === 'application/x-mpegurl' || type === 'application/dash+xml';
            if (known || hasKnownMediaExtension(absolute.href)) {
              report(absolute.href, type, document.title);
              return;
            }
            var key = absolute.href;
            if (seen['candidate:' + key]) return;
            seen['candidate:' + key] = true;
            WebCastChannel.postMessage('WEBCAST_MEDIA_CANDIDATE:' + reason + '|' + key);
          } catch(e) {}
        }
        function hasKnownMediaExtension(value) {
          var candidate = String(value || '').toLowerCase();
          for (var pass = 0; pass < 3; pass++) {
            if (['.mp4', '.m4v', '.mov', '.webm', '.m3u8', '.mpd'].some(function(ext) {
              return candidate.indexOf(ext) !== -1;
            })) return true;
            try {
              var decoded = decodeURIComponent(candidate);
              if (decoded === candidate) break;
              candidate = decoded;
            } catch(e) { break; }
          }
          return false;
        }
        function inspectVideo(video) {
          if (!video) return;
          var mime = video.getAttribute('type') || video.type || '';
          report(video.currentSrc, mime, document.title);
          report(video.src, mime, document.title);
          // HTMLMediaElement.currentSrc can be a valid extensionless HTTP URL.
          // Keep it as a candidate instead of dropping it for lacking MIME/extension.
          reportVideoCandidate(video.currentSrc || video.src, mime, 'elemento video');
          if (video.querySelectorAll) video.querySelectorAll('source').forEach(function(s) {
            report(s.src || s.getAttribute('src'), s.type, document.title);
            reportVideoCandidate(s.src || s.getAttribute('src'), s.type, 'source HTML5');
          });
        }
        function scan(root) {
          if (!root || !root.querySelectorAll) return;
          if (root.matches && root.matches('video')) inspectVideo(root);
          root.querySelectorAll('video').forEach(inspectVideo);
          root.querySelectorAll('source').forEach(function(s) {
            report(s.src || s.getAttribute('src'), s.type, document.title);
          });
        }
        // Resource Timing exposes the requested URL and initiator type even
        // when the server uses extensionless endpoints. It does not expose
        // response bodies or reliable MIME for cross-origin resources.
        function scanMediaResources() {
          try {
            performance.getEntriesByType('resource').forEach(function(entry) {
              if (entry.initiatorType !== 'video' && entry.initiatorType !== 'audio') return;
              reportVideoCandidate(entry.name, '', 'requisição ' + entry.initiatorType);
            });
          } catch(e) {}
        }
        // Capture media manifests and files requested by fetch-based players (HLS.js/DASH.js).
        function manifestKind(url, mime) {
          var type = (mime || '').split(';')[0].trim().toLowerCase();
          var absolute = '';
          try { absolute = new URL(url, location.href).href; } catch(e) {}
          var decodedUrl = absolute;
          try { for (var i = 0; i < 2; i++) decodedUrl = decodeURIComponent(decodedUrl); } catch(e) {}
          if (type === 'application/vnd.apple.mpegurl' || type === 'application/x-mpegurl' ||
              type === 'audio/mpegurl' || decodedUrl.toLowerCase().indexOf('.m3u8') !== -1) return 'HLS';
          if (type === 'application/dash+xml' || decodedUrl.toLowerCase().indexOf('.mpd') !== -1) return 'DASH';
          return '';
        }
        function reportManifest(url, mime, body) {
          try {
            var kind = manifestKind(url, mime);
            if (!kind || typeof body !== 'string' || body.length === 0 || body.length > 131072) return;
            var absolute = new URL(url, location.href);
            if (absolute.protocol !== 'http:' && absolute.protocol !== 'https:') return;
            WebCastChannel.postMessage('WEBCAST_MANIFEST:' + kind + '|' + absolute.href + '|' + encodeURIComponent(body));
          } catch(e) {}
        }
        if (window.fetch && !window.__webcastFetchWrapped) {
          window.__webcastFetchWrapped = true;
          var originalFetch = window.fetch;
          window.fetch = function() {
            var requestUrl = typeof arguments[0] === 'string' ? arguments[0] :
              (arguments[0] && arguments[0].url) || '';
            return originalFetch.apply(this, arguments).then(function(response) {
              var responseUrl = response.url || requestUrl;
              var responseMime = '';
              try {
                responseMime = response.headers.get('content-type') || '';
                report(responseUrl, responseMime);
                if (manifestKind(responseUrl, responseMime)) {
                  response.clone().text().then(function(body) {
                    reportManifest(responseUrl, responseMime, body);
                  }).catch(function() {});
                }
              } catch(e) {}
              return response;
            });
          };
        }
        if (window.XMLHttpRequest && !window.__webcastXhrWrapped) {
          window.__webcastXhrWrapped = true;
          var originalOpen = XMLHttpRequest.prototype.open;
          var originalSend = XMLHttpRequest.prototype.send;
          XMLHttpRequest.prototype.open = function(method, url) {
            this.__webcastUrl = url;
            return originalOpen.apply(this, arguments);
          };
          XMLHttpRequest.prototype.send = function() {
            this.addEventListener('load', function() {
              try {
                var responseUrl = this.responseURL || this.__webcastUrl;
                var responseMime = this.getResponseHeader('content-type') || '';
                report(responseUrl, responseMime);
                if (manifestKind(responseUrl, responseMime)) {
                  var body = typeof this.responseText === 'string' ? this.responseText : '';
                  reportManifest(responseUrl, responseMime, body);
                }
              } catch(e) {}
            });
            return originalSend.apply(this, arguments);
          };
        }
        scan(document);
        scanMediaResources();
        function scanFrames(root) {
          if (!root || !root.querySelectorAll) return;
          root.querySelectorAll('iframe').forEach(function(frame) {
            try { if (frame.contentDocument) { scan(frame.contentDocument); scanFrames(frame.contentDocument); } }
            catch(e) {}
          });
        }
        var reportedBlobPlayers = Object.create(null);
        var reportedFrames = Object.create(null);
        var reportedActivePlayers = new WeakSet();
        function detectDynamicPlayers() {
          document.querySelectorAll('video').forEach(function(video) {
            var source = video.currentSrc || video.src || '';
            if (source.indexOf('blob:') === 0 && !reportedBlobPlayers[source]) {
              reportedBlobPlayers[source] = true;
              try { WebCastChannel.postMessage('WEBCAST_BLOB_MSE:' + document.title + '|' + location.href); } catch(e) {}
            }
            // A playing HTML video is useful evidence even when its URL has
            // no recognizable suffix and the browser exposes no MIME type.
            if (!video.paused && (video.readyState >= 2 || video.currentTime > 0) &&
                !reportedActivePlayers.has(video)) {
              reportedActivePlayers.add(video);
              try { WebCastChannel.postMessage('WEBCAST_PLAYER_ACTIVE:' + document.title + '|' + location.href); } catch(e) {}
            }
          });
          document.querySelectorAll('iframe').forEach(function(frame) {
            var frameUrl = frame.src || frame.getAttribute('src') || '';
            if (!frameUrl || frameUrl.indexOf('http') !== 0) return;
            try {
              var frameOrigin = new URL(frameUrl, location.href).origin;
              var rect = frame.getBoundingClientRect();
              var playerSized = rect.width >= 240 && rect.height >= 135;
              var playerHint = /player|embed|video|stream|watch/i.test(frameUrl);
              if (frameOrigin !== location.origin && (playerSized || playerHint) &&
                  !reportedFrames[frameUrl]) {
                reportedFrames[frameUrl] = true;
                WebCastChannel.postMessage('WEBCAST_EMBEDDED_PLAYER:' + frameUrl);
              }
            } catch(e) {}
          });
        }
        scanFrames(document);
        detectDynamicPlayers();
        new MutationObserver(function(records) {
          records.forEach(function(record) {
            if (record.type === 'attributes') {
              var target = record.target;
              if (target.tagName === 'VIDEO') inspectVideo(target);
              if (target.tagName === 'SOURCE' && target.parentElement) inspectVideo(target.parentElement);
            }
            (record.addedNodes || []).forEach(function(node) {
              if (node.nodeType === 1) scan(node);
            });
          });
          scanFrames(document);
          detectDynamicPlayers();
        }).observe(document.documentElement, {
          childList:true, subtree:true, attributes:true,
          attributeFilter:['src','type']
        });
        ['play','playing','loadedmetadata','loadeddata','canplay','durationchange','emptied'].forEach(function(name) {
          document.addEventListener(name, function(event) {
            if (event.target && event.target.tagName === 'VIDEO') inspectVideo(event.target);
          }, true);
        });
        // Some SPA players replace currentSrc without inserting a new DOM node.
        window.setInterval(function() { installMseObserver(); scan(document); scanMediaResources(); detectDynamicPlayers(); }, 1500);
      })();
    ''';

    try {
      await _web.runJavaScript(popupJs);
      await _web.runJavaScript(mediaJs);
    } catch (_) {
      // Some sites block script injection; browsing should continue normally.
    }
  }

  Future<void> _go() async {
    final uri = BrowserNavigationPolicy.normalizeAddress(_address.text);
    if (uri == null) {
      _showMessage('Endereço ou pesquisa inválida.');
      return;
    }
    _address.text = uri.toString();
    _allowedSiteHost = BrowserNavigationPolicy.siteBoundary(uri.host);
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _webError = null; });
    try {
      await _web.loadRequest(uri);
    } catch (error) {
      if (mounted) setState(() { _loading = false; _webError = error.toString(); });
    }
  }

  Future<void> _home() async {
    _address.text = 'https://www.google.com';
    await _go();
  }

  Future<void> _retry() async {
    setState(() { _webError = null; _loading = true; });
    try {
      await _web.reload();
    } catch (_) {
      await _go();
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
        await _go();
      },
    )));
  }


  Future<void> _togglePopupBlocker() async {
    setState(() => _popupBlocking = !_popupBlocking);
    await _installPageEnhancements();
    _showMessage(_popupBlocking
        ? 'Bloqueador básico de pop-ups ativado.'
        : 'Bloqueador de pop-ups desativado.');
  }

  @override
  void dispose() {
    _address.dispose();
    _bridgeServer.close();
    _bridgeWriteQueue.then((_) async {
      try {
        final store = await _bridgeStoreFuture;
        await store.close();
        if (await store.directory.exists()) {
          await store.directory.delete(recursive: true);
        }
      } catch (_) {}
    });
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
          Text('Navegador e transmissor de mídia · 0.4.0'),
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
      leading: Builder(builder: (ctx) => IconButton(
        icon: const Icon(Icons.menu),
        onPressed: () => Scaffold.of(ctx).openDrawer(),
      )),
      titleSpacing: 0,
      title: TextField(
        controller: _address,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _go(),
        decoration: const InputDecoration(
          hintText: 'Pesquisar ou digitar endereço',
          border: InputBorder.none,
          isDense: true,
        ),
      ),
      actions: [
        if (_mseBuffers.isNotEmpty)
          IconButton(
            tooltip: 'Reconstruir e transmitir mídia MSE',
            onPressed: _remuxing ? null : _reconstructMseAndCast,
            icon: _remuxing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cast_connected),
          ),
        PopupMenuButton<String>(
          onSelected: (v) async {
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
            } else if (v == 'popups') {
              await _togglePopupBlocker();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'desktop', child: Text(_desktop ? 'Modo móvel' : 'Modo desktop')),
            PopupMenuItem(value: 'popups', child: Text(_popupBlocking ? 'Desativar bloqueador de pop-ups' : 'Ativar bloqueador de pop-ups')),
            const PopupMenuItem(value: 'favorite', child: Text('Adicionar aos favoritos')),
            const PopupMenuItem(value: 'clear', child: Text('Limpar cache')),
            const PopupMenuItem(value: 'copy', child: Text('Copiar endereço')),
          ],
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(44),
        child: Row(children: [
          IconButton(tooltip: 'Voltar', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 40, height: 40), padding: EdgeInsets.zero, onPressed: _canGoBack ? () async { await _web.goBack(); await _refreshNavigationState(); } : null, icon: const Icon(Icons.arrow_back)),
          IconButton(tooltip: 'Avançar', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 40, height: 40), padding: EdgeInsets.zero, onPressed: _canGoForward ? () async { await _web.goForward(); await _refreshNavigationState(); } : null, icon: const Icon(Icons.arrow_forward)),
          IconButton(tooltip: 'Página inicial', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 40, height: 40), padding: EdgeInsets.zero, onPressed: _home, icon: const Icon(Icons.home_outlined)),
          IconButton(tooltip: 'Recarregar', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 40, height: 40), padding: EdgeInsets.zero, onPressed: _retry, icon: const Icon(Icons.refresh)),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            tooltip: 'Vídeos detectados',
            icon: Icon(Icons.play_circle_fill, color: (_media.isNotEmpty || _protectedMediaDetected) ? const Color(0xFFFFC928) : Colors.white38),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MediaListScreen(items: _media, protectedMediaDetected: _protectedMediaDetected, bridgeDiagnostics: _mseBuffers.values.map((item) => item.summary).toList()))),
          ),
          ValueListenableBuilder<String?>(
            valueListenable: TvConnectionStatus.activeDevice,
            builder: (context, activeDevice, _) => StreamBuilder<dynamic>(
              stream: GoogleCastSenderAdapter().sessions,
              builder: (context, snapshot) {
                final castConnected = GoogleCastSenderAdapter().isConnected;
                final protocolConnected = activeDevice != null;
                final connected = castConnected || protocolConnected;
                final protocol = TvConnectionStatus.activeProtocol.value;
                final tooltip = protocolConnected
                    ? '$activeDevice conectado via ${protocol ?? 'TV'} — abrir dispositivos'
                    : castConnected
                        ? 'Sessão Google Cast conectada — abrir dispositivos'
                        : 'Conectar à TV';
                return IconButton(
                  tooltip: tooltip,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.cast, color: connected ? Colors.green : null),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _media.isNotEmpty
                    ? MediaListScreen(items: List<MediaItem>.unmodifiable(_media), protectedMediaDetected: _protectedMediaDetected, bridgeDiagnostics: _mseBuffers.values.map((item) => item.summary).toList())
                    : const DevicesScreen())),
                );
              },
            ),
          ),
          const Spacer(),
          Padding(padding: const EdgeInsets.only(right: 8), child: Icon(
            _popupBlocking ? Icons.shield : Icons.shield_outlined,
            color: _popupBlocking ? const Color(0xFFFFC928) : Colors.white54,
            size: 18,
          )),
        ]),
      ),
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
              ElevatedButton.icon(onPressed: _retry, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
            ]),
          )))),
      ])),
    ]),
  );

  Widget _drawerItem(IconData icon, String title, LibrarySection section) =>
    ListTile(leading: Icon(icon), title: Text(title), onTap: () => _openLibrary(section));
}
