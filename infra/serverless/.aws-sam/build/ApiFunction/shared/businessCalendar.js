const BUSINESS_TZ = 'Asia/Kolkata';

function businessDateLabel(value = new Date()) {
  const d = typeof value === 'string' ? new Date(value) : value;
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: BUSINESS_TZ,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(d);
}

function businessDayBounds(dateLabel) {
  const dayStart = new Date(`${dateLabel}T00:00:00+05:30`);
  const dayEnd = new Date(dayStart.getTime() + 86400000);
  return { dayStart, dayEnd };
}

module.exports = {
  BUSINESS_TZ,
  businessDateLabel,
  businessDayBounds,
};
