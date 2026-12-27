package com.ticketdesk.service;

import com.ticketdesk.config.AwsProperties;
import com.ticketdesk.dto.AttachmentResponse;
import com.ticketdesk.dto.PresignAttachmentRequest;
import com.ticketdesk.dto.PresignAttachmentResponse;
import com.ticketdesk.exception.BadRequestException;
import com.ticketdesk.exception.ResourceNotFoundException;
import com.ticketdesk.model.Attachment;
import com.ticketdesk.model.Ticket;
import com.ticketdesk.repository.AttachmentRepository;
import com.ticketdesk.repository.TicketRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.model.S3Exception;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.GetObjectPresignRequest;
import software.amazon.awssdk.services.s3.presigner.model.PresignedPutObjectRequest;
import software.amazon.awssdk.services.s3.presigner.model.PutObjectPresignRequest;

import java.time.Duration;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;

/**
 * Handles attachment metadata persistence and AWS S3 presigned URL generation.
 * The backend API never buffers or streams uploaded file bytes: the browser
 * uploads directly to S3 via the returned presigned PUT URL.
 */
@Service
public class AttachmentService {

    private static final Logger log = LoggerFactory.getLogger(AttachmentService.class);

    static final Set<String> ALLOWED_CONTENT_TYPES = Set.of(
            "image/png",
            "image/jpeg",
            "image/webp",
            "image/gif",
            "application/pdf",
            "text/plain"
    );

    private final TicketRepository ticketRepository;
    private final AttachmentRepository attachmentRepository;
    private final S3Client s3Client;
    private final S3Presigner s3Presigner;
    private final AwsProperties awsProperties;

    public AttachmentService(TicketRepository ticketRepository,
                             AttachmentRepository attachmentRepository,
                             S3Client s3Client,
                             S3Presigner s3Presigner,
                             AwsProperties awsProperties) {
        this.ticketRepository = ticketRepository;
        this.attachmentRepository = attachmentRepository;
        this.s3Client = s3Client;
        this.s3Presigner = s3Presigner;
        this.awsProperties = awsProperties;
    }

    @Transactional
    public PresignAttachmentResponse createPresignedUpload(Long ticketId, PresignAttachmentRequest req) {
        Ticket ticket = ticketRepository.findById(ticketId)
                .orElseThrow(() -> new ResourceNotFoundException("Ticket not found: " + ticketId));

        String bucket = awsProperties.getS3AttachmentsBucket();
        if (!StringUtils.hasText(bucket)) {
            throw new IllegalStateException("S3 attachments bucket is not configured");
        }

        String normalizedType = req.contentType().trim().toLowerCase(Locale.ROOT);
        if (!ALLOWED_CONTENT_TYPES.contains(normalizedType)) {
            throw new BadRequestException("Unsupported file type: " + normalizedType
                    + ". Allowed types: png, jpeg, webp, gif, pdf, txt");
        }
        if (req.fileSize() > awsProperties.getMaxUploadBytes()) {
            throw new BadRequestException("File size exceeds maximum limit of "
                    + awsProperties.getMaxUploadBytes() + " bytes");
        }

        String safeFilename = sanitizeFilename(req.filename());
        String uniqueId = UUID.randomUUID().toString();
        String uploadsPrefix = normalizePrefix(awsProperties.getUploadsPrefix());
        String thumbnailsPrefix = normalizePrefix(awsProperties.getThumbnailsPrefix());

        String relativePath = ticketId + "/" + uniqueId + "-" + safeFilename;
        String s3Key = uploadsPrefix + relativePath;
        // Matches the Lambda thumbnail generator output convention: thumbnails/<relativePath>.png
        String thumbnailKey = thumbnailsPrefix + relativePath + ".png";

        Attachment attachment = new Attachment();
        attachment.setTicket(ticket);
        attachment.setFilename(safeFilename);
        attachment.setContentType(normalizedType);
        attachment.setFileSize(req.fileSize());
        attachment.setS3Key(s3Key);
        attachment.setThumbnailKey(thumbnailKey);
        Attachment saved = attachmentRepository.save(attachment);

        Duration expiry = Duration.ofMinutes(awsProperties.getPresignExpiryMinutes());
        PutObjectRequest putObjectRequest = PutObjectRequest.builder()
                .bucket(bucket)
                .key(s3Key)
                .contentType(normalizedType)
                .build();

        PutObjectPresignRequest presignRequest = PutObjectPresignRequest.builder()
                .signatureDuration(expiry)
                .putObjectRequest(putObjectRequest)
                .build();

        PresignedPutObjectRequest presigned = s3Presigner.presignPutObject(presignRequest);

        return new PresignAttachmentResponse(
                saved.getId(),
                saved.getFilename(),
                saved.getContentType(),
                saved.getFileSize(),
                saved.getS3Key(),
                saved.getThumbnailKey(),
                presigned.url().toString(),
                expiry.toSeconds()
        );
    }

    public AttachmentResponse toResponse(Attachment attachment) {
        String bucket = awsProperties.getS3AttachmentsBucket();
        String downloadUrl = null;
        String thumbnailUrl = null;
        boolean thumbnailAvailable = false;

        if (StringUtils.hasText(bucket)) {
            downloadUrl = presignGet(bucket, attachment.getS3Key());
            if (isImage(attachment.getContentType()) && objectExists(bucket, attachment.getThumbnailKey())) {
                thumbnailUrl = presignGet(bucket, attachment.getThumbnailKey());
                thumbnailAvailable = true;
            }
        }

        return new AttachmentResponse(
                attachment.getId(),
                attachment.getTicket().getId(),
                attachment.getFilename(),
                attachment.getContentType(),
                attachment.getFileSize(),
                attachment.getS3Key(),
                attachment.getThumbnailKey(),
                downloadUrl,
                thumbnailUrl,
                thumbnailAvailable,
                attachment.getCreatedAt()
        );
    }

    private String presignGet(String bucket, String key) {
        try {
            GetObjectPresignRequest req = GetObjectPresignRequest.builder()
                    .signatureDuration(Duration.ofMinutes(awsProperties.getPresignExpiryMinutes()))
                    .getObjectRequest(GetObjectRequest.builder().bucket(bucket).key(key).build())
                    .build();
            return s3Presigner.presignGetObject(req).url().toString();
        } catch (Exception ex) {
            log.warn("Failed to presign GET URL for key {}: {}", key, ex.getClass().getSimpleName());
            return null;
        }
    }

    private boolean objectExists(String bucket, String key) {
        try {
            s3Client.headObject(HeadObjectRequest.builder().bucket(bucket).key(key).build());
            return true;
        } catch (NoSuchKeyException ex) {
            return false;
        } catch (S3Exception ex) {
            if (ex.statusCode() == 404) {
                return false;
            }
            log.debug("HeadObject failed for {} (status {}): {}", key, ex.statusCode(), ex.getMessage());
            return false;
        } catch (Exception ex) {
            log.debug("HeadObject error for {}: {}", key, ex.getClass().getSimpleName());
            return false;
        }
    }

    static boolean isImage(String contentType) {
        return contentType != null && contentType.toLowerCase(Locale.ROOT).startsWith("image/");
    }

    static String sanitizeFilename(String original) {
        String base = original.replace("\\", "/");
        int lastSlash = base.lastIndexOf('/');
        if (lastSlash >= 0) {
            base = base.substring(lastSlash + 1);
        }
        String cleaned = base.replaceAll("[^a-zA-Z0-9._-]", "_").trim();
        if (cleaned.isEmpty() || cleaned.equals(".") || cleaned.equals("..")) {
            return "attachment";
        }
        return cleaned.length() > 120 ? cleaned.substring(cleaned.length() - 120) : cleaned;
    }

    private static String normalizePrefix(String prefix) {
        if (!StringUtils.hasText(prefix)) {
            return "";
        }
        return prefix.endsWith("/") ? prefix : prefix + "/";
    }
}
