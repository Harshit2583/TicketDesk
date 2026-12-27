package com.ticketdesk.controller;

import com.ticketdesk.dto.*;
import com.ticketdesk.service.AttachmentService;
import com.ticketdesk.service.TicketService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/tickets")
public class TicketController {

    private final TicketService ticketService;
    private final AttachmentService attachmentService;

    public TicketController(TicketService ticketService, AttachmentService attachmentService) {
        this.ticketService = ticketService;
        this.attachmentService = attachmentService;
    }

    @PostMapping
    public ResponseEntity<TicketSummaryResponse> createTicket(@Valid @RequestBody CreateTicketRequest request) {
        TicketSummaryResponse created = ticketService.createTicket(request);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    @GetMapping
    public List<TicketSummaryResponse> listTickets(
            @RequestParam(required = false) String status,
            @RequestParam(required = false) String priority,
            @RequestParam(required = false) String category) {
        return ticketService.listTickets(status, priority, category);
    }

    @GetMapping("/{id}")
    public TicketDetailResponse getTicket(@PathVariable Long id) {
        return ticketService.getTicketDetail(id);
    }

    @PatchMapping("/{id}/status")
    public TicketSummaryResponse updateStatus(@PathVariable Long id,
                                              @Valid @RequestBody UpdateStatusRequest request) {
        return ticketService.updateStatus(id, request);
    }

    @PostMapping("/{id}/comments")
    public ResponseEntity<CommentResponse> addComment(@PathVariable Long id,
                                                      @Valid @RequestBody CreateCommentRequest request) {
        CommentResponse created = ticketService.addComment(id, request);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    @PostMapping("/{id}/attachments/presign")
    public ResponseEntity<PresignAttachmentResponse> presignAttachment(
            @PathVariable Long id,
            @Valid @RequestBody PresignAttachmentRequest request) {
        PresignAttachmentResponse response = attachmentService.createPresignedUpload(id, request);
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }
}
