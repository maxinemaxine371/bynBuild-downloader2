import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const MediaSaverApp());

class MediaSaverApp extends StatelessWidget {
  const MediaSaverApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Media Saver',
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6750A4)),
          scaffoldBackgroundColor: const Color(0xFFF7F5FA),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
        home: const HomePage(),
      );
}

class MediaItem {
  const MediaItem(this.url, this.type, {this.filename});
  final String url;
  final String type;
  final String? filename;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _channel = MethodChannel('media_saver/downloads');
  static const _apiKey = 'media_saver_api_url';
  static const _tokenKey = 'media_saver_api_token';
  // Preconfigured resolver for fresh installs. These values are bundled in the APK.
  // Treat the API key as public because APK contents can be inspected.
  static const _defaultResolverUrl = 'https://cobalt-tools-production-76e876f9.up.railway.app';
  static const _defaultResolverApiKey = '9000';
  final _urlController = TextEditingController();
  final _apiController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _busy = false;
  double? _progress;
  String _mode = 'video';
  String _status = 'Paste a supported social-media link or a direct media URL.';
  String? _savedName;
  String? _savedUri;
  String? _platform;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      final savedUrl = prefs.getString(_apiKey);
      final savedToken = prefs.getString(_tokenKey);
      _apiController.text = (savedUrl == null || savedUrl.trim().isEmpty)
          ? _defaultResolverUrl
          : savedUrl;
      _tokenController.text = (savedToken == null || savedToken.trim().isEmpty)
          ? _defaultResolverApiKey
          : savedToken;
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _apiController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  String? _platformFor(Uri uri) {
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    if (host == 'tiktok.com' || host.endsWith('.tiktok.com')) return 'TikTok';
    if (host == 'facebook.com' || host == 'fb.watch' || host.endsWith('.facebook.com')) return 'Facebook';
    if (host == 'instagram.com' || host.endsWith('.instagram.com')) return 'Instagram';
    if (host == 'youtube.com' || host == 'youtu.be' || host.endsWith('.youtube.com')) return 'YouTube';
    if (host == 'x.com' || host == 'twitter.com' || host.endsWith('.x.com')) return 'X (Twitter)';
    return null;
  }

  bool _looksLikeDirectMedia(Uri uri) {
    final path = uri.path.toLowerCase();
    return RegExp(r'\.(mp4|m4v|mov|mkv|webm|mp3|m4a|aac|wav|ogg|opus|gif)$').hasMatch(path);
  }

  String _safeFilename(String value) {
    final clean = value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_').replaceAll(RegExp(r'_+'), '_');
    return clean.isEmpty ? 'downloaded_media.mp4' : clean;
  }

  String _filenameFromUrl(String url, String? suggested) {
    if (suggested != null && suggested.trim().isNotEmpty) return _safeFilename(suggested.trim());
    final uri = Uri.tryParse(url);
    final segments = uri?.pathSegments ?? const <String>[];
    final last = segments.isEmpty ? '' : segments.last;
    return _safeFilename(last.contains('.') ? last : 'media_${DateTime.now().millisecondsSinceEpoch}.mp4');
  }

  Future<void> _download() async {
    FocusScope.of(context).unfocus();
    final raw = _urlController.text.trim();
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme || !['https', 'http'].contains(uri.scheme) || uri.host.isEmpty) {
      setState(() => _status = 'Enter a valid http or https link.');
      return;
    }

    final platform = _platformFor(uri);
    final isDirect = _looksLikeDirectMedia(uri);
    if (platform == null && !isDirect) {
      setState(() => _status = 'This link is not from TikTok, Facebook, Instagram, YouTube or X, and it does not look like a direct media file.');
      return;
    }

    setState(() {
      _busy = true;
      _progress = null;
      _savedName = null;
      _savedUri = null;
      _platform = platform;
      _status = platform == null ? 'Connecting to media file…' : 'Resolving $platform link…';
    });

    try {
      String mediaUrl = raw;
      String? filename;
      if (platform != null) {
        final apiText = _apiController.text.trim().replaceAll(RegExp(r'/+$'), '');
        if (apiText.isEmpty) {
          throw const FormatException('No resolver server is configured. Open Settings → Resolver server URL. You must deploy a Cobalt-compatible server or get its URL from the server owner; the app cannot create a server automatically.');
        }
        final apiUri = Uri.tryParse(apiText);
        if (apiUri == null || !apiUri.hasScheme || apiUri.host.isEmpty || !['https', 'http'].contains(apiUri.scheme)) {
          throw const FormatException('The resolver server address is invalid. Include https:// or http://.');
        }
        final resolverResponse = await http.post(
          apiUri.replace(path: '${apiUri.path}/'.replaceAll('//', '/')),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            if (_tokenController.text.trim().isNotEmpty)
              'Authorization': 'Api-Key ${_tokenController.text.trim()}',
          },
          body: jsonEncode({
            'url': raw,
            'downloadMode': _mode == 'audio' ? 'audio' : 'auto',
            if (_mode == 'audio') 'audioFormat': 'mp3',
            if (_mode == 'audio') 'audioBitrate': '128',
            'videoQuality': '720',
            'youtubeVideoCodec': 'h264',
            'filenameStyle': 'basic',
          }),
        ).timeout(const Duration(seconds: 45));
        if (resolverResponse.statusCode < 200 || resolverResponse.statusCode >= 300) {
          throw HttpException('Resolver returned HTTP ${resolverResponse.statusCode}. Check the server address and try again.');
        }
        final payload = jsonDecode(resolverResponse.body) as Map<String, dynamic>;
        final status = payload['status']?.toString();
        if (status == 'error') {
          final error = payload['error'];
          final code = error is Map ? error['code']?.toString() : null;
          throw FormatException(_friendlyResolverError(code));
        }
        if (status == 'picker') {
          final choices = (payload['picker'] as List? ?? []).whereType<Map>().map((e) => MediaItem(
                e['url']?.toString() ?? '', e['type']?.toString() ?? 'media',
              )).where((e) => e.url.isNotEmpty).toList();
          if (choices.isEmpty) throw const FormatException('The post did not contain downloadable media.');
          final selected = await _chooseMedia(choices);
          if (selected == null) throw const FormatException('Download cancelled.');
          mediaUrl = selected.url;
        } else if (status == 'tunnel' || status == 'redirect') {
          mediaUrl = payload['url']?.toString() ?? '';
          filename = payload['filename']?.toString();
          if (mediaUrl.isEmpty) throw const FormatException('The resolver did not return a media URL.');
        } else {
          throw const FormatException('The resolver returned an unsupported response. Check that your server uses the current API.');
        }
        if (mounted) setState(() => _status = 'Media found. Downloading…');
      }
      await _downloadFile(mediaUrl, filename);
    } on TimeoutException {
      if (mounted) setState(() => _status = 'The connection timed out. Check your internet or resolver server.');
    } on SocketException {
      if (mounted) setState(() => _status = 'No internet connection or resolver server unavailable.');
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Could not save the file.');
    } catch (e) {
      if (mounted) setState(() => _status = e.toString().replaceFirst('FormatException: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyResolverError(String? code) {
    if (code == null) return 'The resolver could not process this link. It may be private, unavailable or unsupported.';
    if (code.contains('private') || code.contains('login')) return 'This post is private or requires a login. Only publicly accessible posts can be processed.';
    if (code.contains('rate') || code.contains('limit')) return 'The resolver is temporarily rate-limited. Wait a little and try again.';
    if (code.contains('unsupported')) return 'This link or media type is not supported by the resolver.';
    return 'Could not extract this media ($code). The post may be private, deleted or temporarily unavailable.';
  }

  Future<MediaItem?> _chooseMedia(List<MediaItem> items) => showDialog<MediaItem>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Choose media'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: items.length,
              itemBuilder: (context, index) => ListTile(
                leading: Icon(items[index].type == 'photo' ? Icons.image : Icons.play_circle_outline),
                title: Text('${items[index].type.toUpperCase()} ${index + 1}'),
                onTap: () => Navigator.pop(context, items[index]),
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
        ),
      );

  Future<void> _downloadFile(String url, String? suggestedName) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) throw const FormatException('The resolver returned an invalid media URL.');
    final client = http.Client();
    try {
      final request = http.Request('GET', uri)..headers['User-Agent'] = 'MediaSaver/1.0';
      final response = await client.send(request).timeout(const Duration(seconds: 45));
      if (response.statusCode < 200 || response.statusCode >= 300) throw HttpException('Media server returned HTTP ${response.statusCode}.');
      final contentType = response.headers['content-type']?.toLowerCase() ?? '';
      if (contentType.contains('text/html') || contentType.contains('application/json')) {
        throw const FormatException('The returned link is still a web page, not a media file. Try another post or resolver server.');
      }
      final bytes = BytesBuilder(copy: false);
      var received = 0;
      final total = response.contentLength;
      await for (final chunk in response.stream) {
        bytes.add(chunk);
        received += chunk.length;
        if (mounted && total != null && total > 0) setState(() => _progress = received / total);
        if (received > 500 * 1024 * 1024) throw const FormatException('File is larger than the 500 MB limit.');
      }
      final data = bytes.takeBytes();
      if (data.isEmpty) throw const FormatException('The downloaded file is empty.');
      final name = _filenameFromUrl(url, suggestedName);
      final mime = contentType.split(';').first.trim();
      final saved = await _channel.invokeMethod<String>('saveToDownloads', {
        'name': name,
        'mime': mime.isEmpty || mime == 'application/octet-stream' ? _mimeFromName(name) : mime,
        'bytes': data,
      });
      if (!mounted) return;
      setState(() {
        _savedName = name;
        _savedUri = saved;
        _progress = 1;
        _status = 'Saved successfully to Downloads / MediaSaver.';
      });
    } finally {
      client.close();
    }
  }

  String _mimeFromName(String name) => switch (name.split('.').last.toLowerCase()) {
        'mp3' => 'audio/mpeg', 'm4a' => 'audio/mp4', 'aac' => 'audio/aac', 'wav' => 'audio/wav',
        'ogg' => 'audio/ogg', 'webm' => 'video/webm', 'mov' => 'video/quicktime', 'mkv' => 'video/x-matroska',
        _ => 'video/mp4',
      };

  Future<void> _saveResolver() async {
    final value = _apiController.text.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(value);
    if (value.isNotEmpty && (uri == null || !uri.hasScheme || uri.host.isEmpty || !['https', 'http'].contains(uri.scheme))) {
      setState(() => _status = 'Enter a valid resolver address beginning with https:// or http://.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKey, value);
    await prefs.setString(_tokenKey, _tokenController.text.trim());
    if (mounted) {
      Navigator.pop(context);
      setState(() => _status = value.isEmpty ? 'Resolver address cleared.' : 'Resolver server address saved.');
    }
  }

  void _openSettings() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.of(context).viewInsets.bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Resolver settings', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('The app is preconfigured to use its supplied Cobalt-compatible resolver. You normally do not need to change these values. If the server owner changes the address or key, update them here.'),
            const SizedBox(height: 14),
            TextField(controller: _apiController, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Resolver server URL', hintText: 'https://your-server.example')),
            const SizedBox(height: 10),
            TextField(controller: _tokenController, obscureText: true, decoration: const InputDecoration(labelText: 'API key (optional)', hintText: 'Only if your server owner gave you one')),
            const SizedBox(height: 8),
            const Text('Use the server base URL only. The bundled API key is included in the APK and is not secret; anyone who extracts the app may be able to read it.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            const SelectableText('Hosting guide: https://github.com/imputnet/cobalt/blob/main/docs/run-an-instance.md', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: _saveResolver, child: const Text('Save server'))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Media Saver', style: TextStyle(fontWeight: FontWeight.w800)), actions: [IconButton(onPressed: _openSettings, icon: const Icon(Icons.settings_outlined), tooltip: 'Resolver settings')]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 28), children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(gradient: LinearGradient(colors: [scheme.primary, const Color(0xFF9278CF)]), borderRadius: BorderRadius.circular(26)),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.downloading_rounded, color: Colors.white, size: 38), SizedBox(height: 18),
              Text('Save your media', style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.bold)), SizedBox(height: 7),
              Text('Save supported videos and audio from social links or direct media URLs.', style: TextStyle(color: Colors.white, height: 1.4)),
            ]),
          ),
          const SizedBox(height: 24),
          const Text('Supported platforms', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: ['TikTok', 'Facebook', 'Instagram', 'YouTube', 'X (Twitter)'].map((p) => Chip(label: Text(p))).toList()),
          const SizedBox(height: 20),
          const Text('Media link', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)), const SizedBox(height: 10),
          TextField(controller: _urlController, keyboardType: TextInputType.url, textInputAction: TextInputAction.done, onSubmitted: (_) => _busy ? null : _download(), decoration: InputDecoration(hintText: 'Paste social-media or direct file link', prefixIcon: const Icon(Icons.link_rounded), suffixIcon: IconButton(onPressed: _busy ? null : _urlController.clear, icon: const Icon(Icons.close_rounded)))),
          const SizedBox(height: 14),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'video', label: Text('Video'), icon: Icon(Icons.videocam_outlined)), ButtonSegment(value: 'audio', label: Text('Audio'), icon: Icon(Icons.music_note))], selected: {_mode}, onSelectionChanged: _busy ? null : (v) => setState(() => _mode = v.first)),
          const SizedBox(height: 14),
          SizedBox(height: 54, child: FilledButton.icon(onPressed: _busy ? null : _download, icon: _busy ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.download_rounded), label: Text(_busy ? 'Working…' : 'Download media'))),
          if (_busy && _progress != null) ...[const SizedBox(height: 18), LinearProgressIndicator(value: _progress), const SizedBox(height: 6), Text('${(_progress! * 100).toStringAsFixed(0)}%', textAlign: TextAlign.end)],
          const SizedBox(height: 20),
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(_savedName != null ? Icons.check_circle_rounded : Icons.info_outline_rounded, color: _savedName != null ? Colors.green : scheme.primary), const SizedBox(width: 12), Expanded(child: Text(_status, style: const TextStyle(height: 1.4)))])),
          if (_savedName != null) ...[const SizedBox(height: 12), Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Downloaded file', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 6), Text(_savedName!), if (_savedUri != null) Text(_savedUri!, style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis)]))],
          const SizedBox(height: 24), const Text('Important', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)), const SizedBox(height: 8),
          Text('The app is configured to use its supplied resolver server. Public posts only; private, deleted, age-restricted or otherwise protected content may not be available. Only save media you own or have permission to download, and follow the platform terms.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.45)),
        ]),
      ),
    );
  }
}
