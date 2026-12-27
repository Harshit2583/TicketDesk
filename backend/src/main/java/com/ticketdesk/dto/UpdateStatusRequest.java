package com.ticketdesk.dto;

import com.ticketdesk.model.TicketStatus;
import jakarta.validation.constraints.NotNull;

public record UpdateStatusRequest(
        @NotNull(message = "Status is required")
        TicketStatus status
) {}
