import React, { useState } from 'react';
import { api } from '../api/client.js';

const CATEGORIES = ['Hardware', 'Software', 'Network', 'Access & IAM', 'Email', 'Cloud / AWS', 'Other'];

export default function CreateTicketView({ onCreated, onCancel }) {
  const [form, setForm] = useState({
    title: '',
    description: '',
    category: 'Software',
    priority: 'MEDIUM',
  });
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  const handleSubmit = async (e) => {
    e.preventDefault();
    setSubmitting(true);
    setError('');
    try {
      const created = await api.createTicket(form);
      onCreated(created.id);
    } catch (err) {
      setError(err.message);
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="stack-lg narrow">
      <div className="section-header">
        <div>
          <h1>Create Support Ticket</h1>
          <p className="muted">Submit a new IT issue. You can attach screenshots on the ticket page.</p>
        </div>
        <button className="btn btn-secondary" onClick={onCancel}>
          Back
        </button>
      </div>

      <form className="panel stack-md" onSubmit={handleSubmit}>
        {error && <div className="error-box">{error}</div>}

        <label className="field">
          <span>Title *</span>
          <input
            type="text"
            required
            maxLength={200}
            placeholder="e.g., VPN disconnects after macOS update"
            value={form.title}
            onChange={(e) => setForm({ ...form, title: e.target.value })}
          />
        </label>

        <div className="grid-2">
          <label className="field">
            <span>Category *</span>
            <select
              value={form.category}
              onChange={(e) => setForm({ ...form, category: e.target.value })}
            >
              {CATEGORIES.map((cat) => (
                <option key={cat} value={cat}>
                  {cat}
                </option>
              ))}
            </select>
          </label>

          <label className="field">
            <span>Priority *</span>
            <select
              value={form.priority}
              onChange={(e) => setForm({ ...form, priority: e.target.value })}
            >
              <option value="LOW">Low</option>
              <option value="MEDIUM">Medium</option>
              <option value="HIGH">High</option>
              <option value="CRITICAL">Critical</option>
            </select>
          </label>
        </div>

        <label className="field">
          <span>Description *</span>
          <textarea
            required
            rows={5}
            maxLength={5000}
            placeholder="Describe the issue, steps to reproduce, and any error messages…"
            value={form.description}
            onChange={(e) => setForm({ ...form, description: e.target.value })}
          />
        </label>

        <div className="form-actions">
          <button type="button" className="btn btn-secondary" onClick={onCancel}>
            Cancel
          </button>
          <button type="submit" className="btn btn-primary" disabled={submitting}>
            {submitting ? 'Creating…' : 'Create Ticket'}
          </button>
        </div>
      </form>
    </div>
  );
}
