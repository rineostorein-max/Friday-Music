/// Downsize only known thumbnail URLs. Keep custom/opaque URLs intact.
String? listArtworkUrl(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https') return value;
  final host = uri.host.toLowerCase();
  if ((host.endsWith('.googleusercontent.com') ||
          host.endsWith('.ggpht.com')) &&
      !uri.hasQuery &&
      !uri.hasFragment) {
    final suffix = RegExp(r'=(?:w\d+-h\d+|s\d+)(?:-[a-z0-9]+)*$');
    if (suffix.hasMatch(value)) return value.replaceFirst(suffix, '=w192-h192');
  }
  if (host == 'i.ytimg.com' || host == 'img.youtube.com') {
    final highRes = RegExp(
      r'/(?:maxresdefault|hqdefault|sddefault|mqdefault)\.jpg$',
    );
    if (highRes.hasMatch(uri.path)) {
      return uri
          .replace(path: uri.path.replaceFirst(highRes, '/default.jpg'))
          .toString();
    }
  }
  return value;
}
