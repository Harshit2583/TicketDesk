package com.ticketdesk.controller;

import com.ticketdesk.dto.DashboardResponse;
import com.ticketdesk.service.TicketService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/dashboard")
public class DashboardController {

    private final TicketService ticketService;

    public DashboardController(TicketService ticketService) {
        this.ticketService = ticketService;
    }

    @GetMapping
    public DashboardResponse getDashboard() {
        return ticketService.getDashboard();
    }
}
