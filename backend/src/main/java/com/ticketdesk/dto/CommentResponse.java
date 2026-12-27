package com.ticketdesk.dto;

import java.time.Instant;

public record CommentResponse(
        Long id,
        Long ticketId,
        Long parentCommentId,
        String authorName,
        String body,
        Instant createdAt
) {}
