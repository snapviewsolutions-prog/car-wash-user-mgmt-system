import React, { useState, useEffect } from 'react';
import { BrowserRouter as Router, Routes, Route, NavLink, useLocation, useNavigate } from 'react-router-dom';
import { useSwipeable } from 'react-swipeable';
import EntryForm from './components/EntryForm';
import LiveQueue from './components/LiveQueue';
import AdminDashboard from './components/AdminDashboard';
import LoginScreen from './components/LoginScreen';

import khalidLogo from './assets/khalid_logo.png';
import snapviewLogo from './assets/snapview_logo.jpg';

const Footer = () => (
  <footer className="footer-container">
    <span className="footer-text">POWERED BY</span>
    <img src={snapviewLogo} alt="Snapview" className="builder-logo" />
  </footer>
);

const Header = ({ logo }) => {
  const location = useLocation();
  if (location.pathname !== '/') return null;
  return (
    <div className="header-logo-container">
      <img src={logo} alt="Khalid & Co Car Spa" className="header-logo" />
    </div>
  );
};

const SwipeContainer = () => {
  const navigate = useNavigate();
  const location = useLocation();

  const routesOrder = ['/', '/queue', '/admin'];

  const swipeHandlers = useSwipeable({
    onSwipedLeft: () => {
      const idx = routesOrder.indexOf(location.pathname);
      if (idx !== -1 && idx < routesOrder.length - 1) {
        navigate(routesOrder[idx + 1]);
      }
    },
    onSwipedRight: () => {
      const idx = routesOrder.indexOf(location.pathname);
      if (idx > 0) {
        navigate(routesOrder[idx - 1]);
      }
    },
    preventScrollOnSwipe: true,
    trackMouse: false
  });

  return (
    <div {...swipeHandlers} style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column', paddingTop: '3.5rem' }}>
      {/* BRANDED HEADER */}
      <Header logo={khalidLogo} />

      {/* Navigation Bar */}
      <nav className="nav-bar">
        <NavLink
          to="/"
          className={({ isActive }) => isActive ? "nav-link active" : "nav-link"}
        >
          New<br />Entry
        </NavLink>
        <NavLink
          to="/queue"
          className={({ isActive }) => isActive ? "nav-link active" : "nav-link"}
        >
          Live<br />Queue
        </NavLink>
        <NavLink
          to="/admin"
          className={({ isActive }) => isActive ? "nav-link active" : "nav-link"}
        >
          Admin<br />Dashboard
        </NavLink>
      </nav>

      <main style={{ paddingBottom: '1rem' }}>
        <Routes>
          <Route path="/" element={<EntryForm />} />
          <Route path="/queue" element={<LiveQueue />} />
          <Route path="/admin" element={<AdminDashboard />} />
        </Routes>
      </main>

      <Footer />
    </div>
  );
};

function App() {
  const [isAuthenticated, setIsAuthenticated] = useState(false);

  useEffect(() => {
    const auth = localStorage.getItem('auth_token');
    if (auth === 'valid') {
      setIsAuthenticated(true);
    }
  }, []);

  const handleLogin = () => {
    setIsAuthenticated(true);
  };

  if (!isAuthenticated) {
    return <LoginScreen onLogin={handleLogin} khalidLogo={khalidLogo} snapviewLogo={snapviewLogo} />;
  }

  return (
    <Router>
      <SwipeContainer />
    </Router>
  );
}

export default App;
