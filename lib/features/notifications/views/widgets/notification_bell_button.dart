import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:gifting/app/routes/app_routes.dart';
import 'package:gifting/features/notifications/controllers/notification_controller.dart';

class NotificationBellButton extends StatelessWidget {
  final Color? color;
  final double iconSize;
  final bool isFromBar;
  final bool isFromActiveBar;

  const NotificationBellButton({
    super.key,
    this.color,
    this.iconSize = 22,
    this.isFromBar = false,
    this.isFromActiveBar = false,
  });

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<NotificationController>()
        ? Get.find<NotificationController>()
        : Get.put(NotificationController(), permanent: true);

    return Obx(() {
      final count = controller.unreadCount.value;

      return SizedBox(
        height: 26,
        width: 26,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            IconButton(
              style: const ButtonStyle(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              tooltip: 'Notifications',
              iconSize: 24,
              icon: Icon(
                isFromActiveBar
                    ? Icons.notifications
                    : isFromBar
                    ? Icons.notifications_outlined
                    : count > 0
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_outlined,
                color: isFromActiveBar
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.6),
                size: iconSize,
              ),
              onPressed: isFromActiveBar || isFromBar
                  ? null
                  : () {
                      Get.toNamed(AppRoutes.notifications);
                    },
            ),
            if (count > 0)
              Positioned(
                top: 0,
                right: 0,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444), // Vibrant Red
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Center(
                      child: Text(
                        count > 99 ? '99+' : '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }
}
