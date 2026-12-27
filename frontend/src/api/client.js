// All API requests use relative /api/* paths so CloudFront routes them
// cleanly to the Application Load Balancer without CORS overhead.

async function request(path, options = {}) {
  const response = await fetch(path, {
    headers: {
      'Content-Type': 'application/json',
      ...(options.headers || {}),
    },
    ...options,
  });

  if (!response.ok) {
    let message = `Request failed (${response.status})`;
    try {
      const data = await response.json();
      if (data.error) {
        message = data.details
          ? `${data.error}: ${Object.values(data.details).join(', ')}`
          : data.error;
      }
    } catch {
      // Ignore non-JSON error bodies
    }
    throw new Error(message);
  }

  return response.status === 204 ? null : response.json();
}

export const api = {
  getHealth: () => request('/api/health'),
  getDashboard: () => request('/api/dashboard'),
  listTickets: ({ status, priority, category } = {}) => {
    const params = new URLSearchParams();
    if (status) params.set('status', status);
    if (priority) params.set('priority', priority);
    if (category) params.set('category', category);
    const qs = params.toString();
    return request(`/api/tickets${qs ? `?${qs}` : ''}`);
  },
  getTicket: (id) => request(`/api/tickets/${id}`),
  createTicket: (payload) =>
    request('/api/tickets', {
      method: 'POST',
      body: JSON.stringify(payload),
    }),
  updateStatus: (id, status) =>
    request(`/api/tickets/${id}/status`, {
      method: 'PATCH',
      body: JSON.stringify({ status }),
    }),
  addComment: (id, payload) =>
    request(`/api/tickets/${id}/comments`, {
      method: 'POST',
      body: JSON.stringify(payload),
    }),
  presignAttachment: (id, payload) =>
    request(`/api/tickets/${id}/attachments/presign`, {
      method: 'POST',
      body: JSON.stringify(payload),
    }),
  uploadDirectToS3: async (uploadUrl, file) => {
    const response = await fetch(uploadUrl, {
      method: 'PUT',
      headers: {
        'Content-Type': file.type || 'application/octet-stream',
      },
      body: file,
    });
    if (!response.ok) {
      throw new Error(`Direct S3 upload failed (${response.status})`);
    }
  },
};
