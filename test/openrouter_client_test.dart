import 'dart:convert';
import 'dart:typed_data';

import 'package:briefline/config.dart';
import 'package:briefline/services/openrouter_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('transcribeWav sends free model and base64 wav, parses text', () async {
    final wav = Uint8List.fromList([1, 2, 3, 4]);
    final mock = MockClient((req) async {
      expect(req.url.toString(), 'https://openrouter.ai/api/v1/audio/transcriptions');
      expect(req.headers['Authorization'], 'Bearer test-key');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['model'], Config.sttModel);
      expect((body['model'] as String).endsWith(':free'), isTrue);
      final inputAudio = body['input_audio'] as Map<String, dynamic>;
      expect(inputAudio['format'], 'wav');
      expect(base64Decode(inputAudio['data'] as String), wav);
      return http.Response(jsonEncode({'text': '  Hello world  '}), 200);
    });

    final client = OpenRouterClient(httpClient: mock, apiKey: 'test-key');
    final text = await client.transcribeWav(wavBytes: wav);
    expect(text, 'Hello world');
  });

  test('retries 5xx with growing delays and respects Retry-After on 429', () async {
    final delays = <Duration>[];
    var calls = 0;
    final mock = MockClient((_) async {
      calls++;
      if (calls == 1) return http.Response('err', 502);
      if (calls == 2) {
        return http.Response('rate', 429, headers: {'retry-after': '7'});
      }
      return http.Response(jsonEncode({'text': 'Recovered'}), 200);
    });
    final client = OpenRouterClient(
      httpClient: mock,
      apiKey: 'test-key',
      delayFn: (d) async => delays.add(d),
    );
    final text = await client.transcribeWav(wavBytes: Uint8List.fromList([1, 2]));
    expect(text, 'Recovered');
    expect(delays, [const Duration(seconds: 2), const Duration(seconds: 7)]);
  });
}
