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
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectResponse;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.GetObjectPresignRequest;
import software.amazon.awssdk.services.s3.presigner.model.PresignedGetObjectRequest;
import software.amazon.awssdk.services.s3.presigner.model.PresignedPutObjectRequest;
import software.amazon.awssdk.services.s3.presigner.model.PutObjectPresignRequest;

import java.net.URI;
import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class AttachmentServiceTest {

    @Mock
    private TicketRepository ticketRepository;

    @Mock
    private AttachmentRepository attachmentRepository;

    @Mock
    private S3Client s3Client;

    @Mock
    private S3Presigner s3Presigner;

    private AwsProperties props;
    private AttachmentService attachmentService;
    private Ticket sampleTicket;

    @BeforeEach
    void setUp() {
        props = new AwsProperties();
        props.setS3AttachmentsBucket("tkt-demo-attachments");
        props.setUploadsPrefix("uploads/");
        props.setThumbnailsPrefix("thumbnails/");
        props.setPresignExpiryMinutes(10);
        props.setMaxUploadBytes(5_000_000L);

        attachmentService = new AttachmentService(
                ticketRepository, attachmentRepository, s3Client, s3Presigner, props);

        sampleTicket = new Ticket();
        sampleTicket.setId(7L);
    }

    @Test
    void createPresignedUpload_savesMetadataAndReturnsUrl() throws Exception {
        PresignedPutObjectRequest presignedPut = mock(PresignedPutObjectRequest.class);
        when(presignedPut.url()).thenReturn(URI.create("https://tkt-demo-attachments.s3.amazonaws.com/uploads/7/img.png?sig=abc").toURL());

        when(ticketRepository.findById(7L)).thenReturn(Optional.of(sampleTicket));
        when(attachmentRepository.save(any(Attachment.class))).thenAnswer(inv -> {
            Attachment a = inv.getArgument(0);
            a.setId(55L);
            return a;
        });
        when(s3Presigner.presignPutObject(any(PutObjectPresignRequest.class))).thenReturn(presignedPut);

        PresignAttachmentResponse resp = attachmentService.createPresignedUpload(
                7L, new PresignAttachmentRequest("../screen shot!.png", "image/png", 12345L));

        assertThat(resp.attachmentId()).isEqualTo(55L);
        assertThat(resp.filename()).isEqualTo("screen_shot_.png");
        assertThat(resp.s3Key()).startsWith("uploads/7/").endsWith("-screen_shot_.png");
        assertThat(resp.thumbnailKey()).startsWith("thumbnails/7/").endsWith("-screen_shot_.png.png");
        assertThat(resp.uploadUrl()).startsWith("https://");
        assertThat(resp.expiresInSeconds()).isEqualTo(600L);
    }

    @Test
    void createPresignedUpload_rejectsUnsupportedType() {
        when(ticketRepository.findById(7L)).thenReturn(Optional.of(sampleTicket));

        assertThatThrownBy(() -> attachmentService.createPresignedUpload(
                7L, new PresignAttachmentRequest("script.exe", "application/x-msdownload", 100L)))
                .isInstanceOf(BadRequestException.class)
                .hasMessageContaining("Unsupported file type");
    }

    @Test
    void createPresignedUpload_rejectsOversizedFile() {
        when(ticketRepository.findById(7L)).thenReturn(Optional.of(sampleTicket));

        assertThatThrownBy(() -> attachmentService.createPresignedUpload(
                7L, new PresignAttachmentRequest("huge.png", "image/png", 10_000_000L)))
                .isInstanceOf(BadRequestException.class)
                .hasMessageContaining("exceeds maximum limit");
    }

    @Test
    void createPresignedUpload_missingTicketThrowsNotFound() {
        when(ticketRepository.findById(404L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> attachmentService.createPresignedUpload(
                404L, new PresignAttachmentRequest("a.png", "image/png", 100L)))
                .isInstanceOf(ResourceNotFoundException.class);
    }

    @Test
    void toResponse_includesThumbnailUrlWhenExists() throws Exception {
        PresignedGetObjectRequest getReq = mock(PresignedGetObjectRequest.class);
        when(getReq.url()).thenReturn(URI.create("https://example.s3.amazonaws.com/signed").toURL());

        when(s3Presigner.presignGetObject(any(GetObjectPresignRequest.class))).thenReturn(getReq);
        when(s3Client.headObject(any(HeadObjectRequest.class))).thenReturn(HeadObjectResponse.builder().build());

        Attachment att = new Attachment();
        att.setId(9L);
        att.setTicket(sampleTicket);
        att.setFilename("error.png");
        att.setContentType("image/png");
        att.setFileSize(500L);
        att.setS3Key("uploads/7/error.png");
        att.setThumbnailKey("thumbnails/7/error.png.png");
        att.setCreatedAt(Instant.now());

        AttachmentResponse resp = attachmentService.toResponse(att);

        assertThat(resp.thumbnailAvailable()).isTrue();
        assertThat(resp.thumbnailUrl()).isNotNull();
        assertThat(resp.downloadUrl()).isNotNull();
    }

    @Test
    void toResponse_marksThumbnailUnavailableWhenNotYetGenerated() throws Exception {
        PresignedGetObjectRequest getReq = mock(PresignedGetObjectRequest.class);
        when(getReq.url()).thenReturn(URI.create("https://example.s3.amazonaws.com/signed").toURL());

        when(s3Presigner.presignGetObject(any(GetObjectPresignRequest.class))).thenReturn(getReq);
        when(s3Client.headObject(any(HeadObjectRequest.class))).thenThrow(NoSuchKeyException.builder().build());

        Attachment att = new Attachment();
        att.setId(9L);
        att.setTicket(sampleTicket);
        att.setFilename("error.png");
        att.setContentType("image/png");
        att.setFileSize(500L);
        att.setS3Key("uploads/7/error.png");
        att.setThumbnailKey("thumbnails/7/error.png.png");
        att.setCreatedAt(Instant.now());

        AttachmentResponse resp = attachmentService.toResponse(att);

        assertThat(resp.thumbnailAvailable()).isFalse();
        assertThat(resp.thumbnailUrl()).isNull();
        assertThat(resp.downloadUrl()).isNotNull();
    }

    @Test
    void sanitizeFilename_stripsTraversalAndSpecialChars() {
        assertThat(AttachmentService.sanitizeFilename("../../etc/passwd")).isEqualTo("passwd");
        assertThat(AttachmentService.sanitizeFilename("my shot (1).PNG")).isEqualTo("my_shot__1_.PNG");
    }
}
