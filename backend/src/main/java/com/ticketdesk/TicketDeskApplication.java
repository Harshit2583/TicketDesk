package com.ticketdesk;

import com.ticketdesk.config.AwsRuntimeEnvironmentPostProcessor;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication
public class TicketDeskApplication {

    public static void main(String[] args) {
        SpringApplication app = new SpringApplication(TicketDeskApplication.class);
        // Load DB credentials from Secrets Manager and non-secret config from SSM
        // before the DataSource and Flyway beans initialize.
        app.addInitializers(new AwsRuntimeEnvironmentPostProcessor());
        app.run(args);
    }
}
