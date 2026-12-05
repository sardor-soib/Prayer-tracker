import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prayer_tracker/modules/prayer/locator.dart';

void main() {
  test('search parses Open-Meteo results and sends the query and language', () async {
    Uri? sent;
    final loc = Locator(client: MockClient((r) async {
      sent = r.url;
      return http.Response(
          '{"results":[{"name":"Toshkent","country":"Oʻzbekiston","latitude":41.26,"longitude":69.21},'
          '{"name":"bad"}]}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    final r = await loc.search(' Tosh ', 'uz');
    expect(sent!.host, 'geocoding-api.open-meteo.com');
    expect(sent!.queryParameters['name'], 'Tosh');
    expect(sent!.queryParameters['language'], 'uz');
    expect(r, [(city: 'Toshkent', country: 'Oʻzbekiston', lat: 41.26, lng: 69.21)]);
  });

  test('search: short query sends nothing; errors and no results give empty', () async {
    var n = 0;
    final ok = Locator(client: MockClient((r) async {
      n++;
      return http.Response('{}', 200);
    }));
    expect(await ok.search('T', 'en'), isEmpty);
    expect(n, 0);
    expect(await ok.search('Tash', 'en'), isEmpty);
    expect(await Locator(client: MockClient((r) async => http.Response('x', 500))).search('Tash', 'en'), isEmpty);
    expect(await Locator(client: MockClient((r) async => throw Exception('net'))).search('Tash', 'en'), isEmpty);
    expect(await Locator(client: MockClient((r) async => http.Response('not json', 200))).search('Tash', 'en'), isEmpty);
  });
}
