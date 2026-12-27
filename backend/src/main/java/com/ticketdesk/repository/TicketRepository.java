package com.ticketdesk.repository;

import com.ticketdesk.model.Ticket;
import com.ticketdesk.model.TicketPriority;
import com.ticketdesk.model.TicketStatus;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface TicketRepository extends JpaRepository<Ticket, Long> {

    @Query("""
            SELECT t FROM Ticket t
            WHERE (:status IS NULL OR t.status = :status)
              AND (:priority IS NULL OR t.priority = :priority)
              AND (:category IS NULL OR LOWER(t.category) = LOWER(:category))
            ORDER BY t.createdAt DESC
            """)
    List<Ticket> findFiltered(@Param("status") TicketStatus status,
                              @Param("priority") TicketPriority priority,
                              @Param("category") String category);

    @Query("SELECT t.status, COUNT(t) FROM Ticket t GROUP BY t.status")
    List<Object[]> countGroupedByStatus();

    @Query("SELECT t.priority, COUNT(t) FROM Ticket t GROUP BY t.priority")
    List<Object[]> countGroupedByPriority();
}
