import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../centers/center_service.dart';
import '../db/database.dart';
import '../patrons/loyalty_service.dart';
import '../patrons/patron_service.dart';
import 'job_types.dart';
import 'queue_service.dart';
import '../vehicles/vehicle_types.dart';

class JobService {
  JobService(this._connections, {LoyaltyService? loyalty, PatronService? patrons})
      : _loyalty = loyalty ?? LoyaltyService(_connections),
        _patrons = patrons ?? PatronService(_connections);

  final ConnectionHolder _connections;
  final LoyaltyService _loyalty;
  final PatronService _patrons;
  Connection get _db => _connections.connection;

  QueueService get _queue => QueueService(_connections);

  static const _statuses = {
    'Pending',
    'Queued',
    'InProgress',
    'AwaitingPayment',
    'Completed',
    'Cancelled',
  };

  static const _validTransitions = {
    'Pending': {'InProgress', 'Queued', 'Cancelled'},
    'Queued': {'InProgress', 'Cancelled'},
    'InProgress': {'AwaitingPayment', 'Cancelled'},
    'AwaitingPayment': {'Completed', 'Cancelled'},
    'Completed': <String>{},
    'Cancelled': <String>{},
  };

  static const _paymentMethods = {'Cash', 'UPI', 'UPI+Cash'};

  static const _jobColumns = '''
    job_id, enterprise_id, center_id, bay_id, vehicle_id, technician_id,
    status, price, vehicle_make, vehicle_model, vehicle_color, vehicle_type, job_type,
    requested_delivery_at, expected_delivery_at,
    payment_method, amount_paid, cash_amount, upi_amount,
    started_at, completed_at, cancelled_at, created_at
  ''';

  static const _jobColumnsWithPlate = '''
    j.job_id, j.enterprise_id, j.center_id, j.bay_id, j.vehicle_id, j.technician_id,
    j.status, j.price,
    COALESCE(v.make, j.vehicle_make) AS vehicle_make,
    COALESCE(v.model, j.vehicle_model) AS vehicle_model,
    COALESCE(v.color, j.vehicle_color) AS vehicle_color,
    COALESCE(v.vehicle_type, j.vehicle_type) AS vehicle_type,
    j.job_type,
    j.requested_delivery_at, j.expected_delivery_at,
    j.payment_method, j.amount_paid, j.cash_amount, j.upi_amount,
    j.started_at, j.completed_at, j.cancelled_at, j.created_at,
    v.registration_number, v.owner_phone, p.tier AS loyalty_tier
  ''';

  static const _jobJoins = '''
    FROM jobs j
    LEFT JOIN vehicles v
      ON v.vehicle_id = j.vehicle_id
     AND v.enterprise_id = j.enterprise_id
    LEFT JOIN patrons p
      ON p.patron_id = v.patron_id
  ''';

  Future<List<Map<String, dynamic>>> listJobs(
    AuthContext auth, {
    String? centerId,
    String? status,
    String? vehicleId,
  }) async {
    final parameters = <String, dynamic>{
      'enterpriseId': auth.enterpriseId,
    };
    final filters = <String>['j.enterprise_id = @enterpriseId'];

    if (centerId != null && centerId.isNotEmpty) {
      parameters['centerId'] = centerId;
      filters.add('j.center_id = @centerId');
    }
    if (status != null && status.isNotEmpty) {
      if (!_statuses.contains(status)) {
        throw JobValidationException(
          'status must be one of: ${_statuses.join(', ')}',
        );
      }
      parameters['status'] = status;
      filters.add('j.status = @status');
    }
    if (vehicleId != null && vehicleId.isNotEmpty) {
      parameters['vehicleId'] = vehicleId;
      filters.add('j.vehicle_id = @vehicleId');
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT $_jobColumnsWithPlate
        $_jobJoins
        WHERE ${filters.join(' AND ')}
        ORDER BY j.created_at DESC
      '''),
      parameters: parameters,
    );

    return result.map((row) => _mapJob(row.toColumnMap())).toList();
  }

  /// Active wash queue ordered for dispatch with position and deadline hints.
  Future<List<Map<String, dynamic>>> getLiveQueue(
    AuthContext auth, {
    required String centerId,
  }) async {
    await _validateCenter(auth.enterpriseId, centerId);
    final nowUtc = DateTime.now().toUtc();

    final result = await _db.execute(
      Sql.named('''
        SELECT $_jobColumnsWithPlate
        $_jobJoins
        WHERE j.enterprise_id = @enterpriseId
          AND j.center_id = @centerId
          AND j.status IN ('Queued', 'Pending', 'InProgress', 'AwaitingPayment')
        ORDER BY j.created_at ASC
      '''),
      parameters: {
        'enterpriseId': auth.enterpriseId,
        'centerId': centerId,
      },
    );

    final rows = result.map((row) => row.toColumnMap()).toList();
    final snapshots = await _queue.loadActiveJobs(auth.enterpriseId, centerId);
    final waiting = snapshots
        .where((job) => isQueueWaitingStatus(job.status))
        .toList();
    final inProgress =
        snapshots.where((job) => job.status == 'InProgress').toList();
    final dispatchOrder = computeDispatchOrder(waiting, inProgress, nowUtc);
    final positionById = <String, int>{};
    for (var i = 0; i < dispatchOrder.length; i++) {
      positionById[dispatchOrder[i].jobId] = i + 1;
    }

    final mapped = rows.map(_mapJob).toList();
    for (final job in mapped) {
      final jobId = job['jobId'] as String;
      final snapshot =
          snapshots.where((s) => s.jobId == jobId).firstOrNull;
      final position = positionById[jobId];
      if (position != null) {
        job['queuePosition'] = position;
      }
      if (snapshot != null) {
        job['isImmediate'] = snapshot.isImmediate;
        job['deadlineWarning'] = isDeadlineWarning(
          snapshot.requestedDeliveryAt,
          nowUtc,
        );
      } else if (job['status'] == 'AwaitingPayment') {
        job['isImmediate'] = false;
        job['deadlineWarning'] = false;
      }
    }

    mapped.sort((a, b) {
      int rank(String status) => switch (status) {
            'InProgress' => 0,
            'AwaitingPayment' => 1,
            _ => 2,
          };
      final rankCmp = rank(a['status'] as String).compareTo(rank(b['status'] as String));
      if (rankCmp != 0) {
        return rankCmp;
      }
      if (a['status'] != 'InProgress' && a['status'] != 'AwaitingPayment') {
        final aPos = a['queuePosition'] as int? ?? 999999;
        final bPos = b['queuePosition'] as int? ?? 999999;
        final posCmp = aPos.compareTo(bPos);
        if (posCmp != 0) {
          return posCmp;
        }
      }
      return (a['createdAt'] as String).compareTo(b['createdAt'] as String);
    });

    return mapped;
  }

  Future<Map<String, dynamic>> getJob(AuthContext auth, String jobId) async {
    final job = await _findJob(auth.enterpriseId, jobId);
    if (job == null) {
      throw JobNotFoundException(jobId);
    }
    return _mapJob(job);
  }

  Future<Map<String, dynamic>> createJob({
    required AuthContext auth,
    required String vehicleId,
    required String centerId,
    String? bayId,
    String? technicianId,
    num? price,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? jobType,
    String? deliveryDeadlineTime,
    String? requestedDeliveryAtIso,
    String? insertAfterJobId,
  }) async {
    await _validateVehicle(auth.enterpriseId, vehicleId);
    await _validateCenter(auth.enterpriseId, centerId);
    if (jobType != null && !JobTypes.isValid(jobType)) {
      throw JobValidationException(
        'jobType must be one of: ${JobTypes.values.join(', ')}',
      );
    }
    if (vehicleType != null && !VehicleTypes.isValidStored(vehicleType)) {
      throw JobValidationException(
        'vehicleType must be a known type or custom text (not "Others").',
      );
    }
    if (technicianId != null) {
      await _validateTechnician(auth.enterpriseId, technicianId);
    }

    final nowUtc = DateTime.now().toUtc();
    var createdAt = nowUtc;
    DateTime? requestedDeliveryAt;
    if (requestedDeliveryAtIso != null && requestedDeliveryAtIso.isNotEmpty) {
      requestedDeliveryAt = DateTime.parse(requestedDeliveryAtIso).toUtc();
    } else {
      try {
        requestedDeliveryAt = parseDeliveryDeadlineTime(
          deliveryDeadlineTime,
          nowUtc,
        );
      } on FormatException catch (error) {
        throw JobValidationException(error.message);
      }
    }

    final resolvedTechnicianId =
        technicianId ?? (auth.role == 'TECHNICIAN' ? auth.userId : null);

    final vehicleMetadata = await _loadVehicleMetadata(
      auth.enterpriseId,
      vehicleId,
    );
    final snapshotMake = _trimOrNull(make) ?? vehicleMetadata.make;
    final snapshotModel = _trimOrNull(model) ?? vehicleMetadata.model;
    final snapshotColor = _trimOrNull(color) ?? vehicleMetadata.color;
    final snapshotVehicleType =
        _trimOrNull(vehicleType) ?? vehicleMetadata.vehicleType;

    final active = await _queue.loadActiveJobs(auth.enterpriseId, centerId);
    final waiting = active.where((job) => isQueueWaitingStatus(job.status));
    final inProgress =
        active.where((job) => job.status == 'InProgress').toList();

    if (insertAfterJobId != null && insertAfterJobId.isNotEmpty) {
      final anchor = active
          .where((job) => job.jobId == insertAfterJobId)
          .firstOrNull;
      if (anchor == null) {
        throw JobValidationException(
          'insertAfterJobId must reference a job in the active queue.',
        );
      }
      if (!isQueueWaitingStatus(anchor.status)) {
        throw JobValidationException(
          'insertAfterJobId must reference a queued job.',
        );
      }
      try {
        createdAt = resolveCreatedAtForQueueInsert(
          nowUtc: nowUtc,
          waitingJobs: waiting.toList(),
          inProgressJobs: inProgress,
          insertAfterJobId: insertAfterJobId,
        );
      } on FormatException catch (error) {
        throw JobValidationException(error.message);
      }
    }

    final jobId = _formatJobId(
      vehicleId: vehicleId,
      centerId: centerId,
      at: createdAt,
    );

    final newSnapshot = QueueJobSnapshot(
      jobId: jobId,
      status: 'Queued',
      jobType: jobType,
      createdAt: createdAt,
      requestedDeliveryAt: requestedDeliveryAt,
    );

    final DateTime expectedDeliveryAt;
    if (requestedDeliveryAt != null) {
      expectedDeliveryAt = requestedDeliveryAt;
    } else {
      expectedDeliveryAt = computeExpectedDeliveryForImmediate(
        waitingJobs: waiting.toList(),
        inProgressJobs: inProgress,
        newJob: newSnapshot,
        nowUtc: nowUtc,
      );
    }

    final result = await _db.execute(
      Sql.named('''
        INSERT INTO jobs (
          job_id, enterprise_id, center_id, bay_id, vehicle_id, technician_id,
          status, price, vehicle_make, vehicle_model, vehicle_color, vehicle_type, job_type,
          requested_delivery_at, expected_delivery_at, created_at
        )
        VALUES (
          @jobId, @enterpriseId, @centerId, NULL, @vehicleId, @technicianId,
          'Queued', @price, @make, @model, @color, @vehicleType, @jobType,
          @requestedDeliveryAt, @expectedDeliveryAt, @createdAt
        )
        RETURNING $_jobColumns
      '''),
      parameters: {
        'jobId': jobId,
        'enterpriseId': auth.enterpriseId,
        'centerId': centerId,
        'vehicleId': vehicleId,
        'technicianId': resolvedTechnicianId,
        'price': price,
        'make': snapshotMake,
        'model': snapshotModel,
        'color': snapshotColor,
        'vehicleType': snapshotVehicleType,
        'jobType': jobType,
        'requestedDeliveryAt': requestedDeliveryAt,
        'expectedDeliveryAt': expectedDeliveryAt,
        'createdAt': createdAt,
      },
    );

    await _queue.recalculateImmediateExpectedDeliveries(
      enterpriseId: auth.enterpriseId,
      centerId: centerId,
      nowUtc: nowUtc,
    );
    await _queue.dispatchWaitingJobs(
      enterpriseId: auth.enterpriseId,
      centerId: centerId,
      nowUtc: nowUtc,
    );

    final created = await _findJob(auth.enterpriseId, jobId);
    return _mapJob(created ?? result.first.toColumnMap());
  }

  Future<Map<String, dynamic>> patchJob({
    required AuthContext auth,
    required String jobId,
    String? status,
    String? bayId,
    String? technicianId,
    num? price,
    String? jobType,
    String? paymentMethod,
    num? amountPaid,
    num? cashAmount,
    num? upiAmount,
    bool clearBayId = false,
    bool clearTechnicianId = false,
  }) async {
    final existing = await _findJob(auth.enterpriseId, jobId);
    if (existing == null) {
      throw JobNotFoundException(jobId);
    }

    final currentStatus = existing['status'] as String;
    if (currentStatus == 'Completed' || currentStatus == 'Cancelled') {
      throw JobTransitionException(
        '$currentStatus jobs cannot be modified.',
        fromStatus: currentStatus,
        toStatus: status ?? currentStatus,
      );
    }

    if (status != null && !_statuses.contains(status)) {
      throw JobValidationException(
        'status must be one of: ${_statuses.join(', ')}',
      );
    }
    if (jobType != null && !JobTypes.isValid(jobType)) {
      throw JobValidationException(
        'jobType must be one of: ${JobTypes.values.join(', ')}',
      );
    }

    if (status != null && status != currentStatus) {
      final allowed = _validTransitions[currentStatus] ?? {};
      if (!allowed.contains(status)) {
        throw JobTransitionException(
          'Invalid status transition from $currentStatus to $status.',
          fromStatus: currentStatus,
          toStatus: status,
        );
      }
    }

    final centerId = existing['center_id'] as String;
    final nowUtc = DateTime.now().toUtc();

    if (bayId != null || clearBayId) {
      if (!clearBayId) {
        await _validateBay(auth.enterpriseId, centerId, bayId!);
      }
    }
    if (technicianId != null || clearTechnicianId) {
      if (!clearTechnicianId) {
        await _validateTechnician(auth.enterpriseId, technicianId!);
      }
    }

    var nextStatus = status ?? currentStatus;
    var nextBayId = clearBayId
        ? null
        : (bayId ?? existing['bay_id'] as String?);

    if (nextStatus == 'InProgress' && isQueueWaitingStatus(currentStatus)) {
      nextBayId ??= await _pickFreeBay(auth.enterpriseId, centerId);
      if (nextBayId == null) {
        throw JobValidationException(
          'No bay is available. Job remains queued until a bay frees up.',
        );
      }
    }

    final setStartedAt =
        nextStatus == 'InProgress' && isQueueWaitingStatus(currentStatus);
    final setAwaitingPayment =
        nextStatus == 'AwaitingPayment' && currentStatus == 'InProgress';
    final setCompletedAt = nextStatus == 'Completed' &&
        (currentStatus == 'InProgress' || currentStatus == 'AwaitingPayment');
    final setCancelledAt = nextStatus == 'Cancelled';
    final clearBayOnComplete = setAwaitingPayment || setCompletedAt;
    final clearBayOnCancel = setCancelledAt;

    num? nextAmountPaid;
    num? nextCashAmount;
    num? nextUpiAmount;
    String? nextPaymentMethod;

    if (setCompletedAt) {
      if (paymentMethod == null || amountPaid == null) {
        throw JobValidationException(
          'paymentMethod and amountPaid are required to complete a job.',
        );
      }
      if (!_paymentMethods.contains(paymentMethod)) {
        throw JobValidationException(
          'paymentMethod must be one of: ${_paymentMethods.join(', ')}',
        );
      }
      if (amountPaid <= 0) {
        throw JobValidationException('amountPaid must be greater than zero.');
      }

      nextPaymentMethod = paymentMethod;
      nextAmountPaid = amountPaid;

      if (paymentMethod == 'UPI+Cash') {
        if (cashAmount == null || upiAmount == null) {
          throw JobValidationException(
            'cashAmount and upiAmount are required for UPI+Cash payment.',
          );
        }
        if (cashAmount <= 0 || upiAmount <= 0) {
          throw JobValidationException(
            'cashAmount and upiAmount must be greater than zero.',
          );
        }
        if ((cashAmount + upiAmount - amountPaid).abs() >= 0.01) {
          throw JobValidationException(
            'cashAmount and upiAmount must add up to amountPaid.',
          );
        }
        nextCashAmount = cashAmount;
        nextUpiAmount = upiAmount;
      } else if (paymentMethod == 'Cash') {
        nextCashAmount = amountPaid;
      } else {
        nextUpiAmount = amountPaid;
      }
    }

    final nextTechnicianId = clearTechnicianId
        ? null
        : (technicianId ?? existing['technician_id'] as String?);
    final nextJobType = jobType ?? existing['job_type'] as String?;
    var nextPrice = price ?? _parsePriceNullable(existing['price']);
    if (setAwaitingPayment && price == null) {
      nextPrice = await CenterService(_connections).lookupServicePrice(
        enterpriseId: auth.enterpriseId,
        centerId: centerId,
        vehicleType: existing['vehicle_type'] as String?,
        jobType: nextJobType,
      );
    }
    String? completionPatronId;

    if (setCompletedAt) {
      completionPatronId = await _resolvePatronForVehicle(
        auth.enterpriseId,
        existing['vehicle_id'] as String,
      );
    }

    final result = await _db.execute(
      Sql.named('''
        UPDATE jobs
        SET status = @status,
            bay_id = CASE
              WHEN @clearBayOnComplete OR @clearBayOnCancel THEN NULL
              ELSE @bayId
            END,
            technician_id = @technicianId,
            price = @price,
            job_type = @jobType,
            patron_id = CASE
              WHEN @setCompletedAt THEN @patronId
              ELSE patron_id
            END,
            payment_method = CASE
              WHEN @setCompletedAt THEN @paymentMethod
              ELSE payment_method
            END,
            amount_paid = CASE
              WHEN @setCompletedAt THEN @amountPaid
              ELSE amount_paid
            END,
            cash_amount = CASE
              WHEN @setCompletedAt THEN @cashAmount
              ELSE cash_amount
            END,
            upi_amount = CASE
              WHEN @setCompletedAt THEN @upiAmount
              ELSE upi_amount
            END,
            started_at = CASE
              WHEN @setStartedAt THEN NOW()
              ELSE started_at
            END,
            completed_at = CASE
              WHEN @setCompletedAt THEN NOW()
              ELSE completed_at
            END,
            cancelled_at = CASE
              WHEN @setCancelledAt THEN NOW()
              ELSE cancelled_at
            END
        WHERE job_id = @jobId
          AND enterprise_id = @enterpriseId
        RETURNING $_jobColumns
      '''),
      parameters: {
        'jobId': jobId,
        'enterpriseId': auth.enterpriseId,
        'status': nextStatus,
        'bayId': nextBayId,
        'technicianId': nextTechnicianId,
        'price': nextPrice,
        'jobType': nextJobType,
        'paymentMethod': nextPaymentMethod,
        'amountPaid': nextAmountPaid,
        'cashAmount': nextCashAmount,
        'upiAmount': nextUpiAmount,
        'setStartedAt': setStartedAt,
        'setCompletedAt': setCompletedAt,
        'setCancelledAt': setCancelledAt,
        'clearBayOnComplete': clearBayOnComplete,
        'clearBayOnCancel': clearBayOnCancel,
        'patronId': completionPatronId,
      },
    );

    if (result.isEmpty) {
      throw JobNotFoundException(jobId);
    }

    if (setCompletedAt &&
        completionPatronId != null &&
        nextAmountPaid != null) {
      try {
        await _loyalty.onJobCompleted(
          enterpriseId: auth.enterpriseId,
          patronId: completionPatronId,
          jobId: jobId,
          amountPaid: nextAmountPaid,
        );
      } catch (_) {
        // Payment is already recorded; loyalty refresh must not fail completion.
      }
    }

    if (setCompletedAt || setAwaitingPayment || setCancelledAt) {
      await _queue.recalculateImmediateExpectedDeliveries(
        enterpriseId: auth.enterpriseId,
        centerId: centerId,
        nowUtc: nowUtc,
      );
      await _queue.dispatchWaitingJobs(
        enterpriseId: auth.enterpriseId,
        centerId: centerId,
        nowUtc: nowUtc,
      );
    }

    final refreshed = await _findJob(auth.enterpriseId, jobId);
    return _mapJob(refreshed ?? result.first.toColumnMap());
  }

  Future<String?> _pickFreeBay(String enterpriseId, String centerId) async {
    final active = await _queue.loadActiveJobs(enterpriseId, centerId);
    final occupied = _queue.occupiedBayIds(active);
    final allBays = await _queue.loadActiveBayIds(enterpriseId, centerId);
    for (final bayId in allBays) {
      if (!occupied.contains(bayId)) {
        return bayId;
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> _findJob(
    String enterpriseId,
    String jobId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT $_jobColumnsWithPlate
        $_jobJoins
        WHERE j.job_id = @jobId
          AND j.enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'jobId': jobId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first.toColumnMap();
  }

  Future<({
    String? make,
    String? model,
    String? color,
    String? vehicleType,
  })> _loadVehicleMetadata(
    String enterpriseId,
    String vehicleId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT make, model, color, vehicle_type
        FROM vehicles
        WHERE vehicle_id = @vehicleId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      return (make: null, model: null, color: null, vehicleType: null);
    }

    final row = result.first.toColumnMap();
    return (
      make: row['make'] as String?,
      model: row['model'] as String?,
      color: row['color'] as String?,
      vehicleType: row['vehicle_type'] as String?,
    );
  }

  Future<String?> _resolvePatronForVehicle(
    String enterpriseId,
    String vehicleId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT patron_id, owner_phone, owner_name
        FROM vehicles
        WHERE vehicle_id = @vehicleId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'enterpriseId': enterpriseId,
      },
    );
    if (result.isEmpty) {
      return null;
    }
    final row = result.first.toColumnMap();
    final existingPatronId = row['patron_id'] as String?;
    if (existingPatronId != null) {
      return existingPatronId;
    }

    final ownerPhone = row['owner_phone'] as String?;
    if (ownerPhone == null || ownerPhone.isEmpty) {
      return null;
    }

    try {
      final patron = await _patrons.ensurePatronForPhone(
        enterpriseId: enterpriseId,
        rawPhone: ownerPhone,
        displayName: row['owner_name'] as String?,
      );
      final patronId = patron['patron_id'] as String;
      await _patrons.linkVehicleToPatron(
        enterpriseId: enterpriseId,
        vehicleId: vehicleId,
        patronId: patronId,
      );
      return patronId;
    } on PatronPhoneConflictException {
      return null;
    }
  }

  String? _trimOrNull(String? value) {
    if (value == null) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _validateVehicle(String enterpriseId, String vehicleId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT vehicle_id
        FROM vehicles
        WHERE vehicle_id = @vehicleId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw JobValidationException('vehicleId does not belong to this enterprise.');
    }
  }

  Future<void> _validateCenter(String enterpriseId, String centerId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT center_id
        FROM centers
        WHERE center_id = @centerId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'centerId': centerId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw JobValidationException('centerId does not belong to this enterprise.');
    }
  }

  Future<void> _validateBay(
    String enterpriseId,
    String centerId,
    String bayId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT bay_id
        FROM bays
        WHERE bay_id = @bayId
          AND center_id = @centerId
          AND enterprise_id = @enterpriseId
          AND is_active = TRUE
        LIMIT 1
      '''),
      parameters: {
        'bayId': bayId,
        'centerId': centerId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw JobValidationException(
        'bayId does not belong to this center or is inactive.',
      );
    }
  }

  Future<void> _validateTechnician(
    String enterpriseId,
    String technicianId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT user_id
        FROM users
        WHERE user_id = @technicianId
          AND enterprise_id = @enterpriseId
          AND is_active = TRUE
          AND role IN ('TECHNICIAN', 'SUPERVISOR')
        LIMIT 1
      '''),
      parameters: {
        'technicianId': technicianId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw JobValidationException(
        'technicianId must be an active technician or supervisor in this enterprise.',
      );
    }
  }

  String _formatJobId({
    required String vehicleId,
    required String centerId,
    required DateTime at,
  }) {
    final day = at.day.toString().padLeft(2, '0');
    final month = at.month.toString().padLeft(2, '0');
    final year = at.year.toString().padLeft(4, '0');
    final hour = at.hour.toString().padLeft(2, '0');
    final minute = at.minute.toString().padLeft(2, '0');
    final second = at.second.toString().padLeft(2, '0');
    final time = '$day::$month::$year.$hour$minute$second';

    return '$vehicleId-$centerId-none-$time';
  }

  Map<String, dynamic> _mapJob(Map<String, dynamic> row) {
    return {
      'jobId': row['job_id'],
      'enterpriseId': row['enterprise_id'],
      'centerId': row['center_id'],
      if (row['bay_id'] != null) 'bayId': row['bay_id'],
      'vehicleId': row['vehicle_id'],
      if (row['registration_number'] != null)
        'registrationNumber': row['registration_number'],
      if (row['owner_phone'] != null) 'ownerPhone': row['owner_phone'],
      if (row['loyalty_tier'] != null) 'loyaltyTier': row['loyalty_tier'],
      if (row['technician_id'] != null) 'technicianId': row['technician_id'],
      'status': row['status'],
      if (row['price'] != null) 'price': _parsePrice(row['price']),
      if (row['vehicle_make'] != null) 'make': row['vehicle_make'],
      if (row['vehicle_model'] != null) 'model': row['vehicle_model'],
      if (row['vehicle_color'] != null) 'color': row['vehicle_color'],
      if (row['vehicle_type'] != null) 'vehicleType': row['vehicle_type'],
      if (row['job_type'] != null) 'jobType': row['job_type'],
      if (row['requested_delivery_at'] != null)
        'requestedDeliveryAt': _formatTimestamp(row['requested_delivery_at']),
      if (row['expected_delivery_at'] != null)
        'expectedDeliveryAt': _formatTimestamp(row['expected_delivery_at']),
      if (row['payment_method'] != null) 'paymentMethod': row['payment_method'],
      if (row['amount_paid'] != null)
        'amountPaid': _parsePrice(row['amount_paid']),
      if (row['cash_amount'] != null)
        'cashAmount': _parsePrice(row['cash_amount']),
      if (row['upi_amount'] != null) 'upiAmount': _parsePrice(row['upi_amount']),
      if (row['started_at'] != null)
        'startedAt': _formatTimestamp(row['started_at']),
      if (row['completed_at'] != null)
        'completedAt': _formatTimestamp(row['completed_at']),
      if (row['cancelled_at'] != null)
        'cancelledAt': _formatTimestamp(row['cancelled_at']),
      'createdAt': _formatTimestamp(row['created_at']),
    };
  }

  num? _parsePriceNullable(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value;
    }
    return num.parse(value.toString());
  }

  num _parsePrice(dynamic value) {
    if (value is num) {
      return value;
    }
    return num.parse(value.toString());
  }

  String _formatTimestamp(dynamic value) {
    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }
    return DateTime.parse(value.toString()).toUtc().toIso8601String();
  }
}

class JobNotFoundException implements Exception {
  JobNotFoundException(this.jobId);

  final String jobId;
}

class JobTransitionException implements Exception {
  JobTransitionException(
    this.message, {
    required this.fromStatus,
    required this.toStatus,
  });

  final String message;
  final String fromStatus;
  final String toStatus;
}

class JobValidationException implements Exception {
  JobValidationException(this.message);

  final String message;
}
