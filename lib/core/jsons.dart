/// 与 JS / Rust 侧保持一致的宽松取值语义。
///
/// 番茄接口里同一个字段有时是字符串、有时是数字，缺字段时是 null，
/// 直接 `as String` 会到处踩坑，这里统一按 JS 的 String(v) / Number(v) 处理。
library;

/// JS 的 `String(v)`：字符串原样，数字按整数/小数写出，null 记空串
String strOf(Object? v) {
  if (v == null) return '';
  if (v is String) return v;
  if (v is num) {
    if (v is double && v == v.truncateToDouble() && v.abs() < 1e15) {
      return v.toInt().toString();
    }
    return v.toString();
  }
  if (v is bool) return v.toString();
  if (v is List || v is Map) return v.toString();
  return v.toString();
}

/// JS 的 `Number(v) || 0`
double numOf(Object? v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim()) ?? 0;
  if (v is bool) return v ? 1 : 0;
  return 0;
}

/// JS 的真值判断
bool truthy(Object? v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v.isNotEmpty;
  if (v is List) return v.isNotEmpty;
  if (v is Map) return v.isNotEmpty;
  return true;
}

/// JS 的 `a || b || c`：取第一个真值，都不是则返回最后一个
Object? or(List<Object?> values) {
  for (final v in values) {
    if (truthy(v)) return v;
  }
  return values.isEmpty ? null : values.last;
}

/// 安全地从 Map 取值，路径用点号分隔
Object? pick(Object? source, String path) {
  Object? cur = source;
  for (final key in path.split('.')) {
    if (cur is Map) {
      cur = cur[key];
    } else {
      return null;
    }
  }
  return cur;
}

/// 取 Map 列表（非列表时给空表）
List<Map<String, dynamic>> mapList(Object? v) {
  if (v is List) {
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}

/// 数字字段统一转成整数写法，避免前端看到 12.0
Object numJson(double f) {
  if (f.isNaN || f.isInfinite) return 0;
  if (f == f.truncateToDouble() && f.abs() < 9e15) return f.toInt();
  return f;
}
