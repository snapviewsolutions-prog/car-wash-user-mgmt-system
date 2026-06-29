import 'package:flutter_app/domain/entities/job.dart';
import 'package:flutter_app/domain/entities/payment_method.dart';

class PaymentValidationResult {
  const PaymentValidationResult.success({
    required this.paymentMethod,
    required this.amountPaid,
    this.cashAmount,
    this.upiAmount,
  }) : error = null;

  const PaymentValidationResult.failure(this.error)
      : paymentMethod = null,
        amountPaid = null,
        cashAmount = null,
        upiAmount = null;

  final String? error;
  final String? paymentMethod;
  final num? amountPaid;
  final num? cashAmount;
  final num? upiAmount;

  bool get isSuccess => error == null;
}

enum PaymentSheetMode { cash, upi, split }

PaymentValidationResult validatePaymentInput({
  required PaymentSheetMode mode,
  required String amountText,
  required String cashText,
  required String upiText,
}) {
  num? parseAmount(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return num.tryParse(trimmed);
  }

  final amount = parseAmount(amountText);
  if (amount == null || amount <= 0) {
    return const PaymentValidationResult.failure(
      'Enter a valid amount to pay.',
    );
  }

  final paymentMethod = switch (mode) {
    PaymentSheetMode.cash => PaymentMethod.cash,
    PaymentSheetMode.upi => PaymentMethod.upi,
    PaymentSheetMode.split => PaymentMethod.upiCash,
  };

  num? cashAmount;
  num? upiAmount;

  if (mode == PaymentSheetMode.split) {
    cashAmount = parseAmount(cashText);
    upiAmount = parseAmount(upiText);
    if (cashAmount == null ||
        upiAmount == null ||
        cashAmount <= 0 ||
        upiAmount <= 0) {
      return const PaymentValidationResult.failure(
        'Enter both cash and UPI amounts.',
      );
    }
    if ((cashAmount + upiAmount - amount).abs() >= 0.01) {
      return PaymentValidationResult.failure(
        'Cash and UPI amounts must add up to ₹${amount.toString()}.',
      );
    }
  }

  return PaymentValidationResult.success(
    paymentMethod: paymentMethod,
    amountPaid: amount,
    cashAmount: cashAmount,
    upiAmount: upiAmount,
  );
}

bool jobHasFixedPrice(num? price) => price != null && price > 0;

/// Suggested total when every job has a fixed price; otherwise null.
num? suggestedTotalForJobs(List<Job> jobs) {
  if (jobs.isEmpty) {
    return null;
  }
  num total = 0;
  for (final job in jobs) {
    final price = job.price;
    if (!jobHasFixedPrice(price)) {
      return null;
    }
    total += price!;
  }
  return total;
}

class JobPaymentAllocation {
  const JobPaymentAllocation({
    required this.jobId,
    required this.amountPaid,
    this.cashAmount,
    this.upiAmount,
  });

  final String jobId;
  final num amountPaid;
  final num? cashAmount;
  final num? upiAmount;
}

List<JobPaymentAllocation> allocatePaymentAcrossJobs({
  required List<Job> jobs,
  required num amountPaid,
  num? cashAmount,
  num? upiAmount,
}) {
  if (jobs.isEmpty) {
    return const [];
  }

  final weights = jobs
      .map((job) => jobHasFixedPrice(job.price) ? job.price!.toDouble() : 1.0)
      .toList();
  final totalWeight = weights.reduce((a, b) => a + b);

  final allocations = <JobPaymentAllocation>[];
  var remainingAmount = amountPaid;
  num? remainingCash = cashAmount;
  num? remainingUpi = upiAmount;

  for (var i = 0; i < jobs.length; i++) {
    final isLast = i == jobs.length - 1;
    final share = isLast
        ? remainingAmount
        : _roundMoney(amountPaid * weights[i] / totalWeight);
    remainingAmount = _roundMoney(remainingAmount - share);

    num? jobCash;
    num? jobUpi;
    if (cashAmount != null && upiAmount != null) {
      jobCash = isLast
          ? remainingCash
          : _roundMoney(cashAmount * weights[i] / totalWeight);
      jobUpi = isLast ? remainingUpi : _roundMoney(share - (jobCash ?? 0));
      remainingCash = remainingCash == null || jobCash == null
          ? null
          : _roundMoney(remainingCash - jobCash);
      remainingUpi =
          remainingUpi == null || jobUpi == null ? null : _roundMoney(remainingUpi - jobUpi);
    }

    allocations.add(
      JobPaymentAllocation(
        jobId: jobs[i].jobId,
        amountPaid: share,
        cashAmount: jobCash,
        upiAmount: jobUpi,
      ),
    );
  }

  return allocations;
}

num _roundMoney(num value) => (value * 100).round() / 100;
