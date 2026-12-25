import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:product_reference/main.dart';
import 'package:product_reference/product.dart';
import 'package:product_reference/product_api_client.dart';
import 'package:product_reference/product_repository.dart';
import 'package:product_reference/product_state.dart';

class FakeRepository extends ProductRepository {
  FakeRepository()
    : super(
        ProductApiClient(MockClient((_) async => http.Response('{}', 200))),
      );
  bool fail = false;
  final skips = <int>[];
  final all = List.generate(
    65,
    (i) => Product(
      id: i + 1,
      title: 'Product ${i.toString().padLeft(2, '0')}',
      description: 'Description ${i + 1}',
      category: i.isEven ? 'beauty' : 'groceries',
      price: (65 - i).toDouble(),
      rating: 4.5,
      thumbnail: '',
    ),
  );

  @override
  Future<List<String>> categories() async => ['beauty', 'groceries'];

  @override
  Future<ProductPage> page({
    required int skip,
    required int limit,
    required String query,
    required String? category,
    required String sort,
  }) async {
    skips.add(skip);
    if (fail) throw Exception('offline');
    final matches = all
        .where(
          (p) =>
              p.title.toLowerCase().contains(query.toLowerCase()) &&
              (category == null || p.category == category),
        )
        .toList();
    matches.sort(
      (a, b) => sort == 'price'
          ? a.price.compareTo(b.price)
          : a.title.compareTo(b.title),
    );
    return ProductPage(matches.skip(skip).take(limit).toList(), matches.length);
  }
}

void main() {
  test('search, category, sort and empty results', () async {
    final state = ProductState(FakeRepository());
    await state.start();
    expect(state.products, hasLength(20));
    await state.configure(
      search: 'Product 02',
      filter: 'beauty',
      order: 'price',
    );
    expect(state.products.single.id, 3);
    await state.configure(search: 'missing');
    expect(state.products, isEmpty);
    expect(state.error, isNull);
    await state.configure(search: '', clearFilter: true, order: 'price');
    expect(state.products.first.price, 1);
    state.dispose();
  });

  test('large catalog loads pages once and stops at total', () async {
    final repo = FakeRepository();
    final state = ProductState(repo);
    await state.start();
    while (state.hasMore) {
      await state.loadMore();
    }
    expect(repo.skips, [0, 20, 40, 60]);
    expect(state.products, hasLength(65));
    expect(state.products.map((p) => p.id).toSet(), hasLength(65));
    state.dispose();
  });

  test('network failure and retry', () async {
    final repo = FakeRepository()..fail = true;
    final state = ProductState(repo);
    await state.start();
    expect(state.error, isNotNull);
    repo.fail = false;
    await state.reload();
    expect(state.error, isNull);
    expect(state.products, isNotEmpty);
    repo.fail = true;
    await state.loadMore();
    expect(state.pageError, isNotNull);
    repo.fail = false;
    await state.loadMore();
    expect(state.pageError, isNull);
    expect(state.products, hasLength(40));
    state.dispose();
  });

  test('API sends pagination and parses JSON', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/products/search');
      expect(request.url.queryParameters['skip'], '20');
      expect(request.url.queryParameters['limit'], '20');
      expect(request.url.queryParameters['q'], 'phone');
      return http.Response(
        '{"total":21,"products":[{"id":1,"title":"Phone","price":12,"rating":4}]}',
        200,
      );
    });
    final repo = ProductRepository(ProductApiClient(client));
    final page = await repo.page(
      skip: 20,
      limit: 20,
      query: 'phone',
      category: null,
      sort: 'title',
    );
    expect(page.total, 21);
    expect(page.products.single.price, 12.0);
    client.close();
  });

  testWidgets('open product details and search empty result', (tester) async {
    await tester.pumpWidget(CatalogApp(state: ProductState(FakeRepository())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Product 00'));
    await tester.pumpAndSettle();
    expect(find.text('Description 1'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nothing matches');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Продукты не найдены'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
