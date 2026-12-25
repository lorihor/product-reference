import 'package:flutter/foundation.dart';

import 'product.dart';
import 'product_repository.dart';

class ProductState extends ChangeNotifier {
  final ProductRepository repository;
  static const pageSize = 20;
  ProductState(this.repository);

  List<Product> products = [];
  List<String> categories = [];
  String query = '';
  String? category;
  String sort = 'title';
  bool loading = false;
  bool loadingMore = false;
  String? error;
  String? pageError;
  String? categoriesError;
  int _skip = 0;
  int _generation = 0;
  int _categoryGeneration = 0;
  bool hasMore = true;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    await Future.wait([loadCategories(), reload()]);
  }

  Future<void> loadCategories() async {
    final generation = ++_categoryGeneration;
    try {
      final result = await repository.categories();
      if (generation != _categoryGeneration) return;
      categories = result;
      categoriesError = null;
    } catch (_) {
      if (generation != _categoryGeneration) return;
      categoriesError = 'Не удалось загрузить категории';
    }
    _notify();
  }

  Future<void> configure({
    String? search,
    String? filter,
    bool clearFilter = false,
    String? order,
  }) async {
    if (search != null) query = search.trim();
    if (filter != null || clearFilter) category = filter;
    if (order != null) sort = order;
    await reload();
  }

  Future<void> reload() async {
    final generation = ++_generation;
    products = [];
    _skip = 0;
    hasMore = true;
    loading = true;
    loadingMore = false;
    error = null;
    pageError = null;
    _notify();
    await _fetch(generation, initial: true);
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || !hasMore) return;
    loadingMore = true;
    pageError = null;
    _notify();
    await _fetch(_generation, initial: false);
  }

  Future<void> _fetch(int generation, {required bool initial}) async {
    try {
      // Search results can span categories. Continue paging until a match
      // is found or the server has no remaining results.
      bool added;
      do {
        final page = await repository.page(
          skip: _skip,
          limit: pageSize,
          query: query,
          category: category,
          sort: sort,
        );
        if (generation != _generation) return;
        _skip += page.products.length;
        hasMore = page.products.isNotEmpty && _skip < page.total;
        final previousCount = products.length;
        products.addAll(
          page.products.where(
            (p) =>
                (category == null || p.category == category) &&
                p.title.toLowerCase().contains(query.toLowerCase()),
          ),
        );
        added = products.length > previousCount;
      } while (!added && hasMore);
    } catch (_) {
      if (generation != _generation) return;
      if (initial) {
        error = 'Не удалось загрузить продукты. Проверьте соединение.';
      } else {
        pageError = 'Не удалось загрузить следующую страницу.';
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        loadingMore = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _categoryGeneration++;
    super.dispose();
  }
}
