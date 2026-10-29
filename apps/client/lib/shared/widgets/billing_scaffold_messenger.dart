import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:flutter/material.dart';

/// Routes [SnackBar]s to top-right toasts on desktop (Vyapar-style).
class BillingScaffoldMessenger extends ScaffoldMessenger {
  const BillingScaffoldMessenger({required super.child, super.key});

  @override
  ScaffoldMessengerState createState() => BillingScaffoldMessengerState();
}

class BillingScaffoldMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final feedback = normalizeBillingFeedbackSnackBar(snackBar);

    if (!AppPlatform.current.isDesktop) {
      return super.showSnackBar(
        feedback,
        snackBarAnimationStyle: snackBarAnimationStyle,
      );
    }

    hideCurrentSnackBar();

    final controller = _phantomSnackBarController(feedback);
    var phantomClosed = false;
    void closePhantom() {
      if (phantomClosed) return;
      phantomClosed = true;
      controller.close();
    }

    DesktopAppToast.showFromSnackBar(
      context,
      feedback,
      onClosed: closePhantom,
    );

    return controller;
  }

  @override
  void hideCurrentSnackBar({
    SnackBarClosedReason reason = SnackBarClosedReason.hide,
  }) {
    if (AppPlatform.current.isDesktop) {
      DesktopAppToast.dismiss();
    }
    super.hideCurrentSnackBar(reason: reason);
  }

  /// Invisible snack bar so callers still get a [ScaffoldFeatureController].
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
  _phantomSnackBarController(SnackBar source) {
    final width = MediaQuery.sizeOf(context).width;
    return super.showSnackBar(
      SnackBar(
        content: const SizedBox.shrink(),
        duration: source.duration,
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(left: width + 32),
        padding: EdgeInsets.zero,
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
    );
  }
}
