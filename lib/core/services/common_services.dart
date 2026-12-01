import 'dart:convert';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gifting/core/widgets/custom_toast.dart';
import 'package:gifting/features/order/models/order_model.dart';
import 'package:gifting/features/products/models/product_model.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class CommonServices {
  Future<void> openWhatsApp({
    String code = '+91',
    String phone = '9701779683',
    String? referenceCode,
    required List<ProductModel> products,
    String? qunatity,
  }) async {
    try {
      final mobileNumber = (code + phone).replaceAll(RegExp(r'[^0-9]'), '');

      var message = 'Hello, I am interested in this product\n';
      if (referenceCode != null && referenceCode.isNotEmpty) {
        message += '\nReference : $referenceCode';
      }

      for (final p in products) {
        message += '\nName : ${p.name}\nPrice : ${p.price}';
      }

      if (qunatity != null && qunatity.isNotEmpty) {
        message += '\nQuantity : $qunatity';
      }

      message += '\n\nPlease share more details';

      final encodedMessage = Uri.encodeComponent(message);

      // Direct WhatsApp scheme (opens app directly if installed)
      final nativeUri = Uri.parse(
        'whatsapp://send?phone=$mobileNumber&text=$encodedMessage',
      );
      // Web fallback link (wa.me)
      final webUri = Uri.parse(
        'https://wa.me/$mobileNumber?text=$encodedMessage',
      );

      bool launched = false;

      // 1. Try launching native WhatsApp app
      if (await canLaunchUrl(nativeUri)) {
        launched = await launchUrl(
          nativeUri,
          mode: LaunchMode.externalApplication,
        );
      }

      // 2. If native app didn't launch, try web link
      if (!launched) {
        if (await canLaunchUrl(webUri)) {
          launched = await launchUrl(
            webUri,
            mode: LaunchMode.externalApplication,
          );
        } else {
          // In case canLaunchUrl returned false due to package visibility restrictions
          try {
            launched = await launchUrl(
              webUri,
              mode: LaunchMode.externalApplication,
            );
          } catch (_) {
            launched = false;
          }
        }
      }

      if (!launched) {
        customToast(
          title: 'Unable to open WhatsApp',
          text: 'Please install WhatsApp or use the enquiry form.',
        );
      }
    } catch (e, stackTree) {
      customToast(
        title: 'Unable to open WhatsApp',
        text: 'Please try again or use the enquiry form.',
      );
      log('Error whatsapp $e ,$stackTree');
    }
  }

  static final RegExp _lowercaseUuidRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static const int _uuidTokenMagic = 0x50;

  static int _uuidChecksumNibble(List<int> uuidBytes) {
    int xor = 0;
    for (int i = 0; i < uuidBytes.length; i++) {
      xor ^= (uuidBytes[i] + i) & 0xFF;
    }
    return ((xor >> 4) ^ xor) & 0x0F;
  }

  static String _formatUuid(List<int> bytes) {
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  /// Encodes an entity ID into a compact URL-safe token.
  ///
  /// Lowercase UUIDs are packed as 17 binary bytes (23 Base64URL chars);
  /// other IDs use unpadded Base64URL of UTF-8 bytes.
  static String encodeDeepLinkId(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return '';

    if (_lowercaseUuidRegex.hasMatch(trimmed)) {
      final hex = trimmed.replaceAll('-', '');
      final uuidBytes = List<int>.generate(
        16,
        (i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16),
      );
      final header = _uuidTokenMagic | _uuidChecksumNibble(uuidBytes);
      return base64Url.encode([header, ...uuidBytes]).replaceAll('=', '');
    }

    return base64Url.encode(utf8.encode(trimmed)).replaceAll('=', '');
  }

  /// Decodes a compact deep link token back to the original entity ID.
  ///
  /// Supports compact 23-char binary UUID tokens, full Base64URL UTF-8 tokens,
  /// and plain unencoded IDs/slugs for backwards compatibility.
  static String decodeDeepLinkId(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';

    final unpadded = trimmed.replaceAll('=', '');
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(unpadded) ||
        unpadded.length % 4 == 1) {
      return trimmed;
    }

    try {
      final padded = unpadded.padRight((unpadded.length + 3) ~/ 4 * 4, '=');
      final bytes = base64Url.decode(padded);

      // 1. Compact binary UUID token (1 header byte + 16 UUID bytes = 23 chars)
      if (unpadded.length == 23 &&
          bytes.length == 17 &&
          (bytes[0] & 0xF0) == _uuidTokenMagic) {
        final uuidBytes = bytes.sublist(1);
        final reEncoded = base64Url.encode(bytes).replaceAll('=', '');
        if (reEncoded == unpadded &&
            (bytes[0] & 0x0F) == _uuidChecksumNibble(uuidBytes)) {
          return _formatUuid(uuidBytes);
        }
      }

      // 2. General UTF-8 Base64URL token
      final decoded = utf8.decode(bytes, allowMalformed: false);
      if (decoded.isEmpty || RegExp(r'[\x00-\x1F\x7F]').hasMatch(decoded)) {
        return trimmed;
      }

      final reEncoded = base64Url
          .encode(utf8.encode(decoded))
          .replaceAll('=', '');
      if (reEncoded != unpadded) {
        return trimmed;
      }

      return decoded;
    } catch (_) {
      return trimmed;
    }
  }

  /// Encodes [productId] into a compact URL-safe token.
  static String encodeProductId(String productId) =>
      encodeDeepLinkId(productId);

  /// Decodes a compact deep link token back to the original product ID.
  static String decodeProductId(String value) => decodeDeepLinkId(value);

  /// Encodes [orderId] into a compact URL-safe token.
  static String encodeOrderId(String orderId) => encodeDeepLinkId(orderId);

  /// Decodes a compact deep link token back to the original order ID.
  static String decodeOrderId(String value) => decodeDeepLinkId(value);

  static const String deepLinkBaseUrl = 'https://vjy-p.github.io/gifting/';

  /// Builds a unified deep link URL for sharing a product with an encoded ID.
  String buildProductDeepLink(ProductModel product) {
    final String path = product.name.isNotEmpty
        ? replaceSpecialCharacters(product.name.trim())
        : '';
    final encodedId = encodeProductId(product.id);
    final routeSuffix = path.isNotEmpty
        ? 'product/$path/$encodedId'
        : 'product/$encodedId';

    return '$deepLinkBaseUrl$routeSuffix';
  }

  /// Builds a unified deep link URL for sharing an order with an encoded ID.
  String buildOrderDeepLink(OrderModel order) {
    final String path = order.orderNumber.trim().isNotEmpty
        ? replaceSpecialCharacters(order.orderNumber.trim())
        : '';
    final encodedId = encodeOrderId(order.id);
    final routeSuffix = path.isNotEmpty
        ? 'order/$path/$encodedId'
        : 'order/$encodedId';

    return '$deepLinkBaseUrl$routeSuffix';
  }

  /// Shares a deep link for [order].
  Future<void> shareOrderLink({required OrderModel order}) async {
    final link = buildOrderDeepLink(order);
    log('order link $link');
    await _shareDeepLinkText(link: link, itemLabel: 'order');
  }

  /// Shares a deep link for [product].
  Future<void> shareLink({required ProductModel product}) async {
    final link = buildProductDeepLink(product);
    log('link to share $link');
    await _shareDeepLinkText(link: link, itemLabel: 'product');
  }

  Future<void> _shareDeepLinkText({
    required String link,
    required String itemLabel,
  }) async {
    try {
      final result = await SharePlus.instance.share(ShareParams(text: link));
      if (result.status == ShareResultStatus.success) {
        log('Successfully shared $itemLabel link');
      }
    } catch (e) {
      log("\ncan't share $itemLabel link $e");
      if (kIsWeb) {
        try {
          await Clipboard.setData(ClipboardData(text: link));
          customToast(
            title: 'Link copied',
            text: 'Link copied to clipboard.',
          );
          return;
        } catch (_) {}
      }
      customToast(title: 'Error', text: "Can't share $itemLabel link");
    }
  }

  String replaceSpecialCharacters(String input) {
    // Combined regex that preserves:
    // 1. English letters (a-z, A-Z)
    // 2. Digits (0-9)
    // 3. Hyphen (-) and slash (/)
    // 4. Indian language characters
    final preservedChars = RegExp(
      r'[^a-zA-Z0-9\-/'
      r'\u0900-\u097F'
      r'\u0C00-\u0C7F'
      r'\u0B80-\u0BFF'
      r'\u0980-\u09FF'
      r'\u0A80-\u0AFF'
      r'\u0C80-\u0CFF'
      r'\u0D00-\u0D7F'
      r']+',
      unicode: true,
    );

    // // Replace any sequence that doesn't match preservedChars with a single hyphen
    // String cleaned = input.replaceAllMapped(
    //     RegExp(
    //         r'[^a-zA-Z0-9\-/\u0900-\u097F\u0C00-\u0C7F\u0B80-\u0BFF\u0980-\u09FF\u0A80-\u0AFF\u0C80-\u0CFF\u0D00-\u0D7F]+'),
    //     (_) => '-');

    // // Remove leading/trailing hyphens
    // cleaned = cleaned.replaceAll(RegExp(r'^-|-$'), '');
    // Replace any unwanted sequence with a hyphen
    String cleaned = input.replaceAll(preservedChars, '-');

    // Collapse multiple hyphens to a single hyphen
    cleaned = cleaned.replaceAll(RegExp(r'-+'), '-');

    // Remove leading/trailing hyphens
    cleaned = cleaned.replaceAll(RegExp(r'^-+|-+$'), '');

    return cleaned;
  }
}
