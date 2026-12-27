package com.ticketdesk.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.ticketdesk.dto.*;
import com.ticketdesk.exception.ResourceNotFoundException;
import com.ticketdesk.model.TicketPriority;
import com.ticketdesk.model.TicketStatus;
import com.ticketdesk.service.AttachmentService;
import com.ticketdesk.service.TicketService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest({TicketController.class, DashboardController.class})
class TicketControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @MockBean
    private TicketService ticketService;

    @MockBean
    private AttachmentService attachmentService;

    @Test
    void createTicket_returns201() throws Exception {
        TicketSummaryResponse created = new TicketSummaryResponse(
                1L, "Email outage", "Cannot send emails", "Email",
                TicketPriority.HIGH, TicketStatus.OPEN, Instant.now(), Instant.now());
        when(ticketService.createTicket(any(CreateTicketRequest.class))).thenReturn(created);

        mockMvc.perform(post("/api/tickets")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new CreateTicketRequest(
                                "Email outage", "Cannot send emails", "Email", TicketPriority.HIGH))))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.status").value("OPEN"));
    }

    @Test
    void createTicket_validationFailureReturns400() throws Exception {
        mockMvc.perform(post("/api/tickets")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.error").value("Validation failed"));
    }

    @Test
    void listTickets_forwardsQueryParams() throws Exception {
        when(ticketService.listTickets("OPEN", "HIGH", "Network"))
                .thenReturn(List.of());

        mockMvc.perform(get("/api/tickets")
                        .param("status", "OPEN")
                        .param("priority", "HIGH")
                        .param("category", "Network"))
                .andExpect(status().isOk())
                .andExpect(content().json("[]"));
    }

    @Test
    void getTicket_notFoundReturns404() throws Exception {
        when(ticketService.getTicketDetail(99L)).thenThrow(new ResourceNotFoundException("Ticket not found: 99"));

        mockMvc.perform(get("/api/tickets/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.error").value("Ticket not found: 99"));
    }

    @Test
    void updateStatus_returnsUpdatedTicket() throws Exception {
        TicketSummaryResponse updated = new TicketSummaryResponse(
                1L, "Email outage", "Cannot send emails", "Email",
                TicketPriority.HIGH, TicketStatus.RESOLVED, Instant.now(), Instant.now());
        when(ticketService.updateStatus(eq(1L), any(UpdateStatusRequest.class))).thenReturn(updated);

        mockMvc.perform(patch("/api/tickets/1/status")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"RESOLVED\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("RESOLVED"));
    }

    @Test
    void addComment_returns201() throws Exception {
        CommentResponse comment = new CommentResponse(5L, 1L, null, "Dana", "Fixed DNS", Instant.now());
        when(ticketService.addComment(eq(1L), any(CreateCommentRequest.class))).thenReturn(comment);

        mockMvc.perform(post("/api/tickets/1/comments")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new CreateCommentRequest("Dana", "Fixed DNS", null))))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(5))
                .andExpect(jsonPath("$.authorName").value("Dana"));
    }

    @Test
    void presignAttachment_returns201WithUploadUrl() throws Exception {
        PresignAttachmentResponse resp = new PresignAttachmentResponse(
                12L, "shot.png", "image/png", 2048L,
                "uploads/1/uuid-shot.png", "thumbnails/1/uuid-shot.png.png",
                "https://bucket.s3.amazonaws.com/presigned", 600L);
        when(attachmentService.createPresignedUpload(eq(1L), any(PresignAttachmentRequest.class))).thenReturn(resp);

        mockMvc.perform(post("/api/tickets/1/attachments/presign")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new PresignAttachmentRequest("shot.png", "image/png", 2048L))))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.attachmentId").value(12))
                .andExpect(jsonPath("$.uploadUrl").value("https://bucket.s3.amazonaws.com/presigned"));
    }

    @Test
    void dashboard_returnsCounts() throws Exception {
        DashboardResponse resp = new DashboardResponse(
                3L,
                Map.of("OPEN", 2L, "IN_PROGRESS", 1L, "RESOLVED", 0L, "CLOSED", 0L),
                Map.of("LOW", 1L, "MEDIUM", 1L, "HIGH", 1L, "CRITICAL", 0L)
        );
        when(ticketService.getDashboard()).thenReturn(resp);

        mockMvc.perform(get("/api/dashboard"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalTickets").value(3))
                .andExpect(jsonPath("$.byStatus.OPEN").value(2));
    }
}
