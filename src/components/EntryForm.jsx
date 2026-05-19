import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { db } from '../firebase';
import { collection, query, where, getDocs, addDoc, setDoc, doc, Timestamp, orderBy, limit } from 'firebase/firestore';
import { Camera, CameraResultType, CameraSource } from '@capacitor/camera';
import axios from 'axios';

const EntryForm = () => {
    const navigate = useNavigate();
    const [formData, setFormData] = useState({
        carNumber: '',
        name: '',
        phone: '',
        category: 'Hatchback', // Default
        serviceType: 'Full Wash', // Default
        deadlineTime: '',
        remarks: '' // New Field
    });

    const [price, setPrice] = useState(400);
    const [loading, setLoading] = useState(false);

    // Initialize Deadline to Now + 1 Hour
    useEffect(() => {
        const now = new Date();
        now.setHours(now.getHours() + 1);
        const timeString = now.toTimeString().slice(0, 5);
        setFormData(prev => ({ ...prev, deadlineTime: timeString }));
    }, []);

    // Pricing Logic
    useEffect(() => {
        let basePrice = 0;
        const { category, serviceType } = formData;

        if (category === '2-Wheeler') basePrice = 250;
        else if (category === 'Hatchback') basePrice = 400;
        else if (category === 'Sedan' || category === 'SUV') basePrice = 450;
        else if (category === 'MPV') basePrice = 500;

        if (serviceType === 'Body Wash' && category !== '2-Wheeler') {
            basePrice -= 50;
        }

        setPrice(basePrice);
    }, [formData.category, formData.serviceType]);

    // SPECIAL HANDLER: Auto-Format Car Number
    const handleCarNumberChange = (e) => {
        let value = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ''); // Strip non-alphanumeric

        // Format: XX-00-XX-0000
        // Logic: Insert hyphen after char 2, char 4, char 6
        if (value.length > 2) value = value.slice(0, 2) + '-' + value.slice(2);
        if (value.length > 5) value = value.slice(0, 5) + '-' + value.slice(5);
        if (value.length > 8) value = value.slice(0, 8) + '-' + value.slice(8);

        // Limit length (XX-00-XX-0000 is 13 chars)
        if (value.length > 13) value = value.slice(0, 13);

        setFormData(prev => ({ ...prev, carNumber: value }));
    };

    const handleChange = (e) => {
        const { name, value } = e.target;
        setFormData(prev => ({ ...prev, [name]: value }));
    };

    const handleCarNumberBlur = async (manualPlate = null) => {
        const plate = manualPlate || formData.carNumber;
        if (!plate) return;

        try {
            // 1. Fetch Customer Details (Name, Phone)
            const qCust = query(collection(db, 'Customers'), where('car_number', '==', plate));
            const custSnapshot = await getDocs(qCust);

            let fetchedData = {};
            if (!custSnapshot.empty) {
                const docData = custSnapshot.docs[0].data();
                fetchedData = {
                    name: docData.name || '',
                    phone: docData.phone_number || ''
                };
            }

            // 2. Fetch Last Transaction (Category, Remarks) for this plate
            const qTx = query(
                collection(db, 'Transactions'),
                where('car_number', '==', plate),
                orderBy('date', 'desc'),
                limit(1)
            );
            const txSnapshot = await getDocs(qTx);
            if (!txSnapshot.empty) {
                const txData = txSnapshot.docs[0].data();
                fetchedData = {
                    ...fetchedData,
                    category: txData.category || formData.category,
                    remarks: txData.remarks || formData.remarks
                };
            }

            if (Object.keys(fetchedData).length > 0) {
                setFormData(prev => ({ ...prev, ...fetchedData, carNumber: plate }));
            }
        } catch (error) {
            console.error("Error searching history:", error);
        }
    };

    const scanVehicle = async () => {
        setLoading(true);
        try {
            const image = await Camera.getPhoto({
                quality: 90,
                allowEditing: false,
                resultType: CameraResultType.Base64,
                source: CameraSource.Camera
            });

            if (image && image.base64String) {
                // Plate Recognizer API Call
                const response = await axios.post('https://api.platerecognizer.com/v1/plate-reader/', {
                    upload: image.base64String,
                    regions: ['in'] // Focus on India
                }, {
                    headers: {
                        'Authorization': 'Token 7149d59f3cb2929e46a1df8a76d8b0e774574945' // Temporary Dev Token
                    }
                });

                if (response.data.results && response.data.results.length > 0) {
                    const result = response.data.results[0];
                    const plate = result.plate.toUpperCase();
                    const vehicle = result.vehicle || {};
                    const make = vehicle.make ? vehicle.make[0].make : '';
                    const model = vehicle.model ? vehicle.model[0].model : '';
                    const type = vehicle.type || '';

                    // Map API types to our categories
                    let mappedCategory = formData.category;
                    if (type === 'suv') mappedCategory = 'SUV';
                    else if (type === 'sedan') mappedCategory = 'Sedan';
                    else if (type === 'hatchback') mappedCategory = 'Hatchback';
                    else if (type === 'mpv') mappedCategory = 'MPV';
                    else if (type === 'motorcycle') mappedCategory = '2-Wheeler';

                    const newRemarks = `${make} ${model}`.trim();

                    setFormData(prev => ({
                        ...prev,
                        carNumber: plate,
                        category: mappedCategory,
                        remarks: newRemarks || prev.remarks
                    }));

                    // After scanning, fetch history for this plate
                    handleCarNumberBlur(plate);
                } else {
                    alert("No plate detected. Please try clearly again.");
                }
            }
        } catch (error) {
            console.error("Scan Error:", error);
            alert("Scan failed. Error: " + (error.response?.data?.err || error.message));
        }
        setLoading(false);
    };

    const saveCustomer = async () => {
        try {
            await setDoc(doc(db, "Customers", formData.carNumber), {
                car_number: formData.carNumber,
                name: formData.name,
                phone_number: formData.phone
            });
        } catch (e) {
            console.error("Error saving customer", e);
        }
    };

    const validate = () => {
        // Regex for: XX-00-XX-0000
        const carRegex = /^[A-Z0-9]{2}-[0-9]{2}-[A-Z0-9]{1,2}-[0-9]{1,4}$/;
        if (formData.carNumber.length < 8) {
            alert("Please enter a valid Vehicle Number (e.g., KL-10-BK-7864)");
            return false;
        }

        const phoneRegex = /^\d{10}$/;
        if (!phoneRegex.test(formData.phone)) {
            alert("Phone number must be exactly 10 digits.");
            return false;
        }
        return true;
    };

    const handleSubmit = async () => {
        if (!validate()) return;
        setLoading(true);
        try {
            await saveCustomer();

            const deadlineDate = new Date();
            const [hours, minutes] = formData.deadlineTime.split(':');
            deadlineDate.setHours(hours, minutes, 0, 0);

            const transactionData = {
                car_number: formData.carNumber,
                date: Timestamp.now(),
                deadline: Timestamp.fromDate(deadlineDate),
                service_type: formData.serviceType,
                category: formData.category,
                amount_paid: price,
                payment_method: 'Unpaid',
                status: 'Pending',
                phone: formData.phone, // NEW: Save phone for WhatsApp notifications
                remarks: formData.remarks || '' // Save Remarks
            };

            await addDoc(collection(db, 'Transactions'), transactionData);

            alert("Success! Added to Queue.");
            navigate('/queue');

        } catch (error) {
            console.error("Error submitting transaction", error);
            alert("Error: " + error.message);
        }
        setLoading(false);
    };

    return (
        <div className="glass-panel">
            <h2 style={{ marginBottom: '0.5rem' }}>New Entry</h2>

            <div className="grid-cols-2">
                <div className="input-group">
                    <label>Vehicle Number</label>
                    <div style={{ display: 'flex', gap: '0.5rem' }}>
                        <input
                            name="carNumber"
                            value={formData.carNumber}
                            onChange={handleCarNumberChange}
                            onBlur={() => handleCarNumberBlur()}
                            placeholder="KL-10-BK-7864"
                            style={{ flex: 1 }}
                        />
                        <button
                            className="btn btn-primary"
                            onClick={scanVehicle}
                            disabled={loading}
                            style={{ width: '45px', minWidth: '45px', padding: '0', borderRadius: '12px' }}
                            title="Scan Vehicle"
                        >
                            <svg viewBox="0 0 24 24" width="20" height="20" fill="currentColor">
                                <path d="M4 4h3V2H4c-1.1 0-2 .9-2 2v3h2V4zm16 0h-3v2h3v3h2V4c0-1.1-.9-2-2-2zM4 20h3v2H4c-1.1 0-2-.9-2-2v-3h2v3zm16 0h-3v-2h3v-3h2v3c0 1.1-.9 2-2 2zM12 9c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3zm0 4.5c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5z" />
                            </svg>
                        </button>
                    </div>
                </div>
                <div className="input-group">
                    <label>Total Amount (₹)</label>
                    <input
                        value={price}
                        readOnly
                        style={{ fontWeight: 'bold', fontSize: '1.2rem', color: 'var(--success)', textAlign: 'center' }}
                    />
                </div>
            </div>

            <div className="grid-cols-2">
                <div className="input-group">
                    <label>Customer Name</label>
                    <input name="name" value={formData.name} onChange={handleChange} placeholder="John Doe" />
                </div>
                <div className="input-group">
                    <label>Phone Number</label>
                    <input
                        name="phone"
                        value={formData.phone}
                        onChange={handleChange}
                        placeholder="9876543210"
                        maxLength={10}
                        type="tel"
                    />
                </div>
            </div>

            <div className="grid-cols-2">
                <div className="input-group">
                    <label>Category</label>
                    <select name="category" value={formData.category} onChange={handleChange}>
                        <option value="Hatchback">Hatchback</option>
                        <option value="2-Wheeler">2-Wheeler</option>
                        <option value="Sedan">Sedan</option>
                        <option value="SUV">SUV</option>
                        <option value="MPV">MPV</option>
                    </select>
                </div>
                <div className="input-group">
                    <label>Service Type</label>
                    <select name="serviceType" value={formData.serviceType} onChange={handleChange}>
                        <option value="Full Wash">Full Wash</option>
                        <option value="Body Wash">Body Wash</option>
                    </select>
                </div>
            </div>

            <div className="input-group">
                <label>Remarks (Vehicle Model)</label>
                <input
                    name="remarks"
                    value={formData.remarks}
                    onChange={handleChange}
                    placeholder="e.g. Swift, Activa 5G"
                />
            </div>

            <div className="input-group">
                <label>Delivery By</label>
                <input
                    type="time"
                    name="deadlineTime"
                    value={formData.deadlineTime}
                    onChange={handleChange}
                    style={{ fontWeight: 'bold', textAlign: 'center' }}
                />
            </div>

            <div style={{ marginTop: '0.5rem' }}>
                <button
                    className="btn btn-primary"
                    onClick={handleSubmit}
                    disabled={loading}
                    style={{ fontSize: '1rem', padding: '0.8rem' }}
                >
                    {loading ? 'Processing...' : 'ADD TO QUEUE'}
                </button>
            </div>
        </div>
    );
};

export default EntryForm;
