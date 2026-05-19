import React, { useState } from 'react';
import { db } from '../firebase';
import { doc, getDoc, setDoc } from 'firebase/firestore';

const LoginScreen = ({ onLogin, khalidLogo, snapviewLogo }) => {
    const [pin, setPin] = useState('');
    const [loading, setLoading] = useState(false);
    const [error, setError] = useState('');

    const handleLogin = async (e) => {
        e.preventDefault();
        setLoading(true);
        setError('');

        try {
            const securityRef = doc(db, 'AppSettings', 'security');
            const docSnap = await getDoc(securityRef);

            let validPin = '7864'; // Default PIN if not set in DB

            if (docSnap.exists()) {
                const data = docSnap.data();
                if (data.access_pin) {
                    validPin = data.access_pin;
                }
            } else {
                console.log("Security doc missing, using default.");
            }

            if (pin === validPin) {
                localStorage.setItem('auth_token', 'valid');
                onLogin();
            } else {
                setError('Invalid License Key');
            }

        } catch (err) {
            console.error("Login Error:", err);
            setError('Connection Error. Check Internet.');
        }

        setLoading(false);
    };

    return (
        <div style={{
            display: 'flex',
            flexDirection: 'column',
            justifyContent: 'space-between',
            alignItems: 'center',
            height: '100vh',
            padding: '2rem',
            background: 'var(--bg-color)',
            textAlign: 'center'
        }}>
            {/* Header Spacer */}
            <div style={{ flex: 1 }}></div>

            <div className="glass-panel" style={{ width: '100%', maxWidth: '350px' }}>
                {/* BRANDED LOGO */}
                <img
                    src={khalidLogo}
                    alt="Khalid & Co"
                    style={{ maxWidth: '150px', marginBottom: '1.5rem', filter: 'drop-shadow(0 0 10px rgba(255, 215, 0, 0.2))' }}
                />

                <h2 style={{ color: 'var(--primary)', marginBottom: '0.5rem', fontSize: '1.2rem' }}>CAR SPA ACCESS</h2>
                <div style={{ color: 'var(--text-muted)', marginBottom: '2rem', fontSize: '0.9rem' }}>
                    ENTER LICENSE KEY
                </div>

                <form onSubmit={handleLogin}>
                    <input
                        type="password"
                        value={pin}
                        onChange={(e) => setPin(e.target.value)}
                        placeholder="••••"
                        style={{
                            textAlign: 'center',
                            fontSize: '2rem',
                            letterSpacing: '0.8rem',
                            marginBottom: '1.5rem',
                            background: '#000',
                            border: '1px solid var(--border-color)',
                            padding: '1.5rem'
                        }}
                    />

                    {error && (
                        <div style={{ color: 'var(--danger)', marginBottom: '1rem', fontWeight: 'bold' }}>
                            {error}
                        </div>
                    )}

                    <button
                        type="submit"
                        className="btn btn-primary"
                        disabled={loading}
                        style={{ opacity: loading ? 0.7 : 1, padding: '1.25rem' }}
                    >
                        {loading ? 'VERIFYING...' : 'UNLOCK APP'}
                    </button>
                </form>

                <div style={{ marginTop: '2rem', fontSize: '0.75rem', color: '#444' }}>
                    Secure License Protection
                </div>
            </div>

            {/* Footer Spacer */}
            <div style={{ flex: 1, display: 'flex', alignItems: 'flex-end', paddingBottom: '2rem' }}>
                <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '0.5rem' }}>
                    <span style={{ fontSize: '0.65rem', color: '#666', textTransform: 'uppercase', letterSpacing: '1px' }}>
                        Powered by
                    </span>
                    <img src={snapviewLogo} alt="Snapview" style={{ height: '20px', opacity: 0.5 }} />
                </div>
            </div>
        </div>
    );
};

export default LoginScreen;
