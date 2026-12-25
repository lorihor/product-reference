import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'product.dart';
import 'product_api_client.dart';
import 'product_repository.dart';
import 'product_state.dart';

void main() {
  final api = ProductApiClient(http.Client());
  runApp(CatalogApp(state: ProductState(ProductRepository(api)), api: api));
}

class CatalogApp extends StatefulWidget {
  final ProductState state;
  final ProductApiClient? api;
  const CatalogApp({super.key, required this.state, this.api});

  @override
  State<CatalogApp> createState() => _CatalogAppState();
}

class _CatalogAppState extends State<CatalogApp> {
  @override
  void dispose() {
    widget.state.dispose();
    widget.api?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Справочник продуктов',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.black),
      scaffoldBackgroundColor: Colors.white,
      useMaterial3: true,
    ),
    home: ProductListScreen(state: widget.state),
  );
}

class ProductListScreen extends StatefulWidget {
  final ProductState state;
  const ProductListScreen({super.key, required this.state});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  final scroll = ScrollController();
  Timer? debounce;
  ProductState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.start();
    scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (scroll.hasClients &&
        scroll.position.extentAfter < 350 &&
        state.pageError == null) {
      state.loadMore();
    }
  }

  void _resetScroll() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  void dispose() {
    debounce?.cancel();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Справочник продуктов')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListenableBuilder(
            listenable: state,
            builder: (context, _) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Поиск по названию',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      debounce?.cancel();
                      debounce = Timer(const Duration(milliseconds: 350), () {
                        _resetScroll();
                        state.configure(search: value);
                      });
                    },
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _chip('Все', null),
                      for (final category in state.categories)
                        _chip(category, category),
                    ],
                  ),
                ),
                if (state.categoriesError != null)
                  TextButton(
                    onPressed: state.loadCategories,
                    child: const Text('Повторить загрузку категорий'),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Text('Сортировка'),
                      const Spacer(),
                      DropdownButton<String>(
                        value: state.sort,
                        items: const [
                          DropdownMenuItem(
                            value: 'title',
                            child: Text('По названию'),
                          ),
                          DropdownMenuItem(
                            value: 'price',
                            child: Text('По цене'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            _resetScroll();
                            state.configure(order: value);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(child: _results()),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _chip(String label, String? category) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: state.category == category,
      onSelected: (_) {
        _resetScroll();
        state.configure(filter: category, clearFilter: category == null);
      },
    ),
  );

  Widget _results() {
    if (state.loading) return const Center(child: CircularProgressIndicator());
    if (state.error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(state.error!, textAlign: TextAlign.center),
            ),
            OutlinedButton(
              onPressed: state.reload,
              child: const Text('Повторить'),
            ),
          ],
        ),
      );
    }
    if (state.products.isEmpty) {
      return const Center(child: Text('Продукты не найдены'));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        return CustomScrollView(
          controller: scroll,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: wide
                  ? SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisExtent: 270,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                      itemCount: state.products.length,
                      itemBuilder: (_, i) => ProductCard(
                        product: state.products[i],
                        vertical: true,
                      ),
                    )
                  : SliverList.separated(
                      itemCount: state.products.length,
                      itemBuilder: (_, i) =>
                          ProductCard(product: state.products[i]),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                    ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: state.loadingMore
                      ? const CircularProgressIndicator()
                      : state.hasMore
                      ? OutlinedButton(
                          onPressed: state.loadMore,
                          child: Text(
                            state.pageError == null
                                ? 'Загрузить ещё'
                                : 'Повторить загрузку',
                          ),
                        )
                      : const Text('Конец каталога'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class ProductImage extends StatelessWidget {
  final String url;
  const ProductImage({super.key, required this.url});
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xfff2f2f2),
    child: url.isEmpty
        ? const Center(child: Icon(Icons.image_outlined))
        : Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Center(child: Icon(Icons.broken_image_outlined)),
          ),
  );
}

class ProductCard extends StatelessWidget {
  final Product product;
  final bool vertical;
  const ProductCard({super.key, required this.product, this.vertical = false});

  @override
  Widget build(BuildContext context) {
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          product.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text('\$${product.price.toStringAsFixed(2)}'),
        if (product.rating != null)
          Text('Рейтинг ${product.rating!.toStringAsFixed(1)}'),
      ],
    );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xffdddddd)),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProductDetailScreen(product: product),
          ),
        ),
        child: vertical
            ? Column(
                children: [
                  SizedBox(
                    height: 135,
                    width: double.infinity,
                    child: ProductImage(url: product.thumbnail),
                  ),
                  Padding(padding: const EdgeInsets.all(10), child: info),
                ],
              )
            : Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: ProductImage(url: product.thumbnail),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: info),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
      ),
    );
  }
}

class ProductDetailScreen extends StatelessWidget {
  final Product product;
  const ProductDetailScreen({super.key, required this.product});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Продукт')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SizedBox(height: 240, child: ProductImage(url: product.thumbnail)),
            const SizedBox(height: 20),
            Text(
              product.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text('\$${product.price.toStringAsFixed(2)}'),
            if (product.rating != null)
              Text('Рейтинг ${product.rating!.toStringAsFixed(1)}'),
            Text('Категория: ${product.category}'),
            const SizedBox(height: 16),
            Text(product.description),
          ],
        ),
      ),
    ),
  );
}
