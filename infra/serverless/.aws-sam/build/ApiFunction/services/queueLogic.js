const JOB_TYPE_MINUTES = {
  'Full Wash': 45,
  'Body Wash': 30,
  'Polish & Wax': 60,
  'Interior Deep Clean': 90,
};

const DEFAULT_MINUTES = 45;
const VALID_TRANSITIONS = {
  Pending: ['InProgress', 'Queued', 'Cancelled'],
  Queued: ['InProgress', 'Cancelled'],
  InProgress: ['AwaitingPayment', 'Cancelled'],
  AwaitingPayment: ['Completed', 'Cancelled'],
  Completed: [],
  Cancelled: [],
};

function isAwaitingPayment(status) {
  return status === 'AwaitingPayment';
}

function serviceMinutes(jobType) {
  return JOB_TYPE_MINUTES[jobType] ?? DEFAULT_MINUTES;
}

function isWaiting(status) {
  return status === 'Queued' || status === 'Pending';
}

function parseDeliveryDeadlineTime(hhmm, nowUtc) {
  if (!hhmm?.trim()) return null;
  const match = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(hhmm.trim());
  if (!match) throw new Error('deliveryDeadlineTime must be HH:mm (24h).');
  let deadline = new Date(
    Date.UTC(
      nowUtc.getUTCFullYear(),
      nowUtc.getUTCMonth(),
      nowUtc.getUTCDate(),
      Number(match[1]),
      Number(match[2]),
    ),
  );
  if (deadline <= nowUtc) {
    deadline = new Date(deadline.getTime() + 86400000);
  }
  return deadline.toISOString();
}

function jobToJson(j, extras = {}) {
  const out = {
    jobId: j.jobId,
    enterpriseId: j.enterpriseId,
    centerId: j.centerId,
    vehicleId: j.vehicleId,
    status: j.status,
    createdAt: j.createdAt,
  };
  const optional = [
    'registrationNumber',
    'ownerPhone',
    'bayId',
    'technicianId',
    'price',
    'make',
    'model',
    'color',
    'vehicleType',
    'jobType',
    'requestedDeliveryAt',
    'expectedDeliveryAt',
    'paymentMethod',
    'amountPaid',
    'cashAmount',
    'upiAmount',
    'startedAt',
    'completedAt',
    'cancelledAt',
    'patronId',
    'loyaltyTier',
    'queuePosition',
    'isImmediate',
    'deadlineWarning',
  ];
  for (const key of optional) {
    if (j[key] !== undefined && j[key] !== null) out[key] = j[key];
    if (extras[key] !== undefined) out[key] = extras[key];
  }
  return out;
}

function gsi1Keys(enterpriseId, centerId, status, createdAt, jobId) {
  return {
    gsi1pk: `ENT#${enterpriseId}#CENTER#${centerId}#STATUS#${status}`,
    gsi1sk: `${createdAt}#${jobId}`,
  };
}

function computeDispatchOrder(waiting, inProgress, nowUtc) {
  const ordered = [];
  const remaining = waiting.filter((j) => isWaiting(j.status));
  const bayEndTimes = inProgress
    .filter((j) => j.status === 'InProgress')
    .map((j) =>
      new Date(j.startedAt || nowUtc).getTime() +
      serviceMinutes(j.jobType) * 60000,
    )
    .sort((a, b) => a - b);

  while (remaining.length) {
    remaining.sort((a, b) => {
      const aImm = !a.requestedDeliveryAt;
      const bImm = !b.requestedDeliveryAt;
      if (aImm !== bImm) return aImm ? -1 : 1;
      if (aImm) return a.createdAt.localeCompare(b.createdAt);
      return a.requestedDeliveryAt.localeCompare(b.requestedDeliveryAt);
    });
    const pick = remaining.shift();
    ordered.push(pick);
    const bayFree = bayEndTimes.length ? bayEndTimes[0] : nowUtc.getTime();
    if (bayEndTimes.length) bayEndTimes.shift();
    bayEndTimes.push(bayFree + serviceMinutes(pick.jobType) * 60000);
    bayEndTimes.sort((a, b) => a - b);
  }
  return ordered;
}

module.exports = {
  JOB_TYPE_MINUTES,
  DEFAULT_MINUTES,
  VALID_TRANSITIONS,
  serviceMinutes,
  isWaiting,
  isAwaitingPayment,
  parseDeliveryDeadlineTime,
  jobToJson,
  gsi1Keys,
  computeDispatchOrder,
};
