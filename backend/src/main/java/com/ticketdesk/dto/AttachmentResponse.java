package com.ticketdesk.dto;

import java.time.Instant;

public record AttachmentResponse(
        Long id,
        Long ticketId,
        String filename,
        String contentType,
        long fileSize,
        String s3Key,
        String thumbnailKey,
        String downloadUrl,
        String thumbnailUrl,
        boolean thumbnailAvailable,
        Instant createdAt
) {}
