// site/ klasörünü yerelde Cloudflare Pages gibi sunar (yalnız 127.0.0.1):
// "/gizlilik" → gizlilik.html, bilinmeyen adres → 404.html.
//
//   dart run tool/serve_site.dart [port] [klasör]   (varsayılan: site)
import 'dart:io';

Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? int.parse(args.first) : 5592;
  final root = Directory(args.length > 1 ? args[1] : 'site').absolute.path;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('Site: http://127.0.0.1:$port/');
  await for (final req in server) {
    var path = Uri.decodeComponent(req.uri.path);
    if (path.endsWith('/')) path = '${path}index.html';
    var file = File('$root$path');
    if (!file.existsSync() && !path.contains('.')) file = File('$root$path.html');
    final inside = file.absolute.path.startsWith(root);
    var status = HttpStatus.ok;
    if (!inside || !file.existsSync()) {
      file = File('$root/404.html');
      status = HttpStatus.notFound;
      if (!file.existsSync()) {
        req.response.statusCode = status;
        await req.response.close();
        continue;
      }
    }
    final p = file.path;
    req.response
      ..statusCode = status
      ..headers.contentType = p.endsWith('.html')
          ? ContentType.html
          : p.endsWith('.css')
          ? ContentType('text', 'css', charset: 'utf-8')
          : p.endsWith('.png')
          ? ContentType('image', 'png')
          : p.endsWith('.webp')
          ? ContentType('image', 'webp')
          : p.endsWith('.jpg')
          ? ContentType('image', 'jpeg')
          : p.endsWith('.js')
          ? ContentType('text', 'javascript', charset: 'utf-8')
          : p.endsWith('.wasm')
          ? ContentType('application', 'wasm')
          : p.endsWith('.json')
          ? ContentType.json
          : ContentType.binary;
    await req.response.addStream(file.openRead());
    await req.response.close();
  }
}
