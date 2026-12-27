package com.ticketdesk.config;

import org.junit.jupiter.api.Test;

import java.util.Map;

import static org.assertj.core.api.Assertions.*;

class AwsConfigLoaderTest {

    @Test
    void parseDbSecretJson_buildsJdbcUrlFromHostAndDbname() {
        String json = "{\"username\":\"ticketuser\",\"host\":\"db.internal\",\"port\":5432,\"dbname\":\"ticketdesk\"}";
        Map<String, Object> mapped = AwsRuntimeEnvironmentPostProcessor.parseDbSecretJson(json);

        assertThat(mapped).containsEntry("spring.datasource.username", "ticketuser");
        assertThat(mapped).containsEntry("spring.datasource.url", "jdbc:postgresql://db.internal:5432/ticketdesk");
    }

    @Test
    void parseDbSecretJson_prefersExplicitJdbcUrl() {
        String json = "{\"username\":\"ticketuser\",\"url\":\"jdbc:postgresql://custom:6432/app\"}";
        Map<String, Object> mapped = AwsRuntimeEnvironmentPostProcessor.parseDbSecretJson(json);

        assertThat(mapped).containsEntry("spring.datasource.url", "jdbc:postgresql://custom:6432/app");
    }

    @Test
    void mapSsmParameters_mapsKnownKeys() {
        Map<String, Object> mapped = AwsRuntimeEnvironmentPostProcessor.mapSsmParameters(Map.of(
                "s3_attachments_bucket", "my-bucket",
                "aws_region", "eu-west-1",
                "allowed_origins", "https://example.cloudfront.net"
        ));

        assertThat(mapped)
                .containsEntry("ticketdesk.aws.s3-attachments-bucket", "my-bucket")
                .containsEntry("ticketdesk.aws.region", "eu-west-1")
                .containsEntry("ticketdesk.cors.allowed-origins", "https://example.cloudfront.net");
    }
}
