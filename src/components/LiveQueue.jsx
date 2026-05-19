import React, { useState, useEffect } from 'react';
import { db } from '../firebase';
import { collection, query, where, onSnapshot, doc, updateDoc, deleteDoc } from 'firebase/firestore';

const LiveQueue = () => {
    const [queue, setQueue] = useState([]);
    const [selectedTx, setSelectedTx] = useState(null); // Modal State
    const [editAmount, setEditAmount] = useState(0);    // Editable Amount State
    const [editRemarks, setEditRemarks] = useState(''); // Editable Remarks State

    useEffect(() => {
        const q = query(
            collection(db, 'Transactions'),
            where('status', 'in', ['Pending', 'In-Progress'])
        );

        const unsubscribe = onSnapshot(q, (snapshot) => {
            const items = snapshot.docs.map(doc => ({ id: doc.id, ...doc.data() }));

            // Sort by DEADLINE ascending
            items.sort((a, b) => {
                const timeA = a.deadline ? a.deadline.seconds : a.date.seconds;
                const timeB = b.deadline ? b.deadline.seconds : b.date.seconds;
                return timeA - timeB;
            });

            setQueue(items);
        });

        return () => unsubscribe();
    }, []);

    // Open Modal
    const handleRowClick = (item) => {
        setSelectedTx(item);
        setEditAmount(item.amount_paid);
        setEditRemarks(item.remarks || '');
    };

    const handleStartWash = async (e, id) => {
        e.stopPropagation(); // Prevent opening modal
        try {
            const docRef = doc(db, 'Transactions', id);
            await updateDoc(docRef, { status: 'In-Progress' });
        } catch (error) {
            console.error("Error starting wash:", error);
        }
    };

    const handlePayment = async (method) => {
        if (!selectedTx) return;

        try {
            const docRef = doc(db, 'Transactions', selectedTx.id);
            await updateDoc(docRef, {
                status: 'Completed',
                amount_paid: Number(editAmount),
                payment_method: method,
                remarks: editRemarks // Also save remarks on payment
            });

            // Close Modal
            setSelectedTx(null);
        } catch (error) {
            console.error("Error completing payment:", error);
            alert("Payment failed");
        }
    };

    // NEW: Handle Cancel/Delete
    const handleCancel = async () => {
        if (!selectedTx) return;

        const confirmDelete = window.confirm("Are you sure you want to CANCEL this entry? It will be deleted permanently.");
        if (!confirmDelete) return;

        try {
            await deleteDoc(doc(db, 'Transactions', selectedTx.id));
            setSelectedTx(null); // Close modal
        } catch (error) {
            console.error("Error deleting document:", error);
            alert("Error deleting entry: " + error.message);
        }
    };

    const handleRemarksBlur = async () => {
        if (!selectedTx || selectedTx.remarks === editRemarks) return;
        try {
            await updateDoc(doc(db, 'Transactions', selectedTx.id), {
                remarks: editRemarks
            });
            setSelectedTx(prev => ({ ...prev, remarks: editRemarks }));
        } catch (error) {
            console.error("Error updating remarks:", error);
        }
    };

    const formatTime = (timestamp) => {
        if (!timestamp) return '';
        const date = timestamp.toDate();
        return date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    };

    return (
        <div className="glass-panel">
            <h2 style={{ marginBottom: '0.5rem', color: 'var(--primary)' }}>Live Queue</h2>

            <div className="queue-list">
                {queue.length === 0 ? (
                    <p style={{ color: 'var(--text-muted)', textAlign: 'center' }}>No vehicles in queue.</p>
                ) : (
                    queue.map(item => (
                        <div
                            key={item.id}
                            className="queue-item" // This class handles the click now
                            onClick={() => handleRowClick(item)}
                        >
                            <div>
                                <div style={{ display: 'flex', alignItems: 'center', gap: '1rem', marginBottom: '0.5rem' }}>
                                    <span style={{ fontSize: '1.25rem', fontWeight: 'bold' }}>{item.car_number}</span>
                                    <span className={`status-badge ${item.status === 'Pending' ? 'status-pending' : 'status-progress'}`}>
                                        {item.status}
                                    </span>
                                </div>
                                <div style={{ color: 'var(--text-muted)', fontSize: '0.9rem' }}>
                                    {item.serviceType} • {item.category}
                                </div>
                                {item.deadline && (
                                    <div style={{
                                        marginTop: '0.25rem',
                                        fontSize: '0.85rem',
                                        color: item.status === 'Pending' ? '#fbbf24' : '#60a5fa',
                                        fontWeight: 'bold'
                                    }}>
                                        Due by: {formatTime(item.deadline)}
                                    </div>
                                )}
                            </div>

                            <div style={{ display: 'flex', gap: '0.5rem' }}>
                                {item.status === 'Pending' && (
                                    <button
                                        className="btn btn-primary"
                                        style={{ padding: '0.5rem 1rem', width: 'auto' }}
                                        onClick={(e) => handleStartWash(e, item.id)}
                                    >
                                        Start Wash
                                    </button>
                                )}

                                {/* NEW: Optional WhatsApp Notify for In-Progress/Completed */}
                                {(item.status === 'In-Progress' || item.status === 'Completed') && (
                                    <button
                                        className="btn"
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
                                            marginRight: '0.5rem'
                                        }}
                                        onClick={(e) => {
                                            e.stopPropagation();
                                            const cleanPhone = (item.phone || '').trim();
                                            const message = `Hello! Your vehicle ${item.car_number} is ready at Khalid & Co Car Spa. Please come for pickup.`;
                                            const url = `whatsapp://send?phone=91${cleanPhone}&text=${encodeURIComponent(message)}`;
                                            window.location.assign(url);
                                        }}
                                    >
                                        <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
                                            <path d="M.057 24l1.687-6.163c-1.041-1.804-1.588-3.849-1.587-5.946.003-6.556 5.338-11.891 11.893-11.891 3.181.001 6.167 1.24 8.413 3.488 2.245 2.248 3.481 5.236 3.48 8.414-.003 6.557-5.338 11.892-11.893 11.892-1.99-.001-3.951-.5-5.688-1.448l-6.305 1.654zm6.597-3.807c1.676.995 3.276 1.591 5.392 1.592 5.448 0 9.886-4.434 9.889-9.885.002-5.462-4.415-9.89-9.881-9.892-5.452 0-9.887 4.434-9.889 9.884-.001 2.225.651 3.891 1.746 5.634l-.999 3.648 3.742-.981zm11.387-5.464c-.074-.124-.272-.198-.57-.347-.297-.149-1.758-.868-2.031-.967-.272-.099-.47-.149-.669.149-.198.297-.768.967-.941 1.165-.173.198-.347.223-.644.074-.297-.149-1.255-.462-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.297-.347.446-.521.151-.172.2-.296.3-.495.099-.198.05-.372-.025-.521-.075-.148-.669-1.611-.916-2.206-.242-.579-.487-.501-.669-.51l-.57-.01c-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.095 3.2 5.076 4.487.709.306 1.263.489 1.694.626.712.226 1.36.194 1.872.118.571-.085 1.758-.719 2.006-1.413.248-.695.248-1.29.173-1.414z" />
                                        </svg>
                                    </button>
                                )}
                            </div>
                        </div>
                    ))
                )}
            </div>

            {/* PAYMENT DETAILS POPUP MODAL */}
            {selectedTx && (
                <div className="modal-overlay" onClick={() => setSelectedTx(null)}>
                    <div className="modal-content" onClick={e => e.stopPropagation()}>
                        <h3 style={{ marginBottom: '1.5rem' }}>Transaction Details</h3>

                        <div className="grid-cols-2" style={{ marginBottom: '1rem' }}>
                            <div>
                                <label>Car Number</label>
                                <div style={{ fontWeight: 'bold', fontSize: '1.1rem' }}>{selectedTx.car_number}</div>
                            </div>
                            <div>
                                <label>Service</label>
                                <div style={{ fontSize: '0.9rem', color: 'var(--text-muted)' }}>
                                    {selectedTx.serviceType} <br /> ({selectedTx.category})
                                </div>
                            </div>
                        </div>

                        {/* Always show Remarks input */}
                        <div style={{ marginBottom: '1rem', padding: '0.5rem', background: 'rgba(255,255,255,0.05)', borderRadius: '8px' }}>
                            <label style={{ fontSize: '0.8rem' }}>Remarks</label>
                            <input
                                type="text"
                                value={editRemarks}
                                onChange={(e) => setEditRemarks(e.target.value)}
                                onBlur={handleRemarksBlur}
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
                                    boxSizing: 'border-box'
                                }}
                            />
                        </div>

                        <div style={{ marginBottom: '1.5rem' }}>
                            <label>Amount to Pay (₹)</label>
                            <input
                                type="number"
                                value={editAmount}
                                onChange={(e) => setEditAmount(e.target.value)}
                                style={{ fontSize: '1.5rem', fontWeight: 'bold', color: 'var(--success)' }}
                            />
                        </div>

                        <div className="grid-cols-2" style={{ marginBottom: '1rem' }}>
                            <button
                                className="btn btn-success"
                                onClick={() => handlePayment('Cash')}
                            >
                                Paid Cash
                            </button>
                            <button
                                className="btn btn-success"
                                style={{ background: '#8b5cf6' }}
                                onClick={() => handlePayment('UPI')}
                            >
                                Paid UPI
                            </button>
                        </div>

                        {/* CANCEL BUTTON */}
                        <button
                            className="btn btn-danger"
                            onClick={handleCancel}
                            style={{ marginBottom: '1rem' }}
                        >
                            Cancel Entry
                        </button>

                        <button
                            className="btn close-btn-highlight"
                            onClick={() => setSelectedTx(null)}
                        >
                            Close
                        </button>
                    </div>
                </div>
            )}
        </div>
    );
};

export default LiveQueue;
