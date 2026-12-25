import 'product.dart';
import 'product_api_client.dart';

class ProductRepository {
  final ProductApiClient api;
  ProductRepository(this.api);

  Future<List<String>> categories() async {
    final data = await api.get('/products/category-list') as List<dynamic>;
    return data.cast<String>();
  }

  Future<ProductPage> page({
    required int skip,
    required int limit,
    required String query,
    required String? category,
    required String sort,
  }) async {
    final path = query.isNotEmpty
        ? '/products/search'
        : category != null
        ? '/products/category/${Uri.encodeComponent(category)}'
        : '/products';
    final data = await api.get(path, {
      'limit': '$limit',
      'skip': '$skip',
      'sortBy': sort,
      'order': 'asc',
      if (query.isNotEmpty) 'q': query,
    }) as Map<String, dynamic>;
    final products = (data['products'] as List<dynamic>)
        .map((item) => Product.fromJson(item as Map<String, dynamic>))
        .toList();
    return ProductPage(products, data['total'] as int);
  }
}
