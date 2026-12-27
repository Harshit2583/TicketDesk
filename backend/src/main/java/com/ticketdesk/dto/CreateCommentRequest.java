package com.ticketdesk.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record CreateCommentRequest(
        @NotBlank(message = "Author name is required")
        @Size(max = 100, message = "Author name must be at most 100 characters")
        String authorName,

        @NotBlank(message = "Comment body is required")
        @Size(max = 3000, message = "Comment body must be at most 3000 characters")
        String body,

        Long parentCommentId
) {}
