import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kirana_saathi/theme.dart';
import 'package:kirana_saathi/voice.dart';

void main() {
  test('Audio transport is 16 kHz mono 16-bit WAV with correct sizes', () {
    final pcm = Uint8List.fromList([1, 0, 2, 0]);
    final wav = ShopVoice.wav(pcm);
    final data = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(data.getUint32(24, Endian.little), 16000);
    expect(data.getUint16(22, Endian.little), 1);
    expect(data.getUint16(34, Endian.little), 16);
    expect(data.getUint32(40, Endian.little), pcm.length);
    expect(wav.sublist(44), pcm);
  });
  testWidgets('Shared cards fit a narrow phone without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: const Scaffold(
          body: Panel(
            child: Column(
              children: [
                Brand(),
                SizedBox(height: 20),
                SectionHeading('Your shop'),
                Waveform(active: true),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('kirana saathi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
