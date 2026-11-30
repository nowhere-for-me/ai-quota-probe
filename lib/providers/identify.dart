import 'package:dio/dio.dart';

/// 凭据自动识别：拿一个 Key，试各家的「最便宜」接口，谁能 200 就认谁。
///
/// 只用 200 作为判据：401 对所有人都是 401，区分不了。
/// 识别不出来就老实返回 null，不瞎猜。
class ProviderProbe {
  const ProviderProbe({
    required this.id,
    required this.name,
    required this.url,
    this.supported = true,
    this.note,
  });

  final String id;
  final String name;
  final String url;

  /// 识别得出但还不能查询额度（例如千问）。
  final bool supported;
  final String? note;
}

const probes = <ProviderProbe>[
  ProviderProbe(
    id: 'deepseek',
    name: 'DeepSeek',
    url: 'https://api.deepseek.com/user/balance',
  ),
  ProviderProbe(
    id: 'kimi',
    name: 'Kimi',
    url: 'https://api.moonshot.cn/v1/users/me/balance',
  ),
  ProviderProbe(
    id: 'siliconflow',
    name: '硅基流动',
    url: 'https://api.siliconflow.cn/v1/user/info',
  ),
  ProviderProbe(
    id: 'openrouter',
    name: 'OpenRouter',
    url: 'https://openrouter.ai/api/v1/credits',
  ),
  ProviderProbe(
    id: 'qwen',
    name: '千问 / DashScope',
    url: 'https://dashscope.aliyuncs.com/compatible-mode/v1/models',
    supported: false,
    note: '千问的余额要给阿里云登录态，暂未接入',
  ),
];

class IdentifyResult {
  const IdentifyResult({required this.probe, this.detail});

  final ProviderProbe probe;
  final String? detail;
}

/// 并发探测；只返回 200 的那个。
Future<IdentifyResult?> identifyKey(
  Dio dio,
  String key, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final k = key.trim();
  if (k.isEmpty) return null;

  final futures = probes.map((p) async {
    try {
      final res = await dio.get<dynamic>(
        p.url,
        options: Options(
          headers: {
            'Authorization': 'Bearer $k',
            'Accept': 'application/json',
          },
          responseType: ResponseType.json,
          validateStatus: (_) => true,
          receiveTimeout: timeout,
          sendTimeout: timeout,
        ),
      );
      return (probe: p, status: res.statusCode ?? 0);
    } catch (_) {
      return (probe: p, status: 0);
    }
  });

  final results = await Future.wait(futures);
  for (final r in results) {
    if (r.status == 200) {
      return IdentifyResult(probe: r.probe, detail: 'HTTP 200');
    }
  }
  return null;
}

/// 把识别结果拼成一句给人看的话。
String describeIdentify(IdentifyResult? r) {
  if (r == null) {
    return '没识别出来。可能是 Key 无效，或者是还没支持的平台。';
  }
  if (!r.probe.supported) {
    return '识别为 ${r.probe.name}，但${r.probe.note ?? '暂时不支持查询额度'}。';
  }
  return '识别为 ${r.probe.name}';
}
