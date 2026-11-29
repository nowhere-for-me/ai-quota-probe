import 'platform.dart';
import 'trae.dart';
import 'workbuddy.dart';

/// 已实现的签到平台。
class CheckinPlatforms {
  CheckinPlatforms([List<CheckinPlatform>? initial])
      : _byId = {
          for (final p in initial ?? [WorkBuddyCheckin(), TraeCheckin()]) p.provider: p,
        };

  final Map<String, CheckinPlatform> _byId;

  CheckinPlatform? byId(String id) => _byId[id];
  List<CheckinPlatform> get all => List.unmodifiable(_byId.values);
  int get length => _byId.length;
}
