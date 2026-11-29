import 'dart:convert';

import 'package:http/http.dart' as http;

/// 逐条读取 `text/event-stream`，产出每个事件的 `data:` 内容。
///
/// 三个协议都用 SSE，差别只在 data JSON 的结构，因此共用这一层。
Stream<String> sseData(http.StreamedResponse response) async* {
  final List<int> buffer = <int>[];
  await for (final List<int> chunk in response.stream) {
    buffer.addAll(chunk);
    int start = 0;
    for (int index = 0; index < buffer.length; index++) {
      if (buffer[index] != 0x0A) continue;
      final String line = utf8
          .decode(buffer.sublist(start, index), allowMalformed: true)
          .trimRight();
      start = index + 1;
      if (line.startsWith('data:')) {
        yield line.substring(5).trim();
      }
    }
    if (start > 0) buffer.removeRange(0, start);
  }
  if (buffer.isNotEmpty) {
    final String line = utf8.decode(buffer, allowMalformed: true).trim();
    if (line.startsWith('data:')) yield line.substring(5).trim();
  }
}

/// JSON 片段解析失败时返回 null，避免单条坏数据中断整段回复。
Map<String, dynamic>? tryDecodeJson(String raw) {
  try {
    final Object? decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
  } catch (_) {
    // 忽略坏片段。
  }
  return null;
}