import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_shops_marketplace/core/spoken_list.dart';
import 'package:local_shops_marketplace/widgets/text_capture.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('plugin.csdcorp.com/speech_to_text');

void main() {
  test('a pause starts a new line, also when words are corrected', () {
    final list = SpokenList()
      ..hear('do kilo')
      ..hear('do kilo chini')
      ..pause()
      ..pause()
      ..hear('do kilo chini ek')
      ..hear('do kilo chini ek packet namak');
    expect(list.lines, ['do kilo chini', 'ek packet namak']);
    list
      ..pause()
      ..endSession()
      ..hear('doodh');
    expect(list.lines, ['do kilo chini', 'ek packet namak', 'doodh']);
    // The engine shortens what it heard before the pause.
    list
      ..hear('aadha litre doodh')
      ..pause()
      ..hear('aadha doodh');
    expect(list.lines.last, 'aadha doodh');
    expect((SpokenList()..pause()).lines, isEmpty);
  });

  testWidgets('keeps listening through silence until the customer stops', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_language': 'hi'});
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'listen' => true,
        'locales' => ['en_US:English', 'hi_IN:Hindi'],
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
    Future<void> engine(String method, Object arguments) =>
        messenger.handlePlatformMessage(
          _channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );
    Future<void> hear(String words, {bool isFinal = false}) => engine(
      'textRecognition',
      jsonEncode({
        'alternates': [
          {'recognizedWords': words, 'confidence': 0.9},
        ],
        'resultType': isFinal ? 2 : 0,
      }),
    );
    int listens() => calls.where((call) => call.method == 'listen').length;

    final text = TextEditingController();
    addTearDown(text.dispose);
    var readCount = 0;
    Widget page(Key key) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TextCapture(
              key: key,
              controller: text,
              label: 'List',
              hint: '',
              onDone: () => readCount++,
            ),
          ),
        ),
      ),
    );

    // The second visit must work too: the speech engine is shared.
    for (final visit in [1, 2]) {
      text.clear();
      calls.clear();
      await tester.pumpWidget(page(ValueKey(visit)));
      await tester.pumpAndSettle();
      // All three ways are in one bar, not in tabs.
      for (final way in ['फ़ोटो', 'बोलें', 'लिखें']) {
        expect(find.text(way).hitTestable(), findsOneWidget);
      }
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pump(const Duration(milliseconds: 50));
      expect(listens(), 1, reason: 'visit $visit');
      expect('${calls.last.arguments}', contains('hi_IN'));

      await engine('notifyStatus', 'listening');
      await hear('do kilo chini');
      await tester.pump(const Duration(seconds: 1));
      await hear('do kilo chini namak');
      expect(text.text, 'do kilo chini\nnamak');

      // Silence ends the engine's session, not the customer's list.
      await engine(
        'notifyError',
        jsonEncode({'errorMsg': 'error_no_match', 'permanent': true}),
      );
      await engine('notifyStatus', 'notListening');
      await tester.pump(const Duration(milliseconds: 900));
      expect(listens(), 1, reason: 'the last words are still on the way');
      await hear('do kilo chini namak', isFinal: true);
      await engine('notifyStatus', 'done');
      await tester.pump(const Duration(milliseconds: 400));
      expect(listens(), 2);
      expect(find.byType(SnackBar), findsNothing);
      await engine('notifyStatus', 'listening');
      await hear('doodh');
      expect(text.text, 'do kilo chini\nnamak\ndoodh');

      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump(const Duration(seconds: 3));
      expect(readCount, visit);
      expect(listens(), 2);
    }
    expect(tester.takeException(), isNull);
  });
}
