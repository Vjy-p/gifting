import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:gifting/app/routes/app_pages.dart';
import 'package:gifting/app/routes/app_routes.dart';
import 'package:gifting/core/services/common_services.dart';
import 'package:gifting/core/services/deep_link_service.dart';
import 'package:gifting/core/theme/theme_controller.dart';
import 'package:gifting/features/cart/controllers/cart_controller.dart';
import 'package:gifting/features/cart/services/local_cart_services.dart';
import 'package:gifting/features/catalogue/services/product_services.dart';
import 'package:gifting/features/order/controllers/order_controller.dart';
import 'package:gifting/features/order/models/order_model.dart';
import 'package:gifting/features/products/models/product_model.dart';

class _FakeLocalCartServices implements LocalCartServices {
  @override
  Future<void> clearCart() async {}

  @override
  Future<void> deleteProduct(String id) async {}

  @override
  List<ProductModel> getCart() => [];

  @override
  Future<void> saveProduct(ProductModel product) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.testMode = true;
    Get.reset();
    Get.put(ThemeController());
    Get.put(CartController(localServices: _FakeLocalCartServices()));
  });

  group('CommonServices product ID encode/decode and deep link', () {
    test('encodes UUIDs compactly (23 chars) and decodes losslessly', () {
      const uuidId = '8cf6f9a6-5d96-418d-a67a-17050bddb777';
      final encoded = CommonServices.encodeProductId(uuidId);
      expect(encoded, isNot(uuidId));
      expect(encoded.length, 23);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(encoded), isTrue);
      expect(CommonServices.decodeProductId(encoded), uuidId);

      // Still decodes legacy 48-char UTF-8 Base64URL tokens
      expect(
        CommonServices.decodeProductId(
          'OGNmNmY5YTYtNWQ5Ni00MThkLWE2N2EtMTcwNTBiZGRiNzc3',
        ),
        uuidId,
      );

      // Handles non-UUID IDs with special characters safely in URL path
      const specialId = 'prod/2026?variant=1&color=#green';
      final encodedSpecial = CommonServices.encodeProductId(specialId);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(encodedSpecial), isTrue);
      expect(CommonServices.decodeProductId(encodedSpecial), specialId);

      // Preserves plain unencoded IDs/slugs for backwards compatibility
      expect(CommonServices.decodeProductId(uuidId), uuidId);
      expect(
        CommonServices.decodeProductId('copper-water-bottle'),
        'copper-water-bottle',
      );
    });

    test('builds unified HTTPS link with sanitized name and encoded id', () {
      final product = ProductModel(
        id: '8cf6f9a6-5d96-418d-a67a-17050bddb777',
        name: 'Copper Water Bottle!',
        category: 'Drinkware',
        price: 450,
        description: 'Bottle',
      );

      final link = CommonServices().buildProductDeepLink(product);
      final encodedId = CommonServices.encodeProductId(product.id);
      expect(
        link,
        'https://vjy-p.github.io/gifting/product/Copper-Water-Bottle/$encodedId',
      );
      expect(
        DeepLinkService.extractProductId(Uri.parse(link)),
        product.id,
      );
    });

    test('omits empty path segment when product name is empty', () {
      final product = ProductModel(
        id: '8cf6f9a6-5d96-418d-a67a-17050bddb777',
        name: '',
        category: 'Drinkware',
        price: 450,
        description: 'Bottle',
      );

      final link = CommonServices().buildProductDeepLink(product);
      final encodedId = CommonServices.encodeProductId(product.id);
      expect(link, 'https://vjy-p.github.io/gifting/product/$encodedId');
      expect(
        DeepLinkService.extractProductId(Uri.parse(link)),
        product.id,
      );
    });
  });

  group('CommonServices order deep link', () {
    test('builds unified HTTPS link with order number and encoded id', () {
      final order = OrderModel(
        id: '8cf6f9a6-5d96-418d-a67a-17050bddb777',
        orderId: '8cf6f9a6-5d96-418d-a67a-17050bddb777',
        orderNumber: 'ORD-1024',
        userId: 'user-1',
        userEmail: 'user@example.com',
        itemCount: 1,
        totalAmount: 450,
        amountInPaise: 45000,
        currency: 'INR',
        paymentStatus: 'paid',
        status: OrderStatus.newOrder,
        orderStatus: 'placed',
        items: const [],
        createdAt: DateTime(2026, 12, 1),
      );

      final link = CommonServices().buildOrderDeepLink(order);
      final encodedId = CommonServices.encodeOrderId(order.id);
      expect(encodedId.length, 23);
      expect(
        link,
        'https://vjy-p.github.io/gifting/order/ORD-1024/$encodedId',
      );
      expect(DeepLinkService.extractOrderId(Uri.parse(link)), order.id);
    });
  });

  group('DeepLinkService order URI parsing', () {
    test('extracts order id from clean HTTPS path and query URLs', () {
      final encodedId = CommonServices.encodeOrderId(
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
      expect(
        DeepLinkService.extractOrderId(
          Uri.parse(
            'https://vjy-p.github.io/gifting/order/ORD-1024/$encodedId',
          ),
        ),
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
      expect(
        DeepLinkService.extractOrderId(
          Uri.parse('https://vjy-p.github.io/gifting/order/ord-doc-99'),
        ),
        'ord-doc-99',
      );
      expect(
        DeepLinkService.extractOrderId(
          Uri.parse('https://vjy-p.github.io/gifting/order?id=ord-doc-99'),
        ),
        'ord-doc-99',
      );
      expect(
        DeepLinkService.extractOrderId(
          Uri.parse(
            'https://vjy-p.github.io/gifting/order-details?orderId=ord-doc-99',
          ),
        ),
        'ord-doc-99',
      );
      expect(
        DeepLinkService.extractOrderId(
          Uri.parse('/order/ORD-1024/ord-doc-99'),
        ),
        'ord-doc-99',
      );
    });

    test('parses orders list deep links without an order id', () {
      final httpsTarget = DeepLinkService.parseUri(
        Uri.parse('https://vjy-p.github.io/gifting/orders'),
      );
      expect(httpsTarget?.type, DeepLinkTargetType.orders);
      expect(httpsTarget?.id, isNull);

      final pathTarget = DeepLinkService.parseUri(Uri.parse('/orders'));
      expect(pathTarget?.type, DeepLinkTargetType.orders);
      expect(pathTarget?.id, isNull);
    });
  });

  group('DeepLinkService.extractProductId', () {
    test('extracts id from https://vjy-p.github.io/gifting/product/<slug>/<id>', () {
      final uri = Uri.parse(
        'https://vjy-p.github.io/gifting/product/Copper-Water-Bottle/8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
      expect(
        DeepLinkService.extractProductId(uri),
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
    });

    test('extracts id from product/<id> and double-slash variants', () {
      expect(
        DeepLinkService.extractProductId(
          Uri.parse(
            'https://vjy-p.github.io/gifting/product/8cf6f9a6-5d96-418d-a67a-17050bddb777',
          ),
        ),
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
      expect(
        DeepLinkService.extractProductId(
          Uri.parse(
            'https://vjy-p.github.io/gifting/product//8cf6f9a6-5d96-418d-a67a-17050bddb777',
          ),
        ),
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
    });

    test('extracts id from query parameters and clean path URLs', () {
      expect(
        DeepLinkService.extractProductId(
          Uri.parse('https://vjy-p.github.io/gifting/product?id=abc-123'),
        ),
        'abc-123',
      );
      expect(
        DeepLinkService.extractProductId(
          Uri.parse('/product/Copper-Bottle/abc-123'),
        ),
        'abc-123',
      );
      expect(
        DeepLinkService.extractProductId(
          Uri.parse(
            'https://vjy-p.github.io/gifting/product-details?productId=abc-123',
          ),
        ),
        'abc-123',
      );
    });

    test('returns null for non-product or incomplete URIs', () {
      expect(
        DeepLinkService.extractProductId(
          Uri.parse('https://vjy-p.github.io/gifting/home'),
        ),
        isNull,
      );
      expect(
        DeepLinkService.extractProductId(
          Uri.parse('https://vjy-p.github.io/gifting/product'),
        ),
        isNull,
      );
      expect(
        DeepLinkService.extractProductId(
          Uri.parse('https://vjy-p.github.io/gifting/catalogue'),
        ),
        isNull,
      );
    });
  });

  group('DeepLinkService lifecycle', () {
    test('queues cold start link until app is ready and authenticated', () async {
      final controller = StreamController<Uri>.broadcast();
      final navigatedIds = <String>[];

      final service = DeepLinkService.test(
        getInitialLink: () async => Uri.parse(
          'https://vjy-p.github.io/gifting/product/Copper-Water-Bottle/8cf6f9a6-5d96-418d-a67a-17050bddb777',
        ),
        uriStream: controller.stream,
        onNavigateToProduct: navigatedIds.add,
      );

      await service.initialize();
      expect(navigatedIds, isEmpty);
      expect(
        service.pendingProductId,
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );

      // Simulate splash finishing unauthenticated -> login screen
      service.markAppReady(isAuthenticated: false);
      await Future<void>.delayed(Duration.zero);
      expect(navigatedIds, isEmpty);
      expect(
        service.pendingProductId,
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );

      // Simulate user logging in -> home screen -> consume pending link
      service.markAppReady(isAuthenticated: true);
      await Future<void>.delayed(Duration.zero);
      expect(navigatedIds, ['8cf6f9a6-5d96-418d-a67a-17050bddb777']);
      expect(service.pendingProductId, isNull);

      await service.dispose();
      await controller.close();
    });

    test('handles warm stream links and deduplicates initial replay', () async {
      final controller = StreamController<Uri>.broadcast();
      final navigatedIds = <String>[];
      final notifications = <(String, String)>[];

      final initialUri = Uri.parse(
        'https://vjy-p.github.io/gifting/product/Copper-Bottle/p-1',
      );
      final service = DeepLinkService.test(
        getInitialLink: () async => initialUri,
        uriStream: controller.stream,
        onNavigateToProduct: navigatedIds.add,
        onNotify: (title, msg) => notifications.add((title, msg)),
      );

      await service.initialize();
      // Duplicate emission from stream right after getInitialLink
      controller.add(initialUri);
      service.markAppReady(isAuthenticated: true);
      await Future<void>.delayed(Duration.zero);

      expect(navigatedIds, ['p-1']);

      // Warm link for a different product navigates immediately
      controller.add(
        Uri.parse('https://vjy-p.github.io/gifting/product/Bamboo-Bottle/p-2'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(navigatedIds, ['p-1', 'p-2']);

      // Logout resets readiness and auth
      service.resetOnLogout();
      expect(service.isAppReady, false);
      expect(service.isAuthenticated, false);

      // Warm link while ready but unauthenticated notifies & queues
      service.markAppReady(isAuthenticated: false);
      controller.add(
        Uri.parse('https://vjy-p.github.io/gifting/product/Diary/p-3'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(notifications.length, 1);
      expect(service.pendingProductId, 'p-3');

      await service.dispose();
      await controller.close();
    });

    test('queues and opens order deep links across auth boundary', () async {
      final controller = StreamController<Uri>.broadcast();
      final targets = <DeepLinkTarget>[];

      final service = DeepLinkService.test(
        getInitialLink: () async => Uri.parse(
          'https://vjy-p.github.io/gifting/order/ORD-77/ord-doc-77',
        ),
        uriStream: controller.stream,
        onNavigateToTarget: targets.add,
      );

      await service.initialize();
      expect(service.pendingOrderId, 'ord-doc-77');
      expect(targets, isEmpty);

      service.markAppReady(isAuthenticated: true);
      await Future<void>.delayed(Duration.zero);
      expect(targets.length, 1);
      expect(targets.first.type, DeepLinkTargetType.order);
      expect(targets.first.id, 'ord-doc-77');
      expect(service.pendingOrderId, isNull);

      controller.add(Uri.parse('https://vjy-p.github.io/gifting/orders'));
      await Future<void>.delayed(Duration.zero);
      expect(targets.length, 2);
      expect(targets.last.type, DeepLinkTargetType.orders);

      await service.dispose();
      await controller.close();
    });
  });

  group('ProductServices.findInitialProductById', () {
    test('finds initial product by id and slug with fallback price', () {
      final byId = ProductServices.findInitialProductById(
        '8cf6f9a6-5d96-418d-a67a-17050bddb777',
      );
      expect(byId, isNotNull);
      expect(byId!.name, 'Copper Water Bottle');
      expect(byId.price, 450);

      final bySlug = ProductServices.findInitialProductById(
        'copper-water-bottle',
      );
      expect(bySlug, isNotNull);
      expect(bySlug!.id, '8cf6f9a6-5d96-418d-a67a-17050bddb777');

      expect(ProductServices.findInitialProductById('does-not-exist'), isNull);
    });
  });

  group('ProductDetailsScreen deep link navigation', () {
    testWidgets(
      'navigating to AppRoutes.productDetails with productId loads product',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: AppRoutes.home,
            getPages: [
              GetPage(
                name: AppRoutes.home,
                page: () => const Scaffold(body: Text('Home Placeholder')),
              ),
              AppPages.pages.firstWhere(
                (p) => p.name == AppRoutes.productDetails,
              ),
            ],
          ),
        );

        await tester.pump();
        expect(find.text('Home Placeholder'), findsOneWidget);

        Get.toNamed(
          AppRoutes.productDetails,
          arguments: {
            'productId': '8cf6f9a6-5d96-418d-a67a-17050bddb777',
            'tag': 'deeplink_widget_test_1',
          },
          preventDuplicates: false,
        );

        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Copper Water Bottle'), findsOneWidget);
        expect(find.text('450 / unit'), findsOneWidget);

        // Navigating again while already on ProductDetailsScreen replaces cleanly
        Get.offNamed(
          AppRoutes.productDetails,
          arguments: {
            'productId': '533eff4b-5a88-43bd-9fe0-aee679d32269',
            'tag': 'deeplink_widget_test_1b',
          },
          preventDuplicates: false,
        );

        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Insulated Coffee Tumbler'), findsOneWidget);
        expect(find.text('650 / unit'), findsOneWidget);
      },
    );

    testWidgets(
      'navigating with unknown productId shows not-found fallback UI',
      (tester) async {
        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: AppRoutes.home,
            getPages: [
              GetPage(
                name: AppRoutes.home,
                page: () => const Scaffold(body: Text('Home Placeholder')),
              ),
              AppPages.pages.firstWhere(
                (p) => p.name == AppRoutes.productDetails,
              ),
            ],
          ),
        );

        await tester.pump();

        Get.toNamed(
          AppRoutes.productDetails,
          arguments: {
            'productId': 'unknown-product-id',
            'tag': 'deeplink_widget_test_2',
          },
          preventDuplicates: false,
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Product not found.'), findsOneWidget);
        expect(find.text('Browse Catalogue'), findsOneWidget);
      },
    );

    testWidgets(
      'deep link resets intermediate routes back to Home before opening product',
      (tester) async {
        final service = DeepLinkService.test(
          getInitialLink: () async => null,
          uriStream: const Stream<Uri>.empty(),
        );

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: AppRoutes.home,
            getPages: [
              GetPage(
                name: AppRoutes.home,
                page: () => const Scaffold(body: Text('Home Placeholder')),
              ),
              GetPage(
                name: AppRoutes.cart,
                page: () => const Scaffold(body: Text('Cart Placeholder')),
              ),
              AppPages.pages.firstWhere(
                (p) => p.name == AppRoutes.productDetails,
              ),
            ],
          ),
        );

        await tester.pump();
        service.markAppReady(isAuthenticated: true);

        // Push an intermediate route (Cart) onto Home
        Get.toNamed(AppRoutes.cart);
        await tester.pumpAndSettle();
        expect(find.text('Cart Placeholder'), findsOneWidget);

        // Incoming deep link resets intermediate route (Cart) and opens Product
        final link = CommonServices().buildProductDeepLink(
          ProductModel(
            id: '8cf6f9a6-5d96-418d-a67a-17050bddb777',
            name: 'Copper Water Bottle',
            category: 'Drinkware',
            price: 450,
            description: 'Desc',
          ),
        );
        service.handleIncomingUri(Uri.parse(link));
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Copper Water Bottle'), findsOneWidget);
        expect(service.pendingProductId, isNull);

        // Going back returns directly to Home, not Cart
        Get.back();
        await tester.pumpAndSettle();
        expect(find.text('Home Placeholder'), findsOneWidget);
      },
    );

    testWidgets(
      'order deep link resets intermediate routes back to Home and opens order details',
      (tester) async {
        final orderController = Get.put(OrderController());
        final sampleOrder = OrderModel(
          id: 'ord-doc-101',
          orderId: 'ord-doc-101',
          orderNumber: 'ORD-101',
          userId: 'user-1',
          userEmail: 'buyer@example.com',
          itemCount: 1,
          totalAmount: 900,
          amountInPaise: 90000,
          currency: 'INR',
          paymentStatus: 'paid',
          status: OrderStatus.processing,
          orderStatus: 'processing',
          items: const [
            OrderItemModel(
              id: 'p1',
              name: 'Copper Water Bottle',
              quantity: 2,
              minPrice: 450,
            ),
          ],
          createdAt: DateTime(2026, 12, 1),
        );
        orderController.orders.add(sampleOrder);

        final service = DeepLinkService.test(
          getInitialLink: () async => null,
          uriStream: const Stream<Uri>.empty(),
        );

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: AppRoutes.home,
            getPages: [
              GetPage(
                name: AppRoutes.home,
                page: () => const Scaffold(body: Text('Home Placeholder')),
              ),
              GetPage(
                name: AppRoutes.cart,
                page: () => const Scaffold(body: Text('Cart Placeholder')),
              ),
              AppPages.pages.firstWhere(
                (p) => p.name == AppRoutes.orderDetails,
              ),
            ],
          ),
        );

        await tester.pump();
        service.markAppReady(isAuthenticated: true);

        Get.toNamed(AppRoutes.cart);
        await tester.pumpAndSettle();
        expect(find.text('Cart Placeholder'), findsOneWidget);

        final link = CommonServices().buildOrderDeepLink(sampleOrder);
        service.handleIncomingUri(Uri.parse(link));
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('#ORD-101'), findsWidgets);
        expect(find.text('Copper Water Bottle'), findsOneWidget);
        expect(service.pendingOrderId, isNull);

        Get.back();
        await tester.pumpAndSettle();
        expect(find.text('Home Placeholder'), findsOneWidget);
      },
    );
  });

  group('Clean path deep link routing', () {
    test(
      'route observer intercepts in-tab browser path changes for deep links',
      () async {
        final targets = <DeepLinkTarget>[];
        final service = DeepLinkService.test(
          getInitialLink: () async => null,
          uriStream: const Stream<Uri>.empty(),
          attachRouteObserver: true,
          onNavigateToTarget: targets.add,
        );

        await service.initialize();
        service.markAppReady(isAuthenticated: true);

        final handledProduct = await WidgetsBinding.instance.handlePushRoute(
          '/product/Copper-Water-Bottle/8cf6f9a6-5d96-418d-a67a-17050bddb777',
        );
        expect(handledProduct, isTrue);
        expect(targets.length, 1);
        expect(targets.first.type, DeepLinkTargetType.product);
        expect(targets.first.id, '8cf6f9a6-5d96-418d-a67a-17050bddb777');

        final handledNonDeepLink = await WidgetsBinding.instance.handlePushRoute(
          '/home',
        );
        expect(handledNonDeepLink, isFalse);
        expect(targets.length, 1);

        await service.dispose();
      },
    );

    testWidgets(
      'AppPages productDetails decodes encoded id query parameter',
      (tester) async {
        final encodedId = CommonServices.encodeProductId(
          '8cf6f9a6-5d96-418d-a67a-17050bddb777',
        );

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: AppRoutes.home,
            getPages: [
              GetPage(
                name: AppRoutes.home,
                page: () => const Scaffold(body: Text('Home Placeholder')),
              ),
              AppPages.pages.firstWhere(
                (p) => p.name == AppRoutes.productDetails,
              ),
            ],
          ),
        );
        await tester.pump();

        Get.toNamed('${AppRoutes.productDetails}?id=$encodedId');
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Copper Water Bottle'), findsOneWidget);
      },
    );
  });
}
