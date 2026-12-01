import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../products/models/product_model.dart';
import '../data/initial_products.dart';

class ProductServices {
  ProductServices({this._firestore});

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  static bool _hasCheckedSeed = false;
  static const Duration _cacheTtl = Duration(minutes: 5);

  List<ProductModel>? _cachedActiveProducts;
  DateTime? _cacheTimestamp;
  Future<List<ProductModel>>? _inFlightAllProducts;

  /// Clears the in-memory catalogue cache so the next query fetches fresh data.
  void clearCache() {
    _cachedActiveProducts = null;
    _cacheTimestamp = null;
  }

  Future<List<ProductModel>> _getAllActiveProducts({
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _cachedActiveProducts != null &&
        _cacheTimestamp != null &&
        now.difference(_cacheTimestamp!) < _cacheTtl) {
      return _cachedActiveProducts!;
    }

    if (!forceRefresh && _inFlightAllProducts != null) {
      return _inFlightAllProducts!;
    }

    final future = _fetchAndCacheAllProducts();
    _inFlightAllProducts = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightAllProducts, future)) {
        _inFlightAllProducts = null;
      }
    }
  }

  Future<List<ProductModel>> _fetchAndCacheAllProducts() async {
    await seedInitialProductsIfEmpty();

    final snapshot = await _db.collection('products').get();

    List<Map<String, dynamic>> allData = snapshot.docs.map((doc) {
      final data = Map<String, dynamic>.from(doc.data());
      if (!data.containsKey('id') ||
          data['id'] == null ||
          data['id'].toString().isEmpty) {
        data['id'] = doc.id;
      }
      return data;
    }).toList();

    // If Firestore had no documents and seed couldn't commit (e.g. offline/rules),
    // fall back to in-memory initialCatalogueProducts so the app remains functional.
    if (allData.isEmpty) {
      allData = initialCatalogueProducts.map((item) {
        final copy = Map<String, dynamic>.from(item);
        copy['id'] = copy['slug'];
        return copy;
      }).toList();
    }

    allData.sort((a, b) {
      final aOrder = (a['sort_order'] as num?)?.toInt() ?? 0;
      final bOrder = (b['sort_order'] as num?)?.toInt() ?? 0;
      return aOrder.compareTo(bOrder);
    });

    final activeProducts = allData
        .where((data) => data['is_active'] != false)
        .map((data) => ProductModel.fromJson(data))
        .toList(growable: false);

    _cachedActiveProducts = activeProducts;
    _cacheTimestamp = DateTime.now();
    return activeProducts;
  }

  Future<void> seedInitialProductsIfEmpty() async {
    if (_hasCheckedSeed) return;
    try {
      final snapshot = await _db.collection('products').limit(1).get();
      if (snapshot.docs.isEmpty) {
        final batch = _db.batch();
        for (final product in initialCatalogueProducts) {
          final docRef = _db
              .collection('products')
              .doc((product['id'] ?? product['slug']) as String);
          batch.set(docRef, product);
        }
        await batch.commit();
        log(
          'Seeded ${initialCatalogueProducts.length} initial products to Firestore.',
        );
      }
      _hasCheckedSeed = true;
    } catch (e) {
      log('Notice during seed products check: $e');
    }
  }

  /// Fetches a single product by [productId] (or slug) from Firestore,
  /// falling back to [initialCatalogueProducts] when unavailable.
  Future<ProductModel?> fetchProductById(String productId) async {
    final trimmedId = productId.trim();
    if (trimmedId.isEmpty) return null;

    final cached = _cachedActiveProducts;
    if (cached != null) {
      for (final product in cached) {
        if (product.id == trimmedId) return product;
      }
    }

    try {
      await seedInitialProductsIfEmpty();

      final doc = await _db.collection('products').doc(trimmedId).get();
      if (doc.exists && doc.data() != null) {
        return _mapProductData(doc.id, doc.data()!);
      }

      final byIdQuery = await _db
          .collection('products')
          .where('id', isEqualTo: trimmedId)
          .limit(1)
          .get();
      if (byIdQuery.docs.isNotEmpty) {
        final match = byIdQuery.docs.first;
        return _mapProductData(match.id, match.data());
      }

      final bySlugQuery = await _db
          .collection('products')
          .where('slug', isEqualTo: trimmedId)
          .limit(1)
          .get();
      if (bySlugQuery.docs.isNotEmpty) {
        final match = bySlugQuery.docs.first;
        return _mapProductData(match.id, match.data());
      }
    } catch (e, stackTrace) {
      log(
        'Error fetching product by id ($trimmedId) from Firestore: $e $stackTrace',
      );
    }

    return findInitialProductById(trimmedId);
  }

  /// Finds a product by [productId] or slug from [initialCatalogueProducts].
  static ProductModel? findInitialProductById(String productId) {
    final trimmed = productId.trim();
    if (trimmed.isEmpty) return null;

    for (final item in initialCatalogueProducts) {
      if (item['id']?.toString() == trimmed ||
          item['slug']?.toString() == trimmed) {
        final copy = Map<String, dynamic>.from(item);
        if (copy['is_active'] == false) return null;
        copy['id'] = (copy['id'] ?? copy['slug'] ?? trimmed).toString();
        if (copy['price'] == null && copy['min_price'] != null) {
          copy['price'] = copy['min_price'];
        }
        return ProductModel.fromJson(copy);
      }
    }
    return null;
  }

  ProductModel? _mapProductData(String docId, Map<String, dynamic> rawData) {
    final data = Map<String, dynamic>.from(rawData);
    if (data['is_active'] == false) return null;
    if (!data.containsKey('id') ||
        data['id'] == null ||
        data['id'].toString().isEmpty) {
      data['id'] = docId;
    }
    if (data['price'] == null && data['min_price'] != null) {
      data['price'] = data['min_price'];
    }
    return ProductModel.fromJson(data);
  }

  Future<List<ProductModel>> fetchProducts({
    int page = 0,
    int limit = 10,
    String search = '',
    String category = 'All Gifts',
    int? minPrice,
    int? maxPrice,
    List<String> occasions = const [],
    List<String> customisations = const [],
    bool forceRefresh = false,
  }) async {
    try {
      final allActive = await _getAllActiveProducts(forceRefresh: forceRefresh);

      final hasCategory = category != 'All Gifts';
      final searchTerm = search.trim().toLowerCase();
      final hasSearch = searchTerm.isNotEmpty;

      final List<ProductModel> products = allActive.where((p) {
        if (hasCategory && p.category.toLowerCase() != category.toLowerCase()) {
          return false;
        }
        if (hasSearch && !p.name.toLowerCase().contains(searchTerm)) {
          return false;
        }
        if (minPrice != null && p.price < minPrice) {
          return false;
        }
        if (maxPrice != null && p.price > maxPrice) {
          return false;
        }
        if (occasions.isNotEmpty &&
            !occasions.any((occ) => p.occasions.contains(occ))) {
          return false;
        }
        if (customisations.isNotEmpty &&
            !customisations.any((c) => p.customisations.contains(c))) {
          return false;
        }
        return true;
      }).toList(growable: false);

      final from = page * limit;
      if (from >= products.length) {
        return const [];
      }
      final to = (from + limit > products.length)
          ? products.length
          : from + limit;

      final pagedResult = products.sublist(from, to);
      log(
        'products: page $from, limit $limit, returned: ${pagedResult.length}',
      );
      return pagedResult;
    } on FirebaseException catch (error, stackTrace) {
      log('Firebase product query error: ${error.message}, $stackTrace');
      log('Code: ${error.code}');
      rethrow;
    } catch (error, stackTrace) {
      log('Unexpected product query error: $error, $stackTrace');
      rethrow;
    }
  }
}
