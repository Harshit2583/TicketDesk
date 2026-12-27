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
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class TicketServiceTest {

    @Mock
    private TicketRepository ticketRepository;

    @Mock
    private CommentRepository commentRepository;

    @Mock
    private AttachmentRepository attachmentRepository;

    @Mock
    private AttachmentService attachmentService;

    @InjectMocks
    private TicketService ticketService;

    private Ticket sampleTicket;

    @BeforeEach
    void setUp() {
        sampleTicket = new Ticket();
        sampleTicket.setId(42L);
        sampleTicket.setTitle("VPN drops on macOS");
        sampleTicket.setDescription("Disconnects every 10 minutes");
        sampleTicket.setCategory("Network");
        sampleTicket.setPriority(TicketPriority.HIGH);
        sampleTicket.setStatus(TicketStatus.OPEN);
        sampleTicket.setCreatedAt(Instant.now());
        sampleTicket.setUpdatedAt(Instant.now());
    }

    @Test
    void createTicket_setsOpenStatusAndTrimsFields() {
        when(ticketRepository.save(any(Ticket.class))).thenAnswer(inv -> {
            Ticket t = inv.getArgument(0);
            t.setId(1L);
            return t;
        });

        CreateTicketRequest req = new CreateTicketRequest(
                "  Laptop won't boot  ",
                "  Shows black screen  ",
                "  Hardware ",
                TicketPriority.CRITICAL
        );

        TicketSummaryResponse resp = ticketService.createTicket(req);

        assertThat(resp.id()).isEqualTo(1L);
        assertThat(resp.title()).isEqualTo("Laptop won't boot");
        assertThat(resp.description()).isEqualTo("Shows black screen");
        assertThat(resp.category()).isEqualTo("Hardware");
        assertThat(resp.priority()).isEqualTo(TicketPriority.CRITICAL);
        assertThat(resp.status()).isEqualTo(TicketStatus.OPEN);
    }

    @Test
    void listTickets_filtersByStatusPriorityAndCategory() {
        when(ticketRepository.findFiltered(TicketStatus.OPEN, TicketPriority.HIGH, "Network"))
                .thenReturn(List.of(sampleTicket));

        List<TicketSummaryResponse> results = ticketService.listTickets("open", "high", " Network ");

        assertThat(results).hasSize(1);
        assertThat(results.get(0).id()).isEqualTo(42L);
    }

    @Test
    void listTickets_invalidStatusThrowsBadRequest() {
        assertThatThrownBy(() -> ticketService.listTickets("BOGUS", null, null))
                .isInstanceOf(BadRequestException.class)
                .hasMessageContaining("Invalid status filter");
    }

    @Test
    void listTickets_invalidPriorityThrowsBadRequest() {
        assertThatThrownBy(() -> ticketService.listTickets(null, "URGENT", null))
                .isInstanceOf(BadRequestException.class)
                .hasMessageContaining("Invalid priority filter");
    }

    @Test
    void getTicketDetail_returnsCommentsAndAttachments() {
        Comment comment = new Comment();
        comment.setId(10L);
        comment.setTicket(sampleTicket);
        comment.setAuthorName("Alice");
        comment.setBody("Investigating DNS config");
        comment.setCreatedAt(Instant.now());

        when(ticketRepository.findById(42L)).thenReturn(Optional.of(sampleTicket));
        when(commentRepository.findByTicketIdOrderByCreatedAtAsc(42L)).thenReturn(List.of(comment));
        when(attachmentRepository.findByTicketIdOrderByCreatedAtAsc(42L)).thenReturn(List.of());

        TicketDetailResponse detail = ticketService.getTicketDetail(42L);

        assertThat(detail.id()).isEqualTo(42L);
        assertThat(detail.comments()).hasSize(1);
        assertThat(detail.comments().get(0).authorName()).isEqualTo("Alice");
        assertThat(detail.attachments()).isEmpty();
    }

    @Test
    void getTicketDetail_notFoundThrows404() {
        when(ticketRepository.findById(999L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> ticketService.getTicketDetail(999L))
                .isInstanceOf(ResourceNotFoundException.class);
    }

    @Test
    void updateStatus_transitionsTicketStatus() {
        when(ticketRepository.findById(42L)).thenReturn(Optional.of(sampleTicket));
        when(ticketRepository.save(any(Ticket.class))).thenAnswer(inv -> inv.getArgument(0));

        TicketSummaryResponse updated = ticketService.updateStatus(
                42L, new UpdateStatusRequest(TicketStatus.IN_PROGRESS));

        assertThat(updated.status()).isEqualTo(TicketStatus.IN_PROGRESS);
    }

    @Test
    void addComment_supportsThreadedReply() {
        Comment parent = new Comment();
        parent.setId(7L);
        parent.setTicket(sampleTicket);

        when(ticketRepository.findById(42L)).thenReturn(Optional.of(sampleTicket));
        when(commentRepository.findById(7L)).thenReturn(Optional.of(parent));
        when(commentRepository.save(any(Comment.class))).thenAnswer(inv -> {
            Comment c = inv.getArgument(0);
            c.setId(8L);
            return c;
        });

        CommentResponse resp = ticketService.addComment(
                42L, new CreateCommentRequest("Bob", "Same issue here", 7L));

        assertThat(resp.id()).isEqualTo(8L);
        assertThat(resp.parentCommentId()).isEqualTo(7L);
        assertThat(resp.ticketId()).isEqualTo(42L);
    }

    @Test
    void addComment_rejectsParentFromAnotherTicket() {
        Ticket other = new Ticket();
        other.setId(99L);

        Comment foreignParent = new Comment();
        foreignParent.setId(7L);
        foreignParent.setTicket(other);

        when(ticketRepository.findById(42L)).thenReturn(Optional.of(sampleTicket));
        when(commentRepository.findById(7L)).thenReturn(Optional.of(foreignParent));

        assertThatThrownBy(() -> ticketService.addComment(
                42L, new CreateCommentRequest("Bob", "Reply", 7L)))
                .isInstanceOf(BadRequestException.class);
    }

    @Test
    void getDashboard_returnsZeroFilledMapsAndTotals() {
        when(ticketRepository.countGroupedByStatus()).thenReturn(List.of(
                new Object[]{TicketStatus.OPEN, 3L},
                new Object[]{TicketStatus.RESOLVED, 2L}
        ));
        when(ticketRepository.countGroupedByPriority()).thenReturn(List.of(
                new Object[]{TicketPriority.HIGH, 4L},
                new Object[]{TicketPriority.LOW, 1L}
        ));

        DashboardResponse dashboard = ticketService.getDashboard();

        assertThat(dashboard.totalTickets()).isEqualTo(5L);
        assertThat(dashboard.byStatus())
                .containsEntry("OPEN", 3L)
                .containsEntry("IN_PROGRESS", 0L)
                .containsEntry("RESOLVED", 2L)
                .containsEntry("CLOSED", 0L);
        assertThat(dashboard.byPriority())
                .containsEntry("LOW", 1L)
                .containsEntry("MEDIUM", 0L)
                .containsEntry("HIGH", 4L)
                .containsEntry("CRITICAL", 0L);
    }
}
