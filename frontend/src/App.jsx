import React, { useEffect, useState } from 'react';
import { api } from './api/client.js';
import DashboardView from './components/DashboardView.jsx';
import TicketListView from './components/TicketListView.jsx';
import CreateTicketView from './components/CreateTicketView.jsx';
import TicketDetailView from './components/TicketDetailView.jsx';

export default function App() {
  const [view, setView] = useState('dashboard');
  const [selectedTicketId, setSelectedTicketId] = useState(null);
  const [listFilters, setListFilters] = useState({});
  const [health, setHealth] = useState(null);

  useEffect(() => {
    api.getHealth()
      .then((res) => setHealth(res.status === 'UP' ? 'UP' : 'DOWN'))
      .catch(() => setHealth('DOWN'));
  }, []);

  const openList = (filters = {}) => {
    setListFilters(filters);
    setView('tickets');
  };

  const openDetail = (id) => {
    setSelectedTicketId(id);
    setView('detail');
  };

  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="topbar-inner">
          <button className="brand" onClick={() => setView('dashboard')}>
            <span className="brand-dot" />
            TicketDesk
          </button>

          <nav className="nav-tabs">
            <button
              className={`nav-tab ${view === 'dashboard' ? 'active' : ''}`}
              onClick={() => setView('dashboard')}
            >
              Dashboard
            </button>
            <button
              className={`nav-tab ${view === 'tickets' || view === 'detail' ? 'active' : ''}`}
              onClick={() => openList({})}
            >
              Tickets
            </button>
            <button
              className={`nav-tab ${view === 'create' ? 'active' : ''}`}
              onClick={() => setView('create')}
            >
              + Create
            </button>
          </nav>

          <div className="health-pill" title="Backend & PostgreSQL health via /api/health">
            <span className={`dot ${health === 'UP' ? 'dot-up' : health === 'DOWN' ? 'dot-down' : ''}`} />
            <span>{health ? `API ${health}` : 'Checking…'}</span>
          </div>
        </div>
      </header>

      <main className="main-container">
        {view === 'dashboard' && (
          <DashboardView
            onFilterNavigate={openList}
            onCreateClick={() => setView('create')}
          />
        )}
        {view === 'tickets' && (
          <TicketListView
            initialFilters={listFilters}
            onSelectTicket={openDetail}
            onCreateClick={() => setView('create')}
          />
        )}
        {view === 'create' && (
          <CreateTicketView
            onCreated={openDetail}
            onCancel={() => openList({})}
          />
        )}
        {view === 'detail' && selectedTicketId && (
          <TicketDetailView
            ticketId={selectedTicketId}
            onBack={() => openList({})}
          />
        )}
      </main>
    </div>
  );
}
