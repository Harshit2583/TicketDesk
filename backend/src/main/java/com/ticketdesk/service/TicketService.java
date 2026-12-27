package com.ticketdesk.service;

import com.ticketdesk.dto.*;
import com.ticketdesk.exception.BadRequestException;
import com.ticketdesk.exception.ResourceNotFoundException;
import com.ticketdesk.model.Comment;
import com.ticketdesk.model.Ticket;
import com.ticketdesk.model.TicketPriority;
import com.ticketdesk.model.TicketStatus;
import com.ticketdesk.repository.AttachmentRepository;
import com.ticketdesk.repository.CommentRepository;
import com.ticketdesk.repository.TicketRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@Service
public class TicketService {

    private final TicketRepository ticketRepository;
    private final CommentRepository commentRepository;
    private final AttachmentRepository attachmentRepository;
    private final AttachmentService attachmentService;

    public TicketService(TicketRepository ticketRepository,
                         CommentRepository commentRepository,
                         AttachmentRepository attachmentRepository,
                         AttachmentService attachmentService) {
        this.ticketRepository = ticketRepository;
        this.commentRepository = commentRepository;
        this.attachmentRepository = attachmentRepository;
        this.attachmentService = attachmentService;
    }

    @Transactional
    public TicketSummaryResponse createTicket(CreateTicketRequest request) {
        Ticket ticket = new Ticket();
        ticket.setTitle(request.title().trim());
        ticket.setDescription(request.description().trim());
        ticket.setCategory(request.category().trim());
        ticket.setPriority(request.priority());
        ticket.setStatus(TicketStatus.OPEN);

        Ticket saved = ticketRepository.save(ticket);
        return toSummary(saved);
    }

    @Transactional(readOnly = true)
    public List<TicketSummaryResponse> listTickets(String status, String priority, String category) {
        TicketStatus parsedStatus = parseStatus(status);
        TicketPriority parsedPriority = parsePriority(priority);
        String normalizedCategory = StringUtils.hasText(category) ? category.trim() : null;

        return ticketRepository.findFiltered(parsedStatus, parsedPriority, normalizedCategory)
                .stream()
                .map(this::toSummary)
                .toList();
    }

    @Transactional(readOnly = true)
    public TicketDetailResponse getTicketDetail(Long id) {
        Ticket ticket = ticketRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Ticket not found: " + id));

        List<CommentResponse> comments = commentRepository.findByTicketIdOrderByCreatedAtAsc(id)
                .stream()
                .map(this::toCommentResponse)
                .toList();

        List<AttachmentResponse> attachments = attachmentRepository.findByTicketIdOrderByCreatedAtAsc(id)
                .stream()
                .map(attachmentService::toResponse)
                .toList();

        return new TicketDetailResponse(
                ticket.getId(),
                ticket.getTitle(),
                ticket.getDescription(),
                ticket.getCategory(),
                ticket.getPriority(),
                ticket.getStatus(),
                ticket.getCreatedAt(),
                ticket.getUpdatedAt(),
                comments,
                attachments
        );
    }

    @Transactional
    public TicketSummaryResponse updateStatus(Long id, UpdateStatusRequest request) {
        Ticket ticket = ticketRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Ticket not found: " + id));

        ticket.setStatus(request.status());
        Ticket updated = ticketRepository.save(ticket);
        return toSummary(updated);
    }

    @Transactional
    public CommentResponse addComment(Long ticketId, CreateCommentRequest request) {
        Ticket ticket = ticketRepository.findById(ticketId)
                .orElseThrow(() -> new ResourceNotFoundException("Ticket not found: " + ticketId));

        if (request.parentCommentId() != null) {
            Comment parent = commentRepository.findById(request.parentCommentId())
                    .orElseThrow(() -> new ResourceNotFoundException(
                            "Parent comment not found: " + request.parentCommentId()));
            if (!parent.getTicket().getId().equals(ticketId)) {
                throw new BadRequestException("Parent comment does not belong to ticket " + ticketId);
            }
        }

        Comment comment = new Comment();
        comment.setTicket(ticket);
        comment.setParentCommentId(request.parentCommentId());
        comment.setAuthorName(request.authorName().trim());
        comment.setBody(request.body().trim());

        Comment saved = commentRepository.save(comment);
        return toCommentResponse(saved);
    }

    @Transactional(readOnly = true)
    public DashboardResponse getDashboard() {
        Map<String, Long> byStatus = new LinkedHashMap<>();
        for (TicketStatus s : TicketStatus.values()) {
            byStatus.put(s.name(), 0L);
        }
        long total = 0L;
        for (Object[] row : ticketRepository.countGroupedByStatus()) {
            TicketStatus status = (TicketStatus) row[0];
            long count = ((Number) row[1]).longValue();
            byStatus.put(status.name(), count);
            total += count;
        }

        Map<String, Long> byPriority = new LinkedHashMap<>();
        for (TicketPriority p : TicketPriority.values()) {
            byPriority.put(p.name(), 0L);
        }
        for (Object[] row : ticketRepository.countGroupedByPriority()) {
            TicketPriority priority = (TicketPriority) row[0];
            long count = ((Number) row[1]).longValue();
            byPriority.put(priority.name(), count);
        }

        return new DashboardResponse(total, byStatus, byPriority);
    }

    private TicketStatus parseStatus(String raw) {
        if (!StringUtils.hasText(raw)) {
            return null;
        }
        try {
            return TicketStatus.valueOf(raw.trim().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException ex) {
            throw new BadRequestException("Invalid status filter: " + raw);
        }
    }

    private TicketPriority parsePriority(String raw) {
        if (!StringUtils.hasText(raw)) {
            return null;
        }
        try {
            return TicketPriority.valueOf(raw.trim().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException ex) {
            throw new BadRequestException("Invalid priority filter: " + raw);
        }
    }

    private TicketSummaryResponse toSummary(Ticket t) {
        return new TicketSummaryResponse(
                t.getId(),
                t.getTitle(),
                t.getDescription(),
                t.getCategory(),
                t.getPriority(),
                t.getStatus(),
                t.getCreatedAt(),
                t.getUpdatedAt()
        );
    }

    private CommentResponse toCommentResponse(Comment c) {
        return new CommentResponse(
                c.getId(),
                c.getTicket().getId(),
                c.getParentCommentId(),
                c.getAuthorName(),
                c.getBody(),
                c.getCreatedAt()
        );
    }
}
