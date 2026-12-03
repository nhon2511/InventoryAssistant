/// Debug may target local services. Profile and release require HTTPS and a
/// non-local DNS host so the same build can connect from Web and Android.
Uri? parseClientEndpoint(String value, {required bool requireHttps}) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.authority.contains('@') ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }
  if (!requireHttps) return uri;

  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (uri.scheme != 'https' ||
      !host.contains('.') ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      host.endsWith('.test') ||
      host.endsWith('.invalid') ||
      RegExp(r'^[\d.]+$').hasMatch(host) ||
      host.contains(':')) {
    return null;
  }
  return uri;
}
