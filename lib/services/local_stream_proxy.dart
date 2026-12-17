import 'dart:async';
import 'dart:io';

/// Lightweight loopback HTTP proxy on 127.0.0.1 so Android ExoPlayer
/// never triggers YouTube 403 errors from Range: bytes=0- or User-Agent overrides.
class LocalStreamProxy {
  HttpServer? _server;
  int _port = 0;
  final Map<String, _ProxyTarget> _targets = {};
  final HttpClient _client = HttpClient();

  Future<void> ensureStarted() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _port = _server!.port;
    _server!.listen(_handleRequest);
  }

  Future<String> registerUrl(
    String remoteUrl, {
    Map<String, String> headers = const {},
  }) async {
    await ensureStarted();
    final key = DateTime.now().microsecondsSinceEpoch.toString();
    _targets[key] = _ProxyTarget(url: remoteUrl, headers: headers);
    // Keep only recent targets
    if (_targets.length > 8) {
      _targets.remove(_targets.keys.first);
    }
    return 'http://127.0.0.1:$_port/stream/$key.m4a';
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final segs = req.uri.pathSegments;
    if (segs.length < 2 || segs.first != 'stream') {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }

    final key = segs[1].replaceAll('.m4a', '');
    final target = _targets[key];
    if (target == null) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }

    try {
      final upstreamReq = await _client.getUrl(Uri.parse(target.url));
      target.headers.forEach((k, v) {
        if (k.toLowerCase() == 'user-agent') {
          _client.userAgent = v;
        }
        upstreamReq.headers.set(k, v);
      });

      // Only forward bounded ranges; avoid open-ended bytes=0- that triggers 403
      final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
      if (rangeHeader != null &&
          RegExp(r'^bytes=\d+-\d+$').hasMatch(rangeHeader)) {
        upstreamReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      final upstreamRes = await upstreamReq.close();
      req.response.statusCode = upstreamRes.statusCode;
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        upstreamRes.headers.contentType?.toString() ?? 'audio/mp4',
      );
      if (upstreamRes.contentLength > 0) {
        req.response.contentLength = upstreamRes.contentLength;
      }
      await upstreamRes.pipe(req.response);
    } catch (_) {
      try {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
      } catch (_) {}
    }
  }
}

class _ProxyTarget {
  final String url;
  final Map<String, String> headers;
  const _ProxyTarget({required this.url, required this.headers});
}
