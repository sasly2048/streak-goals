import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/services/home_widget_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every widget is refreshed through a class that exists', () async {
    final asked = <String?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          asked.add((call.arguments as Map)['qualifiedAndroidName'] as String?);
          return true;
        });

    final classes = Directory('android/app/src/main/kotlin/com/streak/app')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((f) => f.endsWith('WidgetProvider.kt'))
        .map((f) => f.replaceAll('.kt', ''))
        .toList();
    expect(classes, hasLength(7));
    for (final name in classes) {
      await HomeWidgetService.updateProvider(name);
    }
    expect(asked, [for (final name in classes) 'com.streak.app.$name']);
  });
}
