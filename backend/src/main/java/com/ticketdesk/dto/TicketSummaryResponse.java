package com.ticketdesk.dto;

import com.ticketdesk.model.TicketPriority;
import com.ticketdesk.model.TicketStatus;

import java.time.Instant;

public record TicketSummaryResponse(
        Long id,
        String title,
        String description,
        String category,
        TicketPriority priority,
        TicketStatus status,
        Instant createdAt,
        Instant updatedAt
) {}
