import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    for (final capture in data?['captures'] ?? []) {
      final file = File('docs/previews/${capture['name']}.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(base64Decode(capture['png'] as String));
    }
  },
);
