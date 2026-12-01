import 'package:gifting/features/payment/services/razorpay_web_types.dart';

/// Non-web stub for ensuring the Razorpay Web Checkout JS SDK is loaded.
Future<bool> ensureRazorpayWebSdkLoaded() async => false;

/// Non-web stub for opening Razorpay Web Checkout.
void openRazorpayWebCheckout({
  required Map<String, dynamic> options,
  required void Function(RazorpayWebSuccess response) onSuccess,
  required void Function(RazorpayWebError error) onFailure,
  required void Function() onCancelled,
}) {
  onFailure(
    const RazorpayWebError(
      code: 'UNSUPPORTED_PLATFORM',
      description: 'Razorpay Web Checkout is only supported on web platforms.',
      reason: 'unsupported_platform',
    ),
  );
}
