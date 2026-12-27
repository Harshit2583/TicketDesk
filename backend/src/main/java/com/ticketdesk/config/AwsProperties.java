package com.ticketdesk.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;

@Configuration
@ConfigurationProperties(prefix = "ticketdesk.aws")
public class AwsProperties {

    private String region = "us-east-1";
    private String dbSecretArn = "";
    private String ssmParamPrefix = "";
    private String s3AttachmentsBucket = "";
    private String uploadsPrefix = "uploads/";
    private String thumbnailsPrefix = "thumbnails/";
    private int presignExpiryMinutes = 10;
    private long maxUploadBytes = 10_485_760L;

    public String getRegion() {
        return region;
    }

    public void setRegion(String region) {
        this.region = region;
    }

    public String getDbSecretArn() {
        return dbSecretArn;
    }

    public void setDbSecretArn(String dbSecretArn) {
        this.dbSecretArn = dbSecretArn;
    }

    public String getSsmParamPrefix() {
        return ssmParamPrefix;
    }

    public void setSsmParamPrefix(String ssmParamPrefix) {
        this.ssmParamPrefix = ssmParamPrefix;
    }

    public String getS3AttachmentsBucket() {
        return s3AttachmentsBucket;
    }

    public void setS3AttachmentsBucket(String s3AttachmentsBucket) {
        this.s3AttachmentsBucket = s3AttachmentsBucket;
    }

    public String getUploadsPrefix() {
        return uploadsPrefix;
    }

    public void setUploadsPrefix(String uploadsPrefix) {
        this.uploadsPrefix = uploadsPrefix;
    }

    public String getThumbnailsPrefix() {
        return thumbnailsPrefix;
    }

    public void setThumbnailsPrefix(String thumbnailsPrefix) {
        this.thumbnailsPrefix = thumbnailsPrefix;
    }

    public int getPresignExpiryMinutes() {
        return presignExpiryMinutes;
    }

    public void setPresignExpiryMinutes(int presignExpiryMinutes) {
        this.presignExpiryMinutes = presignExpiryMinutes;
    }

    public long getMaxUploadBytes() {
        return maxUploadBytes;
    }

    public void setMaxUploadBytes(long maxUploadBytes) {
        this.maxUploadBytes = maxUploadBytes;
    }
}
