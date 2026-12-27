import React, { useEffect, useState } from 'react';
import { api } from '../api/client.js';

const STATUSES = ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'];
const PRIORITIES = ['LOW', 'MEDIUM', 'HIGH', 'CRITICAL'];

export default function DashboardView({ onFilterNavigate, onCreateClick }) {
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);

  const load = async () => {
    setLoading(true);
    setError('');
    try {
      const result = await api.getDashboard();
      setData(result);
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  if (loading) return <div className="panel muted">Loading dashboard metrics…</div>;
  if (error) {
    return (
      <div className="panel error-box">
        <strong>Could not load dashboard:</strong> {error}
        <button className="btn btn-secondary" onClick={load} style={{ marginLeft: 12 }}>
          Retry
        </button>
      </div>
    );
  }

  const total = data?.totalTickets || 0;

  return (
    <div className="stack-lg">
      <div className="section-header">
        <div>
          <h1>Support Operations Dashboard</h1>
          <p className="muted">Live ticket counts grouped by workflow status and priority.</p>
        </div>
        <button className="btn btn-primary" onClick={onCreateClick}>
          + New Ticket
        </button>
      </div>

      <div className="kpi-grid">
        <div className="kpi-card total">
          <span className="kpi-label">Total Tickets</span>
          <strong className="kpi-value">{total}</strong>
        </div>
        {STATUSES.map((status) => (
          <button
            key={status}
            className="kpi-card clickable"
            onClick={() => onFilterNavigate({ status })}
            title={`View ${status} tickets`}
          >
            <span className="kpi-label">{status.replace('_', ' ')}</span>
            <strong className={`kpi-value text-status-${status.toLowerCase()}`}>
              {data?.byStatus?.[status] ?? 0}
            </strong>
          </button>
        ))}
      </div>

      <div className="grid-2">
        <section className="panel">
          <h2>Tickets by Status</h2>
          <div className="bar-list">
            {STATUSES.map((status) => {
              const count = data?.byStatus?.[status] ?? 0;
              const pct = total > 0 ? Math.round((count / total) * 100) : 0;
              return (
                <div key={status} className="bar-row">
                  <div className="bar-meta">
                    <span>{status.replace('_', ' ')}</span>
                    <strong>
                      {count} <span className="muted">({pct}%)</span>
                    </strong>
                  </div>
                  <div className="bar-track">
                    <div
                      className={`bar-fill fill-status-${status.toLowerCase()}`}
                      style={{ width: `${pct}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        </section>

        <section className="panel">
          <h2>Tickets by Priority</h2>
          <div className="bar-list">
            {PRIORITIES.map((priority) => {
              const count = data?.byPriority?.[priority] ?? 0;
              const pct = total > 0 ? Math.round((count / total) * 100) : 0;
              return (
                <div key={priority} className="bar-row">
                  <div className="bar-meta">
                    <span>{priority}</span>
                    <strong>
                      {count} <span className="muted">({pct}%)</span>
                    </strong>
                  </div>
                  <div className="bar-track">
                    <div
                      className={`bar-fill fill-priority-${priority.toLowerCase()}`}
                      style={{ width: `${pct}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      </div>
    </div>
  );
}
