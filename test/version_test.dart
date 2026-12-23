import 'dart:io';

import 'package:auristen/core/app_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a versão mostrada no app é a mesma do pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(\+\d+)?\s*$',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'não achei "version:" no pubspec.yaml');
    expect(appVersion, match!.group(1));
  });

  test('esta é a versão 1.0.1', () {
    expect(appVersion, '1.0.1');
  });
}
