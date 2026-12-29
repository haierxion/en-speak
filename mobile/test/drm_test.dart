import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:en_speak/edge_tts_drm_v2.dart';

void main() {
  test('edge-tts Sec-MS-GEC v2 token matches Python edge_tts vectors', () {
    final vecs = jsonDecode(File('test/gec_vectors.json').readAsStringSync()) as List;
    for (final v in vecs) {
      final got = generateSecMsGecV2((v['ts'] as num).toInt());
      expect(got, v['token'], reason: 'ts=${v['ts']}');
    }
  });
}
