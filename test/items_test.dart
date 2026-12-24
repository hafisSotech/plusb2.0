import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plusb2/core/network/api_client.dart';
import 'package:plusb2/core/storage/secure_token_store.dart';
import 'package:plusb2/features/items/data/item.dart';
import 'package:plusb2/features/items/data/items_repository.dart';
import 'package:plusb2/features/items/presentation/item_widgets.dart';

class _Tokens extends SecureTokenStore {
  @override
  Future<String?> getAccessToken() async => 'access';
  @override
  Future<String?> getRefreshToken() async => 'refresh';
  @override
  Future<bool> isAccessTokenExpiringSoon({
    Duration buffer = const Duration(seconds: 60),
  }) async => false;
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
  }) async {}
}

class _Adapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions) reply;
  _Adapter(this.reply);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => reply(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

ItemsRepository _repo(
  ResponseBody Function(RequestOptions) reply, {
  ResponseBody Function(RequestOptions)? refresh,
}) {
  Dio dio(ResponseBody Function(RequestOptions) r) =>
      Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'))
        ..httpClientAdapter = _Adapter(r);
  return ItemsRepository(
    ApiClient(
      tokenStore: _Tokens(),
      dio: dio(reply),
      refreshDio: dio(refresh ?? (_) => _json(500, {})),
    ),
  );
}

Matcher _fails(String message) => throwsA(
  isA<ItemsException>().having((e) => e.message, 'message', message),
);

void main() {
  group('error messages', () {
    const cases = {
      (403, 'FORBIDDEN'): 'You do not have access to this.',
      (404, 'ITEM_NOT_FOUND'): 'This item was not found.',
      (400, 'INVALID_REQUEST'): 'Search text is too long.',
      (503, 'DATA_NOT_CONFIGURED'):
          'Data is not ready for this company. Contact your admin.',
    };
    for (final entry in cases.entries) {
      final (status, code) = entry.key;
      test('$status $code', () async {
        final repo = _repo((_) => _json(status, {'error': code}));
        await expectLater(repo.fetch('1'), _fails(entry.value));
      });
    }

    test('no network', () async {
      final repo = _repo(
        (o) => throw DioException.connectionError(
          requestOptions: o,
          reason: 'offline',
        ),
      );
      await expectLater(
        repo.search('atta'),
        _fails('No connection. You can keep using the last information.'),
      );
    });

    test('failure after a 401 refresh still answers', () async {
      var calls = 0;
      final repo = _repo(
        (_) => ++calls == 1
            ? _json(401, {})
            : _json(404, {'error': 'ITEM_NOT_FOUND'}),
        refresh: (_) => _json(200, {
          'accessToken': 'new',
          'refreshToken': 'new',
          'expiresIn': 900,
        }),
      );
      await expectLater(repo.fetch('1'), _fails('This item was not found.'));
    }, timeout: const Timeout(Duration(seconds: 5)));
  });

  Future<void> show(WidgetTester tester, Item item) => tester.pumpWidget(
    MaterialApp(home: Scaffold(body: ItemFigures(item: item))),
  );

  testWidgets('all figures', (tester) async {
    await show(
      tester,
      const Item(
        itemId: '1',
        code: 'A',
        name: 'Western Atta 1 kg',
        unit: 'KILOGRAMS',
        stock: 59,
        mrp: 484,
        price: 432.5,
      ),
    );
    expect(find.text('59 KILOGRAMS'), findsOneWidget);
    expect(find.text('484'), findsOneWidget);
    expect(find.text('432.50'), findsOneWidget);
  });

  testWidgets('null prices are hidden, negative stock shows', (tester) async {
    await show(
      tester,
      const Item(itemId: '1', code: 'A', name: 'x', stock: -83),
    );
    expect(find.text('-83'), findsOneWidget);
    expect(find.text('MRP'), findsNothing);
    expect(find.text('Price'), findsNothing);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('null stock is hidden', (tester) async {
    await show(tester, const Item(itemId: '1', code: 'A', name: 'x', mrp: 10));
    expect(find.text('Stock'), findsNothing);
    expect(find.text('10'), findsOneWidget);
  });
}
