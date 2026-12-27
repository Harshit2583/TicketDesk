package com.ticketdesk.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;

/**
 * Configures AWS SDK v2 S3 clients using the default credential provider chain
 * (ECS task role IAM credentials in AWS, or local AWS CLI profile/env vars in dev).
 * Never stores static access keys in code or configuration.
 */
@Configuration
public class AwsClientConfig {

    @Bean
    public S3Client s3Client(AwsProperties props) {
        return S3Client.builder()
                .region(Region.of(props.getRegion()))
                .build();
    }

    @Bean
    public S3Presigner s3Presigner(AwsProperties props) {
        return S3Presigner.builder()
                .region(Region.of(props.getRegion()))
                .build();
    }
}
