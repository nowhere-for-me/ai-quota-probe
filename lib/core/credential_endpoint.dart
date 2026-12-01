/// Only credential-free HTTPS base URLs may become account destinations.
/// Reject ambiguous browser URL syntax before Uri normalizes it.
Uri? credentialEndpoint(String raw) {
  final value = raw.trim();
  if (value.contains('\\') || RegExp(r'[\x00-\x20\x7f]').hasMatch(value)) {
    return null;
  }
  try {
    final uri = Uri.parse(value);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.authority.contains('@') ||
        uri.host.contains('%') || uri.hasQuery || uri.hasFragment ||
        uri.port <= 0 || uri.port > 65535) return null;
    return uri;
  } on FormatException {
    return null;
  }
}
