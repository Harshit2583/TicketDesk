package com.ticketdesk.dto;

import com.ticketdesk.model.TicketPriority;
import com.ticketdesk.model.TicketStatus;

import java.time.Instant;
import java.util.List;

public record TicketDetailResponse(
        Long id,
        String title,
        String description,
        String category,
        TicketPriority priority,
        TicketStatus status,
        Instant createdAt,
        Instant updatedAt,
        List<CommentResponse> comments,
        List<AttachmentResponse> attachments
) {}
