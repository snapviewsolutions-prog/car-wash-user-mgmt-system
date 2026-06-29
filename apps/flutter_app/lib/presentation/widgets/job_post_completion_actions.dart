import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/utils/whatsapp_sent_store.dart';
import '../../domain/entities/job.dart';
import '../screens/jobs/job_detail_screen.dart';
import '../screens/jobs/job_queue_screen.dart';
import 'job_payment_bottom_sheet.dart';
import 'job_payment_logic.dart';

String _treatmentLabel(Job job) {
  final type = job.jobType?.trim();
  if (type != null && type.isNotEmpty) {
    return type;
  }
  return 'service';
}

/// Opens WhatsApp for the wash-started message when the job moves to a bay.
Future<void> notifyCustomerWashStartedIfNeeded(
  WidgetRef ref, {
  required Job job,
  BuildContext? context,
}) async {
  if (!job.isInProgress || await WhatsAppSentStore.wasStartSent(job.jobId)) {
    return;
  }

  await WhatsAppSentStore.markStartSent(job.jobId);

  try {
    final plate = job.displayPlate;
    final treatment = _treatmentLabel(job);
    final message =
        'Hi! Your vehicle $plate $treatment treatment has started. We will notify you when it is ready for pickup. Thank you for visiting us!';
    final notification = ref.read(notificationAdapterProvider);
    await notification.sendWhatsApp(
      message: message,
      phone: job.ownerPhone,
    );
  } catch (error) {
    await WhatsAppSentStore.clearStartSent(job.jobId);
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open WhatsApp: $error')),
      );
    }
  }
}

Future<void> sendJobStartedWhatsApp(
  WidgetRef ref, {
  required Job job,
}) =>
    notifyCustomerWashStartedIfNeeded(ref, job: job);

Future<void> sendJobWhatsApp(
  WidgetRef ref, {
  required Job job,
  required VoidCallback onSent,
}) async {
  final plate = job.displayPlate;
  final treatment = _treatmentLabel(job);
  final message =
      'Hi! Your vehicle $plate $treatment treatment is complete and ready for pickup. Thank you for visiting us!';
  final notification = ref.read(notificationAdapterProvider);
  await notification.sendWhatsApp(
    message: message,
    phone: job.ownerPhone,
  );
  await WhatsAppSentStore.markSent(job.jobId);
  onSent();
}

Future<void> collectJobPayment(
  BuildContext context,
  WidgetRef ref, {
  required Job job,
}) async {
  final dataStore = ref.read(dataStoreAdapterProvider);
  final vehicleJobs = await dataStore.listJobs(vehicleId: job.vehicleId);
  final awaiting = vehicleJobs
      .where((entry) => entry.isAwaitingPayment)
      .toList()
    ..sort((a, b) => (a.createdAt ?? '').compareTo(b.createdAt ?? ''));

  if (!context.mounted) {
    return;
  }

  final result = await showJobPaymentBottomSheet(
    context,
    ref: ref,
    job: job,
    vehicleJobs: awaiting.isEmpty ? [job] : awaiting,
  );
  if (!context.mounted || result == null) {
    return;
  }

  final refreshed = await dataStore.listJobs(vehicleId: job.vehicleId);
  final toPay = refreshed.where((entry) => entry.isAwaitingPayment).toList()
    ..sort((a, b) => (a.createdAt ?? '').compareTo(b.createdAt ?? ''));

  final targets = toPay.isNotEmpty
      ? toPay
      : (job.isAwaitingPayment ? [job] : const <Job>[]);

  if (targets.isEmpty) {
    await _refreshJobProviders(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment recorded. Job moved to history.')),
      );
    }
    return;
  }

  await _finalizePaidJobs(
    ref,
    jobs: targets,
    payment: result,
  );

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Payment recorded. Job moved to history.')),
    );
  }
}

Future<void> _refreshJobProviders(WidgetRef ref) async {
  ref.invalidate(liveQueueProvider);
  ref.invalidate(jobListProvider);
  await ref.read(liveQueueProvider.future);
  await ref.read(jobListProvider.future);
}

Future<void> markJobWashCompleted(WidgetRef ref, Job job) async {
  final dataStore = ref.read(dataStoreAdapterProvider);
  await dataStore.patchJob(job.jobId, status: 'AwaitingPayment');
  ref.invalidate(jobDetailProvider(job.jobId));
  await _refreshJobProviders(ref);
}

Future<void> _finalizePaidJobs(
  WidgetRef ref, {
  required List<Job> jobs,
  required JobPaymentResult payment,
}) async {
  final dataStore = ref.read(dataStoreAdapterProvider);
  final awaiting = jobs.where((job) => job.isAwaitingPayment).toList();
  if (awaiting.isEmpty) {
    await _refreshJobProviders(ref);
    return;
  }

  final allocations = allocatePaymentAcrossJobs(
    jobs: awaiting,
    amountPaid: payment.amountPaid,
    cashAmount: payment.cashAmount,
    upiAmount: payment.upiAmount,
  );

  for (final allocation in allocations) {
    await dataStore.patchJob(
      allocation.jobId,
      status: 'Completed',
      paymentMethod: payment.paymentMethod,
      amountPaid: allocation.amountPaid,
      cashAmount: allocation.cashAmount,
      upiAmount: allocation.upiAmount,
    );
  }

  for (final job in awaiting) {
    ref.invalidate(jobDetailProvider(job.jobId));
  }
  await _refreshJobProviders(ref);
}

class JobPostCompletionActions extends StatefulWidget {
  const JobPostCompletionActions({
    required this.job,
    required this.ref,
    super.key,
  });

  final Job job;
  final WidgetRef ref;

  @override
  State<JobPostCompletionActions> createState() => _JobPostCompletionActionsState();
}

class _JobPostCompletionActionsState extends State<JobPostCompletionActions> {
  bool _whatsappSent = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadWhatsAppState();
  }

  Future<void> _loadWhatsAppState() async {
    final sent = await WhatsAppSentStore.wasSent(widget.job.jobId);
    if (mounted) {
      setState(() => _whatsappSent = sent);
    }
  }

  Future<void> _onWhatsApp() async {
    if (_busy || _whatsappSent) {
      return;
    }
    setState(() => _busy = true);
    try {
      await sendJobWhatsApp(
        widget.ref,
        job: widget.job,
        onSent: () {
          if (mounted) {
            setState(() => _whatsappSent = true);
          }
        },
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open WhatsApp: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _onPayment() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await collectJobPayment(context, widget.ref, job: widget.job);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment failed: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy || _whatsappSent ? null : _onWhatsApp,
            icon: Icon(
              Icons.chat,
              color: _whatsappSent ? colorScheme.outline : const Color(0xFF25D366),
            ),
            label: Text(_whatsappSent ? 'WhatsApp sent' : 'WhatsApp'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : _onPayment,
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Payment'),
          ),
        ),
      ],
    );
  }
}
