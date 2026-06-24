import React, { useCallback, useEffect, useMemo, useState } from 'react';
import type { WashRecord } from '@carwash/shared';
import { fetchUrl } from '../lib/api';

type RevenueSummary = {
  totalRevenue: number;
  revenueByPaymentMethod: Record<string, number>;
};

type Props = { authorizedFetch: (path: string, init?: RequestInit) => Promise<Response> };

export function AdminDashboard({ authorizedFetch }: Props) {
  const getTodayString = () => {
    const now = new Date();
    const y = now.getFullYear();
    const m = String(now.getMonth() + 1).padStart(2, '0');
    const d = String(now.getDate()).padStart(2, '0');
    return `${y}-${m}-${d}`;
  };

  const [loading, setLoading] = useState(true);
  const [fromDate, setFromDate] = useState(getTodayString());
  const [toDate, setToDate] = useState(getTodayString());
  const [activeTab, setActiveTab] = useState<'summary' | 'history'>('summary');
  const [rev, setRev] = useState<RevenueSummary | null>(null);
  const [transactions, setTransactions] = useState<WashRecord[]>([]);

  const stats = useMemo(() => {
    const Cash = rev?.revenueByPaymentMethod?.Cash ?? 0;
    const UPI = rev?.revenueByPaymentMethod?.UPI ?? 0;
    const Total = rev?.totalRevenue ?? Cash + UPI;
    let full = 0;
    let body = 0;
    for (const t of transactions) {
      if (t.serviceType === 'Full Wash') full++;
      else if (t.serviceType === 'Body Wash') body++;
    }
    return {
      Cash,
      UPI,
      Total,
      FullWashCount: full,
      BodyWashCount: body,
      TotalCount: transactions.length,
    };
  }, [transactions, rev]);

  const fetchStats = useCallback(async () => {
    setLoading(true);
    try {
      const q = `startDate=${encodeURIComponent(fromDate)}&endDate=${encodeURIComponent(toDate)}`;
      type RevJson = {
        totalRevenue?: number;
        revenueByPaymentMethod?: Record<string, number>;
      };

      const r1 = await authorizedFetch(`/api/v1/reports/revenue?${q}`);
      const r2 = await authorizedFetch(`/api/v1/reports/transactions?${q}&page=1&pageSize=200`);

      if (!r2.ok) {
        setTransactions([]);
      } else {
        const pj = (await r2.json()) as { data?: WashRecord[] };
        setTransactions(pj.data ?? []);
      }

      if (!r1.ok) {
        const errText = (await r1.text()).slice(0, 280);
        alert(errText || 'Revenue endpoint failed — sign in as OUTLET_MANAGER or above.');
        setRev(null);
      } else {
        const j1 = (await r1.json()) as RevJson;
        setRev({
          totalRevenue: j1.totalRevenue ?? 0,
          revenueByPaymentMethod: j1.revenueByPaymentMethod ?? {},
        });
      }
    } catch (err: unknown) {
      alert(`Error loading stats: ${err instanceof Error ? err.message : String(err)}`);
    }
    setLoading(false);
  }, [authorizedFetch, fromDate, toDate]);

  useEffect(() => {
    void fetchStats();
  }, [fetchStats]);

  const downloadPDF = async () => {
    try {
      const q = `startDate=${encodeURIComponent(fromDate)}&endDate=${encodeURIComponent(toDate)}`;
      const tok = sessionStorage.getItem('cw_access');
      const headers = new Headers();
      if (tok) headers.set('Authorization', `Bearer ${tok}`);
      const res = await fetch(fetchUrl(`/api/v1/reports/pdf?${q}`), { headers });
      if (!res.ok) {
        alert(await res.text().catch(() => 'PDF fetch failed'));
        return;
      }
      const blob = await res.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `CarWash_Report_${fromDate}_to_${toDate}.pdf`;
      a.click();
      URL.revokeObjectURL(url);
    } catch (err: unknown) {
      alert(`Export Failed: ${err instanceof Error ? err.message : String(err)}`);
    }
  };

  return (
    <div className="glass-panel">
      <h2 style={{ marginBottom: '0.5rem', color: 'var(--primary)' }}>Admin Dashboard</h2>

      <div style={{ display: 'flex', flexDirection: 'column', gap: '0.5rem', marginBottom: '0.5rem' }}>
        <div className="grid-cols-2" style={{ background: 'rgba(255,255,255,0.05)', padding: '0.75rem', borderRadius: '12px', gap: '0.5rem' }}>
          <div>
            <label style={{ fontSize: '0.8rem' }}>From Date</label>
            <input type="date" value={fromDate} onChange={(e) => setFromDate(e.target.value)} style={{ padding: '0.5rem', fontSize: '0.9rem' }} />
          </div>
          <div>
            <label style={{ fontSize: '0.8rem' }}>To Date</label>
            <input type="date" value={toDate} onChange={(e) => setToDate(e.target.value)} style={{ padding: '0.5rem', fontSize: '0.9rem' }} />
          </div>
        </div>

        <button type="button" onClick={() => fetchStats()} className="btn btn-primary">
          {loading ? 'Refreshing...' : 'Refresh Data'}
        </button>
      </div>

      <div style={{ display: 'flex', marginBottom: '0.5rem', borderBottom: '1px solid var(--border-color)' }}>
        <button
          type="button"
          onClick={() => setActiveTab('summary')}
          style={{
            flex: 1,
            padding: '1rem',
            background: activeTab === 'summary' ? 'var(--primary)' : 'transparent',
            color: activeTab === 'summary' ? 'black' : 'var(--text-muted)',
            border: 'none',
            fontWeight: 'bold',
            cursor: 'pointer',
          }}
        >
          SUMMARY
        </button>
        <button
          type="button"
          onClick={() => setActiveTab('history')}
          style={{
            flex: 1,
            padding: '1rem',
            background: activeTab === 'history' ? 'var(--primary)' : 'transparent',
            color: activeTab === 'history' ? 'black' : 'var(--text-muted)',
            border: 'none',
            fontWeight: 'bold',
            cursor: 'pointer',
          }}
        >
          HISTORY
        </button>
      </div>

      {activeTab === 'summary' && (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '1rem' }}>
          <div style={{ background: 'rgba(16, 185, 129, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
            <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>
              Cash
              <br />
              Collected
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: '#34d399' }}>₹{stats.Cash}</div>
          </div>

          <div style={{ background: 'rgba(139, 92, 246, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
            <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>
              UPI
              <br />
              Collected
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: '#a78bfa' }}>₹{stats.UPI}</div>
          </div>

          <div style={{ background: 'rgba(59, 130, 246, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
            <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>
              Total
              <br />
              Revenue
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: '#60a5fa' }}>₹{stats.Total}</div>
          </div>

          <div style={{ background: 'rgba(255, 255, 255, 0.05)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
            <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>
              Full
              <br />
              Wash
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: 'white' }}>{stats.FullWashCount}</div>
          </div>

          <div style={{ background: 'rgba(255, 255, 255, 0.05)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
            <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>
              Body
              <br />
              Wash
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: 'white' }}>{stats.BodyWashCount}</div>
          </div>

          <div style={{ background: 'rgba(255, 215, 0, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center', border: '1px solid rgba(255, 215, 0, 0.3)' }}>
            <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>
              Total
              <br />
              Vehicles
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: 'var(--primary)' }}>{stats.TotalCount}</div>
          </div>
        </div>
      )}

      {activeTab === 'history' && (
        <div style={{ overflowX: 'auto' }}>
          <div style={{ marginBottom: '1rem', display: 'flex', justifyContent: 'flex-end' }}>
            <button
              type="button"
              onClick={() => downloadPDF()}
              className="btn"
              disabled={transactions.length === 0}
              style={{
                background: '#ef4444',
                color: 'white',
                width: 'auto',
                padding: '0.5rem 1.5rem',
                fontSize: '0.9rem',
                opacity: transactions.length === 0 ? 0.5 : 1,
              }}
            >
              Export
            </button>
          </div>

          <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: '0.9rem' }}>
            <thead>
              <tr style={{ background: 'rgba(255,255,255,0.05)', textAlign: 'left' }}>
                <th style={{ padding: '0.75rem' }}>Sl No</th>
                <th style={{ padding: '0.75rem' }}>Vehicle No</th>
                <th style={{ padding: '0.75rem' }}>Phone*</th>
                <th style={{ padding: '0.75rem' }}>Category</th>
                <th style={{ padding: '0.75rem' }}>Service</th>
                <th style={{ padding: '0.75rem' }}>Method</th>
                <th style={{ padding: '0.75rem' }}>Remarks</th>
                <th style={{ padding: '0.75rem' }}>Amount</th>
              </tr>
            </thead>
            <tbody>
              {transactions.length === 0 ? (
                <tr>
                  <td colSpan={8} style={{ padding: '2rem', textAlign: 'center', color: 'var(--text-muted)' }}>
                    No Records Found
                  </td>
                </tr>
              ) : (
                transactions.map((tx, index) => (
                  <tr key={tx.washId} style={{ borderBottom: '1px solid var(--border-color)' }}>
                    <td style={{ padding: '0.75rem' }}>{index + 1}</td>
                    <td style={{ padding: '0.75rem', fontWeight: 'bold' }}>{tx.plateNumber}</td>
                    <td style={{ padding: '0.75rem', color: 'var(--text-muted)' }}>-</td>
                    <td style={{ padding: '0.75rem' }}>{tx.vehicleCategory}</td>
                    <td style={{ padding: '0.75rem' }}>{tx.serviceType}</td>
                    <td style={{ padding: '0.75rem', color: tx.paymentMethod === 'Cash' ? '#34d399' : '#a78bfa' }}>{tx.paymentMethod}</td>
                    <td style={{ padding: '0.75rem', color: 'var(--text-muted)' }}>{tx.remarks ?? '-'}</td>
                    <td style={{ padding: '0.75rem', fontWeight: 'bold' }}>₹{tx.amountPaid ?? 0}</td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
          <p style={{ fontSize: '0.7rem', color: 'var(--text-muted)', marginTop: '0.5rem' }}>* Phone not stored on Completed wash record server-side.</p>
        </div>
      )}
    </div>
  );
}
