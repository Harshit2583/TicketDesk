package com.ticketdesk.config;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationContextInitializer;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.core.env.ConfigurableEnvironment;
import org.springframework.core.env.MapPropertySource;
import org.springframework.util.StringUtils;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.secretsmanager.SecretsManagerClient;
import software.amazon.awssdk.services.secretsmanager.model.GetSecretValueRequest;
import software.amazon.awssdk.services.ssm.SsmClient;
import software.amazon.awssdk.services.ssm.model.GetParametersByPathRequest;
import software.amazon.awssdk.services.ssm.model.Parameter;

import java.util.HashMap;
import java.util.Map;

/**
 * Loads runtime secrets from AWS Secrets Manager and non-secret application
 * configuration from AWS SSM Parameter Store using AWS SDK v2.
 *
 * <p>This runs early during Spring Boot startup so resolved values are
 * available to DataSource, Flyway, and @ConfigurationProperties beans.
 * ECS may also inject these values directly as environment variables; when
 * already present in the environment, existing non-blank values are kept.
 */
public class AwsRuntimeEnvironmentPostProcessor
        implements ApplicationContextInitializer<ConfigurableApplicationContext> {

    private static final Logger log = LoggerFactory.getLogger(AwsRuntimeEnvironmentPostProcessor.class);
    private static final ObjectMapper OBJECT_MAPPER = new ObjectMapper();

    @Override
    public void initialize(ConfigurableApplicationContext applicationContext) {
        ConfigurableEnvironment env = applicationContext.getEnvironment();
        String regionName = env.getProperty("AWS_REGION", env.getProperty("ticketdesk.aws.region", "us-east-1"));
        Region region = Region.of(regionName);

        Map<String, Object> resolved = new HashMap<>();

        String dbSecretArn = env.getProperty("DB_SECRET_ARN", env.getProperty("ticketdesk.aws.db-secret-arn", ""));
        if (StringUtils.hasText(dbSecretArn)) {
            loadDbSecret(region, dbSecretArn, env, resolved);
        }

        String ssmPrefix = env.getProperty("SSM_PARAM_PREFIX", env.getProperty("ticketdesk.aws.ssm-param-prefix", ""));
        if (StringUtils.hasText(ssmPrefix)) {
            loadSsmParameters(region, ssmPrefix, env, resolved);
        }

        if (!resolved.isEmpty()) {
            env.getPropertySources().addFirst(new MapPropertySource("awsRuntimeConfig", resolved));
            log.info("Loaded {} runtime configuration properties from AWS", resolved.size());
        }
    }

    private void loadDbSecret(Region region,
                              String secretArn,
                              ConfigurableEnvironment env,
                              Map<String, Object> target) {
        try (SecretsManagerClient client = SecretsManagerClient.builder().region(region).build()) {
            String secretString = client.getSecretValue(
                    GetSecretValueRequest.builder().secretId(secretArn).build()
            ).secretString();

            Map<String, Object> mapped = parseDbSecretJson(secretString);
            mapped.forEach((key, value) -> {
                if (!StringUtils.hasText(env.getProperty(key))) {
                    target.put(key, value);
                }
            });
            log.info("Successfully resolved database credentials from Secrets Manager");
        } catch (Exception ex) {
            // Do not log secret contents or stack trace details that might leak metadata
            log.warn("Could not load DB secret from Secrets Manager ({}); falling back to env vars",
                    ex.getClass().getSimpleName());
        }
    }

    private void loadSsmParameters(Region region,
                                   String prefix,
                                   ConfigurableEnvironment env,
                                   Map<String, Object> target) {
        try (SsmClient ssm = SsmClient.builder().region(region).build()) {
            String normalizedPrefix = prefix.endsWith("/") ? prefix.substring(0, prefix.length() - 1) : prefix;
            String nextToken = null;
            Map<String, String> params = new HashMap<>();

            do {
                GetParametersByPathRequest.Builder req = GetParametersByPathRequest.builder()
                        .path(normalizedPrefix)
                        .recursive(true)
                        .withDecryption(false);
                if (nextToken != null) {
                    req.nextToken(nextToken);
                }
                var resp = ssm.getParametersByPath(req.build());
                for (Parameter p : resp.parameters()) {
                    String name = p.name();
                    String shortKey = name.substring(name.lastIndexOf('/') + 1);
                    params.put(shortKey, p.value());
                }
                nextToken = resp.nextToken();
            } while (nextToken != null);

            Map<String, Object> mapped = mapSsmParameters(params);
            mapped.forEach((key, value) -> {
                if (!StringUtils.hasText(env.getProperty(key))) {
                    target.put(key, value);
                }
            });
            log.info("Successfully resolved {} parameters from SSM Parameter Store", params.size());
        } catch (Exception ex) {
            log.warn("Could not load parameters from SSM ({}); falling back to env vars",
                    ex.getClass().getSimpleName());
        }
    }

    /**
     * Parses Secrets Manager DB credential JSON into Spring datasource property keys.
     * Exposed package-private for unit testing.
     */
    static Map<String, Object> parseDbSecretJson(String secretJson) {
        Map<String, Object> result = new HashMap<>();
        if (!StringUtils.hasText(secretJson)) {
            return result;
        }
        try {
            Map<String, Object> raw = OBJECT_MAPPER.readValue(secretJson, new TypeReference<>() {});
            putIfPresent(result, "spring.datasource.username", raw.get("username"));
            putIfPresent(result, "spring.datasource.password", raw.get("password"));

            Object jdbcUrl = raw.get("url");
            if (jdbcUrl != null && StringUtils.hasText(jdbcUrl.toString())) {
                result.put("spring.datasource.url", jdbcUrl.toString());
            } else if (raw.get("host") != null && raw.get("dbname") != null) {
                String port = raw.get("port") != null ? raw.get("port").toString() : "5432";
                result.put("spring.datasource.url",
                        "jdbc:postgresql://" + raw.get("host") + ":" + port + "/" + raw.get("dbname"));
            }
        } catch (Exception ex) {
            throw new IllegalStateException("Failed to parse database secret JSON", ex);
        }
        return result;
    }

    /**
     * Maps short SSM parameter names to Spring Boot configuration keys.
     * Exposed package-private for unit testing.
     */
    static Map<String, Object> mapSsmParameters(Map<String, String> params) {
        Map<String, Object> result = new HashMap<>();
        if (params == null) {
            return result;
        }
        putIfPresent(result, "ticketdesk.aws.s3-attachments-bucket", params.get("s3_attachments_bucket"));
        putIfPresent(result, "ticketdesk.aws.region", params.get("aws_region"));
        putIfPresent(result, "ticketdesk.cors.allowed-origins", params.get("allowed_origins"));
        putIfPresent(result, "ticketdesk.aws.uploads-prefix", params.get("uploads_prefix"));
        putIfPresent(result, "ticketdesk.aws.thumbnails-prefix", params.get("thumbnails_prefix"));
        return result;
    }

    private static void putIfPresent(Map<String, Object> target, String key, Object value) {
        if (value != null && StringUtils.hasText(value.toString())) {
            target.put(key, value.toString());
        }
    }
}
