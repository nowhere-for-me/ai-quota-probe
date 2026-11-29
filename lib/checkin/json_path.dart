/// 极简 JSON 路径：只支持 `$.a.b.c` 这种点号路径，够签到接口用。
///
/// 刻意不做数组下标、通配符——用不上，而且会让字段变更时的报错更难懂。
Object? readJsonPath(Object? root, String path) {
  var cur = root;
  final clean = path.startsWith(r'$.') ? path.substring(2) : path;
  if (clean.isEmpty || clean == r'$') return cur;
  for (final seg in clean.split('.')) {
    if (seg.isEmpty) return null;
    if (cur is Map) {
      cur = cur[seg];
    } else {
      return null;
    }
    if (cur == null) return null;
  }
  return cur;
}