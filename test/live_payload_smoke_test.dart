// Parses the estate payload the cluster really served (saved by the platform session) — a guard
// against the client falling back to the fixture because one new field has a shape the parser
// does not expect.
import 'dart:convert';
import 'dart:io';

import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the live /api/estate payload parses into an Estate', () {
    final String path = Platform.environment['LIVE_ESTATE_JSON'] ?? '';
    if (path.isEmpty) return;
    final Map<String, dynamic> body = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    expect(body['object'], 'QuantlayEstateV1');
    final Estate estate = Estate.fromJson(body);
    expect(estate.nodes, isNotEmpty);
    expect(estate.isFixture, isFalse);
  });
}
