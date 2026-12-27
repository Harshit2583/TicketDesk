package com.ticketdesk.dto;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record PresignAttachmentRequest(
        @NotBlank(message = "Filename is required")
        @Size(max = 255, message = "Filename must be at most 255 characters")
        String filename,

        @NotBlank(message = "Content type is required")
        @Size(max = 120, message = "Content type must be at most 120 characters")
        String contentType,

        @Min(value = 1, message = "File size must be greater than 0")
        long fileSize
) {}
