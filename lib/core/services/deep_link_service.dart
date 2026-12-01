import 'dart:async';
import 'dart:developer';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:gifting/app/routes/app_routes.dart';
import 'package:gifting/core/services/common_services.dart';
import 'package:gifting/core/widgets/custom_toast.dart';
import 'package:gifting/features/catalogue/controllers/catalogue_controller.dart';
import 'package:gifting/features/order/controllers/order_controller.dart';
import 'package:gifting/features/order/models/order_model.dart';
import 'package:gifting/features/products/models/product_model.dart';

/// Supported deep link route targets.
enum DeepLinkTargetType { product, order, orders }

/// Parsed deep link destination and optional entity identifier.
class DeepLinkTarget {
  const DeepLinkTarget({required this.type, this.id});

  final DeepLinkTargetType type;
  final String? id;
}

/// Handles incoming product and order deep links across cold start,
/// background, foreground, and unauthenticated flows.
class DeepLinkService {
  DeepLinkService._({
    this._getInitialLink,
    this._uriStream,
    this._onNavigateToProduct,
    this._onNavigateToTarget,
    this._onNotify,
  });

  @visibleForTesting
  factory DeepLinkService.test({
    Future<Uri?> Function()? getInitialLink,
    Stream<Uri>? uriStream,
    void Function(String productId)? onNavigateToProduct,
    void Function(DeepLinkTarget target)? onNavigateToTarget,
    void Function(String title, String message)? onNotify,
  }) {
    return DeepLinkService._(
      getInitialLink: getInitialLink,
      uriStream: uriStream,
      onNavigateToProduct: onNavigateToProduct,
      onNavigateToTarget: onNavigateToTarget,
      onNotify: onNotify,
    );
  }

  static final DeepLinkService instance = DeepLinkService._();

  final Future<Uri?> Function()? _getInitialLink;
  final Stream<Uri>? _uriStream;
  final void Function(String productId)? _onNavigateToProduct;
  final void Function(DeepLinkTarget target)? _onNavigateToTarget;
  final void Function(String title, String message)? _onNotify;

  StreamSubscription<Uri>? _linkSubscription;
  bool _initialized = false;
  bool _isAppReady = false;
  bool _isAuthenticated = false;
  DeepLinkTarget? _pendingTarget;

  String? _lastHandledUri;
  DateTime? _lastHandledAt;

  @visibleForTesting
  DeepLinkTarget? get pendingTarget => _pendingTarget;

  @visibleForTesting
  String? get pendingProductId =>
      _pendingTarget?.type == DeepLinkTargetType.product
      ? _pendingTarget!.id
      : null;

  @visibleForTesting
  String? get pendingOrderId =>
      _pendingTarget?.type == DeepLinkTargetType.order
      ? _pendingTarget!.id
      : null;

  @visibleForTesting
  bool get isAppReady => _isAppReady;

  @visibleForTesting
  bool get isAuthenticated => _isAuthenticated;

  /// Initializes deep link listening and checks for an initial launch link.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final appLinks = (_getInitialLink == null || _uriStream == null)
          ? AppLinks()
          : null;

      final stream = _uriStream ?? appLinks!.uriLinkStream;
      _linkSubscription = stream.listen(
        (uri) {
          log('[DeepLinkService] Incoming link from stream: $uri');
          handleIncomingUri(uri);
        },
        onError: (Object error, StackTrace stackTrace) {
          log('[DeepLinkService] Link stream error: $error $stackTrace');
        },
      );

      final initialUri = await (_getInitialLink != null
          ? _getInitialLink()
          : appLinks!.getInitialLink());
      if (initialUri != null) {
        log('[DeepLinkService] Initial launch link: $initialUri');
        handleIncomingUri(initialUri);
      }
    } catch (e, stackTrace) {
      log('[DeepLinkService] Initialization error: $e $stackTrace');
    }
  }

  /// Marks the app shell as ready (after splash/auth check) and opens any
  /// pending deep link if [isAuthenticated] is true.
  void markAppReady({required bool isAuthenticated}) {
    _isAppReady = true;
    _isAuthenticated = isAuthenticated;

    if (isAuthenticated && _pendingTarget != null) {
      final target = _pendingTarget!;
      _pendingTarget = null;
      Future.microtask(() => _openTarget(target));
    }
  }

  /// Resets auth/app-readiness state when the user logs out.
  void resetOnLogout() {
    _isAppReady = false;
    _isAuthenticated = false;
    resetPendingDeepLink();
  }

  /// Clears any pending deep link and duplicate-guard state.
  void resetPendingDeepLink() {
    _pendingTarget = null;
    _lastHandledUri = null;
    _lastHandledAt = null;
  }

  /// Processes an incoming [uri] and opens the corresponding screen when valid.
  void handleIncomingUri(Uri uri) {
    final now = DateTime.now();
    final uriString = uri.toString();
    if (_lastHandledUri == uriString &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(milliseconds: 1000)) {
      return;
    }
    _lastHandledUri = uriString;
    _lastHandledAt = now;

    final target = parseUri(uri);
    if (target == null) {
      log('[DeepLinkService] Ignored unsupported link: $uri');
      return;
    }

    if (!_isAppReady) {
      log(
        '[DeepLinkService] App not ready yet; queueing ${target.type.name} (${target.id ?? ''})',
      );
      _pendingTarget = target;
      return;
    }

    if (!_isAuthenticated) {
      log(
        '[DeepLinkService] User not authenticated; queueing ${target.type.name} (${target.id ?? ''})',
      );
      _pendingTarget = target;
      final itemLabel = target.type == DeepLinkTargetType.product
          ? 'product'
          : 'order';
      _notify('Sign in required', 'Please sign in to view this $itemLabel.');
      return;
    }

    _openTarget(target);
  }

  /// Parses an incoming [uri] into a [DeepLinkTarget] for product or order routes.
  static DeepLinkTarget? parseUri(Uri uri) {
    final direct = _parseUriParts(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host.toLowerCase(),
      pathSegments: uri.pathSegments,
      queryParameters: uri.queryParameters,
    );
    if (direct != null) return direct;

    // Support web hash-based routes like https://domain/#/product/<slug>/<id>
    // or https://domain/#/order/<orderNumber>/<id>
    if (uri.fragment.isNotEmpty) {
      final normalizedFragment = uri.fragment.startsWith('/')
          ? uri.fragment
          : '/${uri.fragment}';
      final fragmentUri = Uri.tryParse(normalizedFragment);
      if (fragmentUri != null) {
        return _parseUriParts(
          scheme: '',
          host: '',
          pathSegments: fragmentUri.pathSegments,
          queryParameters: fragmentUri.queryParameters,
        );
      }
    }

    return null;
  }

  static DeepLinkTarget? _parseUriParts({
    required String scheme,
    required String host,
    required List<String> pathSegments,
    required Map<String, String> queryParameters,
  }) {
    final segments = pathSegments
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    // 1. Custom scheme host matching: gifting://product/..., gifting://order/..., gifting://orders
    if (scheme == 'gifting') {
      if (host == 'product') {
        final id = _extractIdFromQueryOrSegments(
          queryParameters: queryParameters,
          queryKeys: const ['productId', 'id'],
          segments: segments,
        );
        return id != null
            ? DeepLinkTarget(type: DeepLinkTargetType.product, id: id)
            : null;
      }

      if (host == 'order') {
        final id = _extractIdFromQueryOrSegments(
          queryParameters: queryParameters,
          queryKeys: const ['orderId', 'id'],
          segments: segments,
        );
        return id != null
            ? DeepLinkTarget(type: DeepLinkTargetType.order, id: id)
            : const DeepLinkTarget(type: DeepLinkTargetType.orders);
      }

      if (host == 'orders') {
        final id = _extractIdFromQueryOrSegments(
          queryParameters: queryParameters,
          queryKeys: const ['orderId', 'id'],
          segments: segments,
        );
        return id != null
            ? DeepLinkTarget(type: DeepLinkTargetType.order, id: id)
            : const DeepLinkTarget(type: DeepLinkTargetType.orders);
      }
    }

    // 2. Path-based routes: /product/..., /product-details?id=..., /order/..., /order-details?id=..., /orders
    final productIdx = segments.indexWhere((s) {
      final lower = s.toLowerCase();
      return lower == 'product' || lower == 'product-details';
    });
    if (productIdx != -1) {
      final id = _extractIdFromQueryOrSegments(
        queryParameters: queryParameters,
        queryKeys: const ['productId', 'id'],
        segments: segments.sublist(productIdx + 1),
      );
      if (id != null) {
        return DeepLinkTarget(type: DeepLinkTargetType.product, id: id);
      }
    }

    final orderIdx = segments.indexWhere((s) {
      final lower = s.toLowerCase();
      return lower == 'order' || lower == 'order-details' || lower == 'orders';
    });
    if (orderIdx != -1) {
      final segmentName = segments[orderIdx].toLowerCase();
      final id = _extractIdFromQueryOrSegments(
        queryParameters: queryParameters,
        queryKeys: const ['orderId', 'id'],
        segments: segments.sublist(orderIdx + 1),
      );
      if (id != null) {
        return DeepLinkTarget(type: DeepLinkTargetType.order, id: id);
      }
      if (segmentName == 'orders' || segmentName == 'order') {
        return const DeepLinkTarget(type: DeepLinkTargetType.orders);
      }
    }

    return null;
  }

  static String? _extractIdFromQueryOrSegments({
    required Map<String, String> queryParameters,
    required List<String> queryKeys,
    required List<String> segments,
  }) {
    for (final key in queryKeys) {
      final raw = queryParameters[key];
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = _safeDecode(raw.trim());
        if (decoded.isNotEmpty) return decoded;
      }
    }
    if (segments.isNotEmpty) {
      final decoded = _safeDecode(segments.last);
      if (decoded.isNotEmpty) return decoded;
    }
    return null;
  }

  /// Extracts a product ID from supported custom-scheme and HTTP(S) deep links.
  static String? extractProductId(Uri uri) {
    final target = parseUri(uri);
    if (target?.type == DeepLinkTargetType.product) {
      return target!.id;
    }
    return null;
  }

  /// Extracts an order ID from supported custom-scheme and HTTP(S) deep links.
  static String? extractOrderId(Uri uri) {
    final target = parseUri(uri);
    if (target?.type == DeepLinkTargetType.order) {
      return target!.id;
    }
    return null;
  }

  static String _safeDecode(String value) {
    String uriDecoded = value;
    try {
      uriDecoded = Uri.decodeComponent(value);
    } catch (_) {
      uriDecoded = value;
    }
    return CommonServices.decodeDeepLinkId(uriDecoded);
  }

  /// Searches already-loaded [CatalogueController] product lists in memory.
  static ProductModel? findProductInMemory(String productId) {
    if (!Get.isRegistered<CatalogueController>()) return null;
    final catalogue = Get.find<CatalogueController>();
    final lists = <List<ProductModel>>[
      catalogue.products,
      catalogue.trendingProducts,
      catalogue.bannerProducts,
      catalogue.mostRequestedProducts,
      catalogue.topProducts,
    ];

    for (final list in lists) {
      for (final item in list) {
        if (item.id == productId) {
          return item;
        }
      }
    }
    return null;
  }

  /// Searches already-loaded [OrderController] orders in memory by doc ID,
  /// order ID, or order number.
  static OrderModel? findOrderInMemory(String orderId) {
    if (!Get.isRegistered<OrderController>()) return null;
    final orderController = Get.find<OrderController>();
    for (final order in orderController.orders) {
      if (order.id == orderId ||
          order.orderId == orderId ||
          order.orderNumber == orderId) {
        return order;
      }
    }
    return null;
  }

  void _openTarget(DeepLinkTarget target) {
    _pendingTarget = null;

    if (_onNavigateToTarget != null) {
      _onNavigateToTarget(target);
      return;
    }
    if (target.type == DeepLinkTargetType.product &&
        _onNavigateToProduct != null &&
        target.id != null) {
      _onNavigateToProduct(target.id!);
      return;
    }

    switch (target.type) {
      case DeepLinkTargetType.product:
        final productId = target.id;
        if (productId == null || productId.isEmpty) return;
        final cachedProduct = findProductInMemory(productId);
        final tag = 'deeplink_${DateTime.now().microsecondsSinceEpoch}';
        final arguments = <String, dynamic>{
          'product': ?cachedProduct,
          'productId': productId,
          'tag': tag,
          'fromDeepLink': true,
        };
        _navigateResettingToHome(AppRoutes.productDetails, arguments: arguments);

      case DeepLinkTargetType.order:
        final orderId = target.id;
        if (orderId == null || orderId.isEmpty) return;
        final cachedOrder = findOrderInMemory(orderId);
        final arguments = <String, dynamic>{
          'order': ?cachedOrder,
          'orderId': cachedOrder?.id ?? orderId,
          'fromDeepLink': true,
        };
        _navigateResettingToHome(AppRoutes.orderDetails, arguments: arguments);

      case DeepLinkTargetType.orders:
        _navigateResettingToHome(AppRoutes.order);
    }
  }

  void _navigateResettingToHome(String routeName, {dynamic arguments}) {
    if (Get.currentRoute == AppRoutes.home) {
      Get.toNamed(routeName, arguments: arguments, preventDuplicates: false);
      return;
    }

    Get.offNamedUntil(
      routeName,
      (route) => route.settings.name == AppRoutes.home || route.isFirst,
      arguments: arguments,
    );
  }

  void _notify(String title, String message) {
    if (_onNotify != null) {
      _onNotify(title, message);
      return;
    }
    if (Get.context != null) {
      customToast(title: title, text: message);
    }
  }

  /// Cancels the deep link stream subscription.
  Future<void> dispose() async {
    await _linkSubscription?.cancel();
    _linkSubscription = null;
    _initialized = false;
  }
}
