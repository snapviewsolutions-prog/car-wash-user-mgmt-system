import React, { useState, useEffect } from 'react';
import { db } from '../firebase';
import { collection, query, where, getDocs, Timestamp } from 'firebase/firestore';
import jsPDF from 'jspdf';
import autoTable from 'jspdf-autotable';
import { Capacitor } from '@capacitor/core';
import { Filesystem, Directory, Encoding } from '@capacitor/filesystem';
import { Share } from '@capacitor/share';

const AdminDashboard = () => {
    // Helper to get today's date string YYYY-MM-DD
    const getTodayString = () => {
        const now = new Date();
        const year = now.getFullYear();
        const month = String(now.getMonth() + 1).padStart(2, '0');
        const day = String(now.getDate()).padStart(2, '0');
        return `${year}-${month}-${day}`;
    };

    const [stats, setStats] = useState({ Cash: 0, UPI: 0, Total: 0, FullWashCount: 0, BodyWashCount: 0, TotalCount: 0 });
    const [transactions, setTransactions] = useState([]);
    const [loading, setLoading] = useState(true);
    const [fromDate, setFromDate] = useState(getTodayString());
    const [toDate, setToDate] = useState(getTodayString());

    // TAB STATE
    const [activeTab, setActiveTab] = useState('summary'); // 'summary' | 'history'

    const fetchStats = async () => {
        setLoading(true);
        try {
            // Construct Date Objects from Inputs
            const start = new Date(fromDate);
            start.setHours(0, 0, 0, 0);
            const startTimestamp = Timestamp.fromDate(start);

            const end = new Date(toDate);
            end.setHours(23, 59, 59, 999);
            const endTimestamp = Timestamp.fromDate(end);

            console.log(`Fetching from ${start.toLocaleString()} to ${end.toLocaleString()}`);

            const q = query(
                collection(db, 'Transactions'),
                where('date', '>=', startTimestamp),
                where('date', '<=', endTimestamp)
            );

            const querySnapshot = await getDocs(q);
            console.log(`Found ${querySnapshot.size} total records in date range.`);

            let cashTotal = 0;
            let upiTotal = 0;
            let fullWashCount = 0;
            let bodyWashCount = 0;
            let totalCount = 0;
            let tempTransactions = [];

            querySnapshot.forEach(doc => {
                const data = doc.data();

                // ONLY count COMPLETED transactions
                if (data.status === 'Completed') {
                    const amount = Number(data.amount_paid) || 0;
                    const method = (data.payment_method || '').toUpperCase();
                    const service = data.service_type || '';

                    if (method === 'CASH') cashTotal += amount;
                    else if (method === 'UPI') upiTotal += amount;

                    // Service Counts
                    totalCount++;
                    if (service === 'Full Wash') fullWashCount++;
                    else if (service === 'Body Wash') bodyWashCount++;
                    // Add other services if needed, or they just contribute to TotalCount

                    // Push to History List
                    tempTransactions.push({
                        id: doc.id,
                        ...data,
                        amount: amount
                    });
                }
            });

            // UPDATE STATS
            setStats({
                Cash: cashTotal,
                UPI: upiTotal,
                Total: cashTotal + upiTotal,
                FullWashCount: fullWashCount,
                BodyWashCount: bodyWashCount,
                TotalCount: totalCount
            });

            // UPDATE HISTORY (Sorted by Date Newest First)
            tempTransactions.sort((a, b) => b.date.seconds - a.date.seconds);
            setTransactions(tempTransactions);

        } catch (error) {
            console.error("Error fetching stats:", error);
            alert("Error loading stats: " + error.message);
        }
        setLoading(false);
    };

    useEffect(() => {
        fetchStats();
    }, []); // Initial load

    // EXPORT PDF FUNCTION
    const downloadPDF = async () => {
        try {
            const doc = new jsPDF();

            // Header
            doc.setFontSize(18);
            doc.setTextColor(40);
            doc.text("Khalid & Co Car Spa - Report", 14, 22);

            // Date Info
            doc.setFontSize(11);
            doc.setTextColor(100);
            doc.text(`Generated on: ${new Date().toLocaleString()}`, 14, 30);
            doc.text(`Period: ${fromDate} to ${toDate}`, 14, 36);

            // Statistics Summary
            doc.setFontSize(12);
            doc.setTextColor(0);
            doc.text(`Total Revenue: Rs ${stats.Total}`, 14, 46);
            doc.text(`(Cash: Rs ${stats.Cash} | UPI: Rs ${stats.UPI})`, 14, 52);

            // Table
            const tableColumn = ["Sl No", "Vehicle No", "Phone", "Category", "Service", "Method", "Remarks", "Amount"];
            const tableRows = [];

            transactions.forEach((tx, index) => {
                const rowData = [
                    index + 1,
                    tx.car_number,
                    tx.phone || '-', // NEW: Added Phone
                    tx.category,
                    tx.service_type,
                    tx.payment_method,
                    tx.remarks || '-',
                    tx.amount
                ];
                tableRows.push(rowData);
            });

            // Call autoTable as a separate function, passing doc as the first argument
            autoTable(doc, {
                head: [tableColumn],
                body: tableRows,
                startY: 60,
                theme: 'grid',
                headStyles: { fillColor: [255, 215, 0], textColor: [0, 0, 0] }, // Gold Header
            });

            const fileName = `CarWash_Report_${fromDate}_to_${toDate}.pdf`;

            if (Capacitor.isNativePlatform()) {
                // NATIVE: Write to cache and share
                const base64Data = doc.output('datauristring').split(',')[1];

                try {
                    const result = await Filesystem.writeFile({
                        path: fileName,
                        data: base64Data,
                        directory: Directory.Cache,
                    });

                    const uri = result.uri;

                    await Share.share({
                        title: 'Export Report',
                        text: 'Here is the sales report.',
                        url: uri,
                        dialogTitle: 'Share Report',
                    });

                } catch (e) {
                    console.error('File Write/Share Error', e);
                    alert("Error saving file on device: " + e.message);
                }

            } else {
                // WEB: Default save
                doc.save(fileName);
            }

        } catch (err) {
            console.error(err);
            alert("Export Failed: " + err.message);
        }
    };

    return (
        <div className="glass-panel">
            <h2 style={{ marginBottom: '0.5rem', color: 'var(--primary)' }}>Admin Dashboard</h2>

            {/* Filter Controls (Available for both tabs) */}
            <div style={{ display: 'flex', flexDirection: 'column', gap: '0.5rem', marginBottom: '0.5rem' }}>

                {/* COMPACT PARALLEL LAYOUT for Dates */}
                <div className="grid-cols-2" style={{ background: 'rgba(255,255,255,0.05)', padding: '0.75rem', borderRadius: '12px', gap: '0.5rem' }}>
                    <div>
                        <label style={{ fontSize: '0.8rem' }}>From Date</label>
                        <input
                            type="date"
                            value={fromDate}
                            onChange={(e) => setFromDate(e.target.value)}
                            style={{ padding: '0.5rem', fontSize: '0.9rem' }}
                        />
                    </div>
                    <div>
                        <label style={{ fontSize: '0.8rem' }}>To Date</label>
                        <input
                            type="date"
                            value={toDate}
                            onChange={(e) => setToDate(e.target.value)}
                            style={{ padding: '0.5rem', fontSize: '0.9rem' }}
                        />
                    </div>
                </div>

                <button onClick={fetchStats} className="btn btn-primary">
                    {loading ? 'Refreshing...' : 'Refresh Data'}
                </button>
            </div>

            {/* TAB BUTTONS */}
            <div style={{ display: 'flex', marginBottom: '0.5rem', borderBottom: '1px solid var(--border-color)' }}>
                <button
                    onClick={() => setActiveTab('summary')}
                    style={{
                        flex: 1,
                        padding: '1rem',
                        background: activeTab === 'summary' ? 'var(--primary)' : 'transparent',
                        color: activeTab === 'summary' ? 'black' : 'var(--text-muted)',
                        border: 'none',
                        fontWeight: 'bold',
                        cursor: 'pointer'
                    }}
                >
                    SUMMARY
                </button>
                <button
                    onClick={() => setActiveTab('history')}
                    style={{
                        flex: 1,
                        padding: '1rem',
                        background: activeTab === 'history' ? 'var(--primary)' : 'transparent',
                        color: activeTab === 'history' ? 'black' : 'var(--text-muted)',
                        border: 'none',
                        fontWeight: 'bold',
                        cursor: 'pointer'
                    }}
                >
                    HISTORY
                </button>
            </div>

            {/* SUMMARY VIEW */}
            {activeTab === 'summary' && (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '1rem' }}>

                    {/* ROW 1: REVENUE */}
                    <div style={{ background: 'rgba(16, 185, 129, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
                        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>Cash<br />Collected</div>
                        <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: '#34d399' }}>₹{stats.Cash}</div>
                    </div>

                    <div style={{ background: 'rgba(139, 92, 246, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
                        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>UPI<br />Collected</div>
                        <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: '#a78bfa' }}>₹{stats.UPI}</div>
                    </div>

                    <div style={{ background: 'rgba(59, 130, 246, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
                        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>Total<br />Revenue</div>
                        <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: '#60a5fa' }}>₹{stats.Total}</div>
                    </div>

                    {/* ROW 2: SERVICE COUNTS */}
                    <div style={{ background: 'rgba(255, 255, 255, 0.05)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
                        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>Full<br />Wash</div>
                        <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: 'white' }}>{stats.FullWashCount}</div>
                    </div>

                    <div style={{ background: 'rgba(255, 255, 255, 0.05)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center' }}>
                        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>Body<br />Wash</div>
                        <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: 'white' }}>{stats.BodyWashCount}</div>
                    </div>

                    <div style={{ background: 'rgba(255, 215, 0, 0.1)', padding: '1.5rem', borderRadius: '12px', textAlign: 'center', border: '1px solid rgba(255, 215, 0, 0.3)' }}>
                        <div style={{ color: 'var(--text-muted)', marginBottom: '0.5rem', fontSize: '0.9rem' }}>Total<br />Vehicles</div>
                        <div style={{ fontSize: '1.4rem', fontWeight: 'bold', color: 'var(--primary)' }}>{stats.TotalCount}</div>
                    </div>
                </div>
            )}

            {/* HISTORY VIEW (TABLE) */}
            {activeTab === 'history' && (
                <div style={{ overflowX: 'auto' }}>

                    {/* EXPORT BUTTON */}
                    <div style={{ marginBottom: '1rem', display: 'flex', justifyContent: 'flex-end' }}>
                        <button
                            onClick={downloadPDF}
                            className="btn"
                            disabled={transactions.length === 0}
                            style={{
                                background: '#ef4444',
                                color: 'white',
                                width: 'auto',
                                padding: '0.5rem 1.5rem',
                                fontSize: '0.9rem',
                                opacity: transactions.length === 0 ? 0.5 : 1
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
                                <th style={{ padding: '0.75rem' }}>Phone</th>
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
                                    <td colSpan="8" style={{ padding: '2rem', textAlign: 'center', color: 'var(--text-muted)' }}>
                                        No Records Found
                                    </td>
                                </tr>
                            ) : (
                                transactions.map((tx, index) => (
                                    <tr key={tx.id} style={{ borderBottom: '1px solid var(--border-color)' }}>
                                        <td style={{ padding: '0.75rem' }}>{index + 1}</td>
                                        <td style={{ padding: '0.75rem', fontWeight: 'bold' }}>{tx.car_number}</td>
                                        <td style={{ padding: '0.75rem' }}>{tx.phone || '-'}</td>
                                        <td style={{ padding: '0.75rem' }}>{tx.category}</td>
                                        <td style={{ padding: '0.75rem' }}>{tx.service_type}</td>
                                        <td style={{ padding: '0.75rem', color: tx.payment_method === 'Cash' ? '#34d399' : '#a78bfa' }}>
                                            {tx.payment_method}
                                        </td>
                                        <td style={{ padding: '0.75rem', color: 'var(--text-muted)' }}>{tx.remarks || '-'}</td>
                                        <td style={{ padding: '0.75rem', fontWeight: 'bold' }}>₹{tx.amount}</td>
                                    </tr>
                                ))
                            )}
                        </tbody>
                    </table>
                </div>
            )}
        </div>
    );
};

export default AdminDashboard;
