import 'dart:convert';

import 'package:http/http.dart' as http;

class ProductApiClient {
  final http.Client client;
  final String host;
  ProductApiClient(this.client, {this.host = 'dummyjson.com'});

  Future<dynamic> get(String path, [Map<String, String>? query]) async {
    final response = await client
        .get(Uri.https(host, path, query))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return jsonDecode(response.body);
  }

  void close() => client.close();
}
