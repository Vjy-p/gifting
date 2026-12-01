import 'dart:developer';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:gifting/core/services/common_services.dart';
import 'package:gifting/core/services/deep_link_service.dart';
import 'package:gifting/features/authentication/controllers/auth_controller.dart';
import 'package:gifting/features/authentication/views/login_screen.dart';
import 'package:gifting/features/authentication/views/signup_screen.dart';
import 'package:gifting/features/cart/controllers/cart_controller.dart';
import 'package:gifting/features/cart/views/cart_screen.dart';
import 'package:gifting/features/catalogue/views/catalogue_screen.dart';
import 'package:gifting/features/enquiries/controllers/enquiry_controller.dart';
import 'package:gifting/features/enquiries/views/create_enquiry_screen.dart';
import 'package:gifting/features/enquiries/views/enquiry_screen.dart';
import 'package:gifting/features/home/views/home_screen.dart';
import 'package:gifting/features/notifications/controllers/notification_controller.dart';
import 'package:gifting/features/notifications/views/notifications_screen.dart';
import 'package:gifting/features/order/controllers/order_controller.dart';
import 'package:gifting/features/order/views/order_details_screen.dart';
import 'package:gifting/features/order/views/order_screen.dart';
import 'package:gifting/features/payment/controllers/payment_controller.dart';
import 'package:gifting/features/payment/views/screens/payments_history_screen.dart';
import 'package:gifting/features/products/controllers/product_details_controller.dart';
import 'package:gifting/features/products/views/product_details_screen.dart';
import 'package:gifting/features/profile/controllers/profile_controller.dart';
import 'package:gifting/features/profile/views/edit_profile_screen.dart';
import 'package:gifting/features/profile/views/profile_dashboard_screen.dart';
import 'package:gifting/features/splash/views/splash_screen.dart';
import 'package:gifting/features/support/controller/support_controller.dart';
import 'package:gifting/features/support/views/support_screen.dart';

import '../../features/catalogue/controllers/catalogue_controller.dart';
import '../../features/products/models/product_model.dart';
import 'app_routes.dart';

class _DeepLinkBootMiddleware extends GetMiddleware {
  _DeepLinkBootMiddleware();

  @override
  RouteSettings? redirect(String? route) {
    if (DeepLinkService.instance.isInitialized &&
        !DeepLinkService.instance.isAppReady &&
        route != AppRoutes.landingPage) {
      return const RouteSettings(name: AppRoutes.landingPage);
    }
    return null;
  }
}

class _UnknownRouteMiddleware extends GetMiddleware {
  _UnknownRouteMiddleware();

  @override
  RouteSettings? redirect(String? route) {
    if (DeepLinkService.instance.isInitialized &&
        DeepLinkService.instance.isAppReady) {
      return RouteSettings(
        name: DeepLinkService.instance.isAuthenticated
            ? AppRoutes.home
            : AppRoutes.login,
      );
    }
    return null;
  }
}

class AppPages {
  AppPages._();

  static final List<GetMiddleware> _bootMiddlewares = [
    _DeepLinkBootMiddleware(),
  ];

  static final unknownRoute = GetPage(
    name: AppRoutes.landingPage,
    page: () => const SplashScreen(),
    middlewares: [_UnknownRouteMiddleware()],
    binding: BindingsBuilder(() {
      Get.lazyPut<AuthController>(() => AuthController());
    }),
  );

  static final pages = <GetPage>[
    GetPage(
      name: AppRoutes.landingPage,
      page: () => const SplashScreen(),
      binding: BindingsBuilder(() {
        Get.lazyPut<AuthController>(() => AuthController());
      }),
    ),
    GetPage(
      name: AppRoutes.login,
      page: () => const LoginScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        Get.lazyPut<AuthController>(() => AuthController());
      }),
    ),
    GetPage(
      name: AppRoutes.signup,
      page: () => const SignupScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        Get.lazyPut<AuthController>(() => AuthController());
      }),
    ),
    GetPage(
      name: AppRoutes.home,
      page: () => const HomeScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        Get.lazyPut<AuthController>(() => AuthController());
        Get.lazyPut<CatalogueController>(() => CatalogueController());
        Get.lazyPut<EnquiryController>(() => EnquiryController());
      }),
    ),
    GetPage(
      name: AppRoutes.enquiry,
      page: () => const EnquiryScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        Get.lazyPut<AuthController>(() => AuthController());
        Get.lazyPut<CatalogueController>(() => CatalogueController());
        Get.lazyPut<EnquiryController>(() => EnquiryController());
      }),
    ),
    GetPage(
      name: AppRoutes.order,
      page: () => const OrderScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<OrderController>()) {
          Get.lazyPut<OrderController>(() => OrderController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.orderDetails,
      page: () => const OrderDetailsScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<OrderController>()) {
          Get.lazyPut<OrderController>(() => OrderController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.productDetails,
      page: () => const ProductDetailsScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        final args = Get.arguments;
        ProductModel? product;
        String? productId;
        String? tag;

        if (args is ProductModel) {
          product = args;
        } else if (args is String && args.isNotEmpty) {
          productId = args;
        } else if (args is Map) {
          if (args['product'] is ProductModel) {
            product = args['product'] as ProductModel;
          }
          if (args['productId'] != null) {
            productId = args['productId'].toString();
          } else if (args['id'] != null) {
            productId = args['id'].toString();
          }
          if (args['tag'] is String) {
            tag = args['tag'] as String;
          }
        }

        final rawParamId = Get.parameters['id'] ?? Get.parameters['productId'];
        if (productId == null &&
            rawParamId != null &&
            rawParamId.trim().isNotEmpty) {
          productId = CommonServices.decodeDeepLinkId(rawParamId);
        }

        Get.lazyPut<ProductDetailsController>(
          () => ProductDetailsController(
            product: product,
            productId: productId,
          ),
          tag: tag,
        );
      }),
    ),
    GetPage(
      name: AppRoutes.cart,
      page: () => const CartScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<CartController>()) {
          Get.lazyPut<CartController>(() => CartController(), fenix: true);
        }
        if (!Get.isRegistered<PaymentController>()) {
          Get.lazyPut<PaymentController>(
            () => PaymentController(),
            fenix: true,
          );
        }
      }),
    ),
    GetPage(
      name: AppRoutes.createEnquiry,
      page: () => const CreateEnquiryScreen(),
      middlewares: _bootMiddlewares,
      arguments: Get.arguments,
      binding: BindingsBuilder(() {
        final args = Get.arguments == null
            ? null
            : Get.arguments as Map<String, dynamic>;
        log('args $args');
        Get.lazyPut<EnquiryController>(() => EnquiryController());
      }),
    ),
    GetPage(
      name: AppRoutes.catalogue,
      page: () => const CatalogueScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<CatalogueController>()) {
          Get.lazyPut<CatalogueController>(() => CatalogueController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.support,
      page: () => const SupportScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<SupportController>()) {
          Get.lazyPut<SupportController>(() => SupportController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.paymentHistory,
      page: () => const PaymentsHistoryScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<PaymentController>()) {
          Get.lazyPut<PaymentController>(() => PaymentController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.notifications,
      page: () => const NotificationsScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<NotificationController>()) {
          Get.lazyPut<NotificationController>(() => NotificationController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.profile,
      page: () => const ProfileDashboardScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<ProfileController>()) {
          Get.lazyPut<ProfileController>(() => ProfileController());
        }
      }),
    ),
    GetPage(
      name: AppRoutes.editProfile,
      page: () => const EditProfileScreen(),
      middlewares: _bootMiddlewares,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<ProfileController>()) {
          Get.lazyPut<ProfileController>(() => ProfileController());
        }
      }),
    ),
  ];
}
