import React, { useCallback, useEffect, useState } from 'react';
import {
  type WashRecord,
  buildTreatmentCompleteWhatsAppLink,
  isNotifyableCustomerPhone,
} from '@carwash/shared';
import { deadlineMillis, formatDeadlineTime, sseRelativePath } from '../lib/api';

type QueueRow = WashRecord & { customerPhone?: string };

function mergeRow(prevRow: QueueRow | undefined, w: QueueRow): QueueRow {
  return {
    ...(prevRow ?? ({} as QueueRow)),
    ...w,
    customerPhone: w.customerPhone ?? prevRow?.customerPhone,
  };
}

type Props = {
  authorizedFetch: (path: string, init?: RequestInit) => Promise<Response>;
  accessToken: string;
};

export function LiveQueue({ authorizedFetch, accessToken }: Props) {
  const [queue, setQueue] = useState<QueueRow[]>([]);
  const [whatsAppApiEnabled, setWhatsAppApiEnabled] = useState(false);
  const [selectedTx, setSelectedTx] = useState<QueueRow | null>(null);
  const [editAmount, setEditAmount] = useState<number>(0);
  const [editRemarks, setEditRemarks] = useState('');

  const loadQueue = useCallback(async () => {
    const res = await authorizedFetch('/api/v1/washes/queue?page=1&pageSize=200');
    if (!res.ok) return;
    const j = (await res.json()) as { data?: QueueRow[] };
    const rows = j.data ?? [];
    rows.sort((a, b) => deadlineMillis(a.deadline) - deadlineMillis(b.deadline));
    setQueue(rows);
  }, [authorizedFetch]);

  useEffect(() => {
    void loadQueue();
    void authorizedFetch('/api/v1/messaging/capabilities')
      .then((res) => (res.ok ? res.json() : null))
      .then((j: { whatsAppApi?: boolean } | null) => {
        if (j) setWhatsAppApiEnabled(Boolean(j.whatsAppApi));
      })
      .catch(() => undefined);

    /** Always same-origin URL so dev/preview proxies work reliably. */
    const url = sseRelativePath(
      `/api/v1/washes/stream?access_token=${encodeURIComponent(accessToken)}`,
    );
    const es = new EventSource(url);

    es.addEventListener('message', (ev: MessageEvent) => {
      try {
        const w = JSON.parse(ev.data as string) as QueueRow;
        setQueue((prev) => {
          const prevRow = prev.find((x) => x.washId === w.washId);
          if (w.status === 'Completed' || w.status === 'Cancelled') {
            return prev.filter((x) => x.washId !== w.washId);
          }
          const merged = mergeRow(prevRow, w);
          const others = prev.filter((x) => x.washId !== w.washId);
          const next = [...others, merged];
          next.sort((a, b) => deadlineMillis(a.deadline) - deadlineMillis(b.deadline));
          return next;
        });
      } catch {
        /* ignore */
      }
    });

    /** EventSource retries can spike when API is stopped — soften with polling fallback. */
    es.onerror = () => es.close();

    const pollId = window.setInterval(() => {
      void loadQueue();
    }, 20000);

    return () => {
      window.clearInterval(pollId);
      es.close();
    };
  }, [accessToken, authorizedFetch, loadQueue]);

  const handleRowClick = (item: QueueRow) => {
    setSelectedTx(item);
    setEditAmount(item.price);
    setEditRemarks(item.remarks ?? '');
  };

  const handleStartWash = async (e: React.MouseEvent, washId: string) => {
    e.stopPropagation();
    await authorizedFetch(`/api/v1/washes/${washId}/status`, {
      method: 'PUT',
      body: JSON.stringify({ status: 'In-Progress' }),
    });
    void loadQueue();
  };

  const handlePayment = async (method: 'Cash' | 'UPI') => {
    if (!selectedTx) return;

    const tx = selectedTx;
    await authorizedFetch(`/api/v1/washes/${tx.washId}/status`, {
      method: 'PUT',
      body: JSON.stringify({
        status: 'Completed',
        paymentMethod: method,
        amountPaid: Number(editAmount),
        remarks: editRemarks,
      }),
    });
    setSelectedTx(null);
    void loadQueue();

    if (
      !whatsAppApiEnabled &&
      isNotifyableCustomerPhone(tx.customerPhone) &&
      window.confirm('Open WhatsApp to notify the customer that their vehicle is ready for pickup?')
    ) {
      const url = buildTreatmentCompleteWhatsAppLink(tx.customerPhone!, tx.plateNumber);
      if (url) window.open(url, '_blank', 'noopener,noreferrer');
    }
  };

  const handleCancel = async () => {
    if (!selectedTx) return;
    if (!window.confirm('Are you sure you want to CANCEL this entry?')) return;
    await authorizedFetch(`/api/v1/washes/${selectedTx.washId}/status`, {
      method: 'PUT',
      body: JSON.stringify({ status: 'Cancelled' }),
    });
    setSelectedTx(null);
    void loadQueue();
  };

  const handleRemarksBlur = async () => {
    if (!selectedTx || selectedTx.remarks === editRemarks) return;
    await authorizedFetch(`/api/v1/washes/${selectedTx.washId}`, {
      method: 'PATCH',
      body: JSON.stringify({ remarks: editRemarks }),
    });
    setSelectedTx((prev) => (prev ? { ...prev, remarks: editRemarks } : null));
    void loadQueue();
  };

  const waHref = (item: QueueRow) => {
    if (!isNotifyableCustomerPhone(item.customerPhone)) return '';
    return buildTreatmentCompleteWhatsAppLink(item.customerPhone!, item.plateNumber);
  };

  const showDeviceWhatsApp = (item: QueueRow) =>
    !whatsAppApiEnabled &&
    (item.status === 'In-Progress' || item.status === 'Completed') &&
    waHref(item) !== '';

  return (
    <div className="glass-panel">
      <h2 style={{ marginBottom: '0.5rem', color: 'var(--primary)' }}>Live Queue</h2>

      <div className="queue-list">
        {queue.length === 0 ? (
          <p style={{ color: 'var(--text-muted)', textAlign: 'center' }}>No vehicles in queue.</p>
        ) : (
          queue.map((item) => (
            <div
              key={item.washId}
              className={`queue-item${item.deadlineWarning ? ' deadline-warn' : ''}`}
              onClick={() => handleRowClick(item)}
              onKeyDown={(e) =>
                e.key === 'Enter' || e.key === ' ' ? (e.preventDefault(), handleRowClick(item)) : undefined
              }
              role="button"
              tabIndex={0}
            >
              <div style={{ flex: 1 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: '1rem', marginBottom: '0.5rem', flexWrap: 'wrap' }}>
                  <span style={{ fontSize: '1.25rem', fontWeight: 'bold' }}>{item.plateNumber}</span>
                  <span
                    className={`status-badge ${
                      item.status === 'Pending' ? 'status-pending' : item.status === 'In-Progress' ? 'status-progress' : ''
                    }`}
                  >
                    {item.status}
                  </span>
                </div>
                <div style={{ color: 'var(--text-muted)', fontSize: '0.9rem' }}>
                  {item.serviceType} • {item.vehicleCategory}
                </div>
                {deadlineMillis(item.deadline) > 0 && (
                  <div
                    style={{
                      marginTop: '0.25rem',
                      fontSize: '0.85rem',
                      color: item.status === 'Pending' ? '#fbbf24' : '#60a5fa',
                      fontWeight: 'bold',
                    }}
                  >
                    Due by: {formatDeadlineTime(item.deadline)}
                  </div>
                )}
              </div>

              <div style={{ display: 'flex', gap: '0.5rem', alignItems: 'center' }}>
                {item.status === 'Pending' && (
                  <button
                    type="button"
                    className="btn btn-primary"
                    style={{ padding: '0.5rem 1rem', width: 'auto' }}
                    onClick={(e) => handleStartWash(e, item.washId)}
                  >
                    Start Wash
                  </button>
                )}

                {showDeviceWhatsApp(item) ? (
                  <a
                    className="btn"
                    href={waHref(item)}
                    target="_blank"
                    rel="noopener noreferrer"
                    style={{
                      padding: '0.5rem',
                      width: '40px',
                      height: '40px',
                      borderRadius: '50%',
                      background: '#25D366',
                      color: 'white',
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      border: 'none',
                      marginRight: '0.5rem',
                      textDecoration: 'none',
                      boxSizing: 'border-box',
                    }}
                    title="WhatsApp customer"
                    onClick={(e) => e.stopPropagation()}
                  >
                    <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
                      <path d="M.057 24l1.687-6.163c-1.041-1.804-1.588-3.849-1.587-5.946.003-6.556 5.338-11.891 11.893-11.891 3.181.001 6.167 1.24 8.413 3.488 2.245 2.248 3.481 5.236 3.48 8.414-.003 6.557-5.338 11.892-11.893 11.892-1.99-.001-3.951-.5-5.688-1.448l-6.305 1.654zm6.597-3.807c1.676.995 3.276 1.591 5.392 1.592 5.448 0 9.886-4.434 9.889-9.885.002-5.462-4.415-9.89-9.881-9.892-5.452 0-9.887 4.434-9.889 9.884-.001 2.225.651 3.891 1.746 5.634l-.999 3.648 3.742-.981zm11.387-5.464c-.074-.124-.272-.198-.57-.347-.297-.149-1.758-.868-2.031-.967-.272-.099-.47-.149-.669.149-.198.297-.768.967-.941 1.165-.173.198-.347.223-.644.074-.297-.149-1.255-.462-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.297-.347.446-.521.151-.172.2-.296.3-.495.099-.198.05-.372-.025-.521-.075-.148-.669-1.611-.916-2.206-.242-.579-.487-.501-.669-.51l-.57-.01c-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.095 3.2 5.076 4.487.709.306 1.263.489 1.694.626.712.226 1.36.194 1.872.118.571-.085 1.758-.719 2.006-1.413.248-.695.248-1.29.173-1.414z" />
                    </svg>
                  </a>
                ) : null}
              </div>
            </div>
          ))
        )}
      </div>

      {selectedTx && (
        <div className="modal-overlay" onClick={() => setSelectedTx(null)} onKeyDown={(e) => e.key === 'Escape' && setSelectedTx(null)}>
          <div className="modal-content" onClick={(e) => e.stopPropagation()} role="presentation">
            <h3 style={{ marginBottom: '1.5rem', color: 'var(--primary)' }}>Transaction Details</h3>

            <div className="grid-cols-2" style={{ marginBottom: '1rem' }}>
              <div>
                <label>Car Number</label>
                <div style={{ fontWeight: 'bold', fontSize: '1.1rem' }}>{selectedTx.plateNumber}</div>
              </div>
              <div>
                <label>Service</label>
                <div style={{ fontSize: '0.9rem', color: 'var(--text-muted)' }}>
                  {selectedTx.serviceType} <br /> ({selectedTx.vehicleCategory})
                </div>
              </div>
            </div>

            <div style={{ marginBottom: '1rem', padding: '0.5rem', background: 'rgba(255,255,255,0.05)', borderRadius: '8px' }}>
              <label style={{ fontSize: '0.8rem' }}>Remarks</label>
              <input
                type="text"
                value={editRemarks}
                onChange={(e) => setEditRemarks(e.target.value)}
                onBlur={() => handleRemarksBlur()}
                placeholder="Add remarks..."
                style={{
                  width: '100%',
                  background: 'transparent',
                  border: '1px solid var(--border-color)',
                  color: 'white',
                  padding: '0.75rem',
                  borderRadius: '8px',
                  marginTop: '0.5rem',
                  fontSize: '1rem',
                  boxSizing: 'border-box',
                }}
              />
            </div>

            <div style={{ marginBottom: '1.5rem' }}>
              <label>Amount to Pay (₹)</label>
              <input
                type="number"
                value={editAmount}
                onChange={(e) => setEditAmount(Number(e.target.value))}
                style={{ fontSize: '1.5rem', fontWeight: 'bold', color: 'var(--success)', width: '100%' }}
              />
            </div>

            <div className="grid-cols-2" style={{ marginBottom: '1rem' }}>
              <button type="button" className="btn btn-success" onClick={() => handlePayment('Cash')}>
                Paid Cash
              </button>
              <button type="button" className="btn btn-success" style={{ background: '#8b5cf6' }} onClick={() => handlePayment('UPI')}>
                Paid UPI
              </button>
            </div>

            <button type="button" className="btn btn-danger" onClick={() => handleCancel()} style={{ marginBottom: '1rem' }}>
              Cancel Entry
            </button>

            <button type="button" className="btn close-btn-highlight" onClick={() => setSelectedTx(null)}>
              Close
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
