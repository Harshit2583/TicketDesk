import React, { useEffect, useState } from 'react';
import { api } from '../api/client.js';
import { PriorityBadge, StatusBadge, formatDate } from './Badges.jsx';

const CATEGORIES = ['Hardware', 'Software', 'Network', 'Access & IAM', 'Email', 'Cloud / AWS', 'Other'];

export default function TicketListView({ initialFilters = {}, onSelectTicket, onCreateClick }) {
  const [filters, setFilters] = useState({
    status: initialFilters.status || '',
    priority: initialFilters.priority || '',
    category: initialFilters.category || '',
  });
  const [tickets, setTickets] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    setFilters({
      status: initialFilters.status || '',
      priority: initialFilters.priority || '',
      category: initialFilters.category || '',
    });
  }, [initialFilters.status, initialFilters.priority, initialFilters.category]);

  useEffect(() => {
    let active = true;
    const load = async () => {
      setLoading(true);
      setError('');
      try {
        const result = await api.listTickets(filters);
        if (active) setTickets(result);
      } catch (err) {
        if (active) setError(err.message);
      } finally {
        if (active) setLoading(false);
      }
    };
    load();
    return () => {
      active = false;
    };
  }, [filters]);

  const updateFilter = (key, value) => {
    setFilters((prev) => ({ ...prev, [key]: value }));
  };

  const resetFilters = () => setFilters({ status: '', priority: '', category: '' });

  return (
    <div className="stack-lg">
      <div className="section-header">
        <div>
          <h1>Support Tickets</h1>
          <p className="muted">Filter tickets by status, priority, or category.</p>
        </div>
        <button className="btn btn-primary" onClick={onCreateClick}>
          + New Ticket
        </button>
      </div>

      <section className="panel filter-bar">
        <label className="field-inline">
          <span>Status</span>
          <select value={filters.status} onChange={(e) => updateFilter('status', e.target.value)}>
            <option value="">All Statuses</option>
            <option value="OPEN">Open</option>
            <option value="IN_PROGRESS">In Progress</option>
            <option value="RESOLVED">Resolved</option>
            <option value="CLOSED">Closed</option>
          </select>
        </label>

        <label className="field-inline">
          <span>Priority</span>
          <select value={filters.priority} onChange={(e) => updateFilter('priority', e.target.value)}>
            <option value="">All Priorities</option>
            <option value="LOW">Low</option>
            <option value="MEDIUM">Medium</option>
            <option value="HIGH">High</option>
            <option value="CRITICAL">Critical</option>
          </select>
        </label>

        <label className="field-inline">
          <span>Category</span>
          <select value={filters.category} onChange={(e) => updateFilter('category', e.target.value)}>
            <option value="">All Categories</option>
            {CATEGORIES.map((cat) => (
              <option key={cat} value={cat}>
                {cat}
              </option>
            ))}
          </select>
        </label>

        <button className="btn btn-secondary" onClick={resetFilters}>
          Clear Filters
        </button>
      </section>

      {error && <div className="panel error-box">{error}</div>}

      <section className="panel table-wrap">
        {loading ? (
          <p className="muted">Loading tickets…</p>
        ) : tickets.length === 0 ? (
          <div className="empty-state">
            <p>No tickets match the current filters.</p>
            <button className="btn btn-primary" onClick={onCreateClick}>
              Create the first ticket
            </button>
          </div>
        ) : (
          <table>
            <thead>
              <tr>
                <th>ID</th>
                <th>Title</th>
                <th>Category</th>
                <th>Priority</th>
                <th>Status</th>
                <th>Created</th>
              </tr>
            </thead>
            <tbody>
              {tickets.map((t) => (
                <tr key={t.id} className="clickable-row" onClick={() => onSelectTicket(t.id)}>
                  <td className="mono">#{t.id}</td>
                  <td>
                    <strong className="row-title">{t.title}</strong>
                  </td>
                  <td>{t.category}</td>
                  <td>
                    <PriorityBadge priority={t.priority} />
                  </td>
                  <td>
                    <StatusBadge status={t.status} />
                  </td>
                  <td className="muted">{formatDate(t.createdAt)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </section>
    </div>
  );
}
