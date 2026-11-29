import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ShopApi {
  ShopApi(this.token, {String? base})
    : base = base ?? (kIsWeb ? Uri.base.origin : 'http://10.0.2.2:8080');
  String base;
  final String token;
  int epoch = 0;
  Map<String, String> get headers => {
    'Content-Type': 'application/json',
    'X-Shop-Token': token,
    'X-Shop-Epoch': epoch.toString(),
  };
  Uri uri(String path) =>
      Uri.parse('${base.replaceAll(RegExp(r'/$'), '')}$path');
  Future<Map<String, dynamic>> decode(http.Response response) async {
    Map<String, dynamic> data;
    try {
      data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception(
        'Could not reach the shop server. Check the server address in Settings.',
      );
    }
    if (response.statusCode >= 400) {
      throw Exception(data['error'] ?? 'Request failed. Please retry.');
    }
    if (data['epoch'] is int) {
      epoch = data['epoch'];
    }
    return data;
  }

  Future<Map<String, dynamic>> get(String path) async => decode(
    await http
        .get(uri(path), headers: headers)
        .timeout(const Duration(seconds: 15)),
  );
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body,
  ) async => decode(
    await http
        .post(uri(path), headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 90)),
  );
  Future<Map<String, dynamic>> audio(
    Uint8List wav,
    String language,
    String kind,
    String id,
  ) async => decode(
    await http
        .post(
          uri('/api/audio'),
          headers: {
            ...headers,
            'Content-Type': 'audio/wav',
            'X-Language': language,
            'X-Recording-Kind': kind,
            'X-Request-Id': id,
          },
          body: wav,
        )
        .timeout(const Duration(seconds: 150)),
  );
}
