package com.keito.calendar_backend;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import com.fasterxml.jackson.databind.ObjectMapper;
import javax.sql.DataSource;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Import;

class OwnerBeanWiringTest {
    private final ApplicationContextRunner contextRunner = new ApplicationContextRunner()
            .withUserConfiguration(OwnerBeanConfiguration.class)
            .withPropertyValues("GITHUB_TOKEN=", "GEMINI_API_KEY=", "OWNER_AUTH_TOKEN=");

    @Test
    void ownerBeansInstantiateWithTheirSpringConstructors() {
        contextRunner.run(context -> {
            assertThat(context).hasNotFailed();
            assertThat(context).hasSingleBean(OwnerController.class);
            assertThat(context).hasSingleBean(OwnerInquiryService.class);
            assertThat(context).hasSingleBean(GitHubWorkflowDispatcher.class);
            assertThat(context).hasSingleBean(OwnerTriageAiService.class);
            assertThat(context).hasSingleBean(OwnerAuthFilter.class);
            assertThat(context).hasSingleBean(TriageSettingsService.class);
            assertThat(context).hasSingleBean(OwnerUserStatsService.class);
            assertThat(context).hasSingleBean(GeminiService.class);
            assertThat(context).hasSingleBean(InquiryService.class);
        });
    }

    @Configuration(proxyBeanMethods = false)
    @Import({
        OwnerController.class,
        OwnerInquiryService.class,
        GitHubWorkflowDispatcher.class,
        OwnerTriageAiService.class,
        OwnerAuthFilter.class,
        OwnerUserStatsService.class,
        TriageSettingsService.class,
        GeminiService.class,
        InquiryService.class
    })
    static class OwnerBeanConfiguration {
        @Bean
        DataSource dataSource() {
            return mock(DataSource.class);
        }

        @Bean
        ObjectMapper objectMapper() {
            return new ObjectMapper();
        }

        @Bean
        UserRepository userRepository() {
            return mock(UserRepository.class);
        }

        @Bean
        TriageSettingsRepository triageSettingsRepository() {
            return mock(TriageSettingsRepository.class);
        }

        @Bean
        UserInquiryRepository userInquiryRepository() {
            return mock(UserInquiryRepository.class);
        }

        @Bean
        InquiryTriageService inquiryTriageService() {
            return mock(InquiryTriageService.class);
        }
    }
}
