package com.ticketdesk.dto;

import java.util.Map;

public record DashboardResponse(
        long totalTickets,
        Map<String, Long> byStatus,
        Map<String, Long> byPriority
) {}
