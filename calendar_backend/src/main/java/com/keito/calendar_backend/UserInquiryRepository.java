package com.keito.calendar_backend;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface UserInquiryRepository extends JpaRepository<UserInquiry, Long> {
    List<UserInquiry> findAllByOrderByCreatedAtDesc();
    Optional<UserInquiry> findByGithubIssueNumber(Integer githubIssueNumber);
}
