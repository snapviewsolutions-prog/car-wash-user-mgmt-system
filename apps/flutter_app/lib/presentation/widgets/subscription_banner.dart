import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/subscription.dart';

class SubscriptionBanner extends StatelessWidget {
  const SubscriptionBanner({
    required this.subscription,
    super.key,
  });

  final Subscription subscription;

  @override
  Widget build(BuildContext context) {
    if (subscription.isExpired || subscription.isSuspended) {
      return MaterialBanner(
        backgroundColor: Theme.of(context).colorScheme.errorContainer,
        content: Text(
          subscription.isSuspended
              ? 'Subscription suspended. Contact SnapView to renew.'
              : 'Subscription expired. Contact SnapView to renew.',
        ),
        actions: const [SizedBox.shrink()],
      );
    }

    if (!subscription.showRenewalWarning) {
      return const SizedBox.shrink();
    }

    final expiresLabel = subscription.expiresAt == null
        ? 'soon'
        : DateFormat.yMMMd().format(DateTime.parse(subscription.expiresAt!).toLocal());

    return MaterialBanner(
      backgroundColor: Theme.of(context).colorScheme.tertiaryContainer,
      content: Text(
        'Subscription (${subscription.plan}) renews or expires on $expiresLabel. '
        'Contact SnapView if you need to renew.',
      ),
      actions: const [SizedBox.shrink()],
    );
  }
}
