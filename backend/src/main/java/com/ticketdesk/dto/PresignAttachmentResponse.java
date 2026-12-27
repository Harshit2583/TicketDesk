package com.ticketdesk.dto;

public record PresignAttachmentResponse(
        Long attachmentId,
        String filename,
        String contentType,
        long fileSize,
        String s3Key,
        String thumbnailKey,
        String uploadUrl,
        long expiresInSeconds
) {}
