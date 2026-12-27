import React, { useCallback, useEffect, useState } from 'react';
import { api } from '../api/client.js';
import { PriorityBadge, StatusBadge, formatBytes, formatDate } from './Badges.jsx';

const STATUSES = ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'];

export default function TicketDetailView({ ticketId, onBack }) {
  const [ticket, setTicket] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  // Status update
  const [updatingStatus, setUpdatingStatus] = useState(false);

  // Threaded comment form
  const [authorName, setAuthorName] = useState('');
  const [commentBody, setCommentBody] = useState('');
  const [replyTo, setReplyTo] = useState(null);
  const [postingComment, setPostingComment] = useState(false);

  // Presigned S3 upload state
  const [selectedFile, setSelectedFile] = useState(null);
  const [uploading, setUploading] = useState(false);
  const [uploadStatus, setUploadStatus] = useState('');

  const loadTicket = useCallback(async () => {
    setError('');
    try {
      const data = await api.getTicket(ticketId);
      setTicket(data);
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }, [ticketId]);

  useEffect(() => {
    setLoading(true);
    loadTicket();
  }, [loadTicket]);

  // Poll gently while any image attachment is still waiting for Lambda thumbnail generation
  useEffect(() => {
    if (!ticket) return;
    const pendingThumbs = ticket.attachments?.some(
      (a) => a.contentType?.startsWith('image/') && !a.thumbnailAvailable
    );
    if (!pendingThumbs) return;
    const timer = setInterval(loadTicket, 4000);
    return () => clearInterval(timer);
  }, [ticket, loadTicket]);

  const handleStatusChange = async (newStatus) => {
    setUpdatingStatus(true);
    setError('');
    try {
      await api.updateStatus(ticketId, newStatus);
      await loadTicket();
    } catch (err) {
      setError(err.message);
    } finally {
      setUpdatingStatus(false);
    }
  };

  const handleAddComment = async (e) => {
    e.preventDefault();
    setPostingComment(true);
    setError('');
    try {
      await api.addComment(ticketId, {
        authorName,
        body: commentBody,
        parentCommentId: replyTo ? replyTo.id : null,
      });
      setCommentBody('');
      setReplyTo(null);
      await loadTicket();
    } catch (err) {
      setError(err.message);
    } finally {
      setPostingComment(false);
    }
  };

  const handleUpload = async (e) => {
    e.preventDefault();
    if (!selectedFile) return;

    setUploading(true);
    setUploadStatus('Requesting presigned upload URL…');
    setError('');
    try {
      const presign = await api.presignAttachment(ticketId, {
        filename: selectedFile.name,
        contentType: selectedFile.type || 'application/octet-stream',
        fileSize: selectedFile.size,
      });

      setUploadStatus('Uploading directly to Amazon S3…');
      await api.uploadDirectToS3(presign.uploadUrl, selectedFile);

      setUploadStatus('Upload complete! Waiting for Lambda thumbnail…');
      setSelectedFile(null);
      e.target.reset();
      await loadTicket();
    } catch (err) {
      setError(err.message);
      setUploadStatus('');
    } finally {
      setUploading(false);
    }
  };

  if (loading) return <div className="panel muted">Loading ticket #{ticketId}…</div>;
  if (!ticket) {
    return (
      <div className="panel error-box">
        {error || 'Ticket not found.'}{' '}
        <button className="btn btn-secondary" onClick={onBack}>
          Back to list
        </button>
      </div>
    );
  }

  // Group comments into root notes and replies for threaded rendering
  const rootComments = ticket.comments.filter((c) => !c.parentCommentId);
  const repliesByParent = ticket.comments.reduce((acc, c) => {
    if (c.parentCommentId) {
      acc[c.parentCommentId] = acc[c.parentCommentId] || [];
      acc[c.parentCommentId].push(c);
    }
    return acc;
  }, {});

  const renderComment = (comment, depth = 0) => (
    <div key={comment.id} className={`comment ${depth > 0 ? 'comment-reply' : ''}`}>
      <div className="comment-header">
        <strong>{comment.authorName}</strong>
        <span className="muted">{formatDate(comment.createdAt)}</span>
      </div>
      <p className="comment-body">{comment.body}</p>
      <button
        type="button"
        className="link-btn"
        onClick={() => setReplyTo(comment)}
      >
        Reply
      </button>
      {(repliesByParent[comment.id] || []).map((child) => renderComment(child, depth + 1))}
    </div>
  );

  return (
    <div className="stack-lg">
      <button className="link-btn back-link" onClick={onBack}>
        ← Back to Tickets
      </button>

      {error && <div className="panel error-box">{error}</div>}

      <section className="panel stack-md">
        <div className="detail-header">
          <div>
            <div className="meta-row">
              <span className="mono muted">#{ticket.id}</span>
              <span className="chip">{ticket.category}</span>
              <PriorityBadge priority={ticket.priority} />
              <StatusBadge status={ticket.status} />
            </div>
            <h1>{ticket.title}</h1>
            <p className="muted">
              Created {formatDate(ticket.createdAt)} · Updated {formatDate(ticket.updatedAt)}
            </p>
          </div>

          <label className="field status-picker">
            <span>Update Status</span>
            <select
              value={ticket.status}
              disabled={updatingStatus}
              onChange={(e) => handleStatusChange(e.target.value)}
            >
              {STATUSES.map((s) => (
                <option key={s} value={s}>
                  {s.replace('_', ' ')}
                </option>
              ))}
            </select>
          </label>
        </div>

        <div className="description-box">{ticket.description}</div>
      </section>

      <div className="grid-2-uneven">
        {/* Threaded Comments */}
        <section className="panel stack-md">
          <h2>Threaded Comments ({ticket.comments.length})</h2>

          <div className="comment-list">
            {rootComments.length === 0 ? (
              <p className="muted">No comments yet. Add the first update below.</p>
            ) : (
              rootComments.map((c) => renderComment(c))
            )}
          </div>

          <form className="comment-form stack-sm" onSubmit={handleAddComment}>
            {replyTo && (
              <div className="reply-banner">
                Replying to <strong>{replyTo.authorName}</strong>
                <button type="button" className="link-btn" onClick={() => setReplyTo(null)}>
                  Cancel
                </button>
              </div>
            )}
            <label className="field">
              <span>Your Name</span>
              <input
                type="text"
                required
                maxLength={100}
                placeholder="e.g., Alex Rivera"
                value={authorName}
                onChange={(e) => setAuthorName(e.target.value)}
              />
            </label>
            <label className="field">
              <span>Note</span>
              <textarea
                required
                rows={3}
                maxLength={3000}
                placeholder="Share troubleshooting steps or status updates…"
                value={commentBody}
                onChange={(e) => setCommentBody(e.target.value)}
              />
            </label>
            <button className="btn btn-primary" type="submit" disabled={postingComment}>
              {postingComment ? 'Posting…' : replyTo ? 'Post Reply' : 'Post Comment'}
            </button>
          </form>
        </section>

        {/* Attachments & S3 Thumbnails */}
        <section className="panel stack-md">
          <div className="section-header-compact">
            <h2>Attachments ({ticket.attachments.length})</h2>
            <button className="btn btn-secondary btn-sm" onClick={loadTicket}>
              Refresh
            </button>
          </div>

          <form className="upload-box stack-sm" onSubmit={handleUpload}>
            <input
              type="file"
              accept="image/png,image/jpeg,image/webp,image/gif,application/pdf,text/plain"
              onChange={(e) => setSelectedFile(e.target.files?.[0] || null)}
            />
            <button
              type="submit"
              className="btn btn-primary btn-sm"
              disabled={!selectedFile || uploading}
            >
              {uploading ? 'Uploading…' : 'Upload to S3'}
            </button>
            {uploadStatus && <p className="muted small">{uploadStatus}</p>}
          </form>

          <div className="attachment-list">
            {ticket.attachments.length === 0 ? (
              <p className="muted small">
                Upload screenshots (PNG/JPEG/WebP/GIF) to trigger automatic Lambda thumbnail generation.
              </p>
            ) : (
              ticket.attachments.map((att) => (
                <div key={att.id} className="attachment-card">
                  <div className="thumb-frame">
                    {att.thumbnailAvailable && att.thumbnailUrl ? (
                      <img src={att.thumbnailUrl} alt={att.filename} />
                    ) : att.contentType?.startsWith('image/') ? (
                      <span className="muted small">Generating thumbnail…</span>
                    ) : (
                      <span className="mono small">FILE</span>
                    )}
                  </div>
                  <div className="attachment-meta">
                    <strong className="truncate">{att.filename}</strong>
                    <span className="muted small">
                      {formatBytes(att.fileSize)} · {att.contentType}
                    </span>
                    {att.downloadUrl && (
                      <a
                        className="link-btn"
                        href={att.downloadUrl}
                        target="_blank"
                        rel="noreferrer"
                      >
                        Open original ↗
                      </a>
                    )}
                  </div>
                </div>
              ))
            )}
          </div>
        </section>
      </div>
    </div>
  );
}
