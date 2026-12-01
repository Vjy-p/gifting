/// Payment success payload returned by Razorpay Web Checkout (`checkout.js`).
class RazorpayWebSuccess {
  const RazorpayWebSuccess({
    required this.paymentId,
    this.orderId,
    this.signature,
  });

  final String paymentId;
  final String? orderId;
  final String? signature;
}

/// Payment failure payload returned by Razorpay Web Checkout (`checkout.js`).
class RazorpayWebError {
  const RazorpayWebError({
    this.code,
    this.description,
    this.source,
    this.step,
    this.reason,
    this.paymentId,
    this.orderId,
  });

  final String? code;
  final String? description;
  final String? source;
  final String? step;
  final String? reason;
  final String? paymentId;
  final String? orderId;
}
