import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:gifting/features/payment/services/razorpay_web_types.dart';

const String _razorpayCheckoutScriptUrl =
    'https://checkout.razorpay.com/v1/checkout.js';

@JS('Razorpay')
extension type _JSRazorpay._(JSObject _) implements JSObject {
  external factory _JSRazorpay(JSObject options);
  external void open();
  external void on(String event, JSFunction handler);
}

Completer<bool>? _scriptLoadCompleter;

bool _isRazorpayLoaded() {
  final rzp = globalContext.getProperty<JSAny?>('Razorpay'.toJS);
  return rzp != null && !rzp.isUndefinedOrNull;
}

String? _readString(JSObject? obj, String property) {
  if (obj == null || obj.isUndefinedOrNull) return null;
  final val = obj.getProperty<JSAny?>(property.toJS);
  if (val == null || val.isUndefinedOrNull) return null;
  return val.dartify()?.toString();
}

String? _getScriptState(JSObject script) {
  final datasetAny = script.getProperty<JSAny?>('dataset'.toJS);
  if (datasetAny == null || datasetAny.isUndefinedOrNull) return null;
  return _readString(datasetAny as JSObject, 'rzpState');
}

void _removeScriptElement(JSObject script) {
  try {
    script.callMethod<JSAny?>('remove'.toJS);
  } catch (_) {}
}

/// Ensures `https://checkout.razorpay.com/v1/checkout.js` is loaded on `window`.
Future<bool> ensureRazorpayWebSdkLoaded() async {
  if (_isRazorpayLoaded()) {
    return true;
  }

  if (_scriptLoadCompleter != null && !_scriptLoadCompleter!.isCompleted) {
    return _scriptLoadCompleter!.future;
  }

  final completer = Completer<bool>();
  _scriptLoadCompleter = completer;

  void finish(bool loaded) {
    if (!loaded && identical(_scriptLoadCompleter, completer)) {
      _scriptLoadCompleter = null;
    }
    if (!completer.isCompleted) {
      completer.complete(loaded);
    }
  }

  try {
    final document = globalContext.getProperty<JSObject?>('document'.toJS);
    if (document == null || document.isUndefinedOrNull) {
      finish(false);
    } else {
      // If the script tag from web/index.html is already present and hasn't
      // already errored, wait for it instead of injecting a duplicate tag.
      var existingScript = document.callMethod<JSObject?>(
        'querySelector'.toJS,
        'script[src*="checkout.razorpay.com/v1/checkout.js"]'.toJS,
      );

      if (existingScript != null &&
          !existingScript.isUndefinedOrNull &&
          _getScriptState(existingScript) == 'error') {
        _removeScriptElement(existingScript);
        existingScript = null;
      }

      if (existingScript != null && !existingScript.isUndefinedOrNull) {
        final scriptRef = existingScript;
        scriptRef.callMethod<JSAny?>(
          'addEventListener'.toJS,
          'load'.toJS,
          (() {
            final loaded = _isRazorpayLoaded();
            if (!loaded) _removeScriptElement(scriptRef);
            finish(loaded);
          }).toJS,
        );
        scriptRef.callMethod<JSAny?>(
          'addEventListener'.toJS,
          'error'.toJS,
          (() {
            _removeScriptElement(scriptRef);
            finish(false);
          }).toJS,
        );

        // Cover the race where the script finished loading right before
        // listeners were attached.
        Future<void>.delayed(const Duration(milliseconds: 200), () {
          if (_isRazorpayLoaded()) {
            finish(true);
          } else if (_getScriptState(scriptRef) == 'error') {
            _removeScriptElement(scriptRef);
            finish(false);
          }
        });
        Future<void>.delayed(const Duration(seconds: 8), () {
          final loaded = _isRazorpayLoaded();
          if (!loaded) _removeScriptElement(scriptRef);
          finish(loaded);
        });
      } else {
        final script = document.callMethod<JSObject>(
          'createElement'.toJS,
          'script'.toJS,
        );
        script.setProperty('src'.toJS, _razorpayCheckoutScriptUrl.toJS);
        script.setProperty('async'.toJS, true.toJS);
        script.setProperty(
          'onload'.toJS,
          (() {
            final loaded = _isRazorpayLoaded();
            if (!loaded) _removeScriptElement(script);
            finish(loaded);
          }).toJS,
        );
        script.setProperty(
          'onerror'.toJS,
          (() {
            _removeScriptElement(script);
            finish(false);
          }).toJS,
        );

        final parent =
            document.getProperty<JSObject?>('head'.toJS) ??
            document.getProperty<JSObject?>('body'.toJS);
        if (parent == null || parent.isUndefinedOrNull) {
          finish(false);
        } else {
          parent.callMethod<JSAny?>('appendChild'.toJS, script);
          Future<void>.delayed(const Duration(seconds: 10), () {
            final loaded = _isRazorpayLoaded();
            if (!loaded) _removeScriptElement(script);
            finish(loaded);
          });
        }
      }
    }
  } catch (_) {
    finish(false);
  }

  return completer.future;
}

/// Opens the Razorpay Standard Web Checkout modal using `checkout.js`.
void openRazorpayWebCheckout({
  required Map<String, dynamic> options,
  required void Function(RazorpayWebSuccess response) onSuccess,
  required void Function(RazorpayWebError error) onFailure,
  required void Function() onCancelled,
}) {
  var settled = false;
  RazorpayWebError? lastError;

  try {
    final jsOptions = options.jsify() as JSObject;

    jsOptions.setProperty(
      'handler'.toJS,
      ((JSAny? rawResponse) {
        if (settled) return;
        settled = true;
        final response =
            (rawResponse != null && !rawResponse.isUndefinedOrNull)
            ? rawResponse as JSObject
            : null;
        onSuccess(
          RazorpayWebSuccess(
            paymentId: _readString(response, 'razorpay_payment_id') ?? '',
            orderId: _readString(response, 'razorpay_order_id'),
            signature: _readString(response, 'razorpay_signature'),
          ),
        );
      }).toJS,
    );

    final existingModal = jsOptions.getProperty<JSAny?>('modal'.toJS);
    final modalObj =
        (existingModal != null && !existingModal.isUndefinedOrNull)
        ? existingModal as JSObject
        : JSObject();

    modalObj.setProperty(
      'ondismiss'.toJS,
      (() {
        if (settled) return;
        settled = true;
        if (lastError != null) {
          onFailure(lastError!);
        } else {
          onCancelled();
        }
      }).toJS,
    );
    jsOptions.setProperty('modal'.toJS, modalObj);

    final rzp = _JSRazorpay(jsOptions);

    // On web, Razorpay keeps the modal open for retries after payment.failed.
    // Record the error so if the user closes the modal instead of succeeding on
    // retry, ondismiss reports the failure rather than a user cancellation.
    rzp.on(
      'payment.failed',
      ((JSAny? rawResponse) {
        if (settled) return;
        final response =
            (rawResponse != null && !rawResponse.isUndefinedOrNull)
            ? rawResponse as JSObject
            : null;
        final errorAny = response?.getProperty<JSAny?>('error'.toJS);
        final errorObj =
            (errorAny != null && !errorAny.isUndefinedOrNull)
            ? errorAny as JSObject
            : null;
        final metaAny = errorObj?.getProperty<JSAny?>('metadata'.toJS);
        final metaObj =
            (metaAny != null && !metaAny.isUndefinedOrNull)
            ? metaAny as JSObject
            : null;

        lastError = RazorpayWebError(
          code: _readString(errorObj, 'code'),
          description: _readString(errorObj, 'description'),
          source: _readString(errorObj, 'source'),
          step: _readString(errorObj, 'step'),
          reason: _readString(errorObj, 'reason'),
          paymentId: _readString(metaObj, 'payment_id'),
          orderId: _readString(metaObj, 'order_id'),
        );
      }).toJS,
    );

    rzp.open();
  } catch (e) {
    if (!settled) {
      settled = true;
      onFailure(
        RazorpayWebError(
          code: 'OPEN_CHECKOUT_EXCEPTION',
          description: e.toString(),
          reason: 'exception',
        ),
      );
    }
  }
}
