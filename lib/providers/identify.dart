/// A local format hint, never a credential validation. Generic `sk-` keys,
/// JWTs and login bundles are intentionally not attributed to any service.
String? identifyKey(String value) {
  final key = value.trim();
  if (RegExp(r'^sk-or-v1-[A-Za-z0-9_-]+$').hasMatch(key)) return 'OpenRouter';
  if (RegExp(r'^sk-(ws|sp)-[A-Za-z0-9_-]+$').hasMatch(key)) {
    return '千问 / DashScope';
  }
  return null;
}

String describeIdentify(String? name) => name == null
    ? '仅凭格式无法判断。请手动选择签发这个 Key 的平台。'
    : '格式类似 $name；未联网验证，请确认签发平台后手动选择。';
